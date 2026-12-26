#if DEBUG
import SwiftUI

enum DebugStrings {
    static let console = "Консоль розробника"
    static let wifiTest = "Wi-Fi (тест)"
    static let deviceTime = "Час (тест)"
    static let protocolLog = "Журнал обміну"
    static let enterToken = "Введіть токен"
    static let wifiUnavailable = "Wi-Fi недоступна"
}

struct DevConsoleScreen: View {
    @Bindable var model: DevConsoleModel
    @State private var selectedTab = DevConsoleTab.connection
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        SATSettingsPage(topSpacing: SATLayout.DevConsole.pageTopInset) {
            VStack(alignment: .leading, spacing: SATLayout.Screen.cardSpacing) {
                headerLayout {
                    Text(verbatim: "Керування зі стенда через LAN")
                        .satFont(.body)
                        .foregroundStyle(SATStyle.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: SATLayout.DevConsole.headerSpacing) }
                    Text(verbatim: "DEBUG")
                        .satFont(.status)
                        .foregroundStyle(SATStyle.ink)
                        .padding(.horizontal, SATLayout.DevConsole.badgePadding.width)
                        .padding(.vertical, SATLayout.DevConsole.badgePadding.height)
                        .background(SATStyle.control, in: RoundedRectangle(cornerRadius: SATLayout.Radius.segment))
                }
                .frame(minHeight: SATLayout.DevConsole.headerMinHeight)
                status
                DevConsoleTabBar(selection: $selectedTab)
                switch selectedTab {
                case .connection: DevConsoleConnectionForm(model: model)
                case .journal: DevConsoleJournal(entries: model.journal)
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .modifier(SATNavigationTitle(verbatimTitle: DebugStrings.console))
        .task { model.refreshAddress() }
    }

    private var headerLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: SATLayout.DevConsole.headerSpacing))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 0))
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: SATLayout.DevConsole.statusSpacing) {
            Label {
                Text(verbatim: model.stateTitle)
                    .satFont(.button)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: model.state == .connected ? "checkmark.circle.fill" : "network")
                    .resizable()
                    .scaledToFit()
                    .frame(width: SATLayout.DevConsole.statusIcon, height: SATLayout.DevConsole.statusIcon)
            }
            .labelStyle(DevConsoleStatusLabelStyle())
            .accessibilityIdentifier("devConsoleStatus")
            .foregroundStyle(model.state == .connected ? SATStyle.information : model.networkError != nil ? SATStyle.warningTitle : SATStyle.ink)
            if let peer = model.peerAddress {
                Text(verbatim: "Комп’ютер: \(peer)")
                    .font(.subheadline.monospaced())
                    .textSelection(.enabled)
            }
            if let error = model.networkError {
                Text(verbatim: error).satFont(.caption).foregroundStyle(SATStyle.warningBody)
            }
        }
        .padding(.horizontal, SATLayout.DevConsole.statusPadding.width)
        .padding(.vertical, SATLayout.DevConsole.statusPadding.height)
        .frame(maxWidth: .infinity, minHeight: SATLayout.DevConsole.statusMinHeight, alignment: .leading)
        .satWarningSurface(isWarning: model.networkError != nil,
                           normal: model.state == .connected ? SATStyle.connected : SATStyle.card)
    }
}

/// Icon and title side by side, vertically centred.
private struct DevConsoleStatusLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: SATLayout.DevConsole.statusIconSpacing) {
            configuration.icon.accessibilityHidden(true)
            configuration.title
        }
    }
}

private enum DevConsoleTab: CaseIterable, Hashable {
    case connection, journal

    var title: String {
        switch self {
        case .connection: "Підключення"
        case .journal: "Події сеансу"
        }
    }

    var identifier: String {
        switch self {
        case .connection: "devConsoleTab-connection"
        case .journal: "devConsoleTab-journal"
        }
    }
}

