#if DEBUG
import Foundation

// State and rules of the «Час (тест)» screen. One action at a time; Write and
// set_utc are never repeated: after a lost response the state is re-read.

@MainActor
@Observable
final class DeviceTimeTestModel {
    enum TimeState: Equatable {
        case unknown
        case notSet
        /// Device seconds and the iPhone clock at the moment of the response.
        case set(seconds: Int64, phoneAtResponse: Date)
    }

    /// What to set once manual mode is confirmed.
    enum Target: Equatable {
        case phoneTime
        case manual(Int64)
    }

    private(set) var time: TimeState = .unknown
    private(set) var sntpInit: UInt8?
    private(set) var sntpSync: UInt8?
    private(set) var settings: [UInt8: DeviceTimeSettingState] = [:]
    /// The whole group could not be read.
    private(set) var settingsError: String?
    private(set) var isBusy = false
    private(set) var timeMessage: String?
    private(set) var timeNote: String?
    private(set) var settingMessages: [UInt8: String] = [:]
    private(set) var settingNotes: [UInt8: String] = [:]
    /// Mode is automatic: ask before switching to manual.
    private(set) var confirmation: Target?

    @ObservationIgnored private let control: any DeviceTimeControlling
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var isActive = false
    @ObservationIgnored private var needsReload = false

    init(control: any DeviceTimeControlling, now: @escaping () -> Date = Date.init) {
        self.control = control
        self.now = now
    }

    var mode: UInt8? {
        if case let .value(.u8(mode)) = settings[DeviceTimeSetting.modeID] { mode } else { nil }
    }

    var isManual: Bool { mode == DeviceTimeSetting.manual }

    // MARK: - Lifecycle

    /// Screen shown with Bluetooth ready, or a new connection: read everything.
    func activate() async {
        guard !isActive else { return }
        isActive = true
        guard !isBusy else {
            needsReload = true
            return
        }
        await perform { await readEverything() }
    }

    func deactivate() {
        isActive = false
    }

    // MARK: - Actions

    /// «Оновити»: time and SNTP state.
    func refresh() async {
        await perform {
            await readTimeShowingErrors()
            await readSNTP()
        }
    }

    /// Reads the mode first; automatic mode asks for confirmation.
    func setTime(_ target: Target) async {
        await perform {
            let mode: SATSettingValue
            do {
                mode = try await control.readSetting(DeviceTimeSetting.modeID)
            } catch {
                timeMessage = "Не вдалося прочитати режим: " + Self.text(error)
                return
            }
            settings[DeviceTimeSetting.modeID] = .value(mode)
            switch mode {
            case .u8(DeviceTimeSetting.automatic):
                confirmation = target
            case .u8(DeviceTimeSetting.manual):
                await setAndRead(target, modeChanged: false)
            default:
                timeMessage = "Невідомий режим часу: \(mode.text)."
            }
        }
    }

    func cancelConfirmation() {
        confirmation = nil
    }

    /// Consent given: write mode 0, then set_utc, then read_utc.
    /// `target` is taken from `confirmation` when the alert button is tapped.
    func confirmManualMode(_ target: Target?) async {
        guard let target else { return }
        confirmation = nil
        await perform {
            do {
                try await control.writeSetting(DeviceTimeSetting.modeID, .u8(DeviceTimeSetting.manual))
            } catch {
                timeMessage = "Ручний режим не ввімкнено: " + Self.writeText(error) + " Час не встановлювався."
                await rereadSetting(DeviceTimeSetting.modeID)
                return
            }
            await rereadSetting(DeviceTimeSetting.modeID)
            await setAndRead(target, modeChanged: true)
        }
    }

    /// «Повернути автоматичний»: write 1, then re-read mode and time.
    func restoreAutomatic() async {
        await perform {
            do {
                try await control.writeSetting(DeviceTimeSetting.modeID, .u8(DeviceTimeSetting.automatic))
            } catch {
                timeMessage = "Автоматичний режим не повернуто: " + Self.writeText(error)
            }
            await rereadSetting(DeviceTimeSetting.modeID)
            await readTimeShowingErrors()
        }
    }

    /// Writes one setting, then reads it back with Read.
    func save(_ id: UInt8, _ value: SATSettingValue) async {
        guard let setting = DeviceTimeSetting.setting(id) else { return }
        await perform {
            if let problem = setting.problem(value) {
                settingMessages[id] = problem
                return
            }
            do {
                try await control.writeSetting(id, value)
            } catch {
                settingMessages[id] = "Не збережено: " + Self.writeText(error)
                if case SATCallError.notSent = error { return }
                await rereadSetting(id)
                return
            }
            await rereadSetting(id)
            if case let .value(fresh) = settings[id] {
                settingNotes[id] = "Збережено. У пристрої: \(setting.text(fresh))."
            }
        }
    }

