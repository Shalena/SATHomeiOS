import SwiftUI

struct AddDeviceScreen: View {
    let coordinator: Coordinator

    private var bluetooth: BluetoothManager { coordinator.bluetoothManager }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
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
                        ProgressView()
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
            .padding(.horizontal, 24)
            .padding(.top, 32)
            .padding(.bottom, 24)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .modifier(SATNavigationTitle(title: "Додати пристрій"))
        .toolbar { ToolbarItem(placement: .topBarTrailing) { SATInfoButton() } }
        .safeAreaInset(edge: .bottom) {
            Button("Повторити пошук") { bluetooth.startScan() }
                .buttonStyle(SATPrimaryButtonStyle())
                .disabled(!bluetooth.bluetoothAvailable || bluetooth.isScanning)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(SATStyle.surface)
        }
        .task { bluetooth.startScan() }
        .onDisappear { bluetooth.stopScan() }
    }
}

private struct DiscoveredSATRow: View {
    let device: DiscoveredDevice
    let hasConflict: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            SATCard {
                HStack {
                    SATProductPlaceholder(size: 64)
                    Text("Пристрій SAT")
                        .satFont(.device)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundStyle(SATStyle.secondary)
                }
                if let metadata = device.metadata {
                    Text("S/N: \(metadata.serialNumber.formatted(.number.grouping(.never)))")
                        .satFont(.caption)
                        .foregroundStyle(SATStyle.secondary)
                }
                Text(discoveryStatus)
                    .satFont(.caption)
                    .foregroundStyle(SATStyle.secondary)
            }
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
