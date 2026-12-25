import SwiftUI

struct HomeView: View {
    let coordinator: Coordinator
    @State private var showSearchSuggestion = false
    @AppStorage("homeDeviceLayout") private var isGrid = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SATLayout.Screen.cardSpacing) {
                SATHomeHeader(homeName: coordinator.home?.name) { coordinator.path.append(.settings) }
                if coordinator.storageError {
                    Label("Не вдалося відкрити збережені дані дому.", systemImage: "exclamationmark.triangle")
                        .satFont(.body)
                        .foregroundStyle(SATStyle.accent)
                        .padding(SATLayout.Card.padding)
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
            .padding(.horizontal, SATLayout.Screen.horizontalInset)
            .padding(.bottom, SATLayout.Screen.bottomInset)
            .frame(maxWidth: SATLayout.Screen.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom) {
            SATHomeActions(homeMissing: coordinator.home == nil, storageError: coordinator.storageError) {
                coordinator.path.append(.addDevice)
            }
        }
        .background(SATScreenBackground())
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
        VStack(alignment: .leading, spacing: SATLayout.Home.headerSpacing) {
            HStack(alignment: .center, spacing: SATLayout.Home.headerItemSpacing) {
                SATBrandLogo(size: SATLayout.Home.logo).accessibilityIdentifier("satBrandLogo")
                if let homeName, !dynamicTypeSize.isAccessibilitySize {
                    Rectangle().fill(SATStyle.border)
                        .frame(width: SATLayout.Size.hairline, height: SATLayout.Home.headerDividerHeight)
                        .accessibilityHidden(true)
                    SATHomeName(name: homeName)
                }
                Spacer(minLength: 0)
                Button(action: settings) {
                    Image("SATSettingsVector")
                        .renderingMode(.template)
                        .resizable()
                        .frame(width: SATLayout.Home.settingsIcon, height: SATLayout.Home.settingsIcon)
                        .frame(width: SATLayout.Size.minTapTarget, height: SATLayout.Size.minTapTarget)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Налаштування")
            }
            .frame(minHeight: SATLayout.Size.minTapTarget)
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
        VStack(spacing: SATLayout.Panel.spacing) {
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
        .padding(.horizontal, SATLayout.Screen.horizontalInset)
        .padding(.vertical, SATLayout.Panel.verticalInset)
        .frame(maxWidth: SATLayout.Screen.maxContentWidth)
        .frame(maxWidth: .infinity)
    }
}

private struct SATEmptyHome: View {
    var body: some View {
        VStack(spacing: SATLayout.Screen.cardSpacing) {
            SATStyle.icon("SATEmptyHome")
                .frame(width: SATLayout.Home.emptyStateIcon, height: SATLayout.Home.emptyStateIcon)
                .accessibilityHidden(true)
            Text("У вас ще немає домів").satFont(.screenTitle)
                .fixedSize(horizontal: false, vertical: true)
            Text("Додайте перший пристрій або\nвідкрийте запрошення від власника.")
                .satFont(.body).foregroundStyle(SATStyle.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, SATLayout.Home.emptyStateTopInset)
        .padding(.bottom, SATLayout.Home.emptyStateBottomInset)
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
        VStack(alignment: .leading, spacing: SATLayout.Screen.cardSpacing) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    SATSavedDevicesTitle()
                    Spacer()
                    SATLayoutControl(isGrid: $isGrid)
                }
                VStack(alignment: .leading, spacing: SATLayout.Home.sectionTitleSpacing) {
                    SATSavedDevicesTitle()
                    SATLayoutControl(isGrid: $isGrid)
                }
            }
            .padding(.top, SATLayout.Home.sectionTopInset)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: SATLayout.Home.gridSpacing),
                                    count: isGrid && !dynamicTypeSize.isAccessibilitySize ? 2 : 1),
                      spacing: isGrid ? SATLayout.Home.gridSpacing : SATLayout.Screen.cardSpacing) {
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
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: SATLayout.DeviceCard.spacing))
            : AnyLayout(HStackLayout(alignment: .center, spacing: SATLayout.DeviceCard.spacing))
        layout {
            SATProductArtwork(artwork: product?.artwork, isOperating: connecting)
                .frame(maxWidth: vertical ? .infinity : nil)
            if !vertical {
                Rectangle().fill(SATStyle.border)
                    .frame(width: SATLayout.Size.hairline, height: SATLayout.DeviceCard.dividerHeight)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
                Text(product?.name ?? "Пристрій SAT")
                    .satFont(isGrid ? .deviceGrid : .device)
                    .fixedSize(horizontal: false, vertical: true)
                if connecting {
                    Text("Підключення…").satFont(.status)
                        .foregroundStyle(SATStyle.connectedText)
                }
                // No production metric source exists in SC-001 (stubs: Scenarios/SC001/).
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !isGrid {
                Image(systemName: "chevron.right").foregroundStyle(SATStyle.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(isGrid ? SATLayout.DeviceCard.padding.grid : SATLayout.DeviceCard.padding.list)
        .padding(.trailing, isGrid ? 0 : SATLayout.DeviceCard.listTrailingPadding)
        .frame(maxWidth: .infinity,
               minHeight: isGrid ? SATLayout.DeviceCard.minHeight.grid : SATLayout.DeviceCard.minHeight.list,
               alignment: .leading)
        .satCardSurface()
    }
}
