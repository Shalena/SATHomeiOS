import SwiftUI

private struct SATCardSurface: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    func body(content: Content) -> some View {
        content
            .background(SATStyle.surface, in: RoundedRectangle(cornerRadius: 17))
            // CSS blur is approximated by native Gaussian shadow radius blur/2.
            // One-point spread uses a slightly expanded shadow shape, not a border.
            .background {
                RoundedRectangle(cornerRadius: 17)
                    .fill(SATStyle.surface)
                    .padding(-1)
                    .shadow(color: Color("SATCardShadowPrimary"), radius: colorScheme == .dark ? 12 : 11.5, x: 0, y: 0)
                    .shadow(color: Color("SATCardShadowSecondary"), radius: colorScheme == .dark ? 4.5 : 4, x: 0, y: 0)
            }
    }
}

extension View {
    func satCardSurface() -> some View { modifier(SATCardSurface()) }
}

struct SATScreenBackground: View {
    var showsHeaderMolecule = false
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                SATStyle.background
                    .ignoresSafeArea()
                ZStack {
                    Color("SATBurgundy")
                    Image("SATFooterTexture")
                        .resizable()
                        .scaledToFill()
                }
                .frame(width: geometry.size.width, height: 196)
                .clipped()
                .mask {
                    LinearGradient(stops: [
                        .init(color: .black.opacity(0), location: 0),
                        .init(color: .black.opacity(0.025), location: 0.13),
                        .init(color: .black.opacity(0.095), location: 0.26),
                        .init(color: .black.opacity(0.225), location: 0.40),
                        .init(color: .black.opacity(0.43), location: 0.55),
                        .init(color: .black.opacity(0.67), location: 0.69),
                        .init(color: .black.opacity(0.88), location: 0.85),
                        .init(color: .black, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
                .ignoresSafeArea(edges: .bottom)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .overlay(alignment: .topTrailing) {
                if showsHeaderMolecule {
                    SATHeaderDecoration()
                        .offset(x: -25.8, y: -104.77)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

struct SATHeaderDecoration: View {
    var body: some View {
        Image("SATBrandMolecule")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .foregroundStyle(Color("SATBrandMoleculeHeader"))
            // I20 supplied reference, normalized to a 390 pt screen.
            // Match the solid-dot and hollow-anchor centers using one similarity
            // transform; reflect and rotate around the same source pivot.
            .frame(width: 180.03, height: 176.49)
            .scaleEffect(x: 1, y: -1, anchor: UnitPoint(x: 0.552, y: 0.544))
            .rotationEffect(.degrees(-14.5667), anchor: UnitPoint(x: 0.552, y: 0.544))
            // Screen background, independent of the header's layout height.
            // The screen edge is the only clipping boundary.
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

struct SATLayoutControl: View {
    @Binding var isGrid: Bool

    var body: some View {
        HStack(spacing: 2) {
            segment(grid: false, symbol: "line.3.horizontal", label: "Список")
            segment(grid: true, symbol: "square.grid.2x2", label: "Сітка")
        }
        .padding(2)
        .background { RoundedRectangle(cornerRadius: 9).fill(SATStyle.control).frame(height: 34) }
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(SATStyle.border, lineWidth: 1).frame(height: 34) }
        .frame(minHeight: 44)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Вигляд пристроїв")
    }

    private func segment(grid: Bool, symbol: String, label: LocalizedStringKey) -> some View {
        Button { isGrid = grid } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .regular))
                .frame(width: 52, height: 30)
                .foregroundStyle(isGrid == grid ? SATStyle.ink : SATStyle.secondary)
                .background {
                    if isGrid == grid {
                        RoundedRectangle(cornerRadius: 7)
                            .fill(SATStyle.selected)
                    }
                }
                .frame(height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isGrid == grid ? .isSelected : [])
    }
}

/// The registry requires explicit, approved full ProductID mappings.
/// Production intentionally starts empty: 0x0405 is not a thermostat mapping.
struct SATProductRegistry {
    enum Artwork: String, CaseIterable {
        case thermostat = "SATProductThermostat"
        case boiler = "SATProductBoiler"
        case wattmeter = "SATProductWattmeter"
    }

    struct Presentation {
        let name: LocalizedStringKey
        let artwork: Artwork
        let unit: String?
    }

    let approvedProducts: [UInt16: Presentation]
    init(approvedProducts: [UInt16: Presentation] = [:]) { self.approvedProducts = approvedProducts }
    func presentation(for productID: UInt16?) -> Presentation? {
        guard let productID else { return nil }
        return approvedProducts[productID]
    }
}

struct SATProductArtwork: View {
    let artwork: SATProductRegistry.Artwork?
    var isOperating = false

    var body: some View {
        ZStack {
            if isOperating { SATPulse(isActive: isOperating) }
            if let artwork {
                Ellipse()
                    .fill(Color("SATContactShadow"))
                    .frame(width: 50, height: 8)
                    .blur(radius: 3)
                    .offset(y: 40)
                Image(artwork.rawValue)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 88, height: 90)
                    .shadow(color: Color("SATDeviceShadow"), radius: 2.5, x: 0, y: 5)
            } else {
                SATProductPlaceholder(size: 64)
            }
        }
        .frame(width: 100, height: 100)
        .accessibilityHidden(true)
    }
}

struct SATMetricView: View {
    let value: Double?
    let unit: String
    var isGrid = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(formattedValue).satFont(isGrid ? .metricGrid : .metric)
                Text(verbatim: unit).satFont(.unit).foregroundStyle(SATStyle.secondary)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(formattedValue).satFont(isGrid ? .metricGrid : .metric)
                Text(verbatim: unit).satFont(.unit).foregroundStyle(SATStyle.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var formattedValue: String {
        value.map { $0.formatted(.number.precision(.fractionLength(0...1))) } ?? "—"
    }
}

struct SATBackupWarning: View {
    let update: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "exclamationmark.circle").font(.system(size: 25))
                .accessibilityHidden(true)
            Rectangle().fill(SATStyle.warningDivider).frame(width: 1, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text("Резервна копія застаріла").satFont(.alertTitle)
                    .foregroundStyle(SATStyle.warningTitle)
                Text("Щоб зберегти можливість відновити доступ до всіх домів.")
                    .satFont(.secondary).foregroundStyle(SATStyle.warningBody)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: update) {
                    Text("Оновити копію")
                        .satFont(.smallButton)
                        .foregroundStyle(SATStyle.fixedWhite)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .frame(minHeight: 44)
                        .background(SATStyle.warningButton, in: RoundedRectangle(cornerRadius: 7))
                        .overlay {
                            RoundedRectangle(cornerRadius: 7)
                                .strokeBorder(SATStyle.warningButtonBorder, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .padding(.top, 7)
            }
        }
        .foregroundStyle(SATStyle.warningTitle)
        .padding(.horizontal, 10)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SATStyle.warningSurface, in: RoundedRectangle(cornerRadius: 17))
    }
}

// Isolated design fixtures only. No production route shows fictional models,
// backup state or measurements from the approved visual reference.
#Preview("I19 approved artwork and warning — fixtures") {
    ScrollView {
        VStack(spacing: 14) {
            SATBackupWarning(update: {})
            ForEach(SATProductRegistry.Artwork.allCases, id: \.self) { artwork in
                HStack {
                    SATProductArtwork(artwork: artwork, isOperating: true)
                    SATMetricView(value: nil, unit: artwork == .wattmeter ? "кВт" : "°C")
                }
                .padding(12)
                .satCardSurface()
            }
        }.padding(12)
    }
    .background(SATScreenBackground())
}

struct SATHomeName: View {
    let name: String
    var showsSelector = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(name).satFont(.homeTitle)
                    .fixedSize(horizontal: false, vertical: true)
                if showsSelector {
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold))
                        .accessibilityHidden(true)
                }
            }
            Capsule().fill(SATStyle.accent).frame(width: 28, height: 2)
                .accessibilityHidden(true)
        }
    }
}

private struct SATWarningSurface: ViewModifier {
    let isWarning: Bool
    let normal: Color
    func body(content: Content) -> some View {
        content.background(isWarning ? SATStyle.warningSurface : normal,
                           in: RoundedRectangle(cornerRadius: 17))
    }
}

extension View {
    func satWarningSurface(isWarning: Bool, normal: Color) -> some View {
        modifier(SATWarningSurface(isWarning: isWarning, normal: normal))
    }
}

#Preview("I20 home selector — awaiting multi-home navigation") {
    SATHomeName(name: "Мій дім", showsSelector: true).padding()
}
