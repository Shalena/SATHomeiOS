import SwiftUI
import CoreBluetooth
import Observation

private struct CharacteristicIdentifier: Hashable {
    let peripheralID: UUID
    let serviceUUID: String
    let characteristicUUID: String

    init(peripheral: CBPeripheral, characteristic: CBCharacteristic) {
        peripheralID = peripheral.identifier
        serviceUUID = characteristic.service?.uuid.uuidString ?? "unknown-service"
        characteristicUUID = characteristic.uuid.uuidString
    }
}

struct BluetoothMessage: Identifiable {
    let id = UUID()
    let characteristicUUID: String
    let value: String
    let receivedAt = Date()
}

struct ExchangeMessage: Identifiable {
    enum Direction { case outgoing, incoming }
    enum Delivery { case sending, acknowledged, failed, unknown }
    let id = UUID()
    let data: Data
    let direction: Direction
    let date = Date()
    var delivery: Delivery

    var value: String {
        String(data: data, encoding: .utf8)
            ?? data.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

enum SATConnectionPhase {
    case disconnected, connecting, preparing, ready, failed
}

enum SATReplyPhase {
    case idle, waiting, received, noResponse, unknown
}

@MainActor
@Observable
final class BluetoothManager: NSObject {
    private var centralManager: CBCentralManager?
    // A BLE session belongs to this app-scoped manager, not the discovery
    // list or a navigation destination. Retain its peripheral until it ends.
    @ObservationIgnored private var activePeripherals: [UUID: CBPeripheral] = [:]
    private(set) var statusMessage: LocalizedStringResource = "Waiting for Bluetooth…"
    private(set) var bluetoothAvailable = false {
        didSet {
            #if DEBUG
            devEventHandler?(.bluetooth)
            #endif
        }
    }
    private(set) var isScanning = false {
        didSet {
            #if DEBUG
            if oldValue != isScanning { devEventHandler?(.scan(isScanning)) }
            #endif
        }
    }
    private(set) var discoveredDevices: [DiscoveredDevice] = []
    private(set) var identityConflicts = Set<UUID>()
    private(set) var connectedPeripheralIDs = Set<UUID>() {
        didSet {
            #if DEBUG
            for id in oldValue.symmetricDifference(connectedPeripheralIDs) { devEventHandler?(.connection(id)) }
            #endif
        }
    }
    private(set) var servicesByPeripheralID: [UUID: [CBService]] = [:]
    private(set) var characteristicsByPeripheralID: [UUID: [String: [CBCharacteristic]]] = [:]
    private(set) var discoveryErrorsByPeripheralID: [UUID: [LocalizedStringResource]] = [:]
    private(set) var connectionPhases: [UUID: SATConnectionPhase] = [:] {
        didSet {
            #if DEBUG
            for (id, phase) in connectionPhases where oldValue[id] != phase { devEventHandler?(.connection(id)) }
            #endif
        }
    }
    private(set) var connectionErrors: [UUID: LocalizedStringResource] = [:]
    private(set) var exchangeMessages: [UUID: [ExchangeMessage]] = [:]
    private(set) var replyPhases: [UUID: SATReplyPhase] = [:]

    private var characteristicValues: [CharacteristicIdentifier: String] = [:]
    private var characteristicStatuses: [CharacteristicIdentifier: LocalizedStringResource] = [:]
    private var deviceMessages: [UUID: [BluetoothMessage]] = [:]
    private var satTransfers: [UUID: SATPendingWrite] = [:]
    private var satAssemblies: [UUID: SATMessageAssembly] = [:]
    private var responseListeningPeripheralIDs = Set<UUID>()
    private var scanRequested = false
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var connectionTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var writeTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var replyTasks: [UUID: Task<Void, Never>] = [:]
    #if DEBUG
    @ObservationIgnored var devEventHandler: ((DevBLEEvent) -> Void)?

    var devBluetoothState: Int { centralManager?.state.rawValue ?? 0 }
    var devKnownPeripherals: [UUID: CBPeripheral] {
        var known = Dictionary(uniqueKeysWithValues: discoveredDevices.map { ($0.id, $0.peripheral) })
        known.merge(activePeripherals) { _, active in active }
        return known
    }
    func devTransfer(on id: UUID) -> UUID? { satTransfers[id]?.messageID }
    #endif

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    func startScan() {
        stopScan()
        discoveredDevices = []
        identityConflicts = []
        scanRequested = true
        beginScanIfPossible()
    }

    private func beginScanIfPossible() {
        guard scanRequested, centralManager?.state == .poweredOn else { return }
        isScanning = true
        centralManager?.scanForPeripherals(
            withServices: [SATTransport.service],
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        scanTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(12)) } catch { return }
            self?.stopScan()
        }
    }

