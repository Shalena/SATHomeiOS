#if DEBUG
import SwiftUI

// SC-003 test screen: device Wi-Fi over Bluetooth («Пристрій») or on the
// simulator («Імітатор»). DEBUG only. The modes have separate models, so the
// networks, slots and state of one never appear in the other. Test strings use
// `Text(verbatim:)` and stay out of the translation catalog.

struct WiFiTestScreen: View {
    let coordinator: Coordinator
    private let simulator: SC003WiFiSimulator
    @State private var simulatorModel: WiFiTestModel
    @State private var preset: SC003Preset
    @State private var mode: Mode = .device
    @State private var device: DiscoveredDevice?
    @State private var deviceModel: WiFiTestModel?

    private static let title = "Wi-Fi (тест)"

    enum Mode: Hashable {
        case device, simulator
    }

    init(coordinator: Coordinator, device: DiscoveredDevice?) {
        self.coordinator = coordinator
        // From Settings: the SAT device connected right now, if any.
        let resolved = device ?? Self.connectedDevice(coordinator.sessions)
        let simulator = coordinator.wifiSimulator(for: device)
        self.simulator = simulator
        _simulatorModel = State(initialValue: WiFiTestModel(control: simulator))
        _preset = State(initialValue: simulator.preset)
        _device = State(initialValue: resolved)
        _deviceModel = State(initialValue: resolved.map { Self.deviceModel(for: $0, coordinator: coordinator) })
    }

    /// A device with an open control session.
    private static func connectedDevice(_ sessions: SATDeviceSessions) -> DiscoveredDevice? {
        guard let id = sessions.connectedDeviceIDs.sorted(by: { $0.uuidString < $1.uuidString })
            .first(where: { sessions.client(for: $0) != nil }) else { return nil }
        return sessions.discoveredDevices.first { $0.id == id } ?? DiscoveredDevice(id: id)
    }

    /// The control asks for the client of the current session at every call, so a
    /// reconnection brings the new one; in `terminal` mode there is none.
    private static func deviceModel(for device: DiscoveredDevice, coordinator: Coordinator) -> WiFiTestModel {
        let sessions = coordinator.sessions
        return WiFiTestModel(control: WiFiSATControl(client: { [weak sessions] in sessions?.client(for: device.id) },
                                                     log: sessions.protocolLog))
    }

    /// Ready only with a `control` session: a `terminal` one counts as no connection.
    static func isReady(_ device: DiscoveredDevice, _ sessions: SATDeviceSessions) -> Bool {
        sessions.client(for: device.id) != nil
    }

    /// Opened without a device: pick up one connected later (e.g. via «Знайти
    /// пристрій SAT»). An already chosen device is never replaced.
    private func resolveDevice() {
        guard device == nil, let found = Self.connectedDevice(bluetooth) else { return }
        device = found
        deviceModel = Self.deviceModel(for: found, coordinator: coordinator)
    }

    /// «Підключитися» opens `control`, also over a `terminal` session.
    static func connect(_ device: DiscoveredDevice, sessions: SATDeviceSessions) {
        sessions.connect(device.id, mode: .control)
    }

    private var bluetooth: SATDeviceSessions { coordinator.sessions }

    var body: some View {
        Group {
            switch mode {
            case .simulator:
                WiFiTestPanel(model: simulatorModel, isAvailable: true, showsLastKnown: false) {
                    modeCard
                } bottomExtra: {
                    EmptyView()
                }
            case .device:
                if let device, let deviceModel {
                    let ready = Self.isReady(device, bluetooth)
                    WiFiTestPanel(model: deviceModel, isAvailable: ready, showsLastKnown: !ready) {
                        modeCard
                        SATConnectionCard(sessions: bluetooth, device: device, mode: .control)
                    } bottomExtra: {
                        if !ready { connectButton(device) }
                    }
                } else {
                    noDevicePage
                }
            }
        }
        .id(mode)
        .onAppear { resolveDevice() }
        .onChange(of: bluetooth.phases) { _, _ in resolveDevice() }
        .modifier(SATNavigationTitle(title: LocalizedStringKey(Self.title)))
        .onChange(of: preset) { _, newPreset in
            simulator.reset(to: newPreset)
            Task { await simulatorModel.restart() }
        }
    }

