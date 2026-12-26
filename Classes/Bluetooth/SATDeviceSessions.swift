import Foundation
import CoreBluetooth // Only for CBManagerState, which BLECentral reports.
import Observation
import SATBluetooth
import SATProtocol

/// Who owns the messages of one BLE connection. One connection has exactly one owner
/// (Packages/SATProtocol/BLUETOOTH.md, «Владение и жизнь соединения»).
enum SATConnectionMode: String {
    /// `SATClient`: typed settings, commands and errors.
    case control
    /// `SATRawTerminal`: whole raw messages for «Обмін даними» and the DEV console.
    case terminal
}

enum SATConnectionPhase {
    case disconnected, connecting, ready, failed
}

/// The only owner of `BLECentral` in the app: scanning, connecting and disconnecting
/// go through here. Screens read the observable state and take `client(for:)` or
/// `terminal(for:)` of the current session.
@MainActor
@Observable
final class SATDeviceSessions {
    static let scanDuration: Duration = .seconds(12)
    static let connectTimeout: Double = 20

    private(set) var bluetoothState: CBManagerState = .unknown
    var bluetoothAvailable: Bool { bluetoothState == .poweredOn }
    private(set) var statusMessage: LocalizedStringResource = "Waiting for Bluetooth…"
    private(set) var isScanning = false
    /// In the order of appearance; the last advertisement of every device.
    private(set) var discoveredDevices: [DiscoveredDevice] = []
    private(set) var identityConflicts = Set<UUID>()
    private(set) var phases: [UUID: SATConnectionPhase] = [:]
    private(set) var connectionErrors: [UUID: LocalizedStringResource] = [:]
    /// The last attempt failed with `unknownDevice`: this phone no longer knows the identifier.
    private(set) var unknownDeviceIDs = Set<UUID>()
    /// The connection was lost and is being made again by the same identifier.
    private(set) var reconnectingIDs = Set<UUID>()

    /// Called for every advertisement, e.g. to refresh the name of a saved device.
    @ObservationIgnored var onDeviceSeen: ((DiscoveredDevice) -> Void)?

    private struct Session {
        let transport: BLETransport
        let mode: SATConnectionMode
        let client: SATClient?
        let terminal: SATRawTerminal?
    }

    /// The attempt that is wanted now. Its number tells a stale result from the current one.
    private struct Attempt {
        let number: UInt64
        let mode: SATConnectionMode
    }

    private var sessions: [UUID: Session] = [:]
    private var attempts: [UUID: Attempt] = [:]
    /// Exchange history per device, kept across reconnections.
    private var histories: [UUID: SATExchangeHistory] = [:]
    @ObservationIgnored private let central = BLECentral()
    /// The latest connection task of every device, finished or not. A new attempt waits for it,
    /// otherwise the library would throw `alreadyConnected`.
    @ObservationIgnored private var connectionTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var nextAttempt: UInt64 = 0
    @ObservationIgnored private var scanRequested = false
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var scanTimer: Task<Void, Never>?
    /// Connections the user wants: a lost one is made again until `disconnect`.
    @ObservationIgnored private var wanted: [UUID: SATConnectionMode] = [:]

    #if DEBUG
    @ObservationIgnored var devEventHandler: ((DevBLEEvent) -> Void)?
    /// Journal of the typed exchange (SC-003); `SATClient` gets a logging transport.
    @ObservationIgnored let protocolLog = SATProtocolLog()
    #endif

    init() {
        central.onStateChange = { [weak self] state in self?.stateChanged(state) }
        central.onDisconnect = { [weak self] transport, error in self?.ended(transport, error) }
    }

    // MARK: - State for screens

    func phase(_ id: UUID) -> SATConnectionPhase { phases[id] ?? .disconnected }

    /// The mode of the open session, or of the attempt being made.
    func mode(_ id: UUID) -> SATConnectionMode? { sessions[id]?.mode ?? attempts[id]?.mode }

    func client(for id: UUID) -> SATClient? { sessions[id]?.client }

    func terminal(for id: UUID) -> SATRawTerminal? { sessions[id]?.terminal }

    func history(for id: UUID) -> SATExchangeHistory {
        if let history = histories[id] { return history }
        let history = SATExchangeHistory()
        histories[id] = history
        return history
    }

    /// The alert «Знайдіть пристрій поблизу» has been answered.
    func dismissUnknownDevice(_ id: UUID) { unknownDeviceIDs.remove(id) }

    var connectedDeviceIDs: Set<UUID> { Set(sessions.keys) }

    /// Fragments that did not fit together on the open connection.
    func invalidFragments(_ id: UUID) -> Int? { sessions[id]?.transport.invalidFragments }

