#if DEBUG
import Foundation

// State and rules of the device Wi-Fi test screen (SC-003). Works through
// `WiFiControlling`, so the simulator can later be replaced by Bluetooth.
// The password is only passed through as a parameter and is never stored here.

enum WiFiFailureKind: Equatable {
    case timeout, lost, wrongPassword, notVisible, other
}

struct WiFiFailure: Equatable {
    var kind: WiFiFailureKind
    var slot: UInt8?
    var ssid: Data
    var disconnectReason: UInt16
    var errorState: UInt8
    var connectCode: Int32 = WiFiConnectCode.started

    var text: String {
        switch kind {
        case .timeout: "Мережа не відповіла за 15 секунд."
        case .lost: "Пристрій втратив Wi-Fi. Під'єднайте його ще раз."
        case .wrongPassword: "Не вдалося увійти в мережу. Можливо, неправильний пароль."
        case .notVisible: "Пристрій не бачить цієї мережі. Перевірте роутер або піднесіть пристрій ближче."
        case .other: "Не вдалося під'єднатися до Wi-Fi."
        }
    }

    /// Small technical line under the error.
    var technical: String {
        var parts = ["disconnectReason \(disconnectReason)", "error 5: \(WiFiErrorState.name(errorState))"]
        if connectCode != WiFiConnectCode.started { parts.append("connect \(WiFiText.hex(connectCode))") }
        return parts.joined(separator: " · ")
    }

    var offersPasswordChange: Bool { kind == .wrongPassword && slot != nil }

    /// Order matters: the reason is never reset and may be from an older event,
    /// so the error 5 state is checked first.
    static func kind(errorState: UInt8, reason: UInt16) -> WiFiFailureKind {
        if errorState == WiFiErrorState.timeout { return .timeout }
        if errorState == WiFiErrorState.disconnected { return .lost }
        switch reason {
        case 202, 204: return .wrongPassword
        case 201: return .notVisible
        default: return .other
        }
    }
}

enum WiFiDisplay: Equatable {
    case unknownYet
    case unavailable
    case notConnected
    case connecting(ssid: Data)
    case obtainingIP(ssid: Data)
    /// Associated for 30 s without an address; frequent polling stopped.
    case waitingForIP(ssid: Data)
    case connected(ssid: Data, ip: [UInt8], rssi: Int8?)
    case disconnecting
    case failed(WiFiFailure)
    case resultUnknown
}

enum WiFiSlotState: Equatable {
    case unknown, empty, damaged
    case saved(ssid: Data)
}

/// A saved network offered next to a message (duplicate SSID).
struct WiFiSavedRef: Equatable {
    let slot: UInt8
    let ssid: Data
}

struct WiFiSlot: Identifiable, Equatable {
    let index: UInt8
    var state: WiFiSlotState
    var id: UInt8 { index }
}

enum WiFiIPConfigState: Equatable {
    case unknown
    case loaded(WiFiIPConfig)
    /// Not read; the reason. The rest of the screen keeps working.
    case failed(String)
}

enum WiFiScanState: Equatable {
    case notStarted
    case found(groups: [WiFiNetworkGroup], shown: Int, total: Int)
    case failed
}

@MainActor
@Observable
final class WiFiTestModel {
    struct Timing {
        var poll: Double = 1
        var monitor: Double = 5
        var associationDeadline: Double = 25
        var ipDeadline: Double = 30
        var settleDeadline: Double = 5
    }

    static let slotCount = 4

    private(set) var display: WiFiDisplay = .unknownYet
    private(set) var slots: [WiFiSlot] = WiFiTestModel.unknownSlots
    private(set) var scanState: WiFiScanState = .notStarted
    private(set) var lastStatus: WiFiStatus?
    /// An action is running; only one at a time.
    private(set) var isBusy = false
    private(set) var isScanning = false
    /// Waiting for the result of a connection attempt; only «Скасувати» is allowed.
    private(set) var isWaiting = false
    /// Error of the last action.
    private(set) var message: String?
    /// Information about the last action.
    private(set) var note: String?
    /// duplicateSSID: the saved network with this name («Під'єднати збережену», «Змінити пароль»).
    private(set) var duplicate: WiFiSavedRef?
    /// noFreeSlot: offer choosing a saved network to remove.
    private(set) var offersRemoval = false
    /// IP policy as read from the device (not the current address, which is `status.ip`).
    private(set) var ipConfig: WiFiIPConfigState = .unknown
    /// Error wifi/3 when DHCP with zeros came back: possibly a rollback after damaged data.
    private(set) var ipStorageState: UInt8?
    private(set) var ipMessage: String?
    private(set) var ipNote: String?
    /// After apply_failed the same set may be saved again.
    private(set) var ipRetryConfig: WiFiIPConfig?

