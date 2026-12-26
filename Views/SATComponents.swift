import SwiftUI
import CoreText

struct SATBrandLogo: View {
    let size: CGFloat

    var body: some View {
        Image("SATLogo")
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityLabel(Text(verbatim: "SAT Systems"))
    }
}

enum SATStyle {
    // Canonical sRGB values and Any/Dark variants live in the Asset Catalog.
    static let accent = Color("SATRed")
    static let fixedWhite = Color("SATWhite")
    static let background = Color("SATBackground")
    static let surface = Color("SATSurface")
    static let ink = Color("SATPrimaryText")
    static let secondary = Color("SATSecondaryText")
    static let information = Color("SATOperationalAccent")
    static let border = Color("SATDivider")
    static let card = surface
    static let control = Color("SATSegmentedBackground")
    static let selected = Color("SATSegmentedSelected")
    static let disabled = Color("SATDisabledControl")
    static let unavailable = Color("SATUnavailableStatus")
    static let connected = information.opacity(0.08)
    static let connectedText = Color("SATActiveStatus")
    static let addReady = Color("SATAddReadyStatus")
    static let warningSurface = Color("SATWarningSurface")
    static let warningTitle = Color("SATWarningTitle")
    static let warningBody = Color("SATWarningBody")
    static let warningDivider = Color("SATWarningDivider")
    static let warningButton = Color("SATWarningButton")
    static let warningButtonBorder = Color("SATWarningButtonBorder")

    @MainActor static func icon(_ name: String) -> Image {
        Image(uiImage: SATIconMask.image(named: name)).renderingMode(.template)
    }
}

/// I19 Typography Book. Point sizes are the standard Dynamic Type sizes.
enum SATTypography: String, CaseIterable {
    case homeTitle, screenTitle, navigation, section, device, alertTitle, deviceGrid
    case metric, metricGrid, unit, button, body, secondary, smallButton, caption, status

    var pointSize: CGFloat {
        switch self {
        case .homeTitle, .screenTitle: 22
        case .navigation: 20
        case .section: 18
        case .device, .button: 16
        case .alertTitle: 15
        case .deviceGrid, .body: 14
        case .metric: 25
        case .metricGrid: 21
        case .unit: 19
        case .secondary, .smallButton: 11.5
        case .caption: 10.5
        case .status: 11
        }
    }

    var textStyle: Font.TextStyle {
        switch self {
        case .homeTitle, .screenTitle: .title2
        case .navigation, .device, .deviceGrid, .alertTitle: .headline
        case .section: .title3
        case .metric: .largeTitle
        case .metricGrid: .title
        case .unit: .title3
        case .body, .button: .body
        case .secondary: .subheadline
        case .smallButton, .caption, .status: .caption
        }
    }

    var isHeading: Bool {
        switch self {
        case .homeTitle, .screenTitle, .navigation, .section, .device, .alertTitle, .deviceGrid: true
        default: false
        }
    }

    var lineHeightMultiple: CGFloat {
        switch self {
        case .body: 1.5
        case .secondary: 1.45
        case .caption, .status: 1.4
        case .homeTitle: 1.15
        case .alertTitle: 1.22
        default: 1.2
        }
    }

    var postScriptName: String { isHeading ? "NunitoSans-12ptExtraLight" : "Montserrat-Thin" }
    var weight: CGFloat {
        if isHeading { return 800 }
        switch self {
        case .button, .smallButton, .status: return 600
        case .caption: return 500
        default: return 400
        }
    }

    func uiFont(at size: CGFloat? = nil, weightOverride: CGFloat? = nil) -> UIFont {
        // The bundled files are variable fonts whose default weights are 200/100.
        // Set wght explicitly; do not rely on synthetic bold or the default instance.
        var axes: [NSNumber: NSNumber] = [NSNumber(value: 0x77676874): NSNumber(value: Double(weightOverride ?? weight))]
        if isHeading {
            axes[NSNumber(value: 0x77647468)] = 100 // wdth
            axes[NSNumber(value: 0x6F70737A)] = 12  // opsz
            axes[NSNumber(value: 0x59544C43)] = 500 // YTLC, matching Figma
        }
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: postScriptName,
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): axes
        ])
        return UIFont(descriptor: descriptor, size: size ?? pointSize)
    }
}

