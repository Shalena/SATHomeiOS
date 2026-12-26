#if DEBUG
import Foundation

// SC-003 stub: imitates the device Wi-Fi commands until the firmware can
// receive them over Bluetooth. Nothing is sent to hardware.
// Details: Sandbox/SC-003-device-wifi.md.

/// Starting sets; choosing one on the screen resets the simulator.
enum SC003Preset: String, CaseIterable, Identifiable {
    case normal, serviceRights, noNetworks, allSlotsFull, damagedSlot, wifiUnavailable, responseLost

    var id: Self { self }

    var title: String {
        switch self {
        case .normal: "Звичайний"
        case .serviceRights: "Права сервісу"
        case .noNetworks: "Мереж немає"
        case .allSlotsFull: "Усі місця зайняті"
        case .damagedSlot: "Пошкоджений слот"
        case .wifiUnavailable: "Wi-Fi недоступний"
        case .responseLost: "Відповідь втрачено"
        }
    }
}

/// State is computed from the moment an action started, using the clock
/// passed to `init`: an attempt keeps going while the screen is closed, and
/// tests need not wait in real time. State lives until the app restarts.
@MainActor
final class SC003WiFiSimulator: WiFiControlling {
    /// Section 3.2 timings. They are NOT from the firmware examples; they are
    /// chosen to exercise the screen.
    enum Timing {
        static let scan: Double = 2
        static let disconnect: Double = 1
        static let association: Double = 3
        static let ip: Double = 2
        static let wrongPassword: Double = 3
        static let unknownNetwork: Double = 4
        static let radioTimeout: Double = 15
        static let lossAfterConnected: Double = 20
    }

    /// Section 3.2: password of every secured simulated network.
    static let password = "12345678"
    /// Firmware example address.
    static let connectedIP: [UInt8] = [192, 0, 2, 70]
    private static let slotCount = 4

    private enum Slot {
        case empty
        case profile(ssid: Data, password: String)
        case damaged
    }

    private enum Plan {
        case connect(noIP: Bool, losesNetwork: Bool)
        case fail(after: Double, reason: UInt16)
        case timeout
    }

    private enum Phase {
        case idle
        case connecting(slot: Int8, ssid: Data, since: TimeInterval, plan: Plan)
        case associated(slot: Int8, ssid: Data, since: TimeInterval, plan: Plan, point: WiFiAccessPoint)
        case disconnecting(slot: Int8, ssid: Data, since: TimeInterval)
    }

    private let now: () -> TimeInterval
    private let sleep: (Double) async throws -> Void
    private(set) var preset: SC003Preset = .normal
    private var slots: [Slot] = []
    private var phase: Phase = .idle
    private var disconnectReason: UInt16 = 0
    private var errors: [UInt8: UInt8] = [:]
    private var dropsNextConnectResponse = false
    /// One policy for all networks, in memory only; starts as DHCP with zeros.
    private var ipConfig = WiFiIPConfig.zeroDHCP

