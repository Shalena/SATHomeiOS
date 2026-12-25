import SwiftUI

struct AddDeviceScreen: View {
    let coordinator: Coordinator

    private var bluetooth: BluetoothManager { coordinator.bluetoothManager }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SATLayout.Screen.cardSpacing) {
                Text("Пристрої поруч")
                    .satFont(.screenTitle)
                if !bluetooth.bluetoothAvailable {
                    SATCard {
                        Label {
                            Text(bluetooth.statusMessage)
                                .satFont(.caption)
                        } icon: {
                            Image(systemName: "antenna.radiowaves.left.and.right.slash")
                        }
                        #if targetEnvironment(simulator)
                        Text("Для пошуку фізичного пристрою запустіть застосунок на iPhone.")
                            .satFont(.caption)
                            .foregroundStyle(SATStyle.secondary)
                        #endif
                    }
                } else if bluetooth.isScanning {
                    HStack {
                        SATLoader(isActive: bluetooth.isScanning)
                        Text("Пошук SAT-пристроїв…")
                            .satFont(.caption)
                    }
                } else if bluetooth.discoveredDevices.isEmpty {
                    ContentUnavailableView {
                        Label("Пристроїв SAT не знайдено", systemImage: "sensor")
                            .satFont(.section)
                    } description: {
                        Text("Перевірте, чи пристрій увімкнений і перебуває поруч.")
                            .satFont(.secondary)
                    }
                }

                ForEach(bluetooth.discoveredDevices) { device in
                    DiscoveredSATRow(
                        device: device,
                        hasConflict: bluetooth.identityConflicts.contains(device.id)
                    ) {
                        coordinator.showSecondView(device: device)
                    }
                }
            }
            .padding(.horizontal, SATLayout.Screen.horizontalInset)
            .padding(.top, 0)
            .padding(.bottom, SATLayout.Screen.bottomInset)
            .frame(maxWidth: SATLayout.Screen.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .modifier(SATNavigationTitle(title: "Додати пристрій"))
        .safeAreaInset(edge: .bottom) {
            Button("Повторити пошук") { bluetooth.startScan() }
                .buttonStyle(SATPrimaryButtonStyle())
                .disabled(!bluetooth.bluetoothAvailable || bluetooth.isScanning)
                .padding(.horizontal, SATLayout.Screen.horizontalInset)
                .padding(.vertical, SATLayout.Panel.verticalInset)
                .frame(maxWidth: SATLayout.Screen.maxContentWidth)
                .frame(maxWidth: .infinity)
        }
        .background(SATScreenBackground(showsHeaderMolecule: true))
        .task { bluetooth.startScan() }
        .onDisappear { bluetooth.stopScan() }
    }
}

private struct DiscoveredSATRow: View {
    let device: DiscoveredDevice
    let hasConflict: Bool
    let select: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var availableAction: Bool { device.isConnectable && !hasConflict }
    private var readyForAdding: Bool {
        availableAction && device.metadata?.isValid == true && device.metadata?.isOpenForAdding == true
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: SATLayout.DiscoveryRow.spacing))
            : AnyLayout(HStackLayout(alignment: .center, spacing: SATLayout.DiscoveryRow.spacing))
        Button(action: select) {
            layout {
                SATStyle.icon("SATBluetooth")
                    .resizable()
                    .frame(width: SATLayout.DiscoveryRow.glyph.width, height: SATLayout.DiscoveryRow.glyph.height)
                    .foregroundStyle(SATStyle.secondary)
                    .frame(width: SATLayout.DiscoveryRow.iconTile, height: SATLayout.DiscoveryRow.iconTile)
                    .background(SATStyle.disabled, in: RoundedRectangle(cornerRadius: SATLayout.Radius.iconTile))
                    .accessibilityHidden(true)
                if dynamicTypeSize.isAccessibilitySize {
                    Rectangle().fill(SATStyle.border).frame(height: SATLayout.Size.hairline)
                } else {
                    Rectangle().fill(SATStyle.border)
                        .frame(width: SATLayout.Size.hairline, height: SATLayout.DiscoveryRow.dividerHeight)
                }
                VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
                    Text("Пристрій SAT").satFont(.device)
                    if let metadata = device.metadata {
                        Text("S/N: \(metadata.serialNumber.formatted(.number.grouping(.never)))")
                            .satFont(.caption).foregroundStyle(SATStyle.secondary)
                    }
                    Text(discoveryStatus)
                        .satFont(.status)
                        .foregroundStyle(readyForAdding ? SATStyle.addReady : SATStyle.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if availableAction {
                    Image(systemName: "chevron.right").foregroundStyle(SATStyle.secondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(SATLayout.DiscoveryRow.padding)
            .frame(maxWidth: .infinity, minHeight: SATLayout.DiscoveryRow.minHeight, alignment: .leading)
            .satCardSurface()
        }
        .buttonStyle(.plain)
        .disabled(!device.isConnectable || hasConflict)
    }

    private var discoveryStatus: LocalizedStringKey {
        if hasConflict { return "Знайдено кілька пристроїв з однаковим серійним номером." }
        if !device.isConnectable { return "Пристрій зайнятий. Зачекайте та повторіть пошук." }
        guard let metadata = device.metadata else {
            return device.serviceData == nil
                ? "Очікуємо інформацію про пристрій."
                : "Формат даних пристрою не підтримується."
        }
        if !metadata.isValid { return "Некоректні дані пристрою." }
        if metadata.isOpenForAdding { return "Готовий до додавання" }
        return metadata.flags & 0x01 != 0 ? "Пристрій уже належить дому" : "Вікно додавання закрито"
    }
}
