import SwiftUI

enum SATMotionGeometry {
    static let loaderPeriod: TimeInterval = 1.92
    static let pulsePeriod: TimeInterval = 1.6
    static let loaderViewBox = CGRect(x: -16, y: -30, width: 820, height: 820)
    static let loaderPivot = CGPoint(x: 394, y: 380)

    static func loaderAngle(elapsed: TimeInterval, reduceMotion: Bool) -> Double {
        guard !reduceMotion else { return 90 }
        return 90 + (max(0, elapsed).truncatingRemainder(dividingBy: loaderPeriod) / loaderPeriod) * 360
    }

    static func pulse(elapsed: TimeInterval, reduceMotion: Bool) -> (opacity: Double, scale: Double) {
        guard !reduceMotion else { return (1, 1) }
        let phase = max(0, elapsed).truncatingRemainder(dividingBy: pulsePeriod) / pulsePeriod
        let eased = (1 - cos(phase * 2 * .pi)) / 2
        return (0.48 + 0.52 * eased, 0.985 + 0.04 * eased)
    }
}

struct SATLoader: View {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var appeared = false
    @State private var epoch = Date()

    private var running: Bool { isActive && appeared && scenePhase == .active }
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !running || reduceMotion)) { context in
            ZStack {
                Image("SATLoaderRing")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .rotationEffect(.degrees(SATMotionGeometry.loaderAngle(
                        elapsed: running ? context.date.timeIntervalSince(epoch) : 0,
                        reduceMotion: reduceMotion || !running)), anchor: .center)
                Image("SATLoaderAnchor")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
            }
        }
        .foregroundStyle(SATStyle.information)
        .frame(width: SATLayout.Size.statusIcon, height: SATLayout.Size.statusIcon)
        .accessibilityHidden(true)
        .onAppear { epoch = .now; appeared = true }
        .onDisappear { appeared = false }
        .onChange(of: running) { _, active in if active { epoch = .now } }
        .onChange(of: reduceMotion) { _, _ in epoch = .now }
    }
}

struct SATPulse: View {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var appeared = false
    @State private var epoch = Date()

    private var running: Bool { isActive && appeared && scenePhase == .active }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !running || reduceMotion)) { context in
            let values = SATMotionGeometry.pulse(elapsed: context.date.timeIntervalSince(epoch), reduceMotion: reduceMotion)
            Image("SATBrandMolecule")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: SATLayout.Product.pulse, height: SATLayout.Product.pulse)
                .foregroundStyle(SATStyle.information)
                .scaleEffect(values.scale)
                .opacity(running ? values.opacity : 0)
        }
        .frame(width: SATLayout.Product.pulse, height: SATLayout.Product.pulse)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .onAppear { epoch = .now; appeared = true }
        .onDisappear { appeared = false }
        .onChange(of: running) { _, active in if active { epoch = .now } }
        .onChange(of: reduceMotion) { _, _ in epoch = .now }
    }
}

#Preview("I19 motion — isolated active-operation fixtures") {
    VStack(spacing: 32) {
        SATLoader(isActive: true)
        SATPulse(isActive: true)
    }
    .padding(32)
    .background(SATStyle.background)
}
