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
    // Canonical sRGB values live only in the seven SAT Color Sets.
    static let accent = Color("SATRed")
    static let ink = Color("SATBlack")
    static let surface = Color("SATWhite")
    static let secondary = Color("SATGraphite")
    static let information = Color("SATTeal")
    static let border = Color("SATGray")
    static let card = Color("SATLightGray")
    static let control = card
    static let connected = information.opacity(0.08)
    static let connectedText = information

    @MainActor static func icon(_ name: String) -> Image {
        Image(uiImage: SATIconMask.image(named: name)).renderingMode(.template)
    }
}

/// Approved Typography Book. Point sizes are the standard Dynamic Type sizes.
enum SATTypography: String, CaseIterable {
    case homeTitle, screenTitle, navigation, section, device
    case body, secondary, caption, metric, button

    var pointSize: CGFloat {
        switch self {
        case .homeTitle: 28
        case .screenTitle: 24
        case .navigation: 20
        case .section: 18
        case .device, .body, .button: 16
        case .secondary: 14
        case .caption: 12
        case .metric: 32
        }
    }

    var textStyle: Font.TextStyle {
        switch self {
        case .homeTitle: .title
        case .screenTitle: .title2
        case .navigation: .headline
        case .section: .title3
        case .device: .headline
        case .body, .button: .body
        case .secondary: .subheadline
        case .caption: .caption
        case .metric: .largeTitle
        }
    }

    var isHeading: Bool {
        switch self {
        case .homeTitle, .screenTitle, .navigation, .section, .device: true
        default: false
        }
    }

    var postScriptName: String { isHeading ? "NunitoSans-12ptExtraLight" : "Montserrat-Thin" }
    var weight: CGFloat { isHeading ? 700 : self == .button ? 600 : 400 }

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
        content.font(Font(typography.uiFont(at: pointSize)))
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
            .frame(maxWidth: .infinity, minHeight: 22)
            .padding(.vertical, 16)
            .foregroundStyle(isEnabled ? SATStyle.surface : SATStyle.secondary)
            .background(isEnabled ? SATStyle.accent : SATStyle.border, in: RoundedRectangle(cornerRadius: 12))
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
            .frame(maxWidth: .infinity, minHeight: 22)
            .padding(.vertical, 16)
            .foregroundStyle(isEnabled ? SATStyle.ink : SATStyle.secondary)
            .background(isEnabled ? SATStyle.control : SATStyle.border, in: RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct SATCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(SATStyle.card, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct SATProductPlaceholder: View {
    var size: CGFloat = 64

    var body: some View {
        Text("SAT")
            // This hidden decorative placeholder behaves like an image; its
            // lettering stays inside the existing product silhouette until I18.
            .font(Font(SATTypography.device.uiFont(at: size * 0.23)))
            .foregroundStyle(SATStyle.secondary)
            .frame(width: size, height: size)
            .background(SATStyle.border, in: RoundedRectangle(cornerRadius: 14))
            .accessibilityHidden(true)
    }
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
            SATProductPlaceholder(size: 92)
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
        .background(SATStyle.card, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct SATConnectionCard: View {
    let bluetoothManager: BluetoothManager
    let device: DiscoveredDevice

    private var phase: SATConnectionPhase { bluetoothManager.phase(on: device.peripheral) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                Text(title)
                    .satFont(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                if phase == .ready {
                    SATStyle.icon("SATBluetooth")
                            .resizable()
                        .frame(width: 14, height: 22)
                        .accessibilityHidden(true)
                } else if phase == .connecting || phase == .preparing {
                    ProgressView()
                        .controlSize(.small)
                }
                Spacer(minLength: 0)
            }
            if let error = bluetoothManager.connectionErrors[device.id] {
                Text(error)
                    .satFont(.caption)
                    .foregroundStyle(SATStyle.secondary)
            }
        }
        .foregroundStyle(phase == .ready ? SATStyle.connectedText : phase == .failed ? SATStyle.accent : SATStyle.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(phase == .ready ? SATStyle.connected : phase == .failed ? SATStyle.accent.opacity(0.08) : SATStyle.card, in: RoundedRectangle(cornerRadius: 12))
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

struct SATInfoButton: View {
    @State private var showsInfo = false

    var body: some View {
        Button {
            showsInfo = true
        } label: {
            Text("i")
                .font(.system(size: 16, weight: .bold))
                .frame(width: 32, height: 32)
                .foregroundStyle(SATStyle.ink)
                .background(SATStyle.control, in: RoundedRectangle(cornerRadius: 14))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Про SAT Home")
        .alert("SAT Home", isPresented: $showsInfo) {
            Button("Гаразд", role: .cancel) {}
        } message: {
            Text("Додавайте SAT-пристрої до дому та обмінюйтеся з ними даними через Bluetooth.")
        }
    }
}

struct SATNavigationTitle: ViewModifier {
    let title: LocalizedStringKey

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .satFont(.navigation)
                        .foregroundStyle(SATStyle.ink)
                }
            }
            .toolbarBackground(SATStyle.surface, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
}