/// I23 (part 2) Layout Book: spacing, corner radii and sizes in points. Views use these
/// tokens instead of literal numbers. Values shared by several screens are
/// named by role; values that belong to one component live under its name.
enum SATLayout {
    /// Column of a scrolling screen and its bottom action panel.
    enum Screen {
        /// Side inset of screen content and of bottom action panels.
        static let horizontalInset: CGFloat = 12
        /// Space below the last block of a scrolling screen.
        static let bottomInset: CGFloat = 24
        /// Readable column width on iPad and in landscape.
        static let maxContentWidth: CGFloat = 600
        /// Gap between cards (and other top-level blocks) in a column.
        static let cardSpacing: CGFloat = 14
        /// Distance from the screen edge to free-standing text (screen
        /// titles, status lines); cards and buttons keep `horizontalInset`.
        static let textInset: CGFloat = 16
    }

    /// Bottom panel with the screen's actions (`safeAreaInset(edge: .bottom)`).
    enum Panel {
        static let verticalInset: CGFloat = 12
        static let spacing: CGFloat = 12
    }

    enum Radius {
        /// Cards and card-like surfaces.
        static let card: CGFloat = 17
        /// Buttons, text fields and list cells.
        static let control: CGFloat = 12
        /// Device icon tile in discovery rows.
        static let iconTile: CGFloat = 13
        /// Response bubble on the developer Services screen.
        static let bubble: CGFloat = 10
        /// Track of a segmented control.
        static let segmentedTrack: CGFloat = 9
        /// Small chips on the developer Services screen.
        static let chip: CGFloat = 8
        /// Selected segment, badges and small buttons.
        static let segment: CGFloat = 7
    }

    enum Size {
        /// Minimum touch target (Human Interface Guidelines).
        static let minTapTarget: CGFloat = 44
        /// Dividers and borders.
        static let hairline: CGFloat = 1
        /// Frame of `SATLoader` and of the status icon that replaces it.
        static let statusIcon: CGFloat = 30
        /// Bluetooth glyph inside the status icon frame.
        static let bluetoothGlyph = CGSize(width: 14, height: 22)
    }

    enum Spacing {
        /// Between a title and the lines of text under it.
        static let textLines: CGFloat = 4
    }

    enum Card {
        static let padding: CGFloat = 16
        static let contentSpacing: CGFloat = 8
        /// Between artwork, text and status icon inside a card.
        static let itemSpacing: CGFloat = 16
        /// The shadow shape is expanded by 1 pt (CSS spread), not bordered.
        static let shadowSpread: CGFloat = 1
        static let primaryShadowRadius: (light: CGFloat, dark: CGFloat) = (11.5, 12)
        static let secondaryShadowRadius: (light: CGFloat, dark: CGFloat) = (4, 4.5)
    }

    enum Button {
        static let horizontalPadding: CGFloat = 16
        static let verticalPadding: CGFloat = 8
        /// Minimum height of the label area; the button grows with its text.
        static let labelMinHeight: CGFloat = 38
        /// Minimum height of the whole button.
        static let minHeight = labelMinHeight + 2 * verticalPadding
    }

    enum Header {
        static let minHeight: CGFloat = 52
        static let verticalPadding: CGFloat = 5
        static let horizontalPadding: CGFloat = 14
        static let backGlyph = CGSize(width: 7, height: 13)
        /// The title clears the back button on both sides, keeping it centred.
        static let titleSideInset = horizontalPadding + Size.minTapTarget
    }

    enum Radio {
        static let diameter: CGFloat = 24
        static let dotDiameter: CGFloat = 11.2
        static let strokeWidth: (selected: CGFloat, normal: CGFloat) = (2.2, 1.8)
    }

    /// Product artwork and its placeholder.
    enum Product {
        static let artwork = CGSize(width: 88, height: 90)
        static let frame: CGFloat = 100
        static let pulse: CGFloat = 96
        static let contactShadow = CGSize(width: 50, height: 8)
        static let contactShadowBlur: CGFloat = 3
        static let contactShadowOffset: CGFloat = 40
        static let deviceShadowRadius: CGFloat = 2.5
        static let deviceShadowOffset: CGFloat = 5
    }

