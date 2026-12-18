import SwiftUI
import CoreText

enum SATStyle {
    static let accent = Color("AccentColor")
    static let ink = Color(red: 23 / 255, green: 24 / 255, blue: 28 / 255)
    static let secondary = Color(red: 98 / 255, green: 101 / 255, blue: 112 / 255)
    static let card = Color(white: 246 / 255)
    static let control = Color(red: 243 / 255, green: 244 / 255, blue: 246 / 255)
    static let connected = Color(red: 237 / 255, green: 248 / 255, blue: 240 / 255)
    static let connectedText = Color(red: 24 / 255, green: 114 / 255, blue: 60 / 255)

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

struct SATPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(SATStyle.font(16, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 22)
            .padding(.vertical, 16)
            .foregroundStyle(isEnabled ? .white : Color(white: 0.53))
            .background(isEnabled ? SATStyle.accent : Color(white: 0.91), in: RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct SATSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(SATStyle.font(16, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 22)
            .padding(.vertical, 16)
            .foregroundStyle(SATStyle.ink)
            .background(SATStyle.control, in: RoundedRectangle(cornerRadius: 12))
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
            .foregroundStyle(Color(white: 0.4))
            .frame(width: size, height: size)
            .background(Color(white: 231 / 255), in: RoundedRectangle(cornerRadius: 14))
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
                    Image("SATBluetooth")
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
        .foregroundStyle(phase == .ready ? SATStyle.connectedText : SATStyle.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(phase == .ready ? SATStyle.connected : SATStyle.card, in: RoundedRectangle(cornerRadius: 12))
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
            .toolbarBackground(.white, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
}
