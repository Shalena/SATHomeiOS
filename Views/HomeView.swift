import SwiftUI

struct HomeView: View {
    let coordinator: Coordinator
    @Environment(\.openURL) private var openURL
    @State private var showSearchSuggestion = false
    @State private var showSettings = false
    @AppStorage("homeDeviceLayout") private var isGrid = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                if coordinator.storageError {
                    Label("Не вдалося відкрити збережені дані дому.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(SATStyle.accent)
                        .padding(.top, 32)
                } else if let home = coordinator.home {
                    savedDevices(home)
                } else {
                    emptyHome
                }
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .background(SATStyle.surface)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                if coordinator.home == nil && !coordinator.storageError {
                    // Recovery is outside SC-001; keep the design affordance inactive.
                    Button("Відновити доступ") {}
                        .buttonStyle(SATSecondaryButtonStyle())
                        .disabled(true)
                        .accessibilityHint("Відновлення доступу поки недоступне")
                }
                Button("Додати пристрій") {
                    coordinator.path.append(.addDevice)
                }
                .buttonStyle(SATPrimaryButtonStyle())
                .disabled(coordinator.storageError)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 12)
            .background(SATStyle.surface)
        }
        .confirmationDialog("Налаштування", isPresented: $showSettings, titleVisibility: .visible) {
            Button("Налаштування Bluetooth і мови") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("Скасувати", role: .cancel) {}
        }
        .alert("Знайдіть пристрій поблизу", isPresented: $showSearchSuggestion) {
            Button("Знайти пристрій") { coordinator.path.append(.addDevice) }
            Button("Скасувати", role: .cancel) {}
        } message: {
            Text("Увімкніть Bluetooth і повторіть пошук цього SAT-пристрою.")
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 0) {
            HStack(alignment: .top, spacing: 2) {
                Text("SAT")
                    .font(SATStyle.font(25, weight: .bold, relativeTo: .title2))
                RoundedRectangle(cornerRadius: 3)
                    .fill(SATStyle.accent)
                    .frame(width: 7, height: 7)
                    .padding(.top, 4)
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("SAT Home")
            Spacer()
            #if DEBUG
            Button { coordinator.path.append(.devConsole) } label: {
                Label("Dev console", systemImage: "terminal")
                    .font(.caption.weight(.semibold))
                    .frame(minHeight: 44)
                    .padding(.horizontal, 12)
                    .background(SATStyle.control, in: RoundedRectangle(cornerRadius: 12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(SATStyle.border, lineWidth: 1)
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("openDevConsole")
            #endif
            Button { showSettings = true } label: {
                SATStyle.icon("SATSettings")
                    .frame(width: 24, height: 24)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Налаштування")
            SATInfoButton()
        }
        .frame(minHeight: 44)
    }

    private var emptyHome: some View {
        VStack(spacing: 0) {
            SATStyle.icon("SATEmptyHome")
                .frame(width: 48, height: 48)
                .accessibilityHidden(true)
            Text("У вас ще немає домів")
                .font(SATStyle.font(23, weight: .bold, relativeTo: .title2))
                .padding(.top, 27)
            Text("Додайте перший пристрій або\nвідкрийте запрошення від власника.")
                .font(SATStyle.font(15))
                .foregroundStyle(SATStyle.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 14)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 132)
        .padding(.bottom, 32)
    }

    private func savedDevices(_ home: SATHome) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(home.name)
                .font(SATStyle.font(28, weight: .bold, relativeTo: .title))
            HStack {
                Text("Збережені пристрої")
                    .font(SATStyle.font(18, weight: .semibold))
                Spacer()
                Picker("Вигляд пристроїв", selection: $isGrid) {
                    Image(systemName: "list.bullet").tag(false)
                    Image(systemName: "square.grid.2x2").tag(true)
                }
                .pickerStyle(.segmented)
                .tint(SATStyle.accent)
                .frame(maxWidth: 100)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: isGrid ? 2 : 1), spacing: 12) {
                ForEach(home.devices) { saved in
                    Button {
                        if let device = coordinator.bluetoothManager.savedPeripheral(saved) {
                            coordinator.path.append(.deviceDetails(device))
                        } else {
                            showSearchSuggestion = true
                        }
                    } label: {
                        if isGrid {
                            SATCard {
                                SATProductPlaceholder(size: 64)
                                    .frame(maxWidth: .infinity)
                                Text("Пристрій SAT")
                                    .font(SATStyle.font(16, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                            }
                        } else {
                            HStack(spacing: 16) {
                                SATProductPlaceholder(size: 56)
                                Text("Пристрій SAT")
                                    .font(SATStyle.font(16, weight: .semibold))
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(SATStyle.secondary)
                            }
                            .padding(14)
                            .background(SATStyle.card, in: RoundedRectangle(cornerRadius: 14))
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.top, 24)
        .padding(.bottom, 24)
    }
}
