import SwiftUI

private struct SATCardSurface: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    func body(content: Content) -> some View {
        content
            .background(SATStyle.surface, in: RoundedRectangle(cornerRadius: SATLayout.Radius.card))
            // CSS blur is approximated by native Gaussian shadow radius blur/2.
            // One-point spread uses a slightly expanded shadow shape, not a border.
            .background {
                RoundedRectangle(cornerRadius: SATLayout.Radius.card)
                    .fill(SATStyle.surface)
                    .padding(-SATLayout.Card.shadowSpread)
                    .shadow(color: Color("SATCardShadowPrimary"), radius: shadowRadius(SATLayout.Card.primaryShadowRadius), x: 0, y: 0)
                    .shadow(color: Color("SATCardShadowSecondary"), radius: shadowRadius(SATLayout.Card.secondaryShadowRadius), x: 0, y: 0)
            }
    }

    private func shadowRadius(_ radius: (light: CGFloat, dark: CGFloat)) -> CGFloat {
        colorScheme == .dark ? radius.dark : radius.light
    }
}

extension View {
    func satCardSurface() -> some View { modifier(SATCardSurface()) }
}

/// Full-screen backdrop of every pushed screen: Background colour, the brand
/// molecule at the top and the burgundy texture at the bottom.
struct SATScreenBackground: View {
    var body: some View {
        ZStack {
            SATStyle.background
            SATFooterTextureLayer()
        }
        .overlay(alignment: .topTrailing) { SATScreenMolecule() }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

extension EnvironmentValues {
    /// Top safe-area inset of the window (status bar / Dynamic Island).
    /// Set once at the root by `satScreenMetrics()`. The default (used only
    /// outside the app hierarchy, e.g. isolated previews) leaves the molecule
    /// unlifted.
    @Entry var satWindowTopInset: CGFloat = SATLayout.HeaderMolecule.titleClearanceTopInset
}

private struct SATScreenMetrics: ViewModifier {
    @State private var topInset = SATLayout.HeaderMolecule.titleClearanceTopInset

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
            .environment(\.satWindowTopInset, topInset)
    }
}

extension View {
    /// Publishes the window's top safe-area inset for screen decorations.
    /// Apply at the root of the navigation hierarchy.
    func satScreenMetrics() -> some View { modifier(SATScreenMetrics()) }
}

/// The brand molecule in its screen position. Overlay it at `.topTrailing`
/// of a view whose top edge is the top edge of the screen; the screen
/// background and the opaque navigation header both use it, so the two
/// copies coincide exactly.
struct SATScreenMolecule: View {
    @Environment(\.satWindowTopInset) private var topInset

    var body: some View {
        SATHeaderDecoration()
            .offset(x: SATLayout.HeaderMolecule.offset.width,
                    y: SATLayout.HeaderMolecule.offset.height - lift)
    }

    /// The screen title sits right below the window's top inset, so the
    /// molecule moves up by however much the inset falls short of the
    /// clearance value: a little on Dynamic Island iPhones, more on iPhone SE.
    private var lift: CGFloat {
        max(0, SATLayout.HeaderMolecule.titleClearanceTopInset - topInset)
    }
}

/// The burgundy texture band pinned to the bottom edge of its container,
/// which must reach the bottom edge of the screen. The band may extend above
/// a short container; the caller clips it when needed.
struct SATFooterTextureLayer: View {
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color("SATBurgundy")
                Image("SATFooterTexture")
                    .resizable()
                    .scaledToFill()
            }
            .frame(width: geometry.size.width, height: SATLayout.Home.footerHeight)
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
            .position(x: geometry.size.width / 2,
                      y: geometry.size.height - SATLayout.Home.footerHeight / 2)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// Background of a bottom action panel: Background colour plus the part of
/// the screen texture that lies behind the panel, so there is no seam.
struct SATPanelBackground: View {
    var showsTexture = true

