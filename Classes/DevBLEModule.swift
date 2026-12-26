#if DEBUG
import Foundation

enum DevBLEEvent {
    case bluetooth, scan(Bool), discovery, connection(UUID)
    case message(UUID, ExchangeMessage)
    case delivery(UUID, UUID, ExchangeMessage.Delivery)
    case error(UUID?, String)
}

/// `bt.*` and `gatt.*` of the DEV console. `bt.connect` opens a `terminal` connection;
/// `gatt.*` work only through its `SATRawTerminal`.
@MainActor
final class DevBLEModule {
    private let bluetooth: SATDeviceSessions
    var publish: ((String, DevValue) -> Void)?
    var sessionID: (() -> UUID?)?
    private var issuingSession: UUID?
    private var operations: [UUID: UUID] = [:]

    init(bluetooth: SATDeviceSessions, console: DevConsole) {
        self.bluetooth = bluetooth
        console.addModule("bt")
        console.addModule("gatt")
        register(in: console)
        bluetooth.devEventHandler = { [weak self] in self?.receive($0) }
    }

    private func register(in console: DevConsole) {
        func command(_ name: String, _ description: String, _ args: [DevArgument] = [],
                     _ handler: @escaping @MainActor ([String: DevValue]) throws -> DevValue) {
            console.register(.init(name: name, description: description, arguments: args, handler: handler))
        }
        let device = DevArgument(name: "device", kind: .string, description: "BLE device identifier UUID")
        command("bt.status", "Bluetooth state, scanning and known connections") { [self] _ in status() }
        command("bt.devices", "Discovered candidates with Discovery validation") { [self] _ in
            .object(["devices": .array(bluetooth.discoveredDevices.map(deviceValue))])
        }
        command("bt.scan.start", "Start the normal 12-second SAT service scan") { [self] _ in
            guard bluetooth.bluetoothAvailable else { throw fault("bluetooth_unavailable", "Bluetooth is unavailable") }
            bluetooth.startScan()
            return .object(["accepted": .bool(true)])
        }
        command("bt.scan.stop", "Stop the normal scan") { [self] _ in
            bluetooth.stopScan()
            return .object(["accepted": .bool(true)])
        }
        command("bt.connect", "Connect a validated discovered candidate in terminal mode", [device]) { [self] args in
            let id = try deviceID(args)
            guard bluetooth.bluetoothAvailable else { throw fault("bluetooth_unavailable", "Bluetooth is unavailable") }
            let phase = bluetooth.phase(id)
            guard phase == .disconnected || phase == .failed else { throw fault("busy", "Device is not disconnected") }
            guard let candidate = bluetooth.discoveredDevices.first(where: { $0.id == id }),
                  candidate.metadata?.isValid == true, candidate.isConnectable,
                  !bluetooth.identityConflicts.contains(candidate.id) else {
                throw fault("discovery_invalid", "A valid, connectable, unambiguous Discovery candidate is required")
            }
            bluetooth.connect(id, mode: .terminal)
            return .object(["accepted": .bool(true)])
        }
        command("bt.disconnect", "Explicitly disconnect a known device", [device]) { [self] args in
            bluetooth.disconnect(try deviceID(args))
            return .object(["accepted": .bool(true)])
        }
        command("gatt.status", "SAT channel mode and active transfer", [device]) { [self] args in
            gattStatus(try deviceID(args))
        }
        command("gatt.send", "Send 1 to 1024 bytes as a contiguous HEX string",
                [device, DevArgument(name: "hex", kind: .string, description: "1 to 1024 bytes, 2 HEX digits per byte")]) { [self] args in
            let id = try deviceID(args)
            guard let hex = args["hex"]?.string, let bytes = DevBytes.decode(hex), !bytes.isEmpty else {
                throw DevFault.invalidArguments
            }
            if bluetooth.phase(id) == .ready, bluetooth.mode(id) == .control {
                throw fault("control_mode", "The device is connected in control mode: run bt.disconnect, then bt.connect")
            }
            guard let terminal = bluetooth.terminal(for: id), terminal.isOpen else {
                throw fault("not_ready", "SAT channel is not ready")
            }
            guard terminal.canSend else { throw fault("busy", "An SAT transfer is already active") }
            issuingSession = sessionID?()
            defer { issuingSession = nil }
            guard let operation = terminal.send(bytes) else {
                throw fault("not_ready", "SAT transfer was not accepted")
            }
            return .object(["accepted": .bool(true), "operation": .string(operation.uuidString)])
        }
    }

    private func fault(_ code: String, _ message: String) -> DevFault { DevFault(code: code, message: message) }

    /// A device found by scanning or with a known connection state.
    private func deviceID(_ args: [String: DevValue]) throws -> UUID {
        guard let raw = args["device"]?.string, let id = UUID(uuidString: raw) else { throw DevFault.invalidArguments }
        guard isKnown(id) else { throw fault("device_not_found", "Device UUID is not known; scan first") }
        return id
    }

    private func isKnown(_ id: UUID) -> Bool {
        bluetooth.discoveredDevices.contains { $0.id == id } || bluetooth.phases[id] != nil
    }

