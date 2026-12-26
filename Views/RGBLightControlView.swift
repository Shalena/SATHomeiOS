import SwiftUI
import SATProtocol

/// Shows the RGB Light state read from the device. Nothing is stored locally:
/// each live session (SATClient) gets its own view model, so opening the screen
/// and every reconnect (a new client) start with a fresh read of isOn, color and brightness.
struct RGBLightControlView: View {
    private let sessionClient: SATClient?
    private let rate: RGBLightUpdateRate
    private let model: RGBLightViewModel?

    init(model: RGBLightViewModel) {
        self.model = model
        sessionClient = nil
        rate = .hz25
    }

    init(sessionClient: SATClient, rate: RGBLightUpdateRate = .hz25) {
        self.sessionClient = sessionClient
        self.rate = rate
        model = nil
    }

    var body: some View {
        if let sessionClient {
            RGBLightSessionView(client: sessionClient, rate: rate)
                // A new client identity resets the session state and triggers a new initial read.
                .id(ObjectIdentifier(sessionClient))
        } else {
            RGBLightSessionView(model: model ?? RGBLightViewModel())
        }
    }
}

private struct RGBLightSessionView: View {
    @State private var model: RGBLightViewModel

    init(model: RGBLightViewModel) {
        _model = State(initialValue: model)
    }

    init(client: SATClient, rate: RGBLightUpdateRate) {
        _model = State(initialValue: RGBLightViewModel(
            controller: RGBLightSATControl(client: client),
            rate: rate,
            supportsSaving: true
        ))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: SATLayout.Screen.cardSpacing) {
                SATCard {
                    Text("RGB Light").satFont(.section)
                    if let selection = model.desired {
                        controls(selection)
                            .disabled(!model.canEdit)
                    }

                    if model.operationFailed {
                        HStack {
                            Text("Could not apply changes")
                                .satFont(.status)
                                .foregroundStyle(SATStyle.warningTitle)
                            Spacer()
                            Button("Закрити", action: model.dismissOperationError)
                                .satFont(.button)
                        }
                    } else {
                        Text(statusTitle)
                            .satFont(.status)
                            .foregroundStyle(SATStyle.secondary)
                    }
                    if let confirmed = model.confirmed, confirmed != model.desired {
                        LabeledContent("Confirmed brightness") {
                            Text(confirmed.brightness, format: .percent.precision(.fractionLength(0)))
                        }
                        .satFont(.body)
                    }
                    Button("Save as default", action: model.saveDefaults)
                        .buttonStyle(SATPrimaryButtonStyle())
                        .disabled(!model.canSave)
                    if let result = model.saveResult {
                        Text(saveTitle(result)).satFont(.status)
                    }
                }
            }
            .padding(.horizontal, SATLayout.Screen.horizontalInset)
            .padding(.bottom, SATLayout.Screen.bottomInset)
        }
        // Keep clipping at the scroll viewport, with room for shadows beside the card.
        .padding(.horizontal, -SATLayout.Screen.horizontalInset)
        // Starts with a device read on every appearance (including return from a pushed screen),
        // then re-reads while idle. The task is cancelled when the view goes away.
        .task { await model.monitor() }
    }

    private func controls(_ selection: RGBLightSelection) -> some View {
        VStack(spacing: SATLayout.Screen.cardSpacing) {
            Toggle("Light power", isOn: Binding(get: { selection.power }, set: { model.setPower($0) }))
                .tint(SATStyle.information)
                .satFont(.body)

            HStack {
                Circle()
                    .fill(Color(hue: selection.hue, saturation: selection.saturation, brightness: 1))
                    .frame(width: SATLayout.Size.minTapTarget, height: SATLayout.Size.minTapTarget)
                    .overlay(Circle().strokeBorder(SATStyle.border))
                    .accessibilityHidden(true)
                LabeledContent("Last measured color rate") {
                    if let rate = model.lastMeasuredColorRate {
                        Text(
                            Measurement(value: rate, unit: UnitFrequency.hertz),
                            format: .measurement(width: .abbreviated, numberFormatStyle: .number.precision(.fractionLength(1)))
                        )
                    } else {
                        Text(verbatim: "—")
                    }
                }
                .satFont(.body)
            }

            RGBLightColorWheel(hue: selection.hue, saturation: selection.saturation,
                               onChange: { model.setColor(hue: $0, saturation: $1) },
                               onEditingChanged: { model.setEditing(.color, $0) })
                .frame(maxWidth: SATLayout.RGBLight.wheel)
                .frame(maxWidth: .infinity)

            VStack(alignment: .leading) {
                LabeledContent("Brightness") {
                    Text(selection.brightness, format: .percent.precision(.fractionLength(0)))
                }
                // Offset the logarithmic curve so the slider includes zero brightness.
                let brightnessScale = 99.0
                let sliderValue = Binding(
                    get: { log1p(selection.brightness * brightnessScale) / log1p(brightnessScale) },
                    set: { model.setBrightness(expm1($0 * log1p(brightnessScale)) / brightnessScale) }
                )
                Slider(value: sliderValue, in: 0...1) {
                    Text("Brightness")
                } onEditingChanged: {
                    model.setEditing(.brightness, $0)
                }
                .tint(SATStyle.information)
                .accessibilityValue(Text(selection.brightness, format: .percent.precision(.fractionLength(0))))
            }
            .satFont(.body)
        }
    }

    private var statusTitle: LocalizedStringKey {
        switch model.status {
        case .unavailable: "Light control unavailable"
        case .idle: "Device state"
        case .pending: "Applying changes…"
        case .stale: "Last known state"
        case .failed: "No device data"
        }
    }

    private func saveTitle(_ result: RGBLightPersistenceResult) -> LocalizedStringKey {
        switch result {
        case .accepted: "Save accepted"
        case .acceptedWithStorageError: "Values accepted; device reports a storage error"
        case .rejected: "Defaults were not saved"
        case .partialFailure: "Defaults partially saved"
        case .unknown: "Save outcome unknown"
        }
    }
}

