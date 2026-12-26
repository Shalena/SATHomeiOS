import SwiftUI

struct AddDeviceScreen: View {
    let coordinator: Coordinator

    private var bluetooth: SATDeviceSessions { coordinator.sessions }

    var body: some View {
        ScrollView {
            AddDeviceLayout(
                unavailableMessage: bluetooth.bluetoothAvailable ? nil : bluetooth.statusMessage,
                isScanning: bluetooth.isScanning,
                hasDevices: !bluetooth.discoveredDevices.isEmpty
            ) {
                ForEach(bluetooth.discoveredDevices) { device in
                    DiscoveredSATRow(
                        device: device,
                        hasConflict: bluetooth.identityConflicts.contains(device.id)
                    ) {
                        coordinator.showSecondView(device: device)
                    }
                }
            }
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
        .background(SATScreenBackground())
        .task { bluetooth.startScan() }
        .onDisappear { bluetooth.stopScan() }
    }
}

/// Column of the "Add device" screen: title, search status or empty state,
/// then the device cards. Free-standing text sits `textInset` from the screen
/// edge; cards keep the regular `horizontalInset`.
private struct AddDeviceLayout<Rows: View>: View {
    let unavailableMessage: LocalizedStringResource?
    let isScanning: Bool
    let hasDevices: Bool
    @ViewBuilder let rows: Rows

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Extra indent of free-standing text relative to the cards.
    private let textIndent = SATLayout.Screen.textInset - SATLayout.Screen.horizontalInset

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Пристрої поруч")
                .satFont(.screenTitle)
                .padding(.horizontal, textIndent)
            if let unavailableMessage {
                SATCard {
                    Label {
                        Text(unavailableMessage)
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
                .padding(.top, SATLayout.AddDevice.titleToFirstCard)
            } else if isScanning {
                HStack(alignment: .center, spacing: SATLayout.AddDevice.searchSpacing) {
                    SATLoader(isActive: isScanning)
                    Text("Пошук SAT-пристроїв…")
                        .satFont(.body)
                        .foregroundStyle(SATStyle.secondary)
                }
                .padding(.top, SATLayout.AddDevice.titleToSearch)
                .padding(.horizontal, textIndent)
            } else if !hasDevices {
                VStack(alignment: .leading, spacing: SATLayout.AddDevice.notFoundSpacing) {
                    Text("Пристроїв SAT не знайдено")
                        .satFont(.section)
                        .foregroundStyle(SATStyle.ink)
                    Text("Перевірте, чи пристрій увімкнений і перебуває поруч.")
                        .satFont(.body)
                        .foregroundStyle(SATStyle.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, dynamicTypeSize.isAccessibilitySize
                         ? SATLayout.AddDevice.notFoundTopInsetAccessibility
                         : SATLayout.AddDevice.notFoundTopInset)
                .padding(.horizontal, textIndent)
            }

            if hasDevices {
                VStack(alignment: .leading, spacing: SATLayout.Screen.cardSpacing) {
                    rows
                }
                .padding(.top, firstCardTopInset)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, SATLayout.Screen.horizontalInset)
        .padding(.top, SATLayout.AddDevice.titleTopInset)
        .padding(.bottom, SATLayout.Screen.bottomInset)
        .frame(maxWidth: SATLayout.Screen.maxContentWidth)
        .frame(maxWidth: .infinity)
    }

    private var firstCardTopInset: CGFloat {
        if unavailableMessage != nil { return SATLayout.Screen.cardSpacing }
        return isScanning ? SATLayout.AddDevice.searchToFirstCard : SATLayout.AddDevice.titleToFirstCard
    }
}

private struct DiscoveredSATRow: View {
    let device: DiscoveredDevice
    let hasConflict: Bool
    let select: () -> Void

    /// Opens at once, also before SAT Data: connecting needs only the identifier, and the
    /// device screen finds the product by reading it.
    private var availableAction: Bool { device.isConnectable && !hasConflict }
    private var readyForAdding: Bool {
        availableAction && device.metadata?.isValid == true && device.metadata?.isOpenForAdding == true
    }

    var body: some View {
        Button(action: select) {
            DiscoveredSATRowContent(
                serialNumber: device.metadata?.serialNumber,
                status: discoveryStatus,
                readyForAdding: readyForAdding,
                showsChevron: availableAction
            )
        }
        .buttonStyle(.plain)
        .disabled(!availableAction)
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

/// Card content of a discovered device; separate from `DiscoveredSATRow`
/// so it does not depend on a live peripheral.
private struct DiscoveredSATRowContent: View {
    let serialNumber: UInt32?
    let status: LocalizedStringKey
    let readyForAdding: Bool
    let showsChevron: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isAccessibility = dynamicTypeSize.isAccessibilitySize
        let layout = isAccessibility
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: SATLayout.DiscoveryRow.spacing))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 0))
        layout {
            SATStyle.icon("SATBluetooth")
                .resizable()
                .frame(width: SATLayout.DiscoveryRow.glyph.width, height: SATLayout.DiscoveryRow.glyph.height)
                .foregroundStyle(SATStyle.secondary)
                .frame(width: SATLayout.DiscoveryRow.iconTile, height: SATLayout.DiscoveryRow.iconTile)
                .background(SATStyle.disabled, in: RoundedRectangle(cornerRadius: SATLayout.Radius.iconTile))
                .accessibilityHidden(true)
            if isAccessibility {
                Rectangle().fill(SATStyle.border).frame(height: SATLayout.Size.hairline)
            } else {
                Rectangle().fill(SATStyle.border)
                    .frame(width: SATLayout.Size.hairline, height: SATLayout.DiscoveryRow.dividerHeight)
                    .padding(.leading, SATLayout.DiscoveryRow.iconToDivider)
                    .padding(.trailing, SATLayout.DiscoveryRow.dividerToText)
            }
            VStack(alignment: .leading, spacing: SATLayout.DiscoveryRow.textSpacing) {
                Text("Пристрій SAT").satFont(.device)
                if let serialNumber {
                    Text("S/N: \(serialNumber.formatted(.number.grouping(.never)))")
                        .satFont(.secondary).foregroundStyle(SATStyle.secondary)
                }
                Text(status)
                    .satFont(.status)
                    .foregroundStyle(readyForAdding ? SATStyle.addReady : SATStyle.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: SATLayout.DiscoveryRow.chevron, weight: .medium))
                    .foregroundStyle(SATStyle.secondary)
                    .padding(.leading, isAccessibility ? 0 : SATLayout.DiscoveryRow.spacing)
                    .accessibilityHidden(true)
            }
        }
        .padding(SATLayout.DiscoveryRow.padding)
        .frame(maxWidth: .infinity, minHeight: SATLayout.DiscoveryRow.minHeight, alignment: .leading)
        .satCardSurface()
    }
}