    private func deviceValue(_ device: DiscoveredDevice) -> DevValue {
        var value: [String: DevValue] = [
            "device": .string(device.id.uuidString), "name": device.name.map(DevValue.string) ?? .null,
            "rssi": device.rssi.map { .integer($0) } ?? .null, "connectable": .bool(device.isConnectable),
            "serviceData": device.serviceData.map { .string(DevBytes.hex($0)) } ?? .null,
            "discoveryValid": .bool(device.metadata?.isValid == true),
            "identityConflict": .bool(bluetooth.identityConflicts.contains(device.id)),
            "selectable": .bool(device.metadata?.isValid == true && device.isConnectable &&
                                !bluetooth.identityConflicts.contains(device.id))
        ]
        if let metadata = device.metadata {
            value["productID"] = .integer(metadata.productID)
            value["serialNumber"] = .integer(metadata.serialNumber)
            value["flags"] = .integer(metadata.flags)
            value["homeHint"] = .integer(metadata.homeHint)
            value["protocolVersion"] = .integer(metadata.protocolVersion)
            value["onboardingOpen"] = .bool(metadata.isOpenForAdding)
        }
        return .object(value)
    }

    func status() -> DevValue {
        let ids = Set(bluetooth.phases.keys).union(bluetooth.connectedDeviceIDs)
        return .object([
            "available": .bool(bluetooth.bluetoothAvailable), "state": .integer(bluetooth.bluetoothState.rawValue),
            "scanning": .bool(bluetooth.isScanning),
            "connections": .array(ids.sorted { $0.uuidString < $1.uuidString }.map(connectionStatus))
        ])
    }

    private func connectionStatus(_ id: UUID) -> DevValue {
        let phase = bluetooth.phase(id)
        return .object([
            "device": .string(id.uuidString), "phase": .string(String(describing: phase)),
            "connected": .bool(bluetooth.connectedDeviceIDs.contains(id)),
            "error": bluetooth.connectionErrors[id].map { .string(String(localized: $0)) } ?? .null
        ])
    }

    /// The library does not report write limits: their fields stay `null`.
    private func gattStatus(_ id: UUID) -> DevValue {
        let phase = bluetooth.phase(id)
        let terminal = bluetooth.terminal(for: id)
        let operation = terminal?.activeMessageID
        let mode = phase == .ready ? bluetooth.mode(id) : nil
        return .object([
            "device": .string(id.uuidString), "phase": .string(String(describing: phase)),
            "ready": .bool(phase == .ready),
            "mode": mode.map { .string($0.rawValue) } ?? .null,
            "canSend": .bool(terminal?.canSend ?? false),
            "sending": .bool(operation != nil),
            "activeOperation": operation.map { .string($0.uuidString) } ?? .null,
            "invalidFragments": bluetooth.invalidFragments(id).map { .integer($0) } ?? .null,
            "maximumWriteWithResponse": .null,
            "maximumWriteWithoutResponse": .null,
            "fragmentWriteLimit": .null,
            "fragmentPayloadLimit": .null,
            "maximumMessageSize": .integer(1024)
        ])
    }

    private func receive(_ event: DevBLEEvent) {
        switch event {
        case .bluetooth:
            publish?("bt.state", status())
        case .scan(let scanning):
            publish?(scanning ? "bt.scan.started" : "bt.scan.stopped", .object(["scanning": .bool(scanning)]))
        case .discovery:
            // Include all candidates: an update can invalidate another candidate with the same serial.
            publish?("bt.devices.updated", .object(["devices": .array(bluetooth.discoveredDevices.map(deviceValue))]))
        case .connection(let id):
            publish?("bt.connection.changed", connectionStatus(id))
            if isKnown(id) {
                publish?("gatt.state", gattStatus(id))
            } else {
                publish?("gatt.state", .object(["device": .string(id.uuidString), "ready": .bool(false)]))
            }
        case .message(let id, let message):
            if message.direction == .outgoing {
                if let issuingSession { operations[message.id] = issuingSession }
                return
            }
            publish?("gatt.received", .object([
                "device": .string(id.uuidString), "size": .integer(message.data.count),
                "hex": .string(DevBytes.hex(message.data)), "crc32": .string(DevBytes.crc32(message.data))
            ]))
        case .delivery(let id, let messageID, let delivery):
            let origin = operations.removeValue(forKey: messageID)
            // Never attribute a previous session's result to a new session.
            if let origin, origin != sessionID?() { return }
            let name: String
            switch delivery {
            case .sending: return
            case .acknowledged: name = "gatt.sent"
            case .failed: name = "gatt.failed"
            case .unknown: name = "gatt.unknown"
            }
            publish?(name, .object([
                "device": .string(id.uuidString), "operation": .string(messageID.uuidString),
                "source": .string(origin == nil ? "app" : "console")
            ]))
            if isKnown(id) {
                publish?("gatt.state", gattStatus(id))
            }
        case .error(let id, let message):
            publish?("gatt.error", .object(["device": id.map { .string($0.uuidString) } ?? .null,
                                          "message": .string(message)]))
        }
    }
}
#endif