    enum Home {
        static let headerSpacing: CGFloat = 10
        static let headerItemSpacing: CGFloat = 12
        static let logo: CGFloat = 40
        static let headerDividerHeight: CGFloat = 32
        static let settingsIcon: CGFloat = 32
        static let footerHeight: CGFloat = 196
        static let emptyStateIcon: CGFloat = 48
        static let emptyStateTopInset: CGFloat = 80
        static let emptyStateBottomInset: CGFloat = 32
        static let sectionTitleSpacing: CGFloat = 10
        static let sectionTopInset: CGFloat = 8
        static let gridSpacing: CGFloat = 10
    }

    enum HomeName {
        static let spacing: CGFloat = 3
        static let selectorSpacing: CGFloat = 5
        static let selectorGlyph: CGFloat = 12
        static let underline = CGSize(width: 28, height: 2)
    }

    /// Decorative molecule in the top-right corner of every screen.
    /// Position measured from the top-right corner of the screen; the same
    /// on every iPhone, no safe-area lift. I25: larger (was 146 × 143.1
    /// at −51 / −110); the colour asset is lighter.
    enum HeaderMolecule {
        static let size = CGSize(width: 212, height: 207.8)
        static let offset = CGSize(width: -33, height: -159)
        static let pivot = UnitPoint(x: 0.552, y: 0.544)
        static let rotation: Double = -58
    }

    enum LayoutControl {
        static let spacing: CGFloat = 2
        static let trackPadding: CGFloat = 2
        static let trackHeight: CGFloat = 34
        static let glyph: CGFloat = 17
        static let segment = CGSize(width: 52, height: 30)
    }

    enum DeviceCard {
        static let spacing: CGFloat = 10
        static let dividerHeight: CGFloat = 53
        static let padding: (grid: CGFloat, list: CGFloat) = (9, 6)
        static let listTrailingPadding: CGFloat = 6
        static let minHeight: (grid: CGFloat, list: CGFloat) = (153, 113)
    }

    /// "Add device" screen. Vertical gaps are measured between blocks.
    enum AddDevice {
        /// Design: 24 and 20. A Nunito Sans line is taller in SwiftUI than
        /// in Figma, so the code uses 2 pt less to keep the visible gaps.
        static let titleTopInset: CGFloat = 22
        static let titleToSearch: CGFloat = 18
        static let searchToFirstCard: CGFloat = 16
        /// From the title to the first card when no search is running,
        /// also to the "Bluetooth unavailable" card.
        static let titleToFirstCard: CGFloat = 18
        static let searchSpacing: CGFloat = 10
        static let notFoundSpacing: CGFloat = 14
        static let notFoundTopInset: CGFloat = 184
        static let notFoundTopInsetAccessibility: CGFloat = 24
    }

    enum DiscoveryRow {
        /// Gap between the text column and the chevron, and between blocks
        /// in the accessibility (vertical) layout.
        static let spacing: CGFloat = 10
        static let iconToDivider: CGFloat = 16
        static let dividerToText: CGFloat = 10
        static let textSpacing: CGFloat = 6
        static let glyph = CGSize(width: 16, height: 25)
        static let iconTile: CGFloat = 50
        static let dividerHeight: CGFloat = 56
        static let padding: CGFloat = 16
        static let minHeight: CGFloat = 110
        static let chevron: CGFloat = 12
    }

    enum DeviceDetails {
        static let topInset: CGFloat = 4
        static let artworkSize: CGFloat = 42
        static let dividerHeight: CGFloat = 35
        static let horizontalPadding: CGFloat = 11
        static let settingsGlyph: CGFloat = 24
    }

    enum RGBLight {
        static let wheel: CGFloat = 232
        static let marker: CGFloat = 24
    }

    enum DeviceSettings {
        static let dividerOpacity = 0.58
    }

    enum DataExchange {
        static let topInset: CGFloat = 16
        static let contentSpacing: CGFloat = 16
        static let panelSpacing: CGFloat = 10
        static let fieldPadding: CGFloat = 14
    }