    @ObservationIgnored private let control: any WiFiControlling
    @ObservationIgnored private let timing: Timing
    @ObservationIgnored private let now: () -> TimeInterval
    @ObservationIgnored private let sleep: (Double) async throws -> Void
    /// Bumped by every new action, cancel, reset and leaving the screen;
    /// a response from an older generation must not overwrite newer state.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var isActive = false
    /// Activated while an action was still running: re-read when it ends.
    @ObservationIgnored private var needsReload = false
    /// The running action only reads (status, scan): a lost response changed nothing.
    @ObservationIgnored private var actionIsReadOnly = false

    init(control: any WiFiControlling,
         timing: Timing = Timing(),
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         sleep: @escaping (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) {
        self.control = control
        self.timing = timing
        self.now = now
        self.sleep = sleep
    }

    private static var unknownSlots: [WiFiSlot] {
        (0..<slotCount).map { WiFiSlot(index: UInt8($0), state: .unknown) }
    }

    var canAct: Bool { !isBusy && !isWaiting }

    var savedCount: Int {
        slots.filter { if case .saved = $0.state { true } else { false } }.count
    }

    func savedSlot(for ssid: Data) -> UInt8? {
        slots.first { $0.state == .saved(ssid: ssid) }?.index
    }

    /// SSID the device is associated with, from the last status.
    var associatedSSID: Data? {
        guard let lastStatus, lastStatus.associated else { return nil }
        return lastStatus.ssid
    }

    // MARK: - Screen lifecycle

    /// Screen shown and Bluetooth ready: read everything and resume an attempt in progress.
    func activate() async {
        guard !isActive else { return }
        isActive = true
        generation += 1
        // An action interrupted by a Bluetooth loss may still be finishing:
        // never skip the re-read silently.
        guard canAct else {
            needsReload = true
            return
        }
        await perform(readOnly: true) { try await reloadAll() }
    }

    /// Screen left or Bluetooth lost: stops polling, not the device action.
    func deactivate() {
        isActive = false
        generation += 1
        stopPolling()
        isWaiting = false
    }

    /// After the simulator was reset to another preset.
    func restart() async {
        stopPolling()
        generation += 1
        isWaiting = false
        display = .unknownYet
        slots = Self.unknownSlots
        scanState = .notStarted
        lastStatus = nil
        message = nil
        note = nil
        ipConfig = .unknown
        ipStorageState = nil
        ipRetryConfig = nil
        guard isActive else { return }
        await perform { try await reloadAll() }
    }

    // MARK: - Actions

    func scan() async {
        await perform(scanning: true, readOnly: true) {
            do {
                switch try await control.scan() {
                case let .found(points, total):
                    scanState = .found(groups: WiFiNetworkGroup.groups(points), shown: points.count, total: total)
                case .failed:
                    scanState = .failed
                }
            } catch {
                // Never present the old list as a new one.
                scanState = .failed
                throw error
            }
        }
    }

    /// New network: save, then steps b–d. A saved network is not saved again.
    /// `manual`: a typed name of a saved network does not connect at once; the
    /// new password would be ignored, so the duplicate actions are offered.
    func connectNew(ssid: Data, password: String, manual: Bool = false) async {
        await perform {
            if manual, let slot = savedSlot(for: ssid) {
                message = Self.text(for: .duplicateSSID)
                duplicate = WiFiSavedRef(slot: slot, ssid: ssid)
                return
            }
            if let slot = savedSlot(for: ssid) {
                _ = try await startAttempt(slot: slot, ssid: ssid, alwaysDisconnect: false)
                return
            }
            guard WiFiCredentials.isValid(ssid: ssid, password: password) else {
                message = Self.text(for: .invalidCredentials)
                return
            }
            let added = try await control.addProfile(ssid: ssid, password: password)
            guard added.result == .added, let slot = added.slot else {
                message = Self.text(for: added.result)
                switch added.result {
                case .duplicateSSID:
                    try await reloadProfiles()
                    duplicate = savedSlot(for: ssid).map { WiFiSavedRef(slot: $0, ssid: ssid) }
                case .noFreeSlot:
                    offersRemoval = true
                case .added, .invalidCredentials:
                    break
                }
                return
            }
            setSlot(slot, .saved(ssid: ssid))
            do {
                if try await startAttempt(slot: slot, ssid: ssid, alwaysDisconnect: false) == false {
                    note = Self.savedNote
                }
            } catch {
                note = Self.savedNote
                throw error
            }
        }
    }

    func connectSaved(slot: UInt8) async {
        guard case let .saved(ssid) = state(of: slot) else { return }
        await perform { _ = try await startAttempt(slot: slot, ssid: ssid, alwaysDisconnect: false) }
    }

    /// There is no change-password command: remove, add again, reconnect.
    func changePassword(slot: UInt8, password: String) async {
        guard case let .saved(ssid) = state(of: slot) else { return }
        await perform {
            guard WiFiCredentials.isValid(ssid: ssid, password: password) else {
                message = Self.text(for: .invalidCredentials)
                return
            }
            guard try await control.removeProfile(slot: slot) == .ok else {
                message = "Не вдалося видалити старий запис."
                try await reloadProfiles()
                return
            }
            setSlot(slot, .empty)
            let added: (result: AddProfileResult, slot: UInt8?)
            do {
                added = try await control.addProfile(ssid: ssid, password: password)
            } catch WiFiCallError.outcomeUnknown {
                throw WiFiCallError.outcomeUnknown
            } catch {
                message = Self.replaceFailed
                try? await reloadProfiles()
                return
            }
            guard added.result == .added, let newSlot = added.slot else {
                message = Self.replaceFailed
                try await reloadProfiles()
                return
            }
            setSlot(newSlot, .saved(ssid: ssid))
            // Disconnect even from the same network so the new password is used.
            _ = try await startAttempt(slot: newSlot, ssid: ssid, alwaysDisconnect: true)
        }
    }

    func remove(slot: UInt8) async {
        await perform {
            let wasCurrent = lastStatus?.associated == true && lastStatus?.profile == Int8(slot)
            let result = try await control.removeProfile(slot: slot)
            try await reloadProfiles()
            if result != .ok {
                message = "Не вдалося видалити мережу."
            } else if wasCurrent {
                note = "Мережу видалено зі списку. Поточне під'єднання не розірвано."
            }
        }
    }

    /// «Скасувати» during waiting sends disconnect.
    func cancel() async {
        guard isWaiting else { return }
        stopPolling()
        generation += 1
        isWaiting = false
        await perform { _ = try await disconnectAndSettle() }
    }

    func disconnectWiFi() async {
        await perform { _ = try await disconnectAndSettle() }
    }

    func checkStatus() async {
        await perform(readOnly: true) { try await reloadAll() }
    }

    /// set_ip_config once; never repeated. Afterwards the policy and status are re-read.
    func saveIPConfig(_ config: WiFiIPConfig) async {
        await perform {
            guard WiFiIPValidation.problems(config).isEmpty else {
                ipMessage = "Перевірте IP-налаштування."
                return
            }
            ipRetryConfig = nil
            let update: WiFiIPUpdate
            do {
                update = try await control.setIPConfig(config)
            } catch WiFiCallError.outcomeUnknown {
                ipMessage = "Пристрій не підтвердив результат, він невідомий. Запит не повторювався."
                try? await reloadAll()
                return
            } catch {
                ipMessage = Self.errorText(error)
                return
            }
            let code = WiFiText.hex(update.error)
            switch update.outcome {
            case .applied:
                ipNote = "IP-налаштування застосовано."
                try await reloadAll()
            case .deferred:
                ipNote = "Збережено. Почне діяти під час наступного під'єднання."
                await reloadIPConfig()
            case .rejected:
                ipMessage = "Пристрій відхилив IP-налаштування, діють попередні. (error \(code))"
            case .applyFailed:
                let state = try? await control.readWiFiError(source: WiFiErrorSource.ipApply)
                let point = state.map { "error 4: \(WiFiErrorState.name($0))" } ?? "error 4 не прочитано"
                ipMessage = "Нові налаштування прийнято, але застосувати не вдалося. (error \(code) · \(point))"
                ipRetryConfig = config
                try await reloadAll()
            }
        }
    }

    // MARK: - Action plumbing

    private func perform(scanning: Bool = false, readOnly: Bool = false, _ body: () async throws -> Void) async {
        guard canAct else { return }
        isBusy = true
        isScanning = scanning
        actionIsReadOnly = readOnly
        message = nil
        note = nil
        duplicate = nil
        offersRemoval = false
        ipMessage = nil
        ipNote = nil
        stopPolling()
        generation += 1
        do {
            try await body()
        } catch {
            await handle(error)
        }
        isBusy = false
        isScanning = false
        if pollTask == nil, case .connected = display { startMonitor() }
        if needsReload, isActive {
            needsReload = false
            await perform(readOnly: true) { try await reloadAll() }
        }
    }

    private func handle(_ error: Error) async {
        if case .outcomeUnknown? = error as? WiFiCallError, !actionIsReadOnly {
            // Never repeated: re-read and continue if an attempt is running.
            message = "Пристрій не підтвердив результат. Запит не повторювався."
            try? await reloadAll()
            return
        }
        message = Self.errorText(error)
    }

    /// Text of a failed call; for a lost response of a read (status, scan),
    /// which changes nothing on the device.
    private static func errorText(_ error: Error) -> String? {
        switch error as? WiFiCallError {
        case .denied: "Для цієї дії потрібні права власника."
        case .outcomeUnknown: "Пристрій не відповів."
        case let .notSent(reason): text(for: reason)
        case let .protocolRefused(code): protocolRefusal(code)
        case let .unexpectedResult(code): "Помилка протоколу: неочікуваний результат \(hex(code))."
        case .notFound: "Пристрій не знає цієї команди (результат 01)."
        case .unsupported: "Пристрій не підтримує цю операцію (результат 03)."
        case .rejected: "Пристрій відхилив запит (результат 05)."
        case .bufferTooSmall: "Відповідь не вмістилася (результат 04)."
        case nil: error is CancellationError ? nil : "Команду не виконано."
        }
    }

    private func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    private func state(of slot: UInt8) -> WiFiSlotState? {
        slots.first { $0.index == slot }?.state
    }

    private func setSlot(_ slot: UInt8, _ state: WiFiSlotState) {
        guard let index = slots.firstIndex(where: { $0.index == slot }) else { return }
        slots[index].state = state
    }

    private func reloadAll() async throws {
        let gen = generation
        let status = try await control.status()
        guard gen == generation else { return }
        try await reloadProfiles()
        guard gen == generation else { return }
        apply(status)
        await reloadIPConfig()
    }

    /// Its failure does not stop the rest of the screen.
    private func reloadIPConfig() async {
        let gen = generation
        do {
            let config = try await control.readIPConfig()
            var storage: UInt8?
            if config.isZeroDHCP,
               let state = try? await control.readWiFiError(source: WiFiErrorSource.ipStorage),
               state != WiFiErrorState.none {
                storage = state
            }
            guard gen == generation else { return }
            ipConfig = .loaded(config)
            ipStorageState = storage
        } catch {
            guard gen == generation else { return }
            ipConfig = .failed(Self.errorText(error) ?? "Команду не виконано.")
        }
    }

    private func reloadProfiles() async throws {
        let gen = generation
        var fresh: [WiFiSlot] = []
        for index in 0..<Self.slotCount {
            let slot = UInt8(index)
            let profile = try await control.readProfile(slot: slot)
            let state: WiFiSlotState = switch profile.result {
            case .ok: .saved(ssid: profile.ssid)
            case .damaged: .damaged
            case .empty, .invalidIndex: .empty
            }
            fresh.append(WiFiSlot(index: slot, state: state))
        }
        guard gen == generation else { return }
        slots = fresh
    }

    private static func display(for status: WiFiStatus) -> WiFiDisplay {
        switch status.operation {
        case .connecting: return .connecting(ssid: status.ssid)
        case .disconnecting: return .disconnecting
        case .none: break
        }
        guard status.ready else { return .unavailable }
        guard status.associated else { return .notConnected }
        return status.hasIP ? connected(status) : .obtainingIP(ssid: status.ssid)
    }

    private static func connected(_ status: WiFiStatus) -> WiFiDisplay {
        .connected(ssid: status.ssid, ip: status.ip, rssi: status.rssiValid ? status.rssi : nil)
    }

    /// Shows a freshly read status outside of waiting and resumes what is in progress.
    private func apply(_ status: WiFiStatus) {
        lastStatus = status
        let slot: UInt8? = status.profile >= 0 ? UInt8(status.profile) : nil
        if case .failed = display, status.ready, status.operation == .none, !status.associated {
            return // keep the error visible
        }
        if case let .waitingForIP(ssid) = display, status.associated, !status.hasIP, ssid == status.ssid {
            return // «Перевірити стан» without an address yet
        }
        display = Self.display(for: status)
        switch display {
        case let .connecting(ssid), let .obtainingIP(ssid):
            startWaiting(ssid: ssid, slot: slot)
        case .disconnecting:
            startFollowingDisconnect()
        default:
            break
        }
    }

    /// Steps b–d. Returns false when the attempt did not start.
    private func startAttempt(slot: UInt8, ssid: Data, alwaysDisconnect: Bool) async throws -> Bool {
        let gen = generation
        let start = now()
        let preparation = try await prepareWiFiConnection(
            status: {
                let status = try await control.status()
                guard gen == generation else { throw CancellationError() }
                lastStatus = status
                return WiFiConnectionPhase(
                    ready: status.ready,
                    associated: status.associated,
                    connecting: status.operation == .connecting,
                    idleOperation: status.operation == .none,
                    matchesProfile: Int(status.profile) == Int(slot) && status.ssid == ssid
                )
            },
            disconnect: {
                display = .disconnecting
                return try await control.disconnect()
            },
            alwaysDisconnect: alwaysDisconnect,
            deadlineReached: { now() - start >= timing.settleDeadline },
            waitForStatus: { try await sleep(timing.poll) }
        )
        guard gen == generation else { return false }
        switch preparation {
        case .alreadyConnected, .attemptInProgress:
            if let lastStatus { apply(lastStatus) }
            return true
        case .disconnectRefused:
            return try await handleDisconnectRefused(allowSettling: false)
        case .timedOut:
            if let lastStatus { display = Self.display(for: lastStatus) }
            message = "Wi-Fi не готовий до нового підключення. Перевірте стан."
            return false
        case .readyToConnect:
            break
        }
        guard let status = lastStatus else { return false }
        try Task.checkCancellation()
        let code = try await control.connect(slot: slot)
        guard gen == generation else { return false }
        switch code {
        case WiFiConnectCode.started:
            display = .connecting(ssid: ssid)
            startWaiting(ssid: ssid, slot: slot)
            return true
        case WiFiConnectCode.notNow:
            message = "Зараз під'єднатися не можна. Перевірте стан і спробуйте ще раз."
            return false
        default:
            display = .failed(WiFiFailure(kind: .other, slot: slot, ssid: ssid,
                                          disconnectReason: status.disconnectReason,
                                          errorState: WiFiErrorState.none, connectCode: code))
            try await reloadProfiles()
            return false
        }
    }

    private func disconnectAndSettle() async throws -> Bool {
        display = .disconnecting
        guard try await control.disconnect() else { return try await handleDisconnectRefused() }
        return try await waitUntilIdle()
    }

    private func waitUntilIdle() async throws -> Bool {
        let start = now()
        while true {
            let status = try await control.status()
            lastStatus = status
            if status.ready, status.operation == .none, !status.associated {
                display = .notConnected
                return true
            }
            if now() - start >= timing.settleDeadline {
                display = Self.display(for: status)
                message = "Пристрій не від'єднався за 5 секунд. Перевірте стан."
                return false
            }
            try await sleep(timing.poll)
        }
    }

    private func handleDisconnectRefused(allowSettling: Bool = true) async throws -> Bool {
        let status = try await control.status()
        lastStatus = status
        if allowSettling, status.operation == .disconnecting { return try await waitUntilIdle() }
        let state = try await control.readWiFiError(source: WiFiErrorSource.start)
        display = Self.display(for: status)
        message = "Не вдалося від'єднатися від Wi-Fi. (error 1: \(WiFiErrorState.name(state)))"
        return false
    }

    // MARK: - Polling

    private func startWaiting(ssid: Data, slot: UInt8?) {
        guard isActive else { return }
        pollTask?.cancel()
        isWaiting = true
        let gen = generation
        pollTask = Task { [weak self] in
            await self?.waitForResult(ssid: ssid, slot: slot, generation: gen)
        }
    }

    /// Step d: `status()` every second until connected, failed or a deadline.
    private func waitForResult(ssid: Data, slot: UInt8?, generation gen: Int) async {
        defer { if gen == generation { isWaiting = false } }
        let start = now()
        var associatedSince: TimeInterval?
        var idleReads = 0
        while true {
            do { try await sleep(timing.poll) } catch { return }
            guard gen == generation, !Task.isCancelled else { return }
            if let status = try? await control.status() {
                guard gen == generation else { return }
                lastStatus = status
                if status.associated && status.ssid == ssid {
                    idleReads = 0
                    if status.hasIP {
                        display = Self.connected(status)
                        isWaiting = false
                        startMonitor()
                        return
                    }
                    let since = associatedSince ?? now()
                    associatedSince = since
                    if now() - since >= timing.ipDeadline {
                        // Stop frequent polling and offer «Перевірити стан».
                        display = .waitingForIP(ssid: ssid)
                        return
                    }
                    display = .obtainingIP(ssid: ssid)
                } else if !status.ready || status.operation != .none {
                    idleReads = 0
                } else {
                    // Two idle reads in a row: the attempt has ended without success.
                    idleReads += 1
                    if idleReads >= 2 {
                        await fail(ssid: ssid, slot: slot, status: status, generation: gen)
                        return
                    }
                }
            }
            if associatedSince == nil, now() - start >= timing.associationDeadline {
                display = .resultUnknown
                return
            }
        }
    }

    private func fail(ssid: Data, slot: UInt8?, status: WiFiStatus, generation gen: Int) async {
        let state = (try? await control.readWiFiError(source: WiFiErrorSource.connect)) ?? WiFiErrorState.none
        guard gen == generation else { return }
        display = .failed(WiFiFailure(kind: WiFiFailure.kind(errorState: state, reason: status.disconnectReason),
                                      slot: slot, ssid: ssid,
                                      disconnectReason: status.disconnectReason, errorState: state))
    }

    /// Connected and visible: `status()` every 5 s; two idle reads mean the network is lost.
    private func startMonitor() {
        guard isActive else { return }
        pollTask?.cancel()
        let gen = generation
        pollTask = Task { [weak self] in
            await self?.monitor(generation: gen)
        }
    }

    private func monitor(generation gen: Int) async {
        var idleReads = 0
        while true {
            do { try await sleep(timing.monitor) } catch { return }
            guard gen == generation, !Task.isCancelled else { return }
            guard let status = try? await control.status() else { continue }
            guard gen == generation else { return }
            lastStatus = status
            if status.associated {
                idleReads = 0
                display = status.hasIP ? Self.connected(status) : .waitingForIP(ssid: status.ssid)
            } else if !status.ready || status.operation != .none {
                idleReads = 0
                if status.operation == .disconnecting { display = .disconnecting }
            } else {
                idleReads += 1
                if idleReads >= 2 {
                    let slot: UInt8? = status.profile >= 0 ? UInt8(status.profile) : nil
                    let ssid: Data = if case let .connected(ssid, _, _) = display { ssid } else { status.ssid }
                    await fail(ssid: ssid, slot: slot, status: status, generation: gen)
                    return
                }
            }
        }
    }

    /// Device was already disconnecting when the screen opened.
    private func startFollowingDisconnect() {
        guard isActive else { return }
        pollTask?.cancel()
        let gen = generation
        pollTask = Task { [weak self] in
            guard let self else { return }
            while true {
                do { try await sleep(timing.poll) } catch { return }
                guard gen == generation, !Task.isCancelled else { return }
                guard let status = try? await control.status() else { continue }
                guard gen == generation else { return }
                if status.operation != .disconnecting {
                    apply(status)
                    return
                }
            }
        }
    }

    // MARK: - Texts

    private static let savedNote = "Мережу збережено на пристрої. Її можна під'єднати зі списку збережених."
    private static let replaceFailed = "Старий запис видалено, новий не збережено. Додайте мережу ще раз."

    static func text(for reason: SATNotSentReason) -> String {
        switch reason {
        case .busy: "Пристрій зайнятий, запит не прийнято. Спробуйте ще раз."
        case .noConnection: "Запит не надіслано: немає з'єднання з пристроєм."
        }
    }

    static func protocolRefusal(_ code: UInt8) -> String {
        let meaning = switch code {
        case 0x83: "невідома операція"
        case 0x84: "відповідь не вміщується"
        case 0x85: "повідомлення складено неправильно"
        default: "відмова протоколу"
        }
        return "Пристрій відхилив повідомлення: \(meaning) (\(hex(code))). Команду не виконано."
    }

    private static func hex(_ code: UInt8) -> String { String(format: "0x%02X", code) }

    private static func text(for result: AddProfileResult) -> String {
        switch result {
        case .added: ""
        case .invalidCredentials: "Перевірте назву мережі та пароль."
        case .duplicateSSID: "Ця мережа вже збережена."
        case .noFreeSlot: "Усі 4 місця зайняті. Видаліть одну зі збережених мереж."
        }
    }
}
#endif