    // MARK: - Header

    private var modeCard: some View {
        SATCard {
            Picker(selection: $mode) {
                Text(verbatim: "Пристрій").tag(Mode.device)
                Text(verbatim: "Імітатор").tag(Mode.simulator)
            } label: {
                Text(verbatim: "Режим")
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("wifiTestMode")
            HStack(alignment: .top, spacing: SATLayout.Card.contentSpacing) {
                Text(verbatim: mode == .device
                     ? "Реальний пристрій. Команди надсилаються по Bluetooth."
                     : "Тестовий режим. Мережі й відповіді несправжні, пристрій SAT команд не отримує.")
                    .satFont(.body)
                    .foregroundStyle(SATStyle.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(verbatim: "DEBUG")
                    .satFont(.status)
                    .foregroundStyle(SATStyle.ink)
                    .padding(.horizontal, SATLayout.DevConsole.badgePadding.width)
                    .padding(.vertical, SATLayout.DevConsole.badgePadding.height)
                    .background(SATStyle.control, in: RoundedRectangle(cornerRadius: SATLayout.Radius.segment))
            }
            switch mode {
            case .simulator:
                Menu {
                    Picker(selection: $preset) {
                        ForEach(SC003Preset.allCases) { preset in
                            Text(verbatim: preset.title).tag(preset)
                        }
                    } label: {
                        Text(verbatim: "Набір імітатора")
                    }
                } label: {
                    Text(verbatim: "Набір імітатора: \(preset.title)")
                        .satFont(.smallButton)
                        .foregroundStyle(SATStyle.information)
                }
                .disabled(!simulatorModel.canAct)
                .accessibilityIdentifier("wifiTestPreset")
            case .device:
                HStack(spacing: SATLayout.Card.padding) {
                    Button { coordinator.path.append(.protocolLog) } label: {
                        Text(verbatim: "Журнал обміну")
                            .satFont(.smallButton)
                            .foregroundStyle(SATStyle.information)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("openProtocolLog")
                    if let device {
                        Button { coordinator.path.append(.timeTest(device)) } label: {
                            Text(verbatim: "Час пристрою")
                                .satFont(.smallButton)
                                .foregroundStyle(SATStyle.information)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("openDeviceTime")
                    }
                }
            }
        }
    }

    private func connectButton(_ device: DiscoveredDevice) -> some View {
        let connecting = bluetooth.phase(device.id) == .connecting && bluetooth.mode(device.id) == .control
        return Button { Self.connect(device, sessions: bluetooth) } label: { Text(verbatim: "Підключитися") }
            .buttonStyle(SATPrimaryButtonStyle())
            .disabled(connecting)
    }

    private var noDevicePage: some View {
        SATSettingsPage(topSpacing: SATLayout.Settings.pageTopInset) {
            VStack(alignment: .leading, spacing: SATLayout.Screen.cardSpacing) {
                modeCard
                SATCard {
                    Text(verbatim: "Пристрій SAT не підключено").satFont(.section)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button { coordinator.path.append(.addDevice) } label: { Text(verbatim: "Знайти пристрій SAT") }
                .buttonStyle(SATPrimaryButtonStyle())
                .accessibilityIdentifier("wifiTestFindDevice")
                .padding(.horizontal, SATLayout.Screen.horizontalInset)
                .padding(.vertical, SATLayout.Panel.verticalInset)
                .background(SATPanelBackground())
        }
    }
}

/// Wi-Fi state, saved and found networks, and the bottom panel of one mode.
/// The password lives only in this view's @State and is cleared right after it
/// is handed over, when another network is chosen and when leaving.
private struct WiFiTestPanel<Header: View, BottomExtra: View>: View {
    let model: WiFiTestModel
    /// Bluetooth ready (always true for the simulator).
    let isAvailable: Bool
    let showsLastKnown: Bool
    @ViewBuilder let header: Header
    @ViewBuilder let bottomExtra: BottomExtra

    @State private var choice: Choice?
    @State private var password = ""
    @State private var manualSSID = ""
    @State private var manualWithoutPassword = false
    @State private var pendingSwitch: PendingSwitch?
    @State private var removal: WiFiSlot?

    private static var passwordTitle: String { "Пароль" }
    private static var nameTitle: String { "Назва мережі" }

    /// What «Під'єднати» in the bottom panel acts on.
    private enum Choice: Equatable {
        case found(WiFiNetworkGroup)
        case manual
        case changePassword(slot: UInt8, ssid: Data)
    }

    private struct PendingSwitch: Equatable {
        let from: String
        let to: String
        /// Saved network connected from its row; nil means the current choice.
        let savedSlot: UInt8?
    }

    private var canAct: Bool { model.canAct && isAvailable }

    var body: some View {
        SATSettingsPage(topSpacing: SATLayout.Settings.pageTopInset) {
            VStack(alignment: .leading, spacing: SATLayout.Screen.cardSpacing) {
                header
                stateCard
                savedCard
                WiFiIPCard(model: model, canAct: canAct)
                foundCard
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .safeAreaInset(edge: .bottom) { bottomPanel }
        .onAppear {
            if isAvailable { Task { await model.activate() } }
        }
        .onDisappear {
            password = ""
            model.deactivate()
        }
        .onChange(of: isAvailable) { _, available in
            // Losing Bluetooth stops polling; actions end with the channel. Re-read on return.
            if available {
                Task { await model.activate() }
            } else {
                model.deactivate()
            }
        }
        .onChange(of: choice) { _, _ in password = "" }
        .alert(Text(verbatim: switchTitle),
               isPresented: Binding(get: { pendingSwitch != nil }, set: { if !$0 { pendingSwitch = nil } }),
               presenting: pendingSwitch) { pending in
            Button { confirmSwitch(pending) } label: { Text(verbatim: "Перейти") }
            Button(role: .cancel) { pendingSwitch = nil } label: { Text(verbatim: "Залишитися") }
        }
        .confirmationDialog(Text(verbatim: removalTitle),
                            isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }),
                            titleVisibility: .visible,
                            presenting: removal) { slot in
            Button(role: .destructive) {
                removal = nil
                Task { await model.remove(slot: slot.index) }
            } label: { Text(verbatim: "Видалити") }
            Button(role: .cancel) { removal = nil } label: { Text(verbatim: "Скасувати") }
        }
    }

    // MARK: - State

    private var stateCard: some View {
        VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
            if showsLastKnown {
                Text(verbatim: "Останній відомий стан")
                    .satFont(.caption)
                    .foregroundStyle(SATStyle.secondary)
            }
            stateContent
            if let message = model.message {
                Text(verbatim: message)
                    .satFont(.secondary)
                    .foregroundStyle(SATStyle.warningBody)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let duplicate = model.duplicate {
                HStack(spacing: SATLayout.Card.padding) {
                    smallButton("Під'єднати збережену") { requestSaved(slot: duplicate.slot, ssid: duplicate.ssid) }
                    smallButton("Змінити пароль") { choice = .changePassword(slot: duplicate.slot, ssid: duplicate.ssid) }
                }
            }
            if model.offersRemoval {
                stateDetail("Виберіть збережену мережу для видалення:")
                ForEach(model.slots) { slot in
                    if case let .saved(ssid) = slot.state {
                        smallButton("Видалити «\(WiFiText.ssid(ssid))»", foreground: SATStyle.accent) { removal = slot }
                    }
                }
            }
            if let note = model.note {
                Text(verbatim: note)
                    .satFont(.secondary)
                    .foregroundStyle(SATStyle.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(SATLayout.Card.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .satWarningSurface(isWarning: stateIsWarning, normal: stateIsConnected ? SATStyle.connected : SATStyle.card)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("wifiTestState")
    }

    private var stateIsWarning: Bool {
        switch model.display {
        case .failed, .resultUnknown: true
        default: model.message != nil
        }
    }

    private var stateIsConnected: Bool {
        if case .connected = model.display { true } else { false }
    }

    @ViewBuilder private var stateContent: some View {
        switch model.display {
        case .unknownYet:
            stateTitle("Читаємо стан Wi-Fi…", loading: model.isBusy)
        case .unavailable:
            stateTitle("Wi-Fi запускається або недоступний")
        case .notConnected:
            stateTitle("Не під'єднано")
        case let .connecting(ssid):
            stateTitle("Під'єднання до \(WiFiText.ssid(ssid))…", loading: true)
        case let .obtainingIP(ssid):
            stateTitle("Отримуємо IP-адресу…", loading: true)
            stateDetail("Мережа \(WiFiText.ssid(ssid))")
        case let .waitingForIP(ssid):
            stateTitle("Wi-Fi є, IP-адреси ще немає")
            stateDetail("Мережа \(WiFiText.ssid(ssid)). Натисніть «Перевірити стан».")
        case let .connected(ssid, ip, rssi):
            stateTitle("Під'єднано до \(WiFiText.ssid(ssid))")
            stateDetail("IP \(WiFiText.ip(ip))" + (rssi.map { " · сигнал \($0) дБм" } ?? ""))
        case .disconnecting:
            stateTitle("Від'єднання…", loading: true)
        case let .failed(failure):
            stateTitle(failure.text)
            Text(verbatim: failure.technical)
                .satFont(.caption)
                .foregroundStyle(SATStyle.warningBody)
            if failure.offersPasswordChange, let slot = failure.slot {
                smallButton("Змінити пароль") { choice = .changePassword(slot: slot, ssid: failure.ssid) }
            }
        case .resultUnknown:
            stateTitle("Результат невідомий")
            stateDetail("Пристрій не повідомив результат за 25 секунд. Перевірте стан.")
        }
    }

    private func stateTitle(_ text: String, loading: Bool = false) -> some View {
        HStack(spacing: SATLayout.Card.contentSpacing) {
            if loading { SATLoader(isActive: true) }
            Text(verbatim: text)
                .satFont(.button)
                .foregroundStyle(stateIsWarning ? SATStyle.warningTitle : SATStyle.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func stateDetail(_ text: String) -> some View {
        Text(verbatim: text)
            .satFont(.secondary)
            .foregroundStyle(SATStyle.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Saved networks

    private var savedCard: some View {
        SATCard {
            Text(verbatim: "Збережені мережі").satFont(.section)
            Text(verbatim: "Зайнято \(model.savedCount) із \(WiFiTestModel.slotCount)")
                .satFont(.caption)
                .foregroundStyle(SATStyle.secondary)
            ForEach(model.slots) { slot in
                savedRow(slot)
            }
        }
    }

    @ViewBuilder private func savedRow(_ slot: WiFiSlot) -> some View {
        let place = "Місце \(slot.index + 1)"
        switch slot.state {
        case let .saved(ssid):
            VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
                Text(verbatim: WiFiText.ssid(ssid)).satFont(.device)
                Text(verbatim: place + (model.associatedSSID == ssid ? " · поточна мережа" : ""))
                    .satFont(.caption)
                    .foregroundStyle(SATStyle.secondary)
                HStack(spacing: SATLayout.Card.padding) {
                    smallButton("Під'єднати") { requestSaved(slot: slot.index, ssid: ssid) }
                    smallButton("Змінити пароль") { choice = .changePassword(slot: slot.index, ssid: ssid) }
                    smallButton("Видалити", foreground: SATStyle.accent) { removal = slot }
                }
                if choice == .changePassword(slot: slot.index, ssid: ssid) {
                    passwordField
                }
            }
        case .damaged:
            VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
                Text(verbatim: "\(place): запис пошкоджено")
                    .satFont(.secondary)
                    .foregroundStyle(SATStyle.warningBody)
                smallButton("Видалити", foreground: SATStyle.accent) { removal = slot }
            }
        case .empty:
            stateDetail("\(place): вільне")
        case .unknown:
            stateDetail("\(place): не прочитано")
        }
    }

    private func smallButton(_ title: String, foreground: Color = SATStyle.information,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .satFont(.smallButton)
                .foregroundStyle(canAct ? foreground : SATStyle.secondary)
        }
        .buttonStyle(.plain)
        .disabled(!canAct)
    }

    // MARK: - Found networks

    private var foundCard: some View {
        SATCard {
            Text(verbatim: "Знайдені мережі").satFont(.section)
            if model.isScanning {
                HStack(spacing: SATLayout.Card.contentSpacing) {
                    SATLoader(isActive: true)
                    stateDetail("Шукаємо мережі…")
                }
            } else {
                switch model.scanState {
                case .notStarted:
                    stateDetail("Натисніть «Знайти мережі».")
                case .failed:
                    Text(verbatim: "Не вдалося знайти мережі. Спробуйте ще раз.")
                        .satFont(.secondary)
                        .foregroundStyle(SATStyle.warningBody)
                case let .found(groups, shown, total):
                    if groups.isEmpty {
                        stateDetail("Мереж не знайдено")
                    } else {
                        ForEach(groups) { group in
                            foundRow(group)
                        }
                    }
                    if total > shown {
                        Text(verbatim: "Показано \(shown) із \(total) точок доступу")
                            .satFont(.caption)
                            .foregroundStyle(SATStyle.secondary)
                    }
                }
            }
            Button { choice = .manual } label: {
                HStack(spacing: SATLayout.Card.contentSpacing) {
                    SATRadio(isSelected: choice == .manual)
                    Text(verbatim: "Ввести назву вручну").satFont(.body)
                }
            }
            .buttonStyle(.plain)
            .disabled(!canAct)
            if choice == .manual {
                manualFields
            }
        }
    }

    @ViewBuilder private func foundRow(_ group: WiFiNetworkGroup) -> some View {
        let isEnterprise = WiFiAuth.isEnterprise(group.auth)
        let isSelected = choice == .found(group)
        let isSaved = model.savedSlot(for: group.ssid) != nil
        VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
            Button {
                // A hidden network needs its name typed in.
                choice = group.isHidden ? .manual : .found(group)
            } label: {
                HStack(spacing: SATLayout.Card.contentSpacing) {
                    SATRadio(isSelected: isSelected)
                    VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
                        Text(verbatim: group.isHidden ? "Прихована мережа" : WiFiText.ssid(group.ssid))
                            .satFont(.body)
                        Text(verbatim: details(group, isSaved: isSaved))
                            .satFont(.caption)
                            .foregroundStyle(SATStyle.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: WiFiAuth.needsPassword(group.auth) ? "lock.fill" : "lock.open")
                        .foregroundStyle(SATStyle.secondary)
                        .accessibilityLabel(Text(verbatim: WiFiAuth.needsPassword(group.auth) ? "З паролем" : "Без пароля"))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canAct || isEnterprise)
            if isEnterprise {
                Text(verbatim: "Потрібні логін і сертифікат, пристрій їх не зберігає.")
                    .satFont(.caption)
                    .foregroundStyle(SATStyle.secondary)
            }
            // A saved network does not ask for the password again.
            if isSelected && !isSaved && WiFiAuth.needsPassword(group.auth) {
                passwordField
            }
        }
    }

    /// Signal, channel, security.
    private func details(_ group: WiFiNetworkGroup, isSaved: Bool) -> String {
        var parts = ["\(group.rssi) дБм", "канал \(group.channel)", WiFiAuth.name(group.auth)]
        if group.accessPointCount > 1 { parts.append(Self.accessPoints(group.accessPointCount)) }
        if isSaved { parts.append("збережена") }
        return parts.joined(separator: " · ")
    }

    private static func accessPoints(_ count: Int) -> String {
        let lastTwo = count % 100
        let last = count % 10
        if (11...14).contains(lastTwo) { return "\(count) точок доступу" }
        switch last {
        case 1: return "\(count) точка доступу"
        case 2...4: return "\(count) точки доступу"
        default: return "\(count) точок доступу"
        }
    }

    // MARK: - Fields

    /// A plain, always visible text field (decision for the test screen).
    private var passwordField: some View {
        VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
            DevConsoleField(title: LocalizedStringKey(Self.passwordTitle)) {
                TextField(text: $password, prompt: nil) { Text(verbatim: Self.passwordTitle) }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("wifiTestPassword")
            }
            Text(verbatim: "8–63 символи латиницею або 64 HEX-цифри")
                .satFont(.caption)
                .foregroundStyle(SATStyle.secondary)
        }
    }

    private var manualFields: some View {
        VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
            DevConsoleField(title: LocalizedStringKey(Self.nameTitle)) {
                TextField(text: $manualSSID, prompt: nil) { Text(verbatim: Self.nameTitle) }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("wifiTestManualSSID")
            }
            Toggle(isOn: $manualWithoutPassword) {
                Text(verbatim: "Без пароля").satFont(.secondary)
            }
            .onChange(of: manualWithoutPassword) { _, _ in password = "" }
            if !manualWithoutPassword {
                passwordField
            }
        }
    }

    // MARK: - Bottom panel

    private var bottomPanel: some View {
        VStack(spacing: SATLayout.Panel.spacing) {
            bottomExtra
            if model.isWaiting {
                Button { Task { await model.cancel() } } label: { Text(verbatim: "Скасувати") }
                    .buttonStyle(SATSecondaryButtonStyle(foreground: SATStyle.accent))
                    .disabled(!isAvailable)
            } else {
                if choice != nil {
                    Button { requestChoice() } label: { Text(verbatim: "Під'єднати") }
                        .buttonStyle(SATPrimaryButtonStyle())
                        .disabled(!canAct || !choiceIsComplete)
                        .accessibilityIdentifier("wifiTestConnect")
                }
                Button { Task { await model.scan() } } label: { Text(verbatim: "Знайти мережі") }
                    .buttonStyle(choice == nil ? AnyButtonStyle(SATPrimaryButtonStyle()) : AnyButtonStyle(SATSecondaryButtonStyle()))
                    .disabled(!canAct)
                    .accessibilityIdentifier("wifiTestScan")
                if showsDisconnect {
                    Button { Task { await model.disconnectWiFi() } } label: { Text(verbatim: "Від'єднати від Wi-Fi") }
                        .buttonStyle(SATSecondaryButtonStyle(foreground: SATStyle.accent))
                        .disabled(!canAct)
                }
                if showsCheckStatus {
                    Button { Task { await model.checkStatus() } } label: { Text(verbatim: "Перевірити стан") }
                        .buttonStyle(SATSecondaryButtonStyle())
                        .disabled(!canAct)
                }
            }
        }
        .padding(.horizontal, SATLayout.Screen.horizontalInset)
        .padding(.vertical, SATLayout.Panel.verticalInset)
        .background(SATPanelBackground())
    }

    private var showsDisconnect: Bool {
        switch model.display {
        case .connected, .obtainingIP, .waitingForIP: true
        default: false
        }
    }

    private var showsCheckStatus: Bool {
        switch model.display {
        case .waitingForIP, .resultUnknown, .unavailable, .failed: true
        default: model.message != nil
        }
    }

    // MARK: - Connecting

    private var choiceIsComplete: Bool {
        switch choice {
        case nil:
            return false
        case let .found(group):
            guard model.savedSlot(for: group.ssid) == nil, WiFiAuth.needsPassword(group.auth) else { return true }
            return isFilledPassword
        case .manual:
            guard WiFiCredentials.isValidSSID(Data(manualSSID.utf8)) else { return false }
            return manualWithoutPassword || isFilledPassword
        case .changePassword:
            return isFilledPassword
        }
    }

    private var isFilledPassword: Bool {
        !password.isEmpty && WiFiCredentials.isValidPassword(password)
    }

    private var choiceSSID: Data? {
        switch choice {
        case let .found(group): group.ssid
        case .manual: Data(manualSSID.utf8)
        case let .changePassword(_, ssid): ssid
        case nil: nil
        }
    }

    /// Switching networks asks first.
    private func requestChoice() {
        guard let target = choiceSSID else { return }
        if let current = model.associatedSSID, current != target {
            pendingSwitch = PendingSwitch(from: WiFiText.ssid(current), to: WiFiText.ssid(target), savedSlot: nil)
        } else {
            submitChoice()
        }
    }

    private func requestSaved(slot: UInt8, ssid: Data) {
        if let current = model.associatedSSID, current != ssid {
            pendingSwitch = PendingSwitch(from: WiFiText.ssid(current), to: WiFiText.ssid(ssid), savedSlot: slot)
        } else {
            choice = nil
            Task { await model.connectSaved(slot: slot) }
        }
    }

    private func confirmSwitch(_ pending: PendingSwitch) {
        pendingSwitch = nil
        if let slot = pending.savedSlot {
            choice = nil
            Task { await model.connectSaved(slot: slot) }
        } else {
            submitChoice()
        }
    }

    /// Hands the password over once and clears it from the screen state.
    private func submitChoice() {
        guard let current = choice else { return }
        let secret = password
        password = ""
        choice = nil
        switch current {
        case let .found(group):
            let password = WiFiAuth.needsPassword(group.auth) ? secret : ""
            Task { await model.connectNew(ssid: group.ssid, password: password) }
        case .manual:
            let ssid = Data(manualSSID.utf8)
            let password = manualWithoutPassword ? "" : secret
            Task { await model.connectNew(ssid: ssid, password: password, manual: true) }
        case let .changePassword(slot, _):
            Task { await model.changePassword(slot: slot, password: secret) }
        }
    }

    private var switchTitle: String {
        guard let pendingSwitch else { return "" }
        return "Від'єднатися від \(pendingSwitch.from) і перейти на \(pendingSwitch.to)?"
    }

    private var removalTitle: String {
        guard let removal else { return "" }
        if case let .saved(ssid) = removal.state { return "Видалити мережу \(WiFiText.ssid(ssid))?" }
        return "Видалити місце \(removal.index + 1)?"
    }
}

/// «IP-налаштування»: DHCP or a static address, one policy for all networks.
/// The current address stays in the state card (`status.ip`). Unsaved input
/// is kept when the model re-reads the policy.
private struct WiFiIPCard: View {
    let model: WiFiTestModel
    let canAct: Bool

    @State private var mode: WiFiIPMode = .dhcp
    @State private var fields = Fields()
    /// The policy the input was filled from.
    @State private var base: WiFiIPConfig?

    struct Fields: Equatable {
        var ip = "", netmask = "", gateway = "", dns = ""

        init() {}

        init(_ config: WiFiIPConfig) {
            ip = WiFiText.ip(config.ip)
            netmask = WiFiText.ip(config.netmask)
            gateway = WiFiText.ip(config.gateway)
            dns = WiFiText.ip(config.dns)
        }
    }

    var body: some View {
        SATCard {
            Text(verbatim: "IP-налаштування").satFont(.section)
            Text(verbatim: "Одне налаштування для всіх мереж.")
                .satFont(.caption)
                .foregroundStyle(SATStyle.secondary)
            switch model.ipConfig {
            case .unknown:
                detail("Не прочитано")
            case let .failed(reason):
                warning("IP-налаштування не прочитано. \(reason)")
            case .loaded:
                editor
            }
            if let state = model.ipStorageState {
                warning("Error wifi/3: \(WiFiErrorState.name(state)). Налаштування могли повернутися до DHCP через пошкоджені дані.")
            }
            if let message = model.ipMessage { warning(message) }
            if let note = model.ipNote { detail(note) }
        }
        .accessibilityIdentifier("wifiTestIPCard")
        .onAppear { seed() }
        .onChange(of: model.ipConfig) { _, _ in seed() }
    }

    @ViewBuilder private var editor: some View {
        Picker(selection: $mode) {
            Text(verbatim: "DHCP").tag(WiFiIPMode.dhcp)
            Text(verbatim: "Статична адреса").tag(WiFiIPMode.staticIP)
        } label: {
            Text(verbatim: "Режим IP")
        }
        .pickerStyle(.segmented)
        .disabled(!canAct)
        if mode == .staticIP {
            field("IP-адреса", text: $fields.ip, problem: problems[.ip])
            field("Маска", text: $fields.netmask, problem: problems[.netmask])
            field("Шлюз", text: $fields.gateway, problem: problems[.gateway])
            field("DNS", text: $fields.dns, problem: problems[.dns])
        } else if draft != nil, !problems.isEmpty {
            warning("Збережені статичні поля неправильні: " + problems.values.sorted().joined(separator: " "))
        }
        Button { save() } label: { Text(verbatim: "Зберегти IP") }
            .buttonStyle(SATSecondaryButtonStyle())
            .disabled(!canSave)
            .accessibilityIdentifier("wifiTestSaveIP")
    }

    private func field(_ title: String, text: Binding<String>, problem: String?) -> some View {
        VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
            DevConsoleField(title: LocalizedStringKey(title)) {
                TextField(text: text, prompt: nil) { Text(verbatim: title) }
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .disabled(!canAct)
            if let problem {
                Text(verbatim: problem)
                    .satFont(.caption)
                    .foregroundStyle(SATStyle.warningBody)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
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

    private var loaded: WiFiIPConfig? {
        if case let .loaded(config) = model.ipConfig { config } else { nil }
    }

    /// DHCP sends the saved static fields exactly as read; static sends the input.
    private var draft: WiFiIPConfig? {
        switch mode {
        case .dhcp:
            guard var config = base else { return nil }
            config.mode = .dhcp
            return config
        case .staticIP:
            guard let ip = WiFiText.parseIP(fields.ip), let netmask = WiFiText.parseIP(fields.netmask),
                  let gateway = WiFiText.parseIP(fields.gateway), let dns = WiFiText.parseIP(fields.dns) else { return nil }
            return WiFiIPConfig(mode: .staticIP, ip: ip, netmask: netmask, gateway: gateway, dns: dns)
        }
    }

    private var problems: [WiFiIPValidation.Field: String] {
        guard mode == .staticIP else { return draft.map(WiFiIPValidation.problems) ?? [:] }
        let format = "Чотири числа від 0 до 255 через крапку."
        var result: [WiFiIPValidation.Field: String] = [:]
        if WiFiText.parseIP(fields.ip) == nil { result[.ip] = format }
        if WiFiText.parseIP(fields.netmask) == nil { result[.netmask] = format }
        if WiFiText.parseIP(fields.gateway) == nil { result[.gateway] = format }
        if WiFiText.parseIP(fields.dns) == nil { result[.dns] = format }
        if result.isEmpty, let draft { result = WiFiIPValidation.problems(draft) }
        return result
    }

    /// Changed and valid; after apply_failed the same set may be saved again.
    private var canSave: Bool {
        guard canAct, let draft, problems.isEmpty else { return false }
        return draft != loaded || draft == model.ipRetryConfig
    }

    private var isEdited: Bool {
        guard let base else { return false }
        return mode != base.mode || fields != Fields(base)
    }

    private func seed() {
        guard let config = loaded else { return }
        guard base == nil || !isEdited || draft == config else { return }
        base = config
        mode = config.mode
        fields = Fields(config)
    }

    private func save() {
        guard let draft else { return }
        Task { await model.saveIPConfig(draft) }
    }
}

/// Lets the scan button switch between primary and secondary style.
private struct AnyButtonStyle: ButtonStyle {
    private let make: (Configuration) -> AnyView

    init<S: ButtonStyle>(_ style: S) {
        make = { AnyView(style.makeBody(configuration: $0)) }
    }

    func makeBody(configuration: Configuration) -> some View {
        make(configuration)
    }
}
#endif