    enum BackupWarning {
        static let spacing: CGFloat = 9
        static let icon: CGFloat = 25
        static let dividerHeight: CGFloat = 48
        static let textSpacing: CGFloat = 3
        static let buttonPadding = CGSize(width: 11, height: 6)
        static let buttonTopInset: CGFloat = 7
        static let padding = CGSize(width: 10, height: 11)
    }

    enum Settings {
        static let pageTopInset: CGFloat = 26
        static let rowGlyph: CGFloat = 21
        static let rowIconFrame: CGFloat = 26
        static let rowIconLeading: CGFloat = 17
        static let rowIconTrailing: CGFloat = 15
        /// Row text and the inset divider start here.
        static let rowTextInset = rowIconLeading + rowIconFrame + rowIconTrailing
        static let rowMinTrailing: CGFloat = 16
        static let rowVerticalPadding: CGFloat = 8
        static let rowMinHeight: CGFloat = 74
        static let dividerTrailing: CGFloat = 16
        static let choiceSpacing: CGFloat = 12
        static let choiceHorizontalPadding: CGFloat = 20
        static let choiceVerticalPadding: CGFloat = 8
        static let choiceMinHeight: CGFloat = 54
        static let infoSpacing: CGFloat = 10
        static let infoPadding = EdgeInsets(top: 10, leading: 18, bottom: 15, trailing: 16)
        static let infoMinHeight: CGFloat = 66
    }

    enum DevConsole {
        static let pageTopInset: CGFloat = 22
        static let headerSpacing: CGFloat = 8
        static let headerMinHeight: CGFloat = 31
        static let badgePadding = CGSize(width: 7, height: 6)
        static let statusSpacing: CGFloat = 8
        static let statusIcon: CGFloat = 18
        static let statusIconSpacing: CGFloat = 9
        static let statusPadding = CGSize(width: 16, height: 13)
        static let statusMinHeight: CGFloat = 49
        static let tabPadding = CGSize(width: 6, height: 4)
        static let tabMinHeight: CGFloat = 40
        static let tabTrackPadding: CGFloat = 2
        static let addressSpacing: CGFloat = 5
        static let addressRowSpacing: CGFloat = 8
        static let copyIcon: CGFloat = 24
        /// Copy icon edge sits 25 pt from the card edge.
        static let addressPadding = EdgeInsets(top: 17, leading: 16, bottom: 16, trailing: 15)
        static let addressMinHeight: CGFloat = 96
        static let fieldLabelSpacing: CGFloat = 6
        static let fieldHorizontalPadding: CGFloat = 14
    }

    /// Developer Services screen.
    enum Services {
        static let listSpacing: CGFloat = 8
        static let chipPadding: CGFloat = 8
        static let rowVerticalPadding: CGFloat = 6
        static let readSpacing: CGFloat = 16
        static let detailSpacing: CGFloat = 6
        static let messagePadding: CGFloat = 10
    }
}

private struct SATFontModifier: ViewModifier {
    let typography: SATTypography
    let weightOverride: CGFloat?
    @ScaledMetric private var pointSize: CGFloat

    init(_ typography: SATTypography, weightOverride: CGFloat?) {
        self.typography = typography
        self.weightOverride = weightOverride
        _pointSize = ScaledMetric(wrappedValue: typography.pointSize, relativeTo: typography.textStyle)
    }

    func body(content: Content) -> some View {
        let font = typography.uiFont(at: pointSize, weightOverride: weightOverride)
        content.font(Font(font))
            .lineSpacing(max(0, pointSize * typography.lineHeightMultiple - font.lineHeight))
    }
}

extension View {
    func satFont(_ typography: SATTypography, weightOverride: CGFloat? = nil) -> some View {
        modifier(SATFontModifier(typography, weightOverride: weightOverride))
    }
}

@MainActor
private enum SATIconMask {
    /// 8-bit RGBA, premultiplied alpha last.
    private enum PixelFormat {
        static let bitsPerComponent = 8
        static let bytesPerPixel = 4
        static let bitsPerPixel = bitsPerComponent * bytesPerPixel
        static let alphaOffset = 3
        static let maxValue = 255
        /// Pixels at least this opaque define the full glyph coverage.
        static let opaqueAlphaThreshold: UInt8 = 240
    }
    private static let cache = NSCache<NSString, UIImage>()

