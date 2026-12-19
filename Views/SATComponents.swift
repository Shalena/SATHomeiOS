import SwiftUI
import CoreText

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

    static func font(_ size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        // Inter is a variable font; set its weight axis explicitly on iOS.
        let axisWeight: CGFloat = weight == .bold ? 700 : weight == .semibold ? 600 : weight == .medium ? 500 : 400
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: "InterVariable",
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [NSNumber(value: 0x77676874): NSNumber(value: Double(axisWeight))]
        ])
        let font = UIFont(descriptor: descriptor, size: size)
        return Font(UIFontMetrics(forTextStyle: .body).scaledFont(for: font))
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
            .font(SATStyle.font(16, weight: .semibold))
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
            .font(SATStyle.font(16, weight: .semibold))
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
            .font(SATStyle.font(size * 0.23, weight: .bold))
            .foregroundStyle(SATStyle.secondary)
            .frame(width: size, height: size)
            .background(SATStyle.border, in: RoundedRectangle(cornerRadius: 14))
            .accessibilityHidden(true)
    }
}

struct SATDeviceIdentityView: View {
    let serialNumber: UInt32?
    let productID: UInt16?

    var body: some View {
        HStack(spacing: 16) {
            SATProductPlaceholder(size: 92)
            VStack(alignment: .leading, spacing: 8) {
                Text("Пристрій SAT")
                    .font(SATStyle.font(23, weight: .bold, relativeTo: .title2))
                if let serialNumber {
                    Text("S/N: \(serialNumber.formatted(.number.grouping(.never)))")
                        .font(SATStyle.font(14))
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
                    .font(SATStyle.font(16, weight: .semibold))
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
                    .font(SATStyle.font(13))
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
                .font(SATStyle.font(16, weight: .bold))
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
                        .font(SATStyle.font(20, weight: .bold, relativeTo: .headline))
                        .foregroundStyle(SATStyle.ink)
                }
            }
            .toolbarBackground(SATStyle.surface, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
}
