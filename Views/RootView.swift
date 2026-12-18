import SwiftUI

struct RootView: View {
    @State private var coordinator = Coordinator()

    var body: some View {
        NavigationStack(path: $coordinator.path) {
            HomeView(coordinator: coordinator)
                .navigationDestination(for: Route.self) { route in
                    switch route {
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
        .font(SATStyle.font(15))
        .preferredColorScheme(.light)
    }
}