    static func image(named name: String) -> UIImage {
        if let cached = cache.object(forKey: name as NSString) { return cached }
        guard let source = UIImage(named: name), let image = source.cgImage else { return UIImage() }
        let width = image.width
        let height = image.height
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        var pixels = [UInt8](repeating: 0, count: width * height * PixelFormat.bytesPerPixel)
        let rendered = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                                          bitsPerComponent: PixelFormat.bitsPerComponent,
                                          bytesPerRow: width * PixelFormat.bytesPerPixel,
                                          space: colorSpace,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard rendered else { return source }

        // Legacy monochrome UI exports include an opaque white background.
        // Recover their existing edge coverage as alpha so token tinting does
        // not produce a solid rectangle. Source PNGs and glyph geometry stay intact.
        var maximumCoverage = 1
        for i in stride(from: 0, to: pixels.count, by: PixelFormat.bytesPerPixel)
        where pixels[i + PixelFormat.alphaOffset] > PixelFormat.opaqueAlphaThreshold {
            maximumCoverage = max(maximumCoverage, PixelFormat.maxValue - Int(min(pixels[i], min(pixels[i + 1], pixels[i + 2]))))
        }
        for i in stride(from: 0, to: pixels.count, by: PixelFormat.bytesPerPixel) {
            let coverage = PixelFormat.maxValue - Int(min(pixels[i], min(pixels[i + 1], pixels[i + 2])))
            let alpha = min(PixelFormat.maxValue, coverage * Int(pixels[i + PixelFormat.alphaOffset]) / maximumCoverage)
            pixels[i] = 0
            pixels[i + 1] = 0
            pixels[i + 2] = 0
            pixels[i + PixelFormat.alphaOffset] = UInt8(alpha)
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let mask = CGImage(width: width, height: height,
                                 bitsPerComponent: PixelFormat.bitsPerComponent,
                                 bitsPerPixel: PixelFormat.bitsPerPixel,
                                 bytesPerRow: width * PixelFormat.bytesPerPixel, space: colorSpace,
                                 bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                 provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return source }
        let template = UIImage(cgImage: mask, scale: source.scale, orientation: source.imageOrientation)
        cache.setObject(template, forKey: name as NSString)
        return template
    }
}

struct SATPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .satFont(.button)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, SATLayout.Button.horizontalPadding)
            .frame(maxWidth: .infinity, minHeight: SATLayout.Button.labelMinHeight)
            .padding(.vertical, SATLayout.Button.verticalPadding)
            .foregroundStyle(isEnabled ? SATStyle.fixedWhite : SATStyle.secondary)
            .background(isEnabled ? SATStyle.accent : SATStyle.disabled, in: RoundedRectangle(cornerRadius: SATLayout.Radius.control))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct SATSecondaryButtonStyle: ButtonStyle {
    /// Text colour when enabled; Accent for actions such as disconnecting.
    var foreground = SATStyle.ink
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .satFont(.button)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, SATLayout.Button.horizontalPadding)
            .frame(maxWidth: .infinity, minHeight: SATLayout.Button.labelMinHeight)
            .padding(.vertical, SATLayout.Button.verticalPadding)
            .foregroundStyle(isEnabled ? foreground : SATStyle.secondary)
            .background(isEnabled ? SATStyle.surface : SATStyle.disabled, in: RoundedRectangle(cornerRadius: SATLayout.Radius.control))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Style Book single-choice indicator: a 24 pt ring, filled with a centred
/// dot when selected. Purely decorative — the containing control carries the
/// label and the `.isSelected` trait for VoiceOver.
struct SATRadio: View {
    let isSelected: Bool