    var body: some View {
        ZStack {
            SATStyle.background
            if showsTexture { SATFooterTextureLayer() }
        }
        .clipped()
        .ignoresSafeArea(edges: .bottom)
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
            // Match the solid-dot and hollow-anchor centers using one similarity
            // transform; reflect and rotate around the same source pivot.
            .frame(width: SATLayout.HeaderMolecule.size.width, height: SATLayout.HeaderMolecule.size.height)
            .scaleEffect(x: 1, y: -1, anchor: SATLayout.HeaderMolecule.pivot)
            .rotationEffect(.degrees(SATLayout.HeaderMolecule.rotation), anchor: SATLayout.HeaderMolecule.pivot)
            // Screen background, independent of the header's layout height.
            // The screen edge is the only clipping boundary.
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

struct SATLayoutControl: View {
    @Binding var isGrid: Bool

    var body: some View {
        HStack(spacing: SATLayout.LayoutControl.spacing) {
            segment(grid: false, symbol: "line.3.horizontal", label: "Список")
            segment(grid: true, symbol: "square.grid.2x2", label: "Сітка")
        }
        .padding(SATLayout.LayoutControl.trackPadding)
        .background {
            RoundedRectangle(cornerRadius: SATLayout.Radius.segmentedTrack).fill(SATStyle.control)
                .frame(height: SATLayout.LayoutControl.trackHeight)
        }
        .overlay {
            RoundedRectangle(cornerRadius: SATLayout.Radius.segmentedTrack)
                .strokeBorder(SATStyle.border, lineWidth: SATLayout.Size.hairline)
                .frame(height: SATLayout.LayoutControl.trackHeight)
        }
        .frame(minHeight: SATLayout.Size.minTapTarget)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Вигляд пристроїв")
    }

    private func segment(grid: Bool, symbol: String, label: LocalizedStringKey) -> some View {
        Button { isGrid = grid } label: {
            Image(systemName: symbol)
                .font(.system(size: SATLayout.LayoutControl.glyph, weight: .regular))
                .frame(width: SATLayout.LayoutControl.segment.width, height: SATLayout.LayoutControl.segment.height)
                .foregroundStyle(isGrid == grid ? SATStyle.ink : SATStyle.secondary)
                .background {
                    if isGrid == grid {
                        RoundedRectangle(cornerRadius: SATLayout.Radius.segment)
                            .fill(SATStyle.selected)
                    }
                }
                .frame(height: SATLayout.Size.minTapTarget)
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
                    .frame(width: SATLayout.Product.contactShadow.width, height: SATLayout.Product.contactShadow.height)
                    .blur(radius: SATLayout.Product.contactShadowBlur)
                    .offset(y: SATLayout.Product.contactShadowOffset)
                Image(artwork.rawValue)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: SATLayout.Product.artwork.width, height: SATLayout.Product.artwork.height)
                    .shadow(color: Color("SATDeviceShadow"), radius: SATLayout.Product.deviceShadowRadius,
                            x: 0, y: SATLayout.Product.deviceShadowOffset)
            } else {
                SATProductPlaceholder()
            }
        }
        .frame(width: SATLayout.Product.frame, height: SATLayout.Product.frame)
        .accessibilityHidden(true)
    }
}

struct SATMetricView: View {
    let value: Double?
    let unit: String
    var isGrid = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .lastTextBaseline, spacing: SATLayout.Spacing.textLines) {
                Text(formattedValue).satFont(isGrid ? .metricGrid : .metric)
                Text(verbatim: unit).satFont(.unit).foregroundStyle(SATStyle.secondary)
            }
            VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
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
        HStack(alignment: .top, spacing: SATLayout.BackupWarning.spacing) {
            Image(systemName: "exclamationmark.circle").font(.system(size: SATLayout.BackupWarning.icon))
                .accessibilityHidden(true)
            Rectangle().fill(SATStyle.warningDivider)
                .frame(width: SATLayout.Size.hairline, height: SATLayout.BackupWarning.dividerHeight)
            VStack(alignment: .leading, spacing: SATLayout.BackupWarning.textSpacing) {
                Text("Резервна копія застаріла").satFont(.alertTitle)
                    .foregroundStyle(SATStyle.warningTitle)
                Text("Щоб зберегти можливість відновити доступ до всіх домів.")
                    .satFont(.secondary).foregroundStyle(SATStyle.warningBody)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: update) {
                    Text("Оновити копію")
                        .satFont(.smallButton)
                        .foregroundStyle(SATStyle.fixedWhite)
                        .padding(.horizontal, SATLayout.BackupWarning.buttonPadding.width)
                        .padding(.vertical, SATLayout.BackupWarning.buttonPadding.height)
                        .frame(minHeight: SATLayout.Size.minTapTarget)
                        .background(SATStyle.warningButton, in: RoundedRectangle(cornerRadius: SATLayout.Radius.segment))
                        .overlay {
                            RoundedRectangle(cornerRadius: SATLayout.Radius.segment)
                                .strokeBorder(SATStyle.warningButtonBorder, lineWidth: SATLayout.Size.hairline)
                        }
                }
                .buttonStyle(.plain)
                .padding(.top, SATLayout.BackupWarning.buttonTopInset)
            }
        }
        .foregroundStyle(SATStyle.warningTitle)
        .padding(.horizontal, SATLayout.BackupWarning.padding.width)
        .padding(.vertical, SATLayout.BackupWarning.padding.height)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SATStyle.warningSurface, in: RoundedRectangle(cornerRadius: SATLayout.Radius.card))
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
        VStack(alignment: .leading, spacing: SATLayout.HomeName.spacing) {
            HStack(alignment: .firstTextBaseline, spacing: SATLayout.HomeName.selectorSpacing) {
                Text(name).satFont(.homeTitle)
                    .fixedSize(horizontal: false, vertical: true)
                if showsSelector {
                    Image(systemName: "chevron.down").font(.system(size: SATLayout.HomeName.selectorGlyph, weight: .semibold))
                        .accessibilityHidden(true)
                }
            }
            Capsule().fill(SATStyle.accent)
                .frame(width: SATLayout.HomeName.underline.width, height: SATLayout.HomeName.underline.height)
                .accessibilityHidden(true)
        }
    }
}

private struct SATWarningSurface: ViewModifier {
    let isWarning: Bool
    let normal: Color
    func body(content: Content) -> some View {
        content.background(isWarning ? SATStyle.warningSurface : normal,
                           in: RoundedRectangle(cornerRadius: SATLayout.Radius.card))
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
