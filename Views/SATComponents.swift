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

    func uiFont(at size: CGFloat? = nil) -> UIFont {
        // The bundled files are variable fonts whose default weights are 200/100.
        // Set wght explicitly; do not rely on synthetic bold or the default instance.
        var axes: [NSNumber: NSNumber] = [NSNumber(value: 0x77676874): NSNumber(value: Double(weight))]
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

private struct SATFontModifier: ViewModifier {
    let typography: SATTypography
    @ScaledMetric private var pointSize: CGFloat

    init(_ typography: SATTypography) {
        self.typography = typography
        _pointSize = ScaledMetric(wrappedValue: typography.pointSize, relativeTo: typography.textStyle)
    }

    func body(content: Content) -> some View {
        let font = typography.uiFont(at: pointSize)
        content.font(Font(font))
            .lineSpacing(max(0, pointSize * typography.lineHeightMultiple - font.lineHeight))
    }
}

extension View {
    func satFont(_ typography: SATTypography) -> some View {
        modifier(SATFontModifier(typography))
    }
}

@MainActor
private enum SATIconMask {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(named name: String) -> UIImage {
        if let cached = cache.object(forKey: name as NSString) { return cached }
        guard let source = UIImage(named: name), let image = source.cgImage else { return UIImage() }
        let width = image.width
        let height = image.height
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let rendered = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4,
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
        for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i + 3] > 240 {
            maximumCoverage = max(maximumCoverage, 255 - Int(min(pixels[i], min(pixels[i + 1], pixels[i + 2]))))
        }
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let coverage = 255 - Int(min(pixels[i], min(pixels[i + 1], pixels[i + 2])))
            let alpha = min(255, coverage * Int(pixels[i + 3]) / maximumCoverage)
            pixels[i] = 0
            pixels[i + 1] = 0
            pixels[i + 2] = 0
            pixels[i + 3] = UInt8(alpha)
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let mask = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                 bytesPerRow: width * 4, space: colorSpace,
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
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 38)
            .padding(.vertical, 8)
            .foregroundStyle(isEnabled ? SATStyle.fixedWhite : SATStyle.secondary)
            .background(isEnabled ? SATStyle.accent : SATStyle.disabled, in: RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct SATSecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .satFont(.button)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 38)
            .padding(.vertical, 8)
            .foregroundStyle(isEnabled ? SATStyle.ink : SATStyle.secondary)
            .background(isEnabled ? SATStyle.surface : SATStyle.disabled, in: RoundedRectangle(cornerRadius: 12))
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
                              lineWidth: isSelected ? 2.2 : 1.8)
            if isSelected {
                Circle()
                    .fill(SATStyle.information)
                    .frame(width: 11.2, height: 11.2)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }
}

struct SATCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .satCardSurface()
    }
}

struct SATProductPlaceholder: View {
    // Same frame as approved product artwork in `SATProductArtwork`.
    var width: CGFloat = 88
    var height: CGFloat = 90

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
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(spacing: 16))
        layout {
            SATProductPlaceholder()
            VStack(alignment: .leading, spacing: 8) {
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
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .satCardSurface()
    }
}

struct SATConnectionCard: View {
    let bluetoothManager: BluetoothManager
    let device: DiscoveredDevice

    var body: some View {
        SATConnectionCardContent(phase: bluetoothManager.phase(on: device.peripheral),
                                 error: bluetoothManager.connectionErrors[device.id])
    }
}

/// Appearance of the connection card for a given phase, separate from
/// BluetoothManager so every state can be previewed.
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                Text(title)
                    .satFont(.status)
                    .fixedSize(horizontal: false, vertical: true)
                if phase == .ready {
                    // Centred in the loader's 30×30 frame so the card keeps
                    // its height when connecting turns into connected.
                    SATStyle.icon("SATBluetooth")
                        .resizable()
                        .frame(width: 14, height: 22)
                        .foregroundStyle(SATStyle.information)
                        .frame(width: 30, height: 30)
                        .accessibilityHidden(true)
                } else if phase == .connecting || phase == .preparing {
                    SATLoader(isActive: phase == .connecting || phase == .preparing)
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
        .padding(16)
    }

    private var title: LocalizedStringKey {
        switch phase {
        case .disconnected: "Не підключено"
        case .connecting: "Підключення…"
        case .preparing: "Підготовка обміну…"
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
    let title: LocalizedStringKey
    /// When true, the header stays transparent until the content scrolls
    /// beneath it, so the top shadow of the first card is not clipped at rest.
    var transparentUntilScrolled = false
    @State private var isScrolled = false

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
    let title: LocalizedStringKey
    var isTransparent = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ZStack {
            // One line at standard text sizes, shrinking slightly on narrow
            // iPhones; accessibility sizes may wrap so the text stays legible.
            // The 58 pt side insets clear the 14 + 44 pt back button on both
            // sides, keeping the title centred.
            Text(title)
                .satFont(.navigation)
                .foregroundStyle(SATStyle.ink)
                .multilineTextAlignment(.center)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.9)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 58)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button { dismiss() } label: {
                    Image("SATBack")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 7, height: 13)
                        .foregroundStyle(SATStyle.ink)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Назад")
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .padding(.vertical, 5)
        .background(isTransparent ? Color.clear : SATStyle.background)
    }
}