    var body: some View {
        ZStack {
            // strokeBorder keeps the outer diameter at exactly 24 pt.
            Circle()
                .strokeBorder(isSelected ? SATStyle.information : SATStyle.border,
                              lineWidth: isSelected ? SATLayout.Radio.strokeWidth.selected
                                                     : SATLayout.Radio.strokeWidth.normal)
            if isSelected {
                Circle()
                    .fill(SATStyle.information)
                    .frame(width: SATLayout.Radio.dotDiameter, height: SATLayout.Radio.dotDiameter)
            }
        }
        .frame(width: SATLayout.Radio.diameter, height: SATLayout.Radio.diameter)
        .accessibilityHidden(true)
    }
}

struct SATCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: SATLayout.Card.contentSpacing) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(SATLayout.Card.padding)
            .satCardSurface()
    }
}

struct SATProductPlaceholder: View {
    // Same frame as approved product artwork in `SATProductArtwork`.
    var width: CGFloat = SATLayout.Product.artwork.width
    var height: CGFloat = SATLayout.Product.artwork.height

    /// The PDF canvas is centred, but its baked-in soft shadow sits below the
    /// device, so the solid body is drawn up and to the left of the canvas
    /// centre (measured: 1.8% of the side horizontally, 5% vertically). Shift
    /// it back so the body is centred like the other product artwork.
    private static let bodyCentreCorrection = CGSize(width: 0.018, height: 0.05)

    var body: some View {
        // Decorative artwork for an unrecognized device; the SAT lettering is
        // part of the vector asset itself.
        let side = min(width, height)
        Image(.satUnknownDevice)
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
            .offset(x: side * Self.bodyCentreCorrection.width,
                    y: side * Self.bodyCentreCorrection.height)
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}

#Preview("Unknown device artwork — call sites") {
    VStack(spacing: 16) {
        HStack(spacing: 24) {
            SATProductArtwork(artwork: nil, isOperating: true)
            SATProductArtwork(artwork: .thermostat, isOperating: true)
        }
        SATDeviceIdentityView(serialNumber: 123456, productID: nil)
    }
    .padding(16)
    .background(SATScreenBackground())
}

