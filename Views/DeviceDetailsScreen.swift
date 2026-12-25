import SwiftUI

struct DeviceDetailsScreen: View {
    let coordinator: Coordinator
    let device: DiscoveredDevice
    @State private var showHomeForm = false

    private var bluetooth: BluetoothManager { coordinator.bluetoothManager }
    private var phase: SATConnectionPhase { bluetooth.phase(on: device.peripheral) }
    private var isSaved: Bool { coordinator.isSaved(device) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SATLayout.Screen.cardSpacing) {
                SATDeviceIdentityView(
                    serialNumber: device.metadata?.serialNumber,
                    productID: device.metadata?.productID
                )
                SATConnectionCard(bluetoothManager: bluetooth, device: device)

                if isSaved, let home = coordinator.home {
                    SATCard {
                        Text("Дім")
                            .satFont(.caption)
                            .foregroundStyle(SATStyle.secondary)
                        Text(home.name)
                            .satFont(.section)
                    }
                } else {
                    SATCard {
                        Text("Додавання до дому")
                            .satFont(.section)
                        Text(addingDescription)
                            .satFont(.body)
                            .foregroundStyle(SATStyle.secondary)
                    }
                }


            }
            .padding(.horizontal, SATLayout.Screen.horizontalInset)
            .padding(.top, SATLayout.DeviceDetails.topInset)
            .padding(.bottom, SATLayout.Screen.bottomInset)
            .frame(maxWidth: SATLayout.Screen.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .background(SATScreenBackground())
        .modifier(SATNavigationTitle(title: "Інформація про пристрій", transparentUntilScrolled: true))
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: SATLayout.Panel.spacing) {
                if phase == .failed || phase == .disconnected {
                    Button("Підключитися") { bluetooth.connect(device.peripheral) }
                        .buttonStyle(SATPrimaryButtonStyle())
                }

                if phase == .ready {
                    if isSaved {
                        Button("Обмін даними") {
                            coordinator.path.append(.exchange(device))
                        }
                        .buttonStyle(SATPrimaryButtonStyle())
                    } else {
                        Button("Додати до дому") { showHomeForm = true }
                            .buttonStyle(SATPrimaryButtonStyle())
                            .disabled(device.metadata?.isOpenForAdding != true)
                    }
                    #if DEBUG
                    Button {
                        coordinator.path.append(.wifiTest(device))
                    } label: {
                        Text(verbatim: "Wi-Fi (тест)")
                    }
                    .buttonStyle(SATSecondaryButtonStyle())
                    .accessibilityIdentifier("openWiFiTest")
                    #endif
                    Button("Від’єднатися", role: .destructive) {
                        bluetooth.disconnect(device.peripheral)
                    }
                    .buttonStyle(SATSecondaryButtonStyle(foreground: SATStyle.accent))
                }
            }
            .padding(.horizontal, SATLayout.Screen.horizontalInset)
            .padding(.vertical, SATLayout.Panel.verticalInset)
            .background(SATPanelBackground())
        }
        .task {
            if phase == .disconnected { bluetooth.connect(device.peripheral) }
        }
        .sheet(isPresented: $showHomeForm) {
            CreateHomeSheet(coordinator: coordinator, device: device)
        }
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
            && coordinator.bluetoothManager.phase(on: device.peripheral) == .ready
    }
}
