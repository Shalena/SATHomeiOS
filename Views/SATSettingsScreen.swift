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
    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            Button { coordinator.path.append(.theme) } label: {
                SATSettingsLabel(title: "Тема оформлення", symbol: "circle.lefthalf.filled")
            }.satSettingsRow()
            Button(action: openApplicationSettings) {
                SATSettingsLabel(title: "Bluetooth", symbol: nil)
            }.satSettingsRow()
            Button(action: openApplicationSettings) {
                SATSettingsLabel(title: "Мова застосунку", symbol: "globe")
            }.satSettingsRow()
            Button { coordinator.path.append(.about) } label: {
                SATSettingsLabel(title: "Про застосунок", symbol: "info.circle")
            }.satSettingsRow()
            #if DEBUG
            Button { coordinator.path.append(.devConsole) } label: {
                SATSettingsLabel(verbatim: "Dev Console", symbol: "terminal")
            }
            .accessibilityIdentifier("openDevConsole")
            .satSettingsRow()
            #endif
        }
        .satFont(.body)
        .foregroundStyle(SATStyle.ink)
        .listRowBackground(SATStyle.surface)
        .scrollContentBackground(.hidden)
        .background(SATStyle.background)
        .modifier(SATNavigationTitle(title: "Налаштування"))
    }

    private func openApplicationSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }
}

private struct SATSettingsLabel: View {
    let title: Text
    let symbol: String?

    init(title: LocalizedStringKey, symbol: String?) {
        self.title = Text(title)
        self.symbol = symbol
    }

    init(verbatim title: String, symbol: String?) {
        self.title = Text(verbatim: title)
        self.symbol = symbol
    }

    var body: some View {
        HStack(spacing: 14) {
            Group {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 21, weight: .regular))
                } else {
                    SATBluetoothGlyph().stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                        .frame(width: 13, height: 22)
                }
            }
            .frame(width: 28, height: 28)
            .accessibilityHidden(true)
            title.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(SATStyle.ink)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

private struct SATBluetoothGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.height * 0.25))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.height * 0.75))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.height * 0.25))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.height * 0.75))
        return path
    }
}

struct SATThemeScreen: View {
    @AppStorage("appearanceMode") private var rawMode = SATAppearanceMode.system.rawValue

    var body: some View {
        List(SATAppearanceMode.allCases) { mode in
            Button { rawMode = mode.rawValue } label: {
                HStack {
                    Text(mode.title)
                    Spacer()
                    if SATAppearanceMode.resolve(rawMode) == mode {
                        Image(systemName: "checkmark").foregroundStyle(SATStyle.information)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(SATAppearanceMode.resolve(rawMode) == mode ? .isSelected : [])
            .accessibilityIdentifier("appearanceMode-\(mode.rawValue)")
            .listRowBackground(SATStyle.surface)
        }
        .satFont(.body)
        .foregroundStyle(SATStyle.ink)
        .scrollContentBackground(.hidden)
        .background(SATStyle.background)
        .modifier(SATNavigationTitle(title: "Тема оформлення"))
    }
}

struct SATAboutScreen: View {
    var body: some View {
        List {
            Text(verbatim: "SAT Home").satFont(.screenTitle).satSettingsRow()
            LabeledContent("Версія", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—").satSettingsRow()
            LabeledContent("Збірка", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—").satSettingsRow()
            LabeledContent("Виробник", value: "—").satSettingsRow()
            LabeledContent("Підтримка", value: "—").satSettingsRow()
            Text("Додавайте SAT-пристрої до дому та обмінюйтеся з ними даними через Bluetooth.")
                .foregroundStyle(SATStyle.secondary)
                .satSettingsRow()
        }
        .satFont(.body)
        .foregroundStyle(SATStyle.ink)
        .listRowBackground(SATStyle.surface)
        .scrollContentBackground(.hidden)
        .background(SATStyle.background)
        .modifier(SATNavigationTitle(title: "Про застосунок"))
    }
}

extension View {
    fileprivate func satSettingsRow() -> some View {
        listRowBackground(SATStyle.surface).listRowSeparatorTint(SATStyle.border)
    }
}
