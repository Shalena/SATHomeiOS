import SwiftUI
import SATProducts
import SATProtocol

struct DeviceDetailsScreen: View {
    let coordinator: Coordinator
    let device: DiscoveredDevice
    /// Found by reading `RGBLightSettings` when the advertisement had no SAT Data yet.
    @State private var detectedProductID: UInt16?
    @State private var didStartConnection = false

    private var sessions: SATDeviceSessions { coordinator.sessions }
    private var phase: SATConnectionPhase { sessions.phase(device.id) }
    private var productID: UInt16? {
        device.metadata?.productID
            ?? sessions.discoveredDevices.first { $0.id == device.id }?.metadata?.productID
            ?? detectedProductID
    }
    private var product: SATProductRegistry.Presentation? {
        SATProductRegistry().presentation(for: productID)
    }

    var body: some View {
        VStack(spacing: SATLayout.DeviceCard.spacing) {
            DeviceDetailsCard(
                name: device.name,
                product: product,
                phase: phase
            ) {
                coordinator.path.append(.deviceSettings(device))
            }

            connectionStatus

            DeviceControlView {
                switch product?.controls {
                case .rgbLight:
                    // One SATClient per connection, shared by RGB, Wi-Fi and time. A new
                    // client after a reconnection reads the light state again.
                    if let client = sessions.client(for: device.id) {
                        RGBLightControlView(sessionClient: client)
                    } else {
                        RGBLightControlView(model: RGBLightViewModel())
                    }
                case nil:
                    EmptyView()
                }
            }
        }
        // Product unknown at connecting: a successful read of the light means RGB Light.
        .task(id: sessions.client(for: device.id).map(ObjectIdentifier.init)) {
            guard productID == nil, let client = sessions.client(for: device.id) else { return }
            if (try? await client.settings.read(RGBLightSettings.isOn)) != nil {
                detectedProductID = RGBLight.productID
            }
        }
        .padding(.horizontal, SATLayout.Screen.horizontalInset)
        .padding(.top, SATLayout.DeviceDetails.topInset)
        .frame(maxWidth: SATLayout.Screen.maxContentWidth)
        .frame(maxWidth: .infinity)
        .background(SATScreenBackground())
        .modifier(SATNavigationTitle(title: "Інформація про пристрій", transparentUntilScrolled: true))
        .task {
            // Normally connecting has started at the tap (`showSecondView`). Only the first
            // appearance: after «Від'єднатися» in the settings the screen does not reconnect.
            guard !didStartConnection else { return }
            didStartConnection = true
            if phase == .disconnected { sessions.connect(device.id, mode: .control) }
        }
        .alert("Знайдіть пристрій поблизу", isPresented: Binding(
            get: { sessions.unknownDeviceIDs.contains(device.id) },
            set: { if !$0 { sessions.dismissUnknownDevice(device.id) } }
        )) {
            Button("Знайти пристрій") { coordinator.path.append(.addDevice) }
            Button("Скасувати", role: .cancel) {}
        } message: {
            Text("Увімкніть Bluetooth і повторіть пошук цього SAT-пристрою.")
        }
    }
}

extension DeviceDetailsScreen {
    /// Connecting, a lost connection and a failure are shown on the screen itself.
    @ViewBuilder fileprivate var connectionStatus: some View {
        switch phase {
        case .connecting:
            Text(sessions.reconnectingIDs.contains(device.id) ? "Зв’язок втрачено. Перепідключення…" : "Підключення…")
                .satFont(.status)
                .foregroundStyle(SATStyle.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .failed, .disconnected:
            VStack(alignment: .leading, spacing: SATLayout.Card.contentSpacing) {
                if let error = sessions.connectionErrors[device.id] {
                    Text(error).satFont(.status).foregroundStyle(SATStyle.warningTitle)
                }
                Button("Повторити") { sessions.connect(device.id, mode: .control) }
                    .buttonStyle(SATPrimaryButtonStyle())
                    .disabled(!sessions.bluetoothAvailable)
            }
        case .ready:
            EmptyView()
        }
    }
}

/// Hosts the controls supplied by a device presentation below its identity card.
struct DeviceControlView<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct DeviceDetailsCard: View {
    let name: String?
    let product: SATProductRegistry.Presentation?
    let phase: SATConnectionPhase
    let openSettings: () -> Void