struct SATDeviceIdentityView: View {
    let serialNumber: UInt32?
    let productID: UInt16?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: SATLayout.Card.itemSpacing))
            : AnyLayout(HStackLayout(spacing: SATLayout.Card.itemSpacing))
        layout {
            SATProductPlaceholder()
            VStack(alignment: .leading, spacing: SATLayout.Card.contentSpacing) {
                Text("Пристрій SAT")
                    .satFont(.device)
                if let serialNumber {
                    Text("S/N: \(serialNumber.formatted(.number.grouping(.never)))")
                        .satFont(.caption)
                        .foregroundStyle(SATStyle.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(SATLayout.Card.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .satCardSurface()
    }
}

struct SATConnectionCard: View {
    let sessions: SATDeviceSessions
    let device: DiscoveredDevice
    /// A screen that needs this mode shows a connection in the other one as none.
    var mode: SATConnectionMode?

    var body: some View {
        let phase = sessions.phase(device.id)
        let isOtherMode = phase == .ready && mode != nil && sessions.mode(device.id) != mode
        SATConnectionCardContent(phase: isOtherMode ? .disconnected : phase,
                                 error: sessions.connectionErrors[device.id])
    }
}

/// Appearance of the connection card for a given phase, separate from
/// SATDeviceSessions so every state can be previewed.
private struct SATConnectionCardContent: View {
    let phase: SATConnectionPhase
    let error: LocalizedStringResource?

    var body: some View {
        // Every phase except a failure uses the regular card surface, so
        // «Підключення…» and «Підключено» differ only in text and icon.
        if phase == .failed {
            content.satWarningSurface(isWarning: true, normal: SATStyle.card)
        } else {
            content.satCardSurface()
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: SATLayout.Card.contentSpacing) {
            HStack(spacing: SATLayout.Card.itemSpacing) {
                Text(phase.statusTitle)
                    .satFont(.status)
                    .fixedSize(horizontal: false, vertical: true)
                if phase == .ready {
                    // Centred in the loader's status-icon frame so the card keeps
                    // its height when connecting turns into connected.
                    SATStyle.icon("SATBluetooth")
                        .resizable()
                        .frame(width: SATLayout.Size.bluetoothGlyph.width,
                               height: SATLayout.Size.bluetoothGlyph.height)
                        .foregroundStyle(SATStyle.information)
                        .frame(width: SATLayout.Size.statusIcon, height: SATLayout.Size.statusIcon)
                        .accessibilityHidden(true)
                } else if phase == .connecting {
                    SATLoader(isActive: true)
                }
                Spacer(minLength: 0)
            }
            if let error {
                Text(error)
                    .satFont(.caption)
                    .foregroundStyle(phase == .failed ? SATStyle.warningBody : SATStyle.secondary)
            }
        }
        .foregroundStyle(phase == .failed ? SATStyle.warningTitle : SATStyle.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(SATLayout.Card.padding)
    }
}

extension SATConnectionPhase {
    var statusTitle: LocalizedStringKey {
        switch self {
        case .disconnected: "Не підключено"
        case .connecting: "Підключення…"
        case .ready: "Підключено"
        case .failed: "Не вдалося підключитися"
        }
    }
}

private struct SATConnectionCardStates: View {
    var body: some View {
        VStack(spacing: 16) {
            SATConnectionCardContent(phase: .connecting, error: nil)
            SATConnectionCardContent(phase: .ready, error: nil)
            SATConnectionCardContent(phase: .failed,
                                     error: "Connection timed out. Try again.")
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(SATStyle.background)
    }
}

#Preview("Connection card — світла") {
    SATConnectionCardStates().preferredColorScheme(.light)
}

#Preview("Connection card — темна") {
    SATConnectionCardStates().preferredColorScheme(.dark)
}

struct SATNavigationTitle: ViewModifier {
    let title: Text
    /// When true, the header stays transparent until the content scrolls
    /// beneath it, so the top shadow of the first card is not clipped at rest.
    var transparentUntilScrolled = false
    @State private var isScrolled = false

    init(title: LocalizedStringKey, transparentUntilScrolled: Bool = false) {
        self.title = Text(title)
        self.transparentUntilScrolled = transparentUntilScrolled
    }

    #if DEBUG
    init(verbatimTitle: String) {
        title = Text(verbatim: verbatimTitle)
    }
    #endif

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                // At rest contentOffset.y == -contentInsets.top; any positive
                // difference means content has moved under the header.
                geometry.contentOffset.y + geometry.contentInsets.top > 0
            } action: { _, scrolled in
                isScrolled = scrolled
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                SATNavigationHeader(
                    title: title,
                    isTransparent: transparentUntilScrolled && !isScrolled
                )
            }
    }
}

/// Shared app chrome; the underlying NavigationStack still owns the route
/// and interactive pop gesture. No UIKit appearance or gesture delegates.
private struct SATNavigationHeader: View {
    let title: Text
    var isTransparent = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ZStack {
            // One line at standard text sizes, shrinking slightly on narrow
            // iPhones; accessibility sizes may wrap so the text stays legible.
            // The side insets clear the back button on both sides, keeping
            // the title centred.
            title
                .satFont(.navigation)
                .foregroundStyle(SATStyle.ink)
                .multilineTextAlignment(.center)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.9)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, SATLayout.Header.titleSideInset)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button { dismiss() } label: {
                    Image("SATBack")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: SATLayout.Header.backGlyph.width,
                               height: SATLayout.Header.backGlyph.height)
                        .foregroundStyle(SATStyle.ink)
                        .frame(width: SATLayout.Size.minTapTarget, height: SATLayout.Size.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Назад")
                Spacer(minLength: 0)
            }
            .padding(.horizontal, SATLayout.Header.horizontalPadding)
        }
        .frame(maxWidth: .infinity, minHeight: SATLayout.Header.minHeight)
        .padding(.vertical, SATLayout.Header.verticalPadding)
        .background {
            // Opaque header: Background colour plus the molecule in exactly
            // the same screen position as in SATScreenBackground, so switching
            // modes neither moves nor doubles it. The backdrop starts at the
            // top edge of the screen, like the screen background.
            if !isTransparent {
                SATStyle.background
                    .overlay(alignment: .topTrailing) { SATScreenMolecule() }
                    .clipped()
                    .ignoresSafeArea(edges: .top)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
    }
}