    init(preset: SC003Preset = .normal,
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         sleep: @escaping (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) {
        self.now = now
        self.sleep = sleep
        reset(to: preset)
    }

    func reset(to preset: SC003Preset) {
        self.preset = preset
        slots = Array(repeating: .empty, count: Self.slotCount)
        phase = .idle
        disconnectReason = 0
        errors = [:]
        dropsNextConnectResponse = false
        ipConfig = .zeroDHCP
        let demo = Data("SAT Demo".utf8)
        switch preset {
        case .normal, .serviceRights, .noNetworks:
            break
        case .allSlotsFull:
            slots = (1...Self.slotCount).map { .profile(ssid: Data("SAT Example \($0)".utf8), password: Self.password) }
        case .damagedSlot:
            slots[0] = .profile(ssid: demo, password: "")
            slots[2] = .damaged
        case .wifiUnavailable:
            errors[WiFiErrorSource.start] = WiFiErrorState.failed
        case .responseLost:
            slots[0] = .profile(ssid: demo, password: "")
            dropsNextConnectResponse = true
        }
    }

    // MARK: - Data from the firmware examples (section 3.1)

    /// 16 of 19 access points. BSSID 02:00:00:00:00:10…1F, channels 1, 6, 11 in turn.
    static let accessPoints: [WiFiAccessPoint] = (0..<16).map { index in
        let ssid: Data
        let rssi: Int8
        let auth: UInt8
        switch index {
        case 0: (ssid, rssi, auth) = (Data("SAT Demo".utf8), -48, WiFiAuth.open)
        case 15: (ssid, rssi, auth) = (Data(), -78, 3)
        default: (ssid, rssi, auth) = (Data("SAT Example \(index)".utf8), Int8(-48 - 2 * index), 3)
        }
        return WiFiAccessPoint(ssid: ssid, rssi: rssi, auth: auth,
                               bssid: [0x02, 0, 0, 0, 0, UInt8(0x10 + index)],
                               channel: [1, 6, 11][index % 3])
    }
    static let accessPointTotal = 19

    // MARK: - WiFiControlling

    func status() async throws -> WiFiStatus {
        advance()
        // "Wi-Fi unavailable": the start-up state never changes.
        guard preset != .wifiUnavailable else {
            return WiFiStatus(ready: false, operation: .none, associated: false, disconnectReason: disconnectReason)
        }
        switch phase {
        case .idle:
            return WiFiStatus(ready: true, operation: .none, associated: false, disconnectReason: disconnectReason)
        case let .connecting(slot, ssid, _, _):
            return WiFiStatus(ready: true, operation: .connecting, associated: false,
                              profile: slot, ssid: ssid, disconnectReason: disconnectReason)
        case let .associated(slot, ssid, since, plan, point):
            var hasIP = now() >= since + Timing.ip
            if case .connect(noIP: true, _) = plan { hasIP = false }
            // A static policy gives its own address at once.
            let ip = ipConfig.mode == .staticIP ? ipConfig.ip : hasIP ? Self.connectedIP : [0, 0, 0, 0]
            return WiFiStatus(ready: true, operation: .none, associated: true,
                              ip: ip,
                              profile: slot, ssid: ssid, bssid: point.bssid,
                              rssi: point.rssi, rssiValid: true, disconnectReason: disconnectReason)
        case let .disconnecting(slot, ssid, _):
            return WiFiStatus(ready: false, operation: .disconnecting, associated: false,
                              profile: slot, ssid: ssid, disconnectReason: disconnectReason)
        }
    }

    func scan() async throws -> WiFiScanOutcome {
        try requireOwner()
        advance()
        guard preset != .wifiUnavailable else { return .failed }
        switch phase {
        case .connecting, .disconnecting: return .failed
        case .idle, .associated: break
        }
        try await sleep(Timing.scan)
        // Zero access points inside `found` is a success.
        if preset == .noNetworks { return .found(accessPoints: [], total: 0) }
        return .found(accessPoints: Self.accessPoints, total: Self.accessPointTotal)
    }

    func connect(slot: UInt8) async throws -> Int32 {
        try requireOwner()
        advance()
        // The phase is checked before the index.
        guard preset != .wifiUnavailable, case .idle = phase else { return WiFiConnectCode.notNow }
        guard Int(slot) < Self.slotCount else { return WiFiConnectCode.invalidIndex }
        switch slots[Int(slot)] {
        case .empty:
            return WiFiConnectCode.emptySlot
        case .damaged:
            return WiFiConnectCode.notNow
        case let .profile(ssid, password):
            phase = .connecting(slot: Int8(slot), ssid: ssid, since: now(), plan: plan(ssid: ssid, password: password))
        }
        if dropsNextConnectResponse {
            // The device accepted the attempt, but the answer is lost.
            dropsNextConnectResponse = false
            throw WiFiCallError.outcomeUnknown
        }
        return WiFiConnectCode.started
    }

    func disconnect() async throws -> Bool {
        try requireOwner()
        advance()
        guard preset != .wifiUnavailable else { return false }
        switch phase {
        case .idle, .disconnecting:
            return true
        case let .connecting(slot, ssid, _, _), let .associated(slot, ssid, _, _, _):
            phase = .disconnecting(slot: slot, ssid: ssid, since: now())
            return true
        }
    }

    func readProfile(slot: UInt8) async throws -> (result: ProfileResult, ssid: Data) {
        guard Int(slot) < Self.slotCount else { return (.invalidIndex, Data()) }
        switch slots[Int(slot)] {
        case .empty: return (.empty, Data())
        case .damaged: return (.damaged, Data())
        case let .profile(ssid, _): return (.ok, ssid)
        }
    }

    func addProfile(ssid: Data, password: String) async throws -> (result: AddProfileResult, slot: UInt8?) {
        try requireOwner()
        guard WiFiCredentials.isValid(ssid: ssid, password: password) else { return (.invalidCredentials, nil) }
        let duplicate = slots.contains {
            if case let .profile(saved, _) = $0 { return saved == ssid }
            return false
        }
        guard !duplicate else { return (.duplicateSSID, nil) }
        guard let index = slots.firstIndex(where: {
            switch $0 {
            case .empty, .damaged: true
            case .profile: false
            }
        }) else { return (.noFreeSlot, nil) }
        // The password stays in the simulator's memory and is never returned.
        slots[index] = .profile(ssid: ssid, password: password)
        return (.added, UInt8(index))
    }

    func removeProfile(slot: UInt8) async throws -> ProfileResult {
        try requireOwner()
        guard Int(slot) < Self.slotCount else { return .invalidIndex }
        // Does not break the current connection or stop an attempt.
        slots[Int(slot)] = .empty
        return .ok
    }

    func readWiFiError(source: UInt8) async throws -> UInt8 {
        advance()
        return errors[source] ?? WiFiErrorState.none
    }

    func readIPConfig() async throws -> WiFiIPConfig {
        ipConfig
    }

    /// Connected: applied, otherwise deferred; «Права сервісу»: denied.
    func setIPConfig(_ config: WiFiIPConfig) async throws -> WiFiIPUpdate {
        try requireOwner()
        advance()
        guard WiFiIPValidation.problems(config).isEmpty else {
            return WiFiIPUpdate(outcome: .rejected, error: WiFiConnectCode.invalidIndex)
        }
        ipConfig = config
        if case .associated = phase { return WiFiIPUpdate(outcome: .applied, error: 0) }
        return WiFiIPUpdate(outcome: .deferred, error: 0)
    }

    // MARK: - Behaviour (section 3.2, chosen for testing, not from the firmware examples)

    private func requireOwner() throws {
        // "Service rights": commands 2, 3, 4, 6, 7 need owner rights.
        if preset == .serviceRights { throw WiFiCallError.denied }
    }

    private func plan(ssid: Data, password: String) -> Plan {
        let name = String(data: ssid, encoding: .utf8) ?? ""
        let hidden = name == "SAT Hidden"
        guard hidden || Self.accessPoints.contains(where: { $0.ssid == ssid && !ssid.isEmpty }) else {
            return .fail(after: Timing.unknownNetwork, reason: 201)
        }
        if name == "SAT Example 4" { return .fail(after: Timing.unknownNetwork, reason: 201) }
        if name != "SAT Demo" && password != Self.password {
            return .fail(after: Timing.wrongPassword, reason: 202)
        }
        switch name {
        case "SAT Example 2": return .connect(noIP: true, losesNetwork: false)
        case "SAT Example 3": return .connect(noIP: false, losesNetwork: true)
        case "SAT Example 5": return .timeout
        default: return .connect(noIP: false, losesNetwork: false)
        }
    }

    /// Access point used once associated. SAT Hidden is the hidden entry of the list.
    private func point(for ssid: Data) -> WiFiAccessPoint {
        Self.accessPoints.first { $0.ssid == ssid } ?? Self.accessPoints[15]
    }

    /// Moves the state forward to the current time.
    private func advance() {
        while true {
            let time = now()
            switch phase {
            case .idle:
                return
            case let .connecting(slot, ssid, since, plan):
                switch plan {
                case .connect:
                    guard time >= since + Timing.association else { return }
                    // Confirmed association clears connection error 5.
                    errors[WiFiErrorSource.connect] = WiFiErrorState.none
                    phase = .associated(slot: slot, ssid: ssid, since: since + Timing.association,
                                        plan: plan, point: point(for: ssid))
                case let .fail(after, reason):
                    guard time >= since + after else { return }
                    disconnectReason = reason
                    errors[WiFiErrorSource.connect] = WiFiErrorState.failed
                    phase = .disconnecting(slot: slot, ssid: ssid, since: since + after)
                case .timeout:
                    guard time >= since + Timing.radioTimeout else { return }
                    // The reason does not change.
                    errors[WiFiErrorSource.connect] = WiFiErrorState.timeout
                    phase = .disconnecting(slot: slot, ssid: ssid, since: since + Timing.radioTimeout)
                }
            case let .associated(slot, ssid, since, plan, _):
                guard case .connect(_, losesNetwork: true) = plan else { return }
                let lostAt = since + Timing.ip + Timing.lossAfterConnected
                guard time >= lostAt else { return }
                disconnectReason = 4
                errors[WiFiErrorSource.connect] = WiFiErrorState.disconnected
                phase = .disconnecting(slot: slot, ssid: ssid, since: lostAt)
            case let .disconnecting(_, _, since):
                guard time >= since + Timing.disconnect else { return }
                // Back to idle; the disconnect reason stays.
                phase = .idle
            }
        }
    }
}
#endif
