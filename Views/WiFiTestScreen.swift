#if DEBUG
import SwiftUI

// SC-003 test screen: device Wi-Fi on the simulator. DEBUG only. Test strings
// use `Text(verbatim:)` so they stay out of the translation catalog.
// The password lives only in this screen's @State and is cleared right after
// it is handed over, when another network is chosen and when leaving.

struct WiFiTestScreen: View {
    let coordinator: Coordinator
    let device: DiscoveredDevice?
    private let simulator: SC003WiFiSimulator
    @State private var model: WiFiTestModel
    @State private var preset: SC003Preset
    @State private var choice: Choice?
    @State private var password = ""
    @State private var showsPassword = false
    @State private var manualSSID = ""
    @State private var manualWithoutPassword = false
    @State private var pendingSwitch: PendingSwitch?
    @State private var removal: WiFiSlot?

    private static let title = "Wi-Fi (тест)"
    private static let passwordTitle = "Пароль"
    private static let nameTitle = "Назва мережі"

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

    init(coordinator: Coordinator, device: DiscoveredDevice?) {
        self.coordinator = coordinator
        self.device = device
        let simulator = coordinator.wifiSimulator(for: device)
        self.simulator = simulator
        _model = State(initialValue: WiFiTestModel(control: simulator))
        _preset = State(initialValue: simulator.preset)
    }

    private var bluetoothReady: Bool {
        guard let device else { return true }
        return coordinator.bluetoothManager.phase(on: device.peripheral) == .ready
    }

    private var canAct: Bool { model.canAct && bluetoothReady }

    var body: some View {
        SATSettingsPage(topSpacing: SATLayout.Settings.pageTopInset) {
            VStack(alignment: .leading, spacing: SATLayout.Screen.cardSpacing) {
                debugCard
                if let device {
                    SATConnectionCard(bluetoothManager: coordinator.bluetoothManager, device: device)
                }
                stateCard
                savedCard
                foundCard
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .modifier(SATNavigationTitle(title: LocalizedStringKey(Self.title)))
        .safeAreaInset(edge: .bottom) { bottomPanel }
        .onAppear {
            if bluetoothReady { Task { await model.activate() } }
        }
        .onDisappear {
            clearPassword()
            model.deactivate()
        }
        .onChange(of: bluetoothReady) { _, ready in
            // Losing Bluetooth stops polling, not the device action; re-read on return.
            if ready {
                Task { await model.activate() }
            } else {
                model.deactivate()
            }
        }
        .onChange(of: choice) { _, _ in clearPassword() }
        .onChange(of: preset) { _, newPreset in
            simulator.reset(to: newPreset)
            choice = nil
            Task { await model.restart() }
        }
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

    // MARK: - Cards

    private var debugCard: some View {
        SATCard {
            HStack(alignment: .top, spacing: SATLayout.Card.contentSpacing) {
                Text(verbatim: "Тестовий режим. Мережі й відповіді несправжні, пристрій SAT команд не отримує.")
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
            .disabled(!model.canAct)
            .accessibilityIdentifier("wifiTestPreset")
        }
    }

    private var stateCard: some View {
        VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
            if device != nil && !bluetoothReady {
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
        .accessibilityElement(children: .combine)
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
            stateTitle("Читаємо стан Wi-Fi…", loading: true)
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
                Button { choice = .changePassword(slot: slot, ssid: failure.ssid) } label: {
                    Text(verbatim: "Змінити пароль").satFont(.smallButton)
                }
                .disabled(!canAct)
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
                    passwordFields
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
            Text(verbatim: "\(place): вільне")
                .satFont(.secondary)
                .foregroundStyle(SATStyle.secondary)
        case .unknown:
            Text(verbatim: "\(place): не прочитано")
                .satFont(.secondary)
                .foregroundStyle(SATStyle.secondary)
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

    private var foundCard: some View {
        SATCard {
            Text(verbatim: "Знайдені мережі").satFont(.section)
            if model.isScanning {
                HStack(spacing: SATLayout.Card.contentSpacing) {
                    SATLoader(isActive: true)
                    stateDetail("Шукаємо мережі…")
                }
            }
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
                passwordFields
            }
        }
    }

    private func details(_ group: WiFiNetworkGroup, isSaved: Bool) -> String {
        var parts = ["\(group.rssi) дБм", WiFiAuth.name(group.auth)]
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

    private var passwordFields: some View {
        VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
            DevConsoleField(title: LocalizedStringKey(Self.passwordTitle)) {
                Group {
                    if showsPassword {
                        TextField(text: $password, prompt: nil) { Text(verbatim: Self.passwordTitle) }
                    } else {
                        SecureField(text: $password, prompt: nil) { Text(verbatim: Self.passwordTitle) }
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("wifiTestPassword")
            }
            Toggle(isOn: $showsPassword) {
                Text(verbatim: "Показати пароль").satFont(.secondary)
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
            .onChange(of: manualWithoutPassword) { _, _ in clearPassword() }
            if !manualWithoutPassword {
                passwordFields
            }
        }
    }

    // MARK: - Bottom panel

    private var bottomPanel: some View {
        VStack(spacing: SATLayout.Panel.spacing) {
            if model.isWaiting {
                Button { Task { await model.cancel() } } label: { Text(verbatim: "Скасувати") }
                    .buttonStyle(SATSecondaryButtonStyle(foreground: SATStyle.accent))
                    .disabled(!bluetoothReady)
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
        default: false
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
        clearPassword()
        choice = nil
        switch current {
        case let .found(group):
            let password = WiFiAuth.needsPassword(group.auth) ? secret : ""
            Task { await model.connectNew(ssid: group.ssid, password: password) }
        case .manual:
            let ssid = Data(manualSSID.utf8)
            let password = manualWithoutPassword ? "" : secret
            Task { await model.connectNew(ssid: ssid, password: password) }
        case let .changePassword(slot, _):
            Task { await model.changePassword(slot: slot, password: secret) }
        }
    }

    private func clearPassword() {
        password = ""
        showsPassword = false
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