    func stopScan() {
        scanRequested = false
        scanTask?.cancel()
        scanTask = nil
        centralManager?.stopScan()
        isScanning = false
    }

    func savedPeripheral(_ saved: SavedSATDevice) -> DiscoveredDevice? {
        guard let peripheral = activePeripherals[saved.peripheralID]
            ?? centralManager?.retrievePeripherals(withIdentifiers: [saved.peripheralID]).first
        else { return nil }
        var device = DiscoveredDevice(peripheral: peripheral)
        // Cached identity is only for SC-001's local membership stub, not authentication.
        device.metadata = SATDiscoveryData(
            productID: saved.productID, serialNumber: saved.serialNumber
        )
        return device
    }

    func phase(on peripheral: CBPeripheral) -> SATConnectionPhase {
        connectionPhases[peripheral.identifier] ?? .disconnected
    }

    func connect(_ peripheral: CBPeripheral) {
        guard centralManager?.state == .poweredOn else {
            failConnection(peripheral, message: statusMessage)
            return
        }
        guard peripheral.state == .disconnected else { return }
        activePeripherals[peripheral.identifier] = peripheral
        stopScan()
        clearChannel(peripheral)
        connectionErrors[peripheral.identifier] = nil
        connectionPhases[peripheral.identifier] = .connecting
        peripheral.delegate = self
        centralManager?.connect(peripheral)
        connectionTasks[peripheral.identifier]?.cancel()
        connectionTasks[peripheral.identifier] = Task { [weak self, weak peripheral] in
            do { try await Task.sleep(for: .seconds(20)) } catch { return }
            guard let self, let peripheral, self.phase(on: peripheral) != .ready else { return }
            self.failConnection(peripheral, message: "Connection timed out. Try again.")
        }
    }

    func disconnect(_ peripheral: CBPeripheral) {
        connectionTasks[peripheral.identifier]?.cancel()
        clearChannel(peripheral)
        connectionPhases[peripheral.identifier] = .disconnected
        // Only an explicit disconnect action ends the session during navigation.
        if peripheral.state == .connected || peripheral.state == .connecting {
            centralManager?.cancelPeripheralConnection(peripheral)
        } else if peripheral.state == .disconnected {
            activePeripherals[peripheral.identifier] = nil
        }
    }

    private func failConnection(_ peripheral: CBPeripheral, message: LocalizedStringResource) {
        connectionTasks[peripheral.identifier]?.cancel()
        clearChannel(peripheral)
        connectionErrors[peripheral.identifier] = message
        #if DEBUG
        devEventHandler?(.error(peripheral.identifier, String(localized: message)))
        #endif
        connectionPhases[peripheral.identifier] = .failed
        if peripheral.state == .connected || peripheral.state == .connecting {
            centralManager?.cancelPeripheralConnection(peripheral)
        } else if peripheral.state == .disconnected {
            activePeripherals[peripheral.identifier] = nil
        }
    }

    private func clearChannel(_ peripheral: CBPeripheral) {
        let id = peripheral.identifier
        if let transfer = satTransfers[id] {
            updateDelivery(transfer.messageID, on: id, to: .unknown)
            replyPhases[id] = .unknown
        } else if replyPhases[id] == .waiting {
            replyPhases[id] = .unknown
        }
        satTransfers[id] = nil
        satAssemblies[id] = nil
        writeTasks[id]?.cancel()
        writeTasks[id] = nil
        replyTasks[id]?.cancel()
        replyTasks[id] = nil
        characteristicValues = characteristicValues.filter { $0.key.peripheralID != id }
        characteristicsByPeripheralID[id] = nil
        servicesByPeripheralID[id] = nil
        responseListeningPeripheralIDs.remove(id)
    }