    // MARK: - Plumbing

    private func perform(_ body: () async -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        timeMessage = nil
        timeNote = nil
        settingMessages = [:]
        settingNotes = [:]
        await body()
        isBusy = false
        if needsReload, isActive {
            needsReload = false
            await perform { await readEverything() }
        }
    }

    private func readEverything() async {
        do {
            settings = try await control.readAllSettings()
            settingsError = nil
        } catch {
            settingsError = Self.text(error)
        }
        await readTimeShowingErrors()
        await readSNTP()
    }

    private func readTime() async throws {
        let utc = try await control.readUTC()
        switch utc {
        case let .set(seconds) where SATTimeFormat.range.contains(seconds):
            time = .set(seconds: seconds, phoneAtResponse: now())
        case .set, .notSet: time = .notSet
        }
    }

    private func readTimeShowingErrors() async {
        do {
            try await readTime()
        } catch {
            let reason = "Час не прочитано: " + Self.text(error)
            timeMessage = timeMessage.map { $0 + " " + reason } ?? reason
        }
    }

    private func readSNTP() async {
        sntpInit = try? await control.readTimeError(source: DeviceTimeErrorSource.sntpInit)
        sntpSync = try? await control.readTimeError(source: DeviceTimeErrorSource.sntpSync)
    }

    private func rereadSetting(_ id: UInt8) async {
        do {
            settings[id] = .value(try await control.readSetting(id))
        } catch let error as SATCallError where error.resultCode != nil {
            settings[id] = .refused(error)
        } catch {
            let reason = "Не вдалося перечитати: " + Self.text(error)
            settingMessages[id] = settingMessages[id].map { $0 + " " + reason } ?? reason
        }
    }

    /// The iPhone time is taken right before set_utc, not before the mode change.
    private func setAndRead(_ target: Target, modeChanged: Bool) async {
        let seconds: Int64 = switch target {
        case .phoneTime: Int64(now().timeIntervalSince1970.rounded(.down))
        case let .manual(value): value
        }
        let prefix = modeChanged ? "Увімкнено ручний режим, але час не встановлено: " : "Час не встановлено: "
        guard SATTimeFormat.range.contains(seconds) else {
            timeMessage = prefix + "дата поза межами 1970–2199."
            return
        }
        var accepted = false
        do {
            accepted = try await control.setUTC(seconds)
            if !accepted {
                timeMessage = prefix + "пристрій відмовив (результат 06)."
            }
        } catch SATCallError.outcomeUnknown {
            timeMessage = (modeChanged ? "Увімкнено ручний режим. " : "")
                + "Пристрій не підтвердив встановлення часу. Запит не повторювався."
        } catch {
            timeMessage = prefix + Self.text(error)
        }
        await readTimeShowingErrors()
        guard accepted, timeMessage == nil else { return }
        if case let .set(actualSeconds, _) = time {
            timeNote = "Встановлено \(SATTimeFormat.text(actualSeconds))."
        } else {
            timeMessage = "Пристрій не підтвердив встановлення часу."
        }
    }

    // MARK: - Texts

    static func text(_ error: Error) -> String {
        switch error as? SATCallError {
        case .outcomeUnknown: "відповіді немає або її відкинуто, результат невідомий."
        case let .notSent(reason): WiFiTestModel.text(for: reason)
        case .denied: "немає прав (результат 02)."
        case let .some(call) where call == .rejected || call == .protocolRefused(0x85):
            // 05 and 85 are handled alike; the documents disagree which one comes.
            "запит відхилено, нічого не виконано (результат \(call.resultCode ?? ""))."
        case let .some(call): "пристрій не виконав запит (результат \(call.resultCode ?? ""))."
        case nil: "команду не виконано."
        }
    }

    /// Settings Write refusals with their reason.
    static func writeText(_ error: Error) -> String {
        switch error as? SATCallError {
        case .notFound: "01, немає такого налаштування."
        case .denied: "02, немає прав."
        case .unsupported: "03, не підтримується."
        case .rejected: "05, значення відхилено."
        case let .protocolRefused(code): String(format: "%02X", code) + ", відмова протоколу."
        case .outcomeUnknown: "пристрій не підтвердив запис. Запит не повторювався."
        default: text(error)
        }
    }

    /// Error_API.md names; ok is shown as "ok".
    static func sntpText(_ state: UInt8?) -> String {
        guard let state else { return "не прочитано" }
        return SATErrorStateName.name(state)
    }
}
#endif
