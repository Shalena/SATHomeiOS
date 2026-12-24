import SwiftUI
import Observation

enum Route: Hashable {
    #if DEBUG
    case devConsole
    #endif
    case addDevice
    case settings
    case theme
    case language
    case about
    case deviceDetails(DiscoveredDevice)
    case exchange(DiscoveredDevice)
}

struct SavedSATDevice: Identifiable, Codable {
    let serialNumber: UInt32
    let productID: UInt16
    let peripheralID: UUID

    var id: UInt32 { serialNumber }
}

struct SATHome: Identifiable, Codable {
    let id: UUID
    var name: String
    var devices: [SavedSATDevice]
}

struct ScenarioPassport {
    enum Role { case owner }
    let role: Role
}

/// SC-001 replaces only the passport and membership operations.
/// This service never sends onboarding or authorization commands to hardware.
struct ScenarioOnboardingService {
    func loadPassport() -> ScenarioPassport {
        ScenarioPassport(role: .owner)
    }

    func createHome(named name: String) -> SATHome {
        SATHome(id: UUID(), name: name, devices: [])
    }

    func addDevice(_ device: SavedSATDevice, to home: SATHome) -> SATHome {
        var updated = home
        if !updated.devices.contains(where: { $0.id == device.id }) {
            updated.devices.append(device)
        }
        return updated
    }
}

@MainActor
@Observable
final class Coordinator {
    var path: [Route] = []
    let bluetoothManager = BluetoothManager()
    #if DEBUG
    @ObservationIgnored lazy var devConsole = DevConsoleModel(bluetooth: bluetoothManager)
    #endif
    private(set) var home: SATHome?
    private(set) var storageError = false

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let onboarding = ScenarioOnboardingService()
    @ObservationIgnored private let storageKey = "SC001.home.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: storageKey) {
            do {
                home = try JSONDecoder().decode(SATHome.self, from: data)
            } catch {
                storageError = true
            }
        }
    }

    @discardableResult
    func addDeviceToHome(_ device: DiscoveredDevice, named name: String) -> Bool {
        let passport = onboarding.loadPassport()
        guard passport.role == .owner,
              bluetoothManager.phase(on: device.peripheral) == .ready,
              let metadata = device.metadata,
              metadata.isOpenForAdding else { return false }
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard home != nil || (1...50).contains(cleaned.count) else { return false }

        let target = home ?? onboarding.createHome(named: cleaned)
        let saved = SavedSATDevice(
            serialNumber: metadata.serialNumber,
            productID: metadata.productID,
            peripheralID: device.id
        )
        let updated = onboarding.addDevice(saved, to: target)
        do {
            let data = try JSONEncoder().encode(updated)
            defaults.set(data, forKey: storageKey)
            home = updated
            storageError = false
            return true
        } catch {
            storageError = true
            return false
        }
    }

    func isSaved(_ device: DiscoveredDevice) -> Bool {
        guard let serial = device.metadata?.serialNumber else { return false }
        return home?.devices.contains(where: { $0.serialNumber == serial }) == true
    }

    func showSecondView(device: DiscoveredDevice) {
        bluetoothManager.stopScan()
        path.append(.deviceDetails(device))
    }
}