    func satRX(on peripheral: CBPeripheral) -> CBCharacteristic? {
        characteristicsByPeripheralID[peripheral.identifier]?[SATTransport.service.uuidString]?
            .first(where: isSATRX)
    }

    func isSATRX(_ characteristic: CBCharacteristic) -> Bool {
        characteristic.service?.uuid == SATTransport.service && characteristic.uuid == SATTransport.rx
    }

    private func isSATTX(_ characteristic: CBCharacteristic) -> Bool {
        characteristic.service?.uuid == SATTransport.service && characteristic.uuid == SATTransport.tx
    }

    func canSend(to characteristic: CBCharacteristic, on peripheral: CBPeripheral) -> Bool {
        guard peripheral.state == .connected else { return false }
        return !isSATRX(characteristic)
            || (phase(on: peripheral) == .ready && satTransfers[peripheral.identifier] == nil)
    }

    @discardableResult
    func sendMessage(_ data: Data, on peripheral: CBPeripheral) -> Bool {
        guard let rx = satRX(on: peripheral) else { return false }
        return sendSAT(data, to: rx, on: peripheral)
    }

    func satWriteLimits(on peripheral: CBPeripheral) -> SATWriteLimits {
        SATWriteLimits(
            maximumWithResponse: peripheral.maximumWriteValueLength(for: .withResponse),
            maximumWithoutResponse: peripheral.maximumWriteValueLength(for: .withoutResponse)
        )
    }

    private func sendSAT(_ data: Data, to rx: CBCharacteristic, on peripheral: CBPeripheral) -> Bool {
        let id = peripheral.identifier
        let key = CharacteristicIdentifier(peripheral: peripheral, characteristic: rx)
        guard (1...1024).contains(data.count) else {
            characteristicStatuses[key] = "Messages must contain 1–1024 bytes."
            return false
        }
        guard canSend(to: rx, on: peripheral) else { return false }
        replyTasks[id]?.cancel()
        replyPhases[id] = .idle
        let message = ExchangeMessage(data: data, direction: .outgoing, delivery: .sending)
        appendMessage(message, on: id)
        satTransfers[id] = SATPendingWrite(message: data, messageID: message.id)
        sendNextFragment(to: rx, on: peripheral)
        writeTasks[id] = Task { [weak self, weak peripheral] in
            do { try await Task.sleep(for: .seconds(15)) } catch { return }
            guard let self, let peripheral,
                  self.satTransfers[id]?.messageID == message.id else { return }
            self.characteristicStatuses[key] = "Delivery could not be confirmed. Message not retried."
            self.failConnection(peripheral, message: "Delivery could not be confirmed. Reconnect to continue.")
        }
        return true
    }

    private func sendNextFragment(to rx: CBCharacteristic, on peripheral: CBPeripheral) {
        let id = peripheral.identifier
        guard var transfer = satTransfers[id] else { return }
        // Refresh both API limits for every fragment. The no-response limit
        // bounds an ordinary ATT write; still send and acknowledge withResponse.
        let limits = satWriteLimits(on: peripheral)
        guard limits.payloadSize > 0 else {
            failConnection(peripheral, message: "The Bluetooth write limit is too small.")
            return
        }
        let end = min(transfer.offset + limits.payloadSize, transfer.message.count)
        let fragment = SATMessageAssembly.fragment(message: transfer.message, offset: transfer.offset, end: end)
        transfer.offset = end
        satTransfers[id] = transfer
        characteristicStatuses[CharacteristicIdentifier(peripheral: peripheral, characteristic: rx)] = "Sending…"
        peripheral.writeValue(fragment, for: rx, type: .withResponse)
    }

    private func appendMessage(_ message: ExchangeMessage, on id: UUID) {
        exchangeMessages[id] = Array(((exchangeMessages[id] ?? []) + [message]).suffix(50))
        #if DEBUG
        devEventHandler?(.message(id, message))
        #endif
    }

    private func updateDelivery(_ messageID: UUID, on id: UUID, to delivery: ExchangeMessage.Delivery) {
        #if DEBUG
        // Terminal transport outcomes must survive eviction from the 50-row UI history.
        devEventHandler?(.delivery(id, messageID, delivery))
        #endif
        guard var messages = exchangeMessages[id],
              let index = messages.firstIndex(where: { $0.id == messageID }) else { return }
        messages[index].delivery = delivery
        exchangeMessages[id] = messages
    }

