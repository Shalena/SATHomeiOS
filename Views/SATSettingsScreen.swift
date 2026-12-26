import SwiftUI

enum SATAppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    static func resolve(_ rawValue: String) -> Self { Self(rawValue: rawValue) ?? .system }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .system: "Системна"
        case .light: "Світла"
        case .dark: "Темна"
        }
    }
}

struct SATSettingsScreen: View {
    let coordinator: Coordinator

    var body: some View {
        SATSettingsPage(topSpacing: SATLayout.Settings.pageTopInset) {
            // One shared card; rows are separated by inset dividers and the
            // last row has none.
            VStack(spacing: 0) {
                SATSettingsRow(title: "Тема оформлення", symbol: "circle.lefthalf.filled") {
                    coordinator.path.append(.theme)
                }
                SATSettingsRowDivider()
                SATSettingsRow(title: "Мова застосунку", symbol: "globe") {
                    coordinator.path.append(.language)
                }
                SATSettingsRowDivider()
                SATSettingsRow(title: "Про застосунок", symbol: "info.circle") {
                    coordinator.path.append(.about)
                }
                #if DEBUG
                SATSettingsRowDivider()
                SATSettingsRow(verbatimTitle: DebugStrings.console, symbol: "terminal") {
                    coordinator.path.append(.devConsole)
                }
                .accessibilityIdentifier("openDevConsole")
                SATSettingsRowDivider()
                SATSettingsRow(verbatimTitle: DebugStrings.wifiTest, symbol: "wifi") {
                    coordinator.path.append(.wifiTest(nil))
                }
                .accessibilityIdentifier("openWiFiTest")
                #endif
            }
            .background(SATStyle.surface, in: RoundedRectangle(cornerRadius: SATLayout.Radius.card))
        }
        .modifier(SATNavigationTitle(title: "Налаштування"))
    }
}

struct SATThemeScreen: View {
    @AppStorage("appearanceMode") private var rawMode = SATAppearanceMode.system.rawValue

    var body: some View {
        SATSettingsPage(topSpacing: SATLayout.Settings.pageTopInset) {
            VStack(spacing: SATLayout.Screen.cardSpacing) {
                ForEach(SATAppearanceMode.allCases) { mode in
                    SATChoiceCard(title: Text(mode.title),
                                  isSelected: SATAppearanceMode.resolve(rawMode) == mode) {
                        rawMode = mode.rawValue
                    }
                    .accessibilityIdentifier("appearanceMode-\(mode.rawValue)")
                }
            }
        }
        .modifier(SATNavigationTitle(title: "Тема оформлення"))
    }
}

/// In-app language choice. Each name is written in its own language and is
/// never translated. The choice is stored as the app's `AppleLanguages`
/// override, which iOS applies to the bundle on the next launch.
///
/// `.system` (the default) stores nothing, so iOS picks the first of uk/ru/en
/// from the iPhone's language list; with no match it falls back to the
/// development region, which Info.plist sets to `uk`.
enum SATAppLanguage: String, CaseIterable, Identifiable {
    case system, uk, ru, en
    var id: String { rawValue }

    var title: Text {
        switch self {
        // Separate key from the theme's «Системна»: the Russian form differs
        // («Системный» язык vs «Системная» тема).
        case .system: Text(String(localized: "appLanguage.system", defaultValue: "System",
                                  comment: "App Language option that follows the iPhone language."))
        case .uk: Text(verbatim: "Українська")
        case .ru: Text(verbatim: "Русский")
        case .en: Text(verbatim: "English")
        }
    }

    private static let overrideKey = "AppleLanguages"

    /// The stored choice. Only a manual choice is written to the app's own
    /// defaults domain; the standard search list also contains the iPhone's
    /// global `AppleLanguages`, so the app domain is read directly.
    static func current(defaults: UserDefaults = .standard,
                        domain: String? = Bundle.main.bundleIdentifier) -> Self {
        guard let domain,
              let stored = defaults.persistentDomain(forName: domain)?[overrideKey] as? [String],
              let first = stored.first,
              let code = Locale.Language(identifier: first).languageCode?.identifier,
              let language = Self(rawValue: code), language != .system
        else { return .system }
        return language
    }

    func select(defaults: UserDefaults = .standard) {
        if self == .system {
            // Removing the app-level override makes iOS use the iPhone list again.
            defaults.removeObject(forKey: Self.overrideKey)
        } else {
            defaults.set([rawValue], forKey: Self.overrideKey)
        }
    }
}

struct SATLanguageScreen: View {
    @State private var selected = SATAppLanguage.current()
    @State private var showsRestartNotice = false

    var body: some View {
        SATSettingsPage(topSpacing: SATLayout.Settings.pageTopInset) {
            VStack(spacing: SATLayout.Screen.cardSpacing) {
                ForEach(SATAppLanguage.allCases) { language in
                    SATChoiceCard(title: language.title,
                                  isSelected: selected == language) {
                        guard language != selected else { return }
                        language.select()
                        selected = language
                        showsRestartNotice = true
                    }
                    .accessibilityIdentifier("appLanguage-\(language.rawValue)")
                }
            }
        }
        .modifier(SATNavigationTitle(title: "Мова застосунку"))
        .alert("Мова зміниться після перезапуску застосунку.", isPresented: $showsRestartNotice) {
            Button("Гаразд", role: .cancel) {}
        }
    }
}