/// Custom two-segment control: the native segmented Picker cannot match the
/// design. Each segment is a button with the selected trait for VoiceOver.
private struct DevConsoleTabBar: View {
    @Binding var selection: DevConsoleTab
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Accessibility text sizes stack the segments so words never break.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 0))
            : AnyLayout(HStackLayout(spacing: 0))
        layout {
            ForEach(DevConsoleTab.allCases, id: \.self) { tab in
                let isSelected = selection == tab
                Button { selection = tab } label: {
                    Text(verbatim: tab.title)
                        .satFont(.smallButton)
                        .foregroundStyle(SATStyle.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, SATLayout.DevConsole.tabPadding.width)
                        .padding(.vertical, SATLayout.DevConsole.tabPadding.height)
                        .frame(maxWidth: .infinity, minHeight: SATLayout.DevConsole.tabMinHeight)
                        .background(isSelected ? SATStyle.selected : .clear,
                                    in: RoundedRectangle(cornerRadius: SATLayout.Radius.segment))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier(tab.identifier)
            }
        }
        .padding(SATLayout.DevConsole.tabTrackPadding)
        .background(SATStyle.control, in: RoundedRectangle(cornerRadius: SATLayout.Radius.segmentedTrack))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Розділ консолі"))
    }
}

private struct DevConsoleConnectionForm: View {
    @Bindable var model: DevConsoleModel
    private enum Field { case port, token }
    @FocusState private var focusedField: Field?

    var body: some View {
        VStack(alignment: .leading, spacing: SATLayout.Screen.cardSpacing) {
            addressCard
            DevConsoleField(title: "Порт") {
                TextField(text: $model.portText, prompt: Text(verbatim: "8765").foregroundStyle(SATStyle.secondary)) {
                    Text(verbatim: "Порт")
                }
                    .focused($focusedField, equals: .port)
                    .keyboardType(.numberPad)
                    .accessibilityIdentifier("devConsolePort")
                    .disabled(model.enabled)
            }
            DevConsoleField(title: "Токен сеансу") {
                SecureField(text: $model.token, prompt: Text(verbatim: DebugStrings.enterToken).foregroundStyle(SATStyle.secondary)) {
                    Text(verbatim: DebugStrings.enterToken)
                }
                    .focused($focusedField, equals: .token)
                    .submitLabel(.done)
                    .onSubmit { focusedField = nil }
                    .keyboardType(.asciiCapable)
                    .textContentType(.oneTimeCode)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("devConsoleToken")
                    .disabled(model.enabled)
            }
            Toggle(isOn: $model.keepAwake) {
                Text(verbatim: "Не гасити екран, поки DEV Console увімкнена")
                    .satFont(.body)
                    .foregroundStyle(SATStyle.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .tint(SATStyle.information)
            if let error = model.validationError {
                Text(verbatim: error).foregroundStyle(SATStyle.accent).satFont(.caption)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "ПК підключається до IP і порту цього iPhone. Залишайте застосунок відкритим; можна переходити між його екранами.")
                // Empty line between the two paragraphs.
                Text(verbatim: " ").accessibilityHidden(true)
                Text(verbatim: "Використовуйте лише довірену локальну мережу. TCP-трафік не зашифрований.")
            }
            .satFont(.secondary)
            .foregroundStyle(SATStyle.secondary)
            .fixedSize(horizontal: false, vertical: true)
            Button {
                focusedField = nil
                if model.enabled { model.disable() } else { model.enable() }
            } label: {
                Text(verbatim: model.enabled ? "Вимкнути DEV Console" : "Увімкнути DEV Console")
                    .satFont(.button)
                    .foregroundStyle(SATStyle.fixedWhite)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, SATLayout.Button.horizontalPadding)
                    .padding(.vertical, SATLayout.Button.verticalPadding)
                    .frame(maxWidth: .infinity, minHeight: SATLayout.Button.minHeight)
                    .background(SATStyle.accent, in: RoundedRectangle(cornerRadius: SATLayout.Radius.control))
                    .contentShape(RoundedRectangle(cornerRadius: SATLayout.Radius.control))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("devConsoleToggle")
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button { focusedField = nil } label: { Text(verbatim: "Готово") }
            }
        }
    }