    func incomingMessages(on peripheral: CBPeripheral) -> [BluetoothMessage] {
        deviceMessages[peripheral.identifier] ?? []
    }

    func value(for characteristic: CBCharacteristic, on peripheral: CBPeripheral) -> String? {
        characteristicValues[CharacteristicIdentifier(peripheral: peripheral, characteristic: characteristic)]
    }

    func status(for characteristic: CBCharacteristic, on peripheral: CBPeripheral) -> LocalizedStringResource? {
        characteristicStatuses[CharacteristicIdentifier(peripheral: peripheral, characteristic: characteristic)]
    }

    func responseCharacteristics(on peripheral: CBPeripheral) -> [CBCharacteristic] {
        (characteristicsByPeripheralID[peripheral.identifier] ?? [:]).values.flatMap { $0 }
            .filter { $0.properties.contains(.notify) || $0.properties.contains(.indicate) }
            .sorted { $0.uuid.uuidString < $1.uuid.uuidString }
    }

    func subscribeToResponseCharacteristics(on peripheral: CBPeripheral) {
        responseListeningPeripheralIDs.insert(peripheral.identifier)
        for characteristic in responseCharacteristics(on: peripheral) where !characteristic.isNotifying {
            setNotifications(enabled: true, for: characteristic, on: peripheral)
        }
    }

    func readValue(for characteristic: CBCharacteristic, from peripheral: CBPeripheral) {
        guard peripheral.state == .connected, characteristic.properties.contains(.read) else { return }
        peripheral.readValue(for: characteristic)
    }

    @discardableResult
    func writeValue(_ value: String, to characteristic: CBCharacteristic, on peripheral: CBPeripheral,
                    type: CBCharacteristicWriteType) -> Bool {
        if isSATRX(characteristic) {
            return sendSAT(Data(value.utf8), to: characteristic, on: peripheral)
        }
        let property: CBCharacteristicProperties = type == .withResponse ? .write : .writeWithoutResponse
        guard peripheral.state == .connected, characteristic.properties.contains(property),
              value.utf8.count <= peripheral.maximumWriteValueLength(for: type) else { return false }
        peripheral.writeValue(Data(value.utf8), for: characteristic, type: type)
        return true
    }

    func setNotifications(enabled: Bool, for characteristic: CBCharacteristic, on peripheral: CBPeripheral) {
        guard peripheral.state == .connected,
              characteristic.properties.contains(.indicate) || characteristic.properties.contains(.notify) else { return }
        peripheral.setNotifyValue(enabled, for: characteristic)
    }
}