    var body: some View {
        HStack(spacing: SATLayout.DeviceCard.spacing) {
            if let artwork = product?.artwork {
                Image(artwork.rawValue)
                    .resizable()
                    .scaledToFit()
                    .frame(width: SATLayout.DeviceDetails.artworkSize, height: SATLayout.DeviceDetails.artworkSize)
                    .accessibilityHidden(true)
            } else {
                SATProductPlaceholder(width: SATLayout.DeviceDetails.artworkSize,
                                      height: SATLayout.DeviceDetails.artworkSize)
            }

            Rectangle()
                .fill(SATStyle.border)
                .frame(width: SATLayout.Size.hairline, height: SATLayout.DeviceDetails.dividerHeight)
                .accessibilityHidden(true)

            Group {
                if let name, !name.isEmpty {
                    Text(verbatim: name)
                } else {
                    Text(product?.name ?? "Пристрій SAT")
                }
            }
            .satFont(.device)
            .foregroundStyle(SATStyle.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)

            statusIcon

            Button(action: openSettings) {
                Image("SATSettingsVector")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: SATLayout.DeviceDetails.settingsGlyph, height: SATLayout.DeviceDetails.settingsGlyph)
                    .foregroundStyle(SATStyle.ink)
                    .frame(width: SATLayout.Size.minTapTarget, height: SATLayout.Size.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Налаштування")
        }
        .padding(.horizontal, SATLayout.DeviceDetails.horizontalPadding)
        .padding(.vertical, SATLayout.Settings.rowVerticalPadding)
        .satCardSurface()
    }

    private var statusIcon: some View {
        Group {
            switch phase {
            case .ready:
                SATStyle.icon("SATBluetooth")
                    .resizable()
                    .frame(width: SATLayout.Size.bluetoothGlyph.width, height: SATLayout.Size.bluetoothGlyph.height)
                    .foregroundStyle(SATStyle.information)
            case .connecting:
                SATLoader(isActive: true)
            case .disconnected:
                Image(systemName: "link.slash")
                    .foregroundStyle(SATStyle.unavailable)
            case .failed:
                Image(systemName: "exclamationmark.circle")
                    .foregroundStyle(SATStyle.warningTitle)
            }
        }
        .frame(width: SATLayout.Size.statusIcon, height: SATLayout.Size.statusIcon)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(phase.statusTitle))
        .accessibilityValue(Text("Bluetooth"))
    }
}

struct DeviceSettingsScreen: View {
    let coordinator: Coordinator
    let device: DiscoveredDevice
    @State private var showHomeForm = false
    @State private var confirmRemoval = false
    @State private var showRemovalError = false

    private var sessions: SATDeviceSessions { coordinator.sessions }
    private var phase: SATConnectionPhase { sessions.phase(device.id) }
    private var isSaved: Bool { coordinator.isSaved(device) }

