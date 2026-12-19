import SwiftUI

struct RootView: View {
    @State private var coordinator = Coordinator()
    #if DEBUG
    @Environment(\.scenePhase) private var scenePhase
    #endif

    var body: some View {
        NavigationStack(path: $coordinator.path) {
            HomeView(coordinator: coordinator)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    #if DEBUG
                    case .devConsole:
                        DevConsoleScreen(model: coordinator.devConsole)
                    #endif
                    case .addDevice:
                        AddDeviceScreen(coordinator: coordinator)
                    case .deviceDetails(let device):
                        DeviceDetailsScreen(coordinator: coordinator, device: device)
                    case .exchange(let device):
                        DataExchangeScreen(bluetoothManager: coordinator.bluetoothManager, device: device)
                    }
                }
        }
        .tint(SATStyle.ink)
        .foregroundStyle(SATStyle.ink)
        .background(SATStyle.surface)
        .font(SATStyle.font(15))
        .preferredColorScheme(.light)
        #if DEBUG
        .onChange(of: scenePhase) { _, phase in
            if phase == .active || phase == .background {
                coordinator.devConsole.setForeground(phase == .active)
            }
        }
        #endif
    }
}