extension BluetoothManager: @preconcurrency CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothAvailable = central.state == .poweredOn
        switch central.state {
        case .poweredOn: statusMessage = "Bluetooth is ready."
        case .poweredOff: statusMessage = "Turn on Bluetooth to find devices."
        case .unauthorized: statusMessage = "Allow Bluetooth access in Settings."
        case .unsupported: statusMessage = "Bluetooth is not available on this device."
        case .resetting: statusMessage = "Bluetooth is restarting…"
        default: statusMessage = "Waiting for Bluetooth…"
        }
        if bluetoothAvailable {
            beginScanIfPossible()
        } else {
            central.stopScan()
            isScanning = false
            scanTask?.cancel()
            for peripheral in activePeripherals.values {
                clearChannel(peripheral)
            }
            activePeripherals.removeAll()
            for id in Array(connectionPhases.keys) {
                connectionPhases[id] = .disconnected
                connectionTasks[id]?.cancel()
            }
            connectedPeripheralIDs = []
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard isScanning else { return }
        let old = discoveredDevices.first(where: { $0.id == peripheral.identifier })
        let payload = (advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data])?[SATTransport.service]
            ?? old?.serviceData
        let device = DiscoveredDevice(
            peripheral: peripheral, serviceData: payload,
            isConnectable: (advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue
                ?? old?.isConnectable ?? true,
            rssi: RSSI.intValue
        )
        if let index = discoveredDevices.firstIndex(where: { $0.id == device.id }) {
            discoveredDevices[index] = device
        } else {
            discoveredDevices.append(device)
        }
        // Keep conflicting transport candidates separate; never silently merge their identities.
        let groups = Dictionary(grouping: discoveredDevices.filter { $0.metadata?.isValid == true }) {
            $0.metadata?.serialNumber
        }
        identityConflicts = Set(groups.values.filter { $0.count > 1 }.flatMap { $0.map(\.id) })
        #if DEBUG
        devEventHandler?(.discovery)
        #endif
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard phase(on: peripheral) == .connecting else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        connectedPeripheralIDs.insert(peripheral.identifier)
        connectionPhases[peripheral.identifier] = .preparing
        peripheral.discoverServices([SATTransport.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        failConnection(peripheral, message: "Could not connect. Check the device and try again.")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let failed = phase(on: peripheral) == .failed
        clearChannel(peripheral)
        connectedPeripheralIDs.remove(peripheral.identifier)
        activePeripherals[peripheral.identifier] = nil
        connectionTasks[peripheral.identifier]?.cancel()
        if !failed { connectionPhases[peripheral.identifier] = .disconnected }
        #if DEBUG
        if error != nil { devEventHandler?(.error(peripheral.identifier, "BLE connection lost")) }
        #endif
    }
}

extension BluetoothManager: @preconcurrency CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard phase(on: peripheral) == .preparing else { return }
        guard error == nil, let service = peripheral.services?.first(where: { $0.uuid == SATTransport.service }) else {
            failConnection(peripheral, message: "The SAT service is unavailable.")
            return
        }
        servicesByPeripheralID[peripheral.identifier] = [service]
        peripheral.discoverCharacteristics([SATTransport.rx, SATTransport.tx], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard phase(on: peripheral) == .preparing else { return }
        guard error == nil,
              let rx = service.characteristics?.first(where: isSATRX),
              let tx = service.characteristics?.first(where: isSATTX),
              rx.properties.contains(.write), tx.properties.contains(.indicate) else {
            failConnection(peripheral, message: "The device does not provide the required data channel.")
            return
        }
        characteristicsByPeripheralID[peripheral.identifier] = [service.uuid.uuidString: [rx, tx]]
        peripheral.setNotifyValue(true, for: tx)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        let key = CharacteristicIdentifier(peripheral: peripheral, characteristic: characteristic)
        guard isSATTX(characteristic) else { return }
        guard error == nil, characteristic.isNotifying else {
            failConnection(peripheral, message: "The data channel closed. Reconnect to continue.")
            return
        }
        guard phase(on: peripheral) == .preparing else { return }
        connectionTasks[peripheral.identifier]?.cancel()
        connectionPhases[peripheral.identifier] = .ready
        characteristicStatuses[key] = "Ready to receive messages."
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        let id = peripheral.identifier
        let key = CharacteristicIdentifier(peripheral: peripheral, characteristic: characteristic)
        guard isSATRX(characteristic), let transfer = satTransfers[id] else { return }
        if let error {
            writeTasks[id]?.cancel()
            satTransfers[id] = nil
            updateDelivery(transfer.messageID, on: id, to: .unknown)
            replyPhases[id] = .unknown
            let code = (error as NSError).code
            switch code {
            case 0x80: characteristicStatuses[key] = "The device is busy. Message not retried."
            case 0xFD: characteristicStatuses[key] = "The data channel is not ready. Reconnect to continue."
            case 0x81: characteristicStatuses[key] = "The device rejected a message fragment."
            case 0x82: characteristicStatuses[key] = "The device rejected the message length."
            default: characteristicStatuses[key] = "Sending failed: \(error.localizedDescription)"
            }
            // Reset the logical channel before another attempt; never continue an uncertain assembly.
            failConnection(peripheral, message: characteristicStatuses[key] ?? "Sending failed.")
            return
        }
        if transfer.offset < transfer.message.count {
            sendNextFragment(to: characteristic, on: peripheral)
        } else {
            satTransfers[id] = nil
            writeTasks[id]?.cancel()
            updateDelivery(transfer.messageID, on: id, to: .acknowledged)
            characteristicStatuses[key] = "All fragments received. This does not confirm a device response."
            let messages = exchangeMessages[id] ?? []
            let outgoingIndex = messages.firstIndex(where: { $0.id == transfer.messageID })
            let alreadyReceived = outgoingIndex.map { index in
                messages.dropFirst(index + 1).contains { $0.direction == .incoming }
            } ?? false
            replyPhases[id] = alreadyReceived ? .received : .waiting
            guard !alreadyReceived else { return }
            replyTasks[id] = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(10)) } catch { return }
                if self?.replyPhases[id] == .waiting { self?.replyPhases[id] = .noResponse }
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        let id = peripheral.identifier
        let key = CharacteristicIdentifier(peripheral: peripheral, characteristic: characteristic)
        guard isSATTX(characteristic), phase(on: peripheral) == .ready else { return }
        guard error == nil, let data = characteristic.value else {
            satAssemblies[id] = nil
            characteristicStatuses[key] = "Could not receive a message."
            #if DEBUG
            devEventHandler?(.error(id, "Could not receive a message"))
            #endif
            return
        }
        var assembly = satAssemblies[id] ?? SATMessageAssembly()
        do {
            let message = try assembly.accept(data)
            satAssemblies[id] = assembly
            guard let message else { return }
            let incoming = ExchangeMessage(data: message, direction: .incoming, delivery: .acknowledged)
            appendMessage(incoming, on: id)
            characteristicValues[key] = incoming.value
            replyTasks[id]?.cancel()
            replyPhases[id] = .received
            let entry = BluetoothMessage(characteristicUUID: characteristic.uuid.uuidString, value: incoming.value)
            deviceMessages[id] = Array(((deviceMessages[id] ?? []) + [entry]).suffix(50))
        } catch {
            satAssemblies[id] = nil
            characteristicStatuses[key] = "Invalid message fragment. Waiting for a new message."
            #if DEBUG
            devEventHandler?(.error(id, "Invalid SAT message fragment"))
            #endif
        }
    }
}