    var body: some View {
        ScrollView {
            VStack(spacing: SATLayout.Screen.cardSpacing) {
                informationCard

                if phase == .ready {
                    actionsCard
                } else if phase == .disconnected || phase == .failed {
                    Button("Підключитися") {
                        sessions.connect(device.id, mode: .control)
                    }
                        .buttonStyle(SATPrimaryButtonStyle())
                }

                if isSaved {
                    removeCard
                }
            }
            .padding(.horizontal, SATLayout.Screen.horizontalInset)
            .padding(.top, SATLayout.DeviceDetails.topInset)
            .padding(.bottom, SATLayout.Screen.bottomInset)
            .frame(maxWidth: SATLayout.Screen.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .background(SATScreenBackground())
        .modifier(SATNavigationTitle(title: "Налаштування", transparentUntilScrolled: true))
        .sheet(isPresented: $showHomeForm) {
            CreateHomeSheet(coordinator: coordinator, device: device)
        }
        .confirmationDialog("Видалити пристрій з дому?", isPresented: $confirmRemoval, titleVisibility: .visible) {
            Button("Видалити пристрій", role: .destructive) {
                if coordinator.removeDeviceFromHome(device) {
                    coordinator.path.removeAll()
                } else {
                    showRemovalError = true
                }
            }
            Button("Скасувати", role: .cancel) {}
        } message: {
            Text("Пристрій зникне зі списку дому, з’єднання буде завершено. Щоб повернути його, додайте пристрій знову.")
        }
        .alert("Не вдалося видалити пристрій", isPresented: $showRemovalError) {
            Button("Гаразд", role: .cancel) {}
        }
    }

    /// Available in any connection state: a device that cannot be reached can be removed too.
    private var removeCard: some View {
        actionRow("Видалити пристрій", role: .destructive) { confirmRemoval = true }
            .accessibilityIdentifier("removeDevice")
            .satCardSurface()
    }

    private var informationCard: some View {
        VStack(spacing: 0) {
            let serial = device.metadata?.serialNumber.formatted(.number.grouping(.never))
            infoRow("Серійний номер", value: Text(verbatim: serial ?? "—"))
            divider
            infoRow("Статус", value: Text(phase.statusTitle), isStatus: true)
            if let error = sessions.connectionErrors[device.id] {
                Text(error)
                    .satFont(.caption)
                    .foregroundStyle(phase == .failed ? SATStyle.warningTitle : SATStyle.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, SATLayout.Header.horizontalPadding)
                    .padding(.bottom, SATLayout.Settings.rowVerticalPadding)
            }
            divider
            if isSaved, let home = coordinator.home {
                infoRow("Дім", value: Text(verbatim: home.name))
            } else {
                infoRow("Дім", value: Text(addingDescription))
            }
        }
        .satCardSurface()
    }

    private var actionsCard: some View {
        VStack(spacing: 0) {
            if isSaved {
                actionRow("Обмін даними", navigates: true) {
                    coordinator.path.append(.exchange(device))
                }
            } else {
                actionRow("Додати до дому", navigates: true) { showHomeForm = true }
                    .disabled(device.metadata?.isOpenForAdding != true)
            }
            #if DEBUG
            divider
            actionRow("Wi-Fi (тест)", navigates: true) {
                coordinator.path.append(.wifiTest(device))
            }
            .accessibilityIdentifier("openWiFiTest")
            #endif
            divider
            actionRow("Від’єднатися", role: .destructive) {
                sessions.disconnect(device.id)
            }
        }
        .satCardSurface()
    }

    private var divider: some View {
        Rectangle()
            .fill(SATStyle.border.opacity(SATLayout.DeviceSettings.dividerOpacity))
            .frame(height: SATLayout.Size.hairline)
            .padding(.horizontal, SATLayout.Header.horizontalPadding)
            .accessibilityHidden(true)
    }

    private func infoRow(_ label: LocalizedStringKey, value: Text, isStatus: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: SATLayout.Card.contentSpacing) {
            Text(label)
                .satFont(.body)
                .foregroundStyle(SATStyle.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            value
                .satFont(isStatus && phase == .ready ? .status : .body,
                         weightOverride: SATTypography.button.weight)
                .foregroundStyle(isStatus && phase == .ready ? SATStyle.connectedText : SATStyle.ink)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .modifier(DeviceSettingsRowLayout())
        .accessibilityElement(children: .combine)
    }

    private func actionRow(
        _ title: LocalizedStringKey,
        navigates: Bool = false,
        role: ButtonRole? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(role: role, action: action) {
            HStack(spacing: SATLayout.Card.contentSpacing) {
                Text(title)
                    .satFont(.button)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if navigates {
                    Image(systemName: "chevron.right")
                        .font(.system(size: SATLayout.DiscoveryRow.chevron, weight: .semibold))
                        .foregroundStyle(SATStyle.secondary)
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(role == .destructive ? SATStyle.accent : SATStyle.ink)
            .modifier(DeviceSettingsRowLayout())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(DeviceSettingsActionAvailability())
    }

    private var addingDescription: LocalizedStringKey {
        guard let metadata = device.metadata else {
            return "Поверніться до пошуку та дочекайтеся інформації про пристрій."
        }
        guard metadata.isValid else { return "Не вдалося прочитати коректні дані пристрою." }
        if metadata.isOpenForAdding {
            return coordinator.home == nil
                ? "Створіть дім і додайте цей пристрій."
                : "Додайте пристрій до вашого дому."
        }
        return metadata.flags & 0x01 != 0
            ? "Пристрій уже належить дому."
            : "Відкрийте вікно додавання на пристрої та повторіть пошук."
    }
}

private struct DeviceSettingsRowLayout: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, SATLayout.Header.horizontalPadding)
            .padding(.vertical, SATLayout.Settings.rowVerticalPadding)
            .frame(minHeight: SATLayout.Size.minTapTarget)
    }
}

private struct DeviceSettingsActionAvailability: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content.opacity(isEnabled ? 1 : 0.5)
    }
}

private struct CreateHomeSheet: View {
    let coordinator: Coordinator
    let device: DiscoveredDevice
    @Environment(\.dismiss) private var dismiss
    @State private var homeName = "Мій дім"
    @State private var showError = false

