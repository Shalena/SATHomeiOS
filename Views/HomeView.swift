import SwiftUI

struct HomeView: View {
    let coordinator: Coordinator
    @State private var showSearchSuggestion = false
    @AppStorage("homeDeviceLayout") private var isGrid = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SATHomeHeader(homeName: coordinator.home?.name) { coordinator.path.append(.settings) }
                if coordinator.storageError {
                    Label("Не вдалося відкрити збережені дані дому.", systemImage: "exclamationmark.triangle")
                        .satFont(.body)
                        .foregroundStyle(SATStyle.accent)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .satCardSurface()
                } else if let home = coordinator.home {
                    SATSavedDevicesSection(home: home, bluetooth: coordinator.bluetoothManager, isGrid: $isGrid) { saved in
                        if let device = coordinator.bluetoothManager.savedPeripheral(saved) {
                            coordinator.path.append(.deviceDetails(device))
                        } else {
                            showSearchSuggestion = true
                        }
                    }
                } else {
                    SATEmptyHome()
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom) {
            SATHomeActions(homeMissing: coordinator.home == nil, storageError: coordinator.storageError) {
                coordinator.path.append(.addDevice)
            }
        }
        .background(SATScreenBackground(showsHeaderMolecule: true))
        .alert("Знайдіть пристрій поблизу", isPresented: $showSearchSuggestion) {
            Button("Знайти пристрій") { coordinator.path.append(.addDevice) }
            Button("Скасувати", role: .cancel) {}
        } message: {
            Text("Увімкніть Bluetooth і повторіть пошук цього SAT-пристрою.")
        }
    }
}

private struct SATHomeHeader: View {
    let homeName: String?
    let settings: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                SATBrandLogo(size: 40).accessibilityIdentifier("satBrandLogo")
                if let homeName, !dynamicTypeSize.isAccessibilitySize {
                    Rectangle().fill(SATStyle.border).frame(width: 1, height: 32)
                        .accessibilityHidden(true)
                    SATHomeName(name: homeName)
                }
                Spacer(minLength: 0)
                Button(action: settings) {
                    Image("SATSettingsVector")
                        .renderingMode(.template)
                        .resizable()
                        .frame(width: 32, height: 32)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Налаштування")
            }
            .frame(minHeight: 44)
            if let homeName, dynamicTypeSize.isAccessibilitySize {
                SATHomeName(name: homeName)
            }
        }
    }
}

private struct SATHomeActions: View {
    let homeMissing: Bool
    let storageError: Bool
    let add: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            if homeMissing && !storageError {
                Button("Відновити доступ") {}
                    .buttonStyle(SATSecondaryButtonStyle())
                    .disabled(true)
                    .accessibilityHint("Відновлення доступу поки недоступне")
            }
            Button("Додати пристрій", action: add)
                .buttonStyle(SATPrimaryButtonStyle())
                .disabled(storageError)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity)
    }
}

private struct SATEmptyHome: View {
    var body: some View {
        VStack(spacing: 14) {
            SATStyle.icon("SATEmptyHome")
                .frame(width: 48, height: 48)
                .accessibilityHidden(true)
            Text("У вас ще немає домів").satFont(.screenTitle)
                .fixedSize(horizontal: false, vertical: true)
            Text("Додайте перший пристрій або\nвідкрийте запрошення від власника.")
                .satFont(.body).foregroundStyle(SATStyle.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
        .padding(.bottom, 32)
    }
}

private struct SATSavedDevicesSection: View {
    let home: SATHome
    let bluetooth: BluetoothManager
    @Binding var isGrid: Bool
    let select: (SavedSATDevice) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let registry = SATProductRegistry()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    SATSavedDevicesTitle()
                    Spacer()
                    SATLayoutControl(isGrid: $isGrid)
                }
                VStack(alignment: .leading, spacing: 10) {
                    SATSavedDevicesTitle()
                    SATLayoutControl(isGrid: $isGrid)
                }
            }
            .padding(.top, 8)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10),
                                    count: isGrid && !dynamicTypeSize.isAccessibilitySize ? 2 : 1),
                      spacing: isGrid ? 10 : 14) {
                ForEach(home.devices) { saved in
                    Button { select(saved) } label: {
                        SATHomeDeviceCard(product: registry.presentation(for: saved.productID),
                                          phase: bluetooth.connectionPhases[saved.peripheralID], isGrid: isGrid)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct SATSavedDevicesTitle: View {
    var body: some View {
        Text("Збережені пристрої").satFont(.section)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct SATHomeDeviceCard: View {
    let product: SATProductRegistry.Presentation?
    let phase: SATConnectionPhase?
    let isGrid: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var connecting: Bool { phase == .connecting || phase == .preparing }

    var body: some View {
        let vertical = isGrid || dynamicTypeSize.isAccessibilitySize
        let layout = vertical
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        layout {
            SATProductArtwork(artwork: product?.artwork, isOperating: connecting)
                .frame(maxWidth: vertical ? .infinity : nil)
            if !vertical {
                Rectangle().fill(SATStyle.border).frame(width: 1, height: 53)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(product?.name ?? "Пристрій SAT")
                    .satFont(isGrid ? .deviceGrid : .device)
                    .fixedSize(horizontal: false, vertical: true)
                if connecting {
                    Text("Підключення…").satFont(.status)
                        .foregroundStyle(SATStyle.connectedText)
                }
                // No production metric source exists in SC-001.
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !isGrid {
                Image(systemName: "chevron.right").foregroundStyle(SATStyle.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(isGrid ? 9 : 6)
        .padding(.trailing, isGrid ? 0 : 6)
        .frame(maxWidth: .infinity, minHeight: isGrid ? 153 : 113, alignment: .leading)
        .satCardSurface()
    }
}
