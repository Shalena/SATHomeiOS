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
        SATSettingsPage(topSpacing: 26) {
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
                SATSettingsRow(title: "Консоль розробника", symbol: "terminal") {
                    coordinator.path.append(.devConsole)
                }
                .accessibilityIdentifier("openDevConsole")
                #endif
            }
            .background(SATStyle.surface, in: RoundedRectangle(cornerRadius: 17))
        }
        .modifier(SATNavigationTitle(title: "Налаштування"))
    }
}

struct SATThemeScreen: View {
    @AppStorage("appearanceMode") private var rawMode = SATAppearanceMode.system.rawValue

    var body: some View {
        SATSettingsPage(topSpacing: 26) {
            VStack(spacing: 14) {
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
enum SATAppLanguage: String, CaseIterable, Identifiable {
    case uk, ru, en
    var id: String { rawValue }

    var nativeName: String {
        switch self {
        case .uk: "Українська"
        case .ru: "Русский"
        case .en: "English"
        }
    }

    private static let overrideKey = "AppleLanguages"

    /// The language the app will use: the stored override (or the system
    /// preference list) resolved against the supported localizations.
    static func current(defaults: UserDefaults = .standard) -> Self {
        let preferences = defaults.stringArray(forKey: overrideKey) ?? Locale.preferredLanguages
        let supported = allCases.map(\.rawValue)
        let resolved = Bundle.preferredLocalizations(from: supported, forPreferences: preferences).first
        return resolved.flatMap(Self.init(rawValue:)) ?? .uk
    }

    func select(defaults: UserDefaults = .standard) {
        defaults.set([rawValue], forKey: Self.overrideKey)
    }
}

struct SATLanguageScreen: View {
    @State private var selected = SATAppLanguage.current()
    @State private var showsRestartNotice = false

    var body: some View {
        SATSettingsPage(topSpacing: 26) {
            VStack(spacing: 14) {
                ForEach(SATAppLanguage.allCases) { language in
                    SATChoiceCard(title: Text(verbatim: language.nativeName),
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
        SATSettingsPage(topSpacing: 26) {
            VStack(spacing: 14) {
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

/// Full-screen Background with scrollable content, 12 pt side insets.
struct SATSettingsPage<Content: View>: View {
    let topSpacing: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 12)
                .padding(.top, topSpacing)
                .padding(.bottom, 24)
        }
        .background(SATStyle.background.ignoresSafeArea())
    }
}

private struct SATSettingsRow: View {
    let title: LocalizedStringKey
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Image(systemName: symbol)
                    .font(.system(size: 21, weight: .regular))
                    .frame(width: 26, height: 26)
                    .padding(.leading, 17)
                    .padding(.trailing, 15) // text starts 58 pt from the card edge
                    .accessibilityHidden(true)
                Text(title)
                    .satFont(.body)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 16)
            }
            .foregroundStyle(SATStyle.ink)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 74)
            .contentShape(Rectangle())
        }
        .buttonStyle(SATPressableRowStyle())
    }
}

private struct SATSettingsRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(SATStyle.border)
            .frame(height: 1)
            .padding(.leading, 58)
            .padding(.trailing, 16)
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
            HStack(spacing: 12) {
                title
                    .satFont(.body)
                    .foregroundStyle(SATStyle.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if isSelected {
                    Text(verbatim: "✓")
                        .satFont(.section)
                        .foregroundStyle(SATStyle.accent)
                        .accessibilityHidden(true)
                }
            }
            .padding(.leading, 20)
            .padding(.trailing, 23)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(SATStyle.surface, in: RoundedRectangle(cornerRadius: 17))
            .contentShape(RoundedRectangle(cornerRadius: 17))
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
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .satFont(.secondary)
                .foregroundStyle(SATStyle.secondary)
            Text(verbatim: value)
                .satFont(.body)
                .foregroundStyle(SATStyle.ink)
                .textSelection(.enabled)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 18)
        .padding(.trailing, 16)
        .padding(.top, 10)
        .padding(.bottom, 15)
        .frame(maxWidth: .infinity, minHeight: 66, alignment: .topLeading)
        .background(SATStyle.surface, in: RoundedRectangle(cornerRadius: 17))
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
