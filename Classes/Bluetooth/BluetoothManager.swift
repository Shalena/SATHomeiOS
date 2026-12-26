import SwiftUI
import CoreBluetooth
import Observation

/// App-scoped BLE session manager.
///
/// The manager is split across `Classes/Bluetooth/`: state, scanning and
/// connection here; SAT messaging in `+Messaging`; CoreBluetooth callbacks in
/// `+Delegates`. State setters are internal only so those extensions can
/// update it — views and other types must treat this state as read-only.
@MainActor
@Observable
final class BluetoothManager: NSObject {
    private var centralManager: CBCentralManager?
    // A BLE session belongs to this app-scoped manager, not the discovery
    // list or a navigation destination. Retain its peripheral until it ends.
    @ObservationIgnored var activePeripherals: [UUID: CBPeripheral] = [:]
    var statusMessage: LocalizedStringResource = "Waiting for Bluetooth…"
    var bluetoothAvailable = false {
        didSet {
            #if DEBUG
            devEventHandler?(.bluetooth)
            #endif
        }
    }
    var isScanning = false {
        didSet {
            #if DEBUG
            if oldValue != isScanning { devEventHandler?(.scan(isScanning)) }
            #endif
        }
    }
    var discoveredDevices: [DiscoveredDevice] = []
    var identityConflicts = Set<UUID>()
    var connectedPeripheralIDs = Set<UUID>() {
        didSet {
            #if DEBUG
            for id in oldValue.symmetricDifference(connectedPeripheralIDs) { devEventHandler?(.connection(id)) }
            #endif
        }
    }
    var servicesByPeripheralID: [UUID: [CBService]] = [:]
    var characteristicsByPeripheralID: [UUID: [String: [CBCharacteristic]]] = [:]
    private(set) var discoveryErrorsByPeripheralID: [UUID: [LocalizedStringResource]] = [:]
    var connectionPhases: [UUID: SATConnectionPhase] = [:] {
        didSet {
            #if DEBUG
            for (id, phase) in connectionPhases where oldValue[id] != phase { devEventHandler?(.connection(id)) }
            #endif
        }
    }
    private(set) var connectionErrors: [UUID: LocalizedStringResource] = [:]
    var exchangeMessages: [UUID: [ExchangeMessage]] = [:]
    var replyPhases: [UUID: SATReplyPhase] = [:]

    // Transport bookkeeping, used only by BluetoothManager and its extensions.
    var characteristicValues: [CharacteristicIdentifier: String] = [:]
    var characteristicStatuses: [CharacteristicIdentifier: LocalizedStringResource] = [:]
    var deviceMessages: [UUID: [BluetoothMessage]] = [:]
    var satTransfers: [UUID: SATPendingWrite] = [:]
    var satAssemblies: [UUID: SATMessageAssembly] = [:]
    var responseListeningPeripheralIDs = Set<UUID>()
    private var scanRequested = false
    @ObservationIgnored var scanTask: Task<Void, Never>?
    @ObservationIgnored var connectionTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored var writeTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored var replyTasks: [UUID: Task<Void, Never>] = [:]
    #if DEBUG
    @ObservationIgnored var devEventHandler: ((DevBLEEvent) -> Void)?
    /// SC-003 protocol hook, separate from `devEventHandler` (used by DevBLEModule).
    @ObservationIgnored var protocolEventHandler: ((UUID, SATTransportEvent) -> Void)?
    /// A protocol request waits for its response: other senders must not write.
    var protocolBusyPeripheralIDs = Set<UUID>()

    var devBluetoothState: Int { centralManager?.state.rawValue ?? 0 }
    var devKnownPeripherals: [UUID: CBPeripheral] {
        var known = Dictionary(uniqueKeysWithValues: discoveredDevices.map { ($0.id, $0.peripheral) })
        known.merge(activePeripherals) { _, active in active }
        return known
    }
    func devTransfer(on id: UUID) -> UUID? { satTransfers[id]?.messageID }
    /// SC-003: the valid object for an identifier. After Bluetooth is turned off
    /// and on, an older CBPeripheral may no longer work.
    func devPeripheral(for id: UUID) -> CBPeripheral? {
        activePeripherals[id] ?? centralManager?.retrievePeripherals(withIdentifiers: [id]).first
    }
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

    func beginScanIfPossible() {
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
        // Cached identity is only for SC-001's local membership stub, not authentication
        // (stub initializer: Scenarios/SC001/SC001OnboardingStub.swift).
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

    func failConnection(_ peripheral: CBPeripheral, message: LocalizedStringResource) {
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

    func clearChannel(_ peripheral: CBPeripheral) {
        let id = peripheral.identifier
        #if DEBUG
        let hadChannel = characteristicsByPeripheralID[id] != nil || satTransfers[id] != nil
        #endif
        if let transfer = satTransfers[id], !transfer.isProtocol {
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
        #if DEBUG
        if hadChannel { protocolEventHandler?(id, .channelClosed) }
        #endif
    }
}
