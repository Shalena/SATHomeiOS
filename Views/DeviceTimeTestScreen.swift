#if DEBUG
import SwiftUI

// «Час (тест)»: device time and the time settings group over Bluetooth (SC-003
// part 2). DEBUG only, device mode only; there is no time simulator. Test
// strings use `Text(verbatim:)` and stay out of the translation catalog.

struct DeviceTimeTestScreen: View {
    let coordinator: Coordinator
    let device: DiscoveredDevice
    @State private var model: DeviceTimeTestModel
    @State private var editedManualDate: Date?
    @State private var phoneDateAtEntry = Date()

    private static let manualDateRange = SATTimeFormat.dateRange
    private static let utc = TimeZone(identifier: "UTC") ?? .gmt

    init(coordinator: Coordinator, device: DiscoveredDevice) {
        self.coordinator = coordinator
        self.device = device
        let sessions = coordinator.sessions
        // The client of the current session is taken for every call.
        _model = State(initialValue: DeviceTimeTestModel(
            control: DeviceTimeSATControl(client: { [weak sessions] in sessions?.client(for: device.id) },
                                          log: sessions.protocolLog)))
    }

    private var bluetooth: SATDeviceSessions { coordinator.sessions }
    private var isReady: Bool { WiFiTestScreen.isReady(device, bluetooth) }
    private var canAct: Bool { isReady && !model.isBusy }

    var body: some View {
        SATSettingsPage(topSpacing: SATLayout.Settings.pageTopInset) {
            VStack(alignment: .leading, spacing: SATLayout.Screen.cardSpacing) {
                SATConnectionCard(sessions: bluetooth, device: device, mode: .control)
                timeCard
                settingsCard
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .safeAreaInset(edge: .bottom) {
            if !isReady {
                let connecting = bluetooth.phase(device.id) == .connecting && bluetooth.mode(device.id) == .control
                Button { WiFiTestScreen.connect(device, sessions: bluetooth) } label: { Text(verbatim: "Підключитися") }
                    .buttonStyle(SATPrimaryButtonStyle())
                    .disabled(connecting)
                    .padding(.horizontal, SATLayout.Screen.horizontalInset)
                    .padding(.vertical, SATLayout.Panel.verticalInset)
                    .background(SATPanelBackground())
            }
        }
        .onAppear {
            phoneDateAtEntry = Date()
            editedManualDate = nil
            if isReady { Task { await model.activate() } }
        }
        .onDisappear { model.deactivate() }
        .onChange(of: isReady) { _, ready in
            // A new connection re-reads everything.
            if ready {
                phoneDateAtEntry = Date()
                editedManualDate = nil
                Task { await model.activate() }
            } else {
                model.deactivate()
            }
        }
        .alert(Text(verbatim: "Увімкнути ручний режим?"),
               isPresented: Binding(get: { model.confirmation != nil },
                                    set: { if !$0 { model.cancelConfirmation() } })) {
            Button {
                let target = model.confirmation
                Task { await model.confirmManualMode(target) }
            } label: { Text(verbatim: "Увімкнути") }
            Button(role: .cancel) { model.cancelConfirmation() } label: { Text(verbatim: "Скасувати") }
        } message: {
            Text(verbatim: "Час із мережі не оновлюватиметься, доки не повернете автоматичний.")
        }
        .modifier(SATNavigationTitle(verbatimTitle: DebugStrings.deviceTime))
    }

    // MARK: - Time

    private var timeCard: some View {
        SATCard {
            Text(verbatim: "Час пристрою").satFont(.section)
            switch model.time {
            case .unknown:
                HStack(spacing: SATLayout.Card.contentSpacing) {
                    if model.isBusy { SATLoader(isActive: true) }
                    detail("Не прочитано")
                }
            case .notSet:
                Text(verbatim: "Час не встановлено").satFont(.button)
            case let .set(seconds, phoneAtResponse):
                Text(verbatim: SATTimeFormat.text(seconds)).satFont(.button)
                detail("iPhone (\(TimeZone.current.identifier)): \(Self.localText(seconds))")
                detail("Різниця з годинником iPhone на момент відповіді: \(Self.difference(seconds, phoneAtResponse))")
            }
            if model.isManual {
                warning("Увімкнено ручний режим")
                smallButton("Повернути автоматичний") { Task { await model.restoreAutomatic() } }
            }
            detail("SNTP: запуск — \(DeviceTimeTestModel.sntpText(model.sntpInit)), "
                   + "синхронізація — \(DeviceTimeTestModel.sntpText(model.sntpSync))")
            HStack(spacing: SATLayout.Card.padding) {
                smallButton("Оновити") { Task { await model.refresh() } }
                smallButton("Встановити час iPhone") { Task { await model.setTime(.phoneTime) } }
            }
            DatePicker(
                selection: Binding(get: { manualDate }, set: { editedManualDate = $0 }),
                in: Self.manualDateRange,
                displayedComponents: [.date, .hourAndMinute]
            ) {
                Text(verbatim: "Дата й час, UTC").satFont(.secondary)
            }
            .environment(\.timeZone, Self.utc)
            .disabled(!canAct)
            smallButton("Встановити") {
                let seconds = Int64(manualDate.timeIntervalSince1970.rounded(.down))
                Task { await model.setTime(.manual(seconds - seconds % 60)) }
            }
            if let message = model.timeMessage { warning(message) }
            if let note = model.timeNote { detail(note) }
        }
        .accessibilityIdentifier("deviceTimeCard")
    }

    private var manualDate: Date {
        if let editedManualDate { return editedManualDate }
        if case let .set(seconds, _) = model.time, SATTimeFormat.range.contains(seconds) {
            return Date(timeIntervalSince1970: TimeInterval(seconds))
        }
        return phoneDateAtEntry
    }

    private static func localText(_ seconds: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(seconds)))
    }