private struct RGBLightColorWheel: View {
    let hue: Double
    let saturation: Double
    let onChange: (Double, Double) -> Void
    let onEditingChanged: (Bool) -> Void
    @GestureState private var isDragging = false

    var body: some View {
        GeometryReader { geometry in
            let radius = geometry.size.width / 2
            let angle = hue * 2 * Double.pi
            Circle()
                .fill(AngularGradient(colors: (0...12).map {
                    Color(hue: Double($0) / 12, saturation: 1, brightness: 1)
                }, center: .center))
                .overlay {
                    Circle().fill(RadialGradient(colors: [.white, .clear], center: .center,
                                                 startRadius: 0, endRadius: radius))
                }
                .overlay {
                    Circle()
                        .strokeBorder(.white, lineWidth: 2)
                        .background(Circle().strokeBorder(.black.opacity(0.6), lineWidth: 4))
                        .frame(width: SATLayout.RGBLight.marker, height: SATLayout.RGBLight.marker)
                        .position(x: radius + cos(angle) * saturation * radius,
                                  y: radius + sin(angle) * saturation * radius)
                        .allowsHitTesting(false)
                }
                .gesture(DragGesture(minimumDistance: 0).updating($isDragging) { _, isDragging, _ in
                    isDragging = true
                }.onChanged {
                    onEditingChanged(true)
                    let x = $0.location.x - radius
                    let y = $0.location.y - radius
                    let rotation = atan2(y, x) / (2 * Double.pi)
                    onChange(rotation < 0 ? rotation + 1 : rotation, min(1, hypot(x, y) / radius))
                })
        }
        .aspectRatio(1, contentMode: .fit)
        .onChange(of: isDragging) { _, dragging in
            if !dragging { onEditingChanged(false) }
        }
        .accessibilityRepresentation {
            Slider(value: Binding(get: { hue }, set: { onChange($0, saturation) }), in: 0...1, step: 0.01) {
                Text("Hue")
            }
            Slider(value: Binding(get: { saturation }, set: { onChange(hue, $0) }), in: 0...1, step: 0.01) {
                Text("Saturation")
            }
        }
    }
}

#if DEBUG
@MainActor
private final class RGBLightPreviewController: RGBLightControlling {
    private var selection = RGBLightSelection(power: true, hue: 0.56, saturation: 0.7, brightness: 0.65)

    func readState() async throws -> RGBLightSelection { selection }

    func apply(_ selection: RGBLightSelection, fields: RGBLightFields) async throws {
        try await Task.sleep(for: .milliseconds(120))
        if fields.contains(.power) { self.selection.power = selection.power }
        if fields.contains(.color) {
            self.selection.hue = selection.hue
            self.selection.saturation = selection.saturation
            self.selection.colorValue = selection.colorValue
        }
        if fields.contains(.brightness) { self.selection.brightness = selection.brightness }
    }

    func saveDefaults(_ observed: RGBLightSelection) async throws -> RGBLightPersistenceResult {
        .unknown
    }
}

private struct RGBLightProductPreview: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: SATLayout.DeviceCard.spacing) {
                DeviceDetailsCard(name: "RGB Light", product: nil, phase: .ready, openSettings: {})
                DeviceControlView {
                    RGBLightControlView(model: RGBLightViewModel(
                        controller: RGBLightPreviewController(),
                        supportsSaving: true
                    ))
                }
            }
            .padding(.top, SATLayout.DeviceDetails.topInset)
            .padding(.horizontal, SATLayout.Screen.horizontalInset)
            .background(SATScreenBackground())
            .modifier(SATNavigationTitle(title: "Інформація про пристрій", transparentUntilScrolled: true))
        }
        .foregroundStyle(SATStyle.ink)
    }
}

#Preview("RGB Light — Light") {
    RGBLightProductPreview().preferredColorScheme(.light)
}

#Preview("RGB Light — Dark") {
    RGBLightProductPreview().preferredColorScheme(.dark)
}

#Preview("RGB Light — unavailable") {
    DeviceControlView {
        RGBLightControlView(model: RGBLightViewModel())
    }
    .padding(.horizontal, SATLayout.Screen.horizontalInset)
    .background(SATScreenBackground())
}
#endif