    var body: some View {
        NavigationStack {
            Form {
                if let home = coordinator.home {
                    Section {
                        Text(home.name)
                            .satFont(.body)
                    } header: {
                        Text("Дім").satFont(.caption)
                    }
                } else {
                    Section {
                        TextField("Назва дому", text: $homeName, prompt: Text("Назва дому").foregroundStyle(SATStyle.secondary))
                            .satFont(.body)
                            .textInputAutocapitalization(.sentences)
                    } header: {
                        Text("Назва дому")
                            .satFont(.caption)
                    } footer: {
                        Text("Від 1 до 50 символів.")
                            .satFont(.caption)
                            .foregroundStyle(SATStyle.secondary)
                    }
                }
                Section {
                    Label("Пристрій SAT", systemImage: "sensor")
                        .satFont(.device)
                    Button("Додати пристрій") {
                        guard coordinator.addDeviceToHome(device, named: homeName) else {
                            showError = true
                            return
                        }
                        // Completing onboarding returns to HOME; opening the saved
                        // device then starts a fresh details route.
                        dismiss()
                        coordinator.path = []
                    }
                    .satFont(.button)
                    .disabled(!canAdd)
                }
            }
            .scrollContentBackground(.hidden)
            .background(SATStyle.background)
            .foregroundStyle(SATStyle.ink)
            .navigationTitle(coordinator.home == nil ? "Створити дім" : "Додати до дому")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(coordinator.home == nil ? "Створити дім" : "Додати до дому")
                        .satFont(.navigation)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Скасувати") { dismiss() }
                }
            }
            .alert("Не вдалося додати пристрій", isPresented: $showError) {
                Button("Гаразд", role: .cancel) {}
            } message: {
                Text("Перевірте підключення та назву дому й спробуйте ще раз.")
            }
        }
        .tint(SATStyle.information)
    }

    private var canAdd: Bool {
        let count = homeName.trimmingCharacters(in: .whitespacesAndNewlines).count
        return (coordinator.home != nil || (1...50).contains(count))
            && coordinator.sessions.phase(device.id) == .ready
    }
}