struct SATAboutScreen: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }
    private var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
    }

    var body: some View {
        SATSettingsPage(topSpacing: SATLayout.Settings.pageTopInset) {
            VStack(spacing: SATLayout.Screen.cardSpacing) {
                SATInfoCard(title: "Назва застосунку", value: "SAT Home")
                SATInfoCard(title: "Версія", value: version)
                SATInfoCard(title: "Номер збірки", value: build)
                // No approved manufacturer or support data yet.
                SATInfoCard(title: "Виробник", value: "—")
                SATInfoCard(title: "Контакти підтримки", value: "—")
            }
        }
        .modifier(SATNavigationTitle(title: "Про застосунок"))
    }
}

// MARK: - Settings building blocks

/// Full-screen Background with scrollable content and standard screen insets.
struct SATSettingsPage<Content: View>: View {
    let topSpacing: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity)
                .padding(.horizontal, SATLayout.Screen.horizontalInset)
                .padding(.top, topSpacing)
                .padding(.bottom, SATLayout.Screen.bottomInset)
        }
        .background(SATScreenBackground())
    }
}

private struct SATSettingsRow: View {
    let title: Text
    let symbol: String
    let action: () -> Void

    init(title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) {
        self.title = Text(title)
        self.symbol = symbol
        self.action = action
    }

    #if DEBUG
    init(verbatimTitle: String, symbol: String, action: @escaping () -> Void) {
        title = Text(verbatim: verbatimTitle)
        self.symbol = symbol
        self.action = action
    }
    #endif

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Image(systemName: symbol)
                    .font(.system(size: SATLayout.Settings.rowGlyph, weight: .regular))
                    .frame(width: SATLayout.Settings.rowIconFrame, height: SATLayout.Settings.rowIconFrame)
                    .padding(.leading, SATLayout.Settings.rowIconLeading)
                    .padding(.trailing, SATLayout.Settings.rowIconTrailing)
                    .accessibilityHidden(true)
                title
                    .satFont(.body)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: SATLayout.Settings.rowMinTrailing)
            }
            .foregroundStyle(SATStyle.ink)
            .padding(.vertical, SATLayout.Settings.rowVerticalPadding)
            .frame(maxWidth: .infinity, minHeight: SATLayout.Settings.rowMinHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(SATPressableRowStyle())
    }
}

private struct SATSettingsRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(SATStyle.border)
            .frame(height: SATLayout.Size.hairline)
            .padding(.leading, SATLayout.Settings.rowTextInset)
            .padding(.trailing, SATLayout.Settings.dividerTrailing)
            .accessibilityHidden(true)
    }
}

/// Selectable card used by Appearance and App Language.
struct SATChoiceCard: View {
    let title: Text
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: SATLayout.Settings.choiceSpacing) {
                title
                    .satFont(.body)
                    .foregroundStyle(SATStyle.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                SATRadio(isSelected: isSelected)
            }
            .padding(.horizontal, SATLayout.Settings.choiceHorizontalPadding)
            .padding(.vertical, SATLayout.Settings.choiceVerticalPadding)
            .frame(maxWidth: .infinity, minHeight: SATLayout.Settings.choiceMinHeight)
            .background(SATStyle.surface, in: RoundedRectangle(cornerRadius: SATLayout.Radius.card))
            .contentShape(RoundedRectangle(cornerRadius: SATLayout.Radius.card))
        }
        .buttonStyle(SATPressableRowStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SATInfoCard: View {
    let title: LocalizedStringKey
    let value: String

    var body: some View {
        // Figma: label box at 9 pt, value box at 32 pt; native text has no
        // extra half-leading on a single line, so the insets are adjusted.
        VStack(alignment: .leading, spacing: SATLayout.Settings.infoSpacing) {
            Text(title)
                .satFont(.secondary)
                .foregroundStyle(SATStyle.secondary)
            Text(verbatim: value)
                .satFont(.body)
                .foregroundStyle(SATStyle.ink)
                .textSelection(.enabled)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(SATLayout.Settings.infoPadding)
        .frame(maxWidth: .infinity, minHeight: SATLayout.Settings.infoMinHeight, alignment: .topLeading)
        .background(SATStyle.surface, in: RoundedRectangle(cornerRadius: SATLayout.Radius.card))
        .accessibilityElement(children: .combine)
    }
}

private struct SATPressableRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: - Previews

#Preview("Налаштування — світла") {
    NavigationStack { SATSettingsScreen(coordinator: Coordinator()) }
        .preferredColorScheme(.light)
}

#Preview("Налаштування — темна") {
    NavigationStack { SATSettingsScreen(coordinator: Coordinator()) }
        .preferredColorScheme(.dark)
}

#Preview("Тема оформлення — світла") {
    NavigationStack { SATThemeScreen() }.preferredColorScheme(.light)
}

#Preview("Тема оформлення — темна") {
    NavigationStack { SATThemeScreen() }.preferredColorScheme(.dark)
}

#Preview("Мова застосунку — світла") {
    NavigationStack { SATLanguageScreen() }.preferredColorScheme(.light)
}

#Preview("Мова застосунку — темна") {
    NavigationStack { SATLanguageScreen() }.preferredColorScheme(.dark)
}

#Preview("Про застосунок — світла") {
    NavigationStack { SATAboutScreen() }.preferredColorScheme(.light)
}

#Preview("Про застосунок — темна") {
    NavigationStack { SATAboutScreen() }.preferredColorScheme(.dark)
}