    private var addressCard: some View {
        // Label box at the top; the address row (minimum tap height) is
        // centred 58 pt from the top of the card (Figma).
        VStack(alignment: .leading, spacing: SATLayout.DevConsole.addressSpacing) {
            Text(verbatim: "IP iPhone")
                .satFont(.secondary)
                .foregroundStyle(SATStyle.secondary)
            HStack(spacing: SATLayout.DevConsole.addressRowSpacing) {
                Text(verbatim: model.address ?? DebugStrings.wifiUnavailable)
                    .satFont(.metricGrid)
                    .foregroundStyle(SATStyle.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Spacer(minLength: 0)
                if let address = model.address {
                    Button { UIPasteboard.general.string = address } label: {
                        Image(systemName: "doc.on.doc")
                            .resizable()
                            .scaledToFit()
                            .frame(width: SATLayout.DevConsole.copyIcon, height: SATLayout.DevConsole.copyIcon)
                            .foregroundStyle(SATStyle.ink)
                            .frame(width: SATLayout.Size.minTapTarget, height: SATLayout.Size.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: "Копіювати"))
                }
            }
            .frame(minHeight: SATLayout.Size.minTapTarget)
        }
        .padding(SATLayout.DevConsole.addressPadding)
        .frame(maxWidth: .infinity, minHeight: SATLayout.DevConsole.addressMinHeight, alignment: .topLeading)
        .satCardSurface()
    }
}

/// Label above a Surface field of minimum tap height with a hairline Divider border.
struct DevConsoleField<Field: View>: View {
    let title: String
    @ViewBuilder let field: Field

    var body: some View {
        VStack(alignment: .leading, spacing: SATLayout.DevConsole.fieldLabelSpacing) {
            Text(verbatim: title)
                .satFont(.secondary)
                .foregroundStyle(SATStyle.ink)
            field
                .satFont(.body)
                .foregroundStyle(SATStyle.ink)
                .padding(.horizontal, SATLayout.DevConsole.fieldHorizontalPadding)
                .frame(maxWidth: .infinity, minHeight: SATLayout.Size.minTapTarget, alignment: .leading)
                .background(SATStyle.surface, in: RoundedRectangle(cornerRadius: SATLayout.Radius.control))
                .overlay(RoundedRectangle(cornerRadius: SATLayout.Radius.control)
                    .strokeBorder(SATStyle.border, lineWidth: SATLayout.Size.hairline))
        }
    }
}

private struct DevConsoleJournal: View {
    let entries: [DevJournalEntry]

    var body: some View {
        LazyVStack(alignment: .leading, spacing: SATLayout.Screen.cardSpacing) {
            if entries.isEmpty {
                Text(verbatim: "Події з’являться після ввімкнення консолі.")
                    .foregroundStyle(SATStyle.secondary)
            }
            ForEach(entries.reversed()) { entry in
                VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
                    Text(entry.date, style: .time)
                        .font(.caption2)
                        .foregroundStyle(SATStyle.secondary)
                    Text(verbatim: entry.text).font(.footnote.monospaced())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Divider().overlay(SATStyle.border)
            }
            Text(verbatim: "Останні 200 подій. Повний JSONL-журнал зберігається на комп’ютері.")
                .satFont(.caption)
                .foregroundStyle(SATStyle.secondary)
        }
    }
}

#Preview("Dev console — світла") {
    NavigationStack { DevConsoleScreen(model: Coordinator().devConsole) }
        .preferredColorScheme(.light)
}

#Preview("Dev console — темна") {
    NavigationStack { DevConsoleScreen(model: Coordinator().devConsole) }
        .preferredColorScheme(.dark)
}
#endif
