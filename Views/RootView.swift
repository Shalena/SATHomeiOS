import SwiftUI

struct RootView: View {
    @State private var coordinator = Coordinator()
    @AppStorage("appearanceMode") private var appearanceMode = SATAppearanceMode.system.rawValue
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
                    case .wifiTest(let device):
                        WiFiTestScreen(coordinator: coordinator, device: device)
                    case .protocolLog:
                        SATProtocolLogScreen(log: coordinator.sessions.protocolLog)
                    case .timeTest(let device):
                        DeviceTimeTestScreen(coordinator: coordinator, device: device)
                    #endif
                    case .addDevice:
                        AddDeviceScreen(coordinator: coordinator)
                    case .settings:
                        SATSettingsScreen(coordinator: coordinator)
                    case .theme:
                        SATThemeScreen()
                    case .language:
                        SATLanguageScreen()
                    case .about:
                        SATAboutScreen()
                    case .deviceDetails(let device):
                        DeviceDetailsScreen(coordinator: coordinator, device: device)
                    case .deviceSettings(let device, let showsDeviceServices):
                        DeviceSettingsScreen(
                            coordinator: coordinator,
                            device: device,
                            showsDeviceServices: showsDeviceServices
                        )
                    case .exchange(let device):
                        DataExchangeScreen(sessions: coordinator.sessions, device: device)
                    }
                }
        }
        .tint(SATStyle.information)
        .foregroundStyle(SATStyle.ink)
        .background(SATStyle.background)
        .satFont(.body)
        .preferredColorScheme(SATAppearanceMode.resolve(appearanceMode).colorScheme)
        #if DEBUG
        .onChange(of: scenePhase) { _, phase in
            if phase == .active || phase == .background {
                coordinator.devConsole.setForeground(phase == .active)
            }
        }
        #endif
    }
}