    // MARK: - Scanning

    func startScan() {
        stopScan()
        discoveredDevices = []
        identityConflicts = []
        scanRequested = true
        beginScanIfPossible()
    }

    func stopScan() {
        scanRequested = false
        endScan()
    }

    /// The 12 s count from the moment the scan really starts, also when Bluetooth was
    /// turned on during a requested scan.
    private func beginScanIfPossible() {
        guard scanRequested, bluetoothAvailable, scanTask == nil else { return }
        setScanning(true)
        let stream = central.scan()
        scanTask = Task { [weak self] in
            for await device in stream {
                self?.discovered(device)
            }
        }
        scanTimer = Task { [weak self] in
            do { try await Task.sleep(for: Self.scanDuration) } catch { return }
            self?.stopScan()
        }
    }

    /// Ends the running scan but keeps the request, so that it restarts with Bluetooth.
    private func endScan() {
        scanTimer?.cancel()
        scanTimer = nil
        scanTask?.cancel()
        scanTask = nil
        central.stopScan()
        setScanning(false)
    }

    private func setScanning(_ scanning: Bool) {
        guard isScanning != scanning else { return }
        isScanning = scanning
        #if DEBUG
        devEventHandler?(.scan(scanning))
        #endif
    }

    private func discovered(_ device: BLEDevice) {
        guard isScanning else { return }
        let found = DiscoveredDevice(device)
        if let index = discoveredDevices.firstIndex(where: { $0.id == found.id }) {
            discoveredDevices[index] = found
        } else {
            discoveredDevices.append(found)
        }
        // Keep conflicting transport candidates separate; never silently merge their identities.
        let groups = Dictionary(grouping: discoveredDevices.filter { $0.metadata?.isValid == true }) {
            $0.metadata?.serialNumber
        }
        identityConflicts = Set(groups.values.filter { $0.count > 1 }.flatMap { $0.map(\.id) })
        onDeviceSeen?(found)
        #if DEBUG
        devEventHandler?(.discovery)
        #endif
    }

    // MARK: - Connecting

    /// Opens a connection in `mode`. An open session in another mode is closed first:
    /// a mode never changes on the same transport. With several requests the last one wins.
    func connect(_ id: UUID, mode: SATConnectionMode) {
        if let session = sessions[id] {
            guard session.mode != mode else { return }
            close(id)
        } else if attempts[id]?.mode == mode {
            return
        }
        stopScan()
        wanted[id] = mode
        nextAttempt += 1
        let attempt = Attempt(number: nextAttempt, mode: mode)
        attempts[id] = attempt
        unknownDeviceIDs.remove(id)
        connectionErrors[id] = nil
        setPhase(.connecting, for: id)

        let previous = connectionTasks[id]
        previous?.cancel()
        connectionTasks[id] = Task { [weak self] in
            // A cancelled attempt must finish before the next `connect`.
            await previous?.value
            guard let self, self.attempts[id]?.number == attempt.number else { return }
            do {
                let transport: BLETransport
                do {
                    transport = try await self.central.connect(id, timeout: Self.connectTimeout)
                } catch BLEError.connectionFailed {
                    // Once more by itself: the phone sometimes fails the first connection.
                    guard self.attempts[id]?.number == attempt.number else { return }
                    transport = try await self.central.connect(id, timeout: Self.connectTimeout)
                }
                guard self.attempts[id]?.number == attempt.number else {
                    transport.disconnect() // A stale result changes nothing.
                    return
                }
                self.attempts[id] = nil
                self.open(transport, mode: attempt.mode)
            } catch {
                guard self.attempts[id]?.number == attempt.number else { return }
                self.attempts[id] = nil
                self.failed(id, error)
            }
        }
    }

    /// Ends the session or the attempt. There is no automatic reconnection.
    func disconnect(_ id: UUID) {
        wanted[id] = nil
        reconnectingIDs.remove(id)
        attempts[id] = nil
        connectionTasks[id]?.cancel()
        close(id)
        connectionErrors[id] = nil
        setPhase(.disconnected, for: id)
    }

    private func open(_ transport: BLETransport, mode: SATConnectionMode) {
        let id = transport.deviceID
        switch mode {
        case .control:
            #if DEBUG
            let messages: any MessageTransport = SATLoggingTransport(transport, log: protocolLog)
            #else
            let messages: any MessageTransport = transport
            #endif
            sessions[id] = Session(transport: transport, mode: mode, client: SATClient(transport: messages), terminal: nil)
        case .terminal:
            let terminal = SATRawTerminal(deviceID: id, transport: transport, history: history(for: id))
            #if DEBUG
            terminal.onEvent = { [weak self] event in
                switch event {
                case let .message(message): self?.devEventHandler?(.message(id, message))
                case let .delivery(messageID, delivery): self?.devEventHandler?(.delivery(id, messageID, delivery))
                }
            }
            #endif
            sessions[id] = Session(transport: transport, mode: mode, client: nil, terminal: terminal)
        }
        reconnectingIDs.remove(id)
        setPhase(.ready, for: id)
    }