enum SATTransport {
    static let headerSize = 2
    static let maximumFragmentSize = 512
    static let service = CBUUID(string: "aeb0b7b8-a70d-4e4e-a309-978294303e12")
    static let rx = CBUUID(string: "aeb0b7b9-a70d-4e4e-a309-978294303e12")
    static let tx = CBUUID(string: "aeb0b7ba-a70d-4e4e-a309-978294303e12")
}

struct SATWriteLimits {
    let maximumWithResponse: Int
    let maximumWithoutResponse: Int

    var fragmentSize: Int {
        max(0, min(SATTransport.maximumFragmentSize, min(maximumWithResponse, maximumWithoutResponse)))
    }

    var payloadSize: Int { max(0, fragmentSize - SATTransport.headerSize) }
}

private struct SATPendingWrite {
    let message: Data
    let messageID: UUID
    var offset = 0
}

struct SATMessageAssembly {
    static func fragment(message: Data, offset: Int, end: Int) -> Data {
        let header = UInt16(offset == 0 ? message.count : offset) | (offset == 0 ? 0x8000 : 0)
        var result = Data([UInt8(truncatingIfNeeded: header), UInt8(header >> 8)])
        result.append(message.subdata(in: offset..<end))
        return result
    }

    private var expectedLength = 0
    private var bytes = Data()
    enum FragmentError: Error { case invalid }

    mutating func accept(_ fragment: Data) throws -> Data? {
        let value = Array(fragment)
        guard (3...512).contains(value.count) else { return try reject() }
        let header = UInt16(value[0]) | UInt16(value[1]) << 8
        let number = Int(header & 0x7fff)
        if header & 0x8000 != 0 {
            guard (1...1024).contains(number) else { return try reject() }
            expectedLength = number
            bytes.removeAll(keepingCapacity: true)
        } else {
            guard expectedLength > 0, number > 0, number == bytes.count else { return try reject() }
        }
        guard value.count - 2 <= expectedLength - bytes.count else { return try reject() }
        bytes.append(contentsOf: value.dropFirst(2))
        guard bytes.count == expectedLength else { return nil }
        let message = bytes
        self = SATMessageAssembly()
        return message
    }

    private mutating func reject() throws -> Data? {
        self = SATMessageAssembly()
        throw FragmentError.invalid
    }
}