    private static func difference(_ seconds: Int64, _ phone: Date) -> String {
        let delta = seconds - Int64(phone.timeIntervalSince1970.rounded(.down))
        return (delta > 0 ? "+" : "") + "\(delta) с"
    }

    // MARK: - Settings

    private var settingsCard: some View {
        SATCard {
            Text(verbatim: "Налаштування часу").satFont(.section)
            detail("Пріоритет 0 вимикає джерело, більше число важливіше. "
                   + "У цій прошивці з автоматичних джерел є лише SNTP. "
                   + "Порожній сервер означає ntp.satsys.com.ua.")
            if let error = model.settingsError {
                warning("Налаштування не прочитано: \(error)")
            }
            ForEach(DeviceTimeSetting.all) { setting in
                DeviceTimeSettingRow(setting: setting,
                                     state: model.settings[setting.id] ?? .unknown,
                                     message: model.settingMessages[setting.id],
                                     note: model.settingNotes[setting.id],
                                     canAct: canAct) { value in
                    Task { await model.save(setting.id, value) }
                }
            }
        }
    }

    // MARK: - Pieces

    private func smallButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .satFont(.smallButton)
                .foregroundStyle(canAct ? SATStyle.information : SATStyle.secondary)
        }
        .buttonStyle(.plain)
        .disabled(!canAct)
    }

    private func detail(_ text: String) -> some View {
        Text(verbatim: text)
            .satFont(.secondary)
            .foregroundStyle(SATStyle.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func warning(_ text: String) -> some View {
        Text(verbatim: text)
            .satFont(.secondary)
            .foregroundStyle(SATStyle.warningBody)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// One time setting: value from the device, own input and «Зберегти».
/// Input the user has not edited follows the value from the device.
private struct DeviceTimeSettingRow: View {
    let setting: DeviceTimeSetting
    let state: DeviceTimeSettingState
    let message: String?
    let note: String?
    let canAct: Bool
    let save: (SATSettingValue) -> Void

    @State private var draft = ""
    /// The device value the input was filled from.
    @State private var seededFrom: SATSettingValue?

    var body: some View {
        VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
            Text(verbatim: setting.title).satFont(.body)
            caption("Початково \(setting.text(setting.initial)) · \(setting.limits)")
            caption(currentText)
            editor
            if let draftValue, let problem = setting.problem(draftValue) {
                warning(problem)
            } else if draftValue == nil, seededFrom != nil {
                warning("Введіть число.")
            }
            Button { if let draftValue { save(draftValue) } } label: {
                Text(verbatim: "Зберегти")
                    .satFont(.smallButton)
                    .foregroundStyle(canSave ? SATStyle.information : SATStyle.secondary)
            }
            .buttonStyle(.plain)
            .disabled(!canSave)
            if let message { warning(message) }
            if let note { caption(note) }
        }
        .onAppear { seed() }
        .onChange(of: state) { _, _ in seed() }
    }

    @ViewBuilder private var editor: some View {
        if setting.id == DeviceTimeSetting.modeID {
            Picker(selection: $draft) {
                Text(verbatim: "Ручний").tag("0")
                Text(verbatim: "Автоматичний").tag("1")
            } label: {
                Text(verbatim: setting.title)
            }
            .pickerStyle(.segmented)
            .disabled(!canAct)
        } else {
            DevConsoleField(title: setting.title) {
                TextField(text: $draft, prompt: nil) { Text(verbatim: setting.title) }
                    .keyboardType(setting.type == .string ? .URL : .numberPad)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .disabled(!canAct)
            if setting.type == .string {
                caption("\(draft.utf8.count) із 253 байтів")
            }
        }
    }

    private var currentText: String {
        switch state {
        case .unknown: "У пристрої: не прочитано"
        case let .value(value): "У пристрої: \(setting.text(value))"
        case let .refused(error): "Не прочитано: результат \(error.resultCode ?? "?")"
        }
    }

    private var current: SATSettingValue? {
        if case let .value(value) = state { value } else { nil }
    }

    private var draftValue: SATSettingValue? {
        switch setting.type {
        case .uint8: UInt8(draft).map(SATSettingValue.u8)
        case .uint32: UInt32(draft).map(SATSettingValue.u32)
        case .string: .string(Data(draft.utf8))
        default: nil
        }
    }

    private var canSave: Bool {
        guard canAct, let draftValue, setting.problem(draftValue) == nil else { return false }
        return draftValue != current
    }

    private func seed() {
        guard let current else { return }
        guard seededFrom == nil || draftValue == seededFrom || draftValue == current else { return }
        seededFrom = current
        draft = Self.text(current)
    }

    private static func text(_ value: SATSettingValue) -> String {
        switch value {
        case let .u8(number): "\(number)"
        case let .u32(number): "\(number)"
        case let .string(bytes): String(decoding: bytes, as: UTF8.self)
        case .other: ""
        }
    }

    private func caption(_ text: String) -> some View {
        Text(verbatim: text)
            .satFont(.caption)
            .foregroundStyle(SATStyle.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func warning(_ text: String) -> some View {
        Text(verbatim: text)
            .satFont(.caption)
            .foregroundStyle(SATStyle.warningBody)
            .fixedSize(horizontal: false, vertical: true)
    }
}
#endif