    /// The same identifier again, after a lost connection or a failed reconnection.
    private func reconnect(_ id: UUID, after delay: Duration = .zero) {
        guard let mode = wanted[id], sessions[id] == nil else { return }
        reconnectingIDs.insert(id)
        setPhase(.connecting, for: id)
        Task { [weak self] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard let self, self.wanted[id] == mode, self.sessions[id] == nil, self.attempts[id] == nil else { return }
            self.connect(id, mode: mode)
        }
    }

    /// Closes the open session without waiting for `onDisconnect`: it no longer matches.
    private func close(_ id: UUID) {
        guard let session = sessions.removeValue(forKey: id) else { return }
        session.terminal?.close()
        session.transport.disconnect()
    }

    /// `onDisconnect`: only the transport of the current session ends it.
    private func ended(_ transport: BLETransport, _ error: (any Error)?) {
        let id = transport.deviceID
        guard let session = sessions[id], session.transport === transport else { return }
        sessions[id] = nil
        session.terminal?.close()
        switch error as? BLEError {
        case .writeFailed, .writeTimeout:
            fail(id, "Delivery could not be confirmed. Reconnect to continue.")
        default:
            // disconnect(), connectionLost, Bluetooth off.
            setPhase(.disconnected, for: id)
        }
        #if DEBUG
        if error != nil { devEventHandler?(.error(id, "BLE connection lost")) }
        #endif
        // Lost, not ended by the app: the same identifier again, then the screens read anew.
        if error != nil { reconnect(id) }
    }

    private func failed(_ id: UUID, _ error: any Error) {
        defer {
            // While reconnecting, the device may still be off: try again until it answers.
            // Without Bluetooth `stateChanged` goes on; an unknown or foreign device stops it.
            if reconnectingIDs.contains(id) {
                switch error as? BLEError {
                case .connectionTimeout, .connectionFailed, .connectionLost:
                    reconnect(id, after: .seconds(1))
                case .bluetoothUnavailable:
                    break
                default:
                    reconnectingIDs.remove(id)
                }
            }
        }
        guard let error = error as? BLEError else {
            // CancellationError: `disconnect` or a newer attempt has set the state.
            if !(error is CancellationError) { fail(id, "Could not connect. Check the device and try again.") }
            return
        }
        switch error {
        case .bluetoothUnavailable:
            fail(id, statusMessage)
        case .connectionTimeout:
            fail(id, "Connection timed out. Try again.")
        case .unknownDevice:
            unknownDeviceIDs.insert(id)
            fail(id, "Could not connect. Check the device and try again.")
        case .incompatibleDevice:
            fail(id, "The SAT service is unavailable.")
        case .writeFailed, .writeTimeout:
            fail(id, "Delivery could not be confirmed. Reconnect to continue.")
        default:
            fail(id, "Could not connect. Check the device and try again.")
        }
    }

    private func fail(_ id: UUID, _ message: LocalizedStringResource) {
        connectionErrors[id] = message
        #if DEBUG
        devEventHandler?(.error(id, String(localized: message)))
        #endif
        setPhase(.failed, for: id)
    }

    private func setPhase(_ phase: SATConnectionPhase, for id: UUID) {
        guard phases[id] != phase else { return }
        phases[id] = phase
        #if DEBUG
        devEventHandler?(.connection(id))
        #endif
    }

    // MARK: - Bluetooth

    private func stateChanged(_ state: CBManagerState) {
        bluetoothState = state
        switch state {
        case .poweredOn: statusMessage = "Bluetooth is ready."
        case .poweredOff: statusMessage = "Turn on Bluetooth to find devices."
        case .unauthorized: statusMessage = "Allow Bluetooth access in Settings."
        case .unsupported: statusMessage = "Bluetooth is not available on this device."
        case .resetting: statusMessage = "Bluetooth is restarting…"
        default: statusMessage = "Waiting for Bluetooth…"
        }
        if bluetoothAvailable {
            beginScanIfPossible()
            for id in wanted.keys where sessions[id] == nil && attempts[id] == nil { reconnect(id) }
        } else {
            endScan()
        }
        #if DEBUG
        devEventHandler?(.bluetooth)
        #endif
    }
}
