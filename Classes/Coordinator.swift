import SwiftUI
import Observation

enum Route: Hashable {
    #if DEBUG
    case devConsole
    /// SC-003: nil opens the screen from Settings without a device.
    case wifiTest(DiscoveredDevice?)
    case protocolLog
    /// SC-003 part 2: device time and time settings over Bluetooth.
    case timeTest(DiscoveredDevice)
    #endif
    case addDevice
    case settings
    case theme
    case language
    case about
    case deviceDetails(DiscoveredDevice)
    case deviceSettings(DiscoveredDevice, showsDeviceServices: Bool)
    case exchange(DiscoveredDevice)
}

struct SavedSATDevice: Identifiable, Codable {
    let serialNumber: UInt32
    let productID: UInt16
    let peripheralID: UUID
    /// From the advertisement. Optional: homes saved by earlier versions have none.
    var name: String?

    var id: UInt32 { serialNumber }
}

struct SATHome: Identifiable, Codable {
    let id: UUID
    var name: String
    var devices: [SavedSATDevice]
}

@MainActor
@Observable
final class Coordinator {
    var path: [Route] = []
    let sessions = SATDeviceSessions()
    #if DEBUG
    @ObservationIgnored lazy var devConsole = DevConsoleModel(sessions: sessions)
    /// SC-003: one simulator per device and one for the entry without a device;
    /// state lives until the app restarts.
    @ObservationIgnored private var wifiSimulators: [UUID: SC003WiFiSimulator] = [:]
    @ObservationIgnored private lazy var standaloneWiFiSimulator = SC003WiFiSimulator()
    func wifiSimulator(for device: DiscoveredDevice?) -> SC003WiFiSimulator {
        guard let device else { return standaloneWiFiSimulator }
        if let simulator = wifiSimulators[device.id] { return simulator }
        let simulator = SC003WiFiSimulator()
        wifiSimulators[device.id] = simulator
        return simulator
    }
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
        sessions.onDeviceSeen = { [weak self] device in self?.refreshName(of: device) }
    }

    /// A saved device found by scanning keeps the name of its advertisement.
    private func refreshName(of device: DiscoveredDevice) {
        guard let name = device.name, let serial = device.metadata?.serialNumber, var updated = home,
              let index = updated.devices.firstIndex(where: { $0.serialNumber == serial }),
              updated.devices[index].name != name else { return }
        updated.devices[index].name = name
        save(updated)
    }

    @discardableResult
    private func save(_ updated: SATHome) -> Bool {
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

    @discardableResult
    func addDeviceToHome(_ device: DiscoveredDevice, named name: String) -> Bool {
        let passport = onboarding.loadPassport()
        guard passport.role == .owner,
              sessions.phase(device.id) == .ready,
              let metadata = device.metadata,
              metadata.isOpenForAdding else { return false }
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard home != nil || (1...50).contains(cleaned.count) else { return false }

        let target = home ?? onboarding.createHome(named: cleaned)
        let saved = SavedSATDevice(
            serialNumber: metadata.serialNumber,
            productID: metadata.productID,
            peripheralID: device.id,
            name: device.name
        )
        return save(onboarding.addDevice(saved, to: target))
    }

    /// A saved device opens at once, without scanning; connecting tells whether this
    /// phone still knows the identifier.
    func device(for saved: SavedSATDevice) -> DiscoveredDevice {
        var device = DiscoveredDevice(id: saved.peripheralID, name: saved.name)
        // Cached identity is only for SC-001's local membership stub, not authentication
        // (stub initializer: Scenarios/SC001/SC001OnboardingStub.swift).
        device.metadata = SATDiscoveryData(productID: saved.productID, serialNumber: saved.serialNumber)
        return device
    }

    /// Removes the device from the local home and ends its connection.
    /// `false` if the home could not be saved; then nothing changes.
    @discardableResult
    func removeDeviceFromHome(_ device: DiscoveredDevice) -> Bool {
        guard let serial = device.metadata?.serialNumber, let current = home else { return false }
        guard save(onboarding.removeDevice(serialNumber: serial, from: current)) else { return false }
        sessions.disconnect(device.id)
        return true
    }

    func isSaved(_ device: DiscoveredDevice) -> Bool {
        guard let serial = device.metadata?.serialNumber else { return false }
        return home?.devices.contains(where: { $0.serialNumber == serial }) == true
    }

    /// Stops the search, starts connecting at once and opens the device screen. Only the
    /// identifier is needed: the serial number and the product may come later or never.
    func showSecondView(device: DiscoveredDevice) {
        sessions.stopScan()
        if sessions.phase(device.id) != .ready { sessions.connect(device.id, mode: .control) }
        path.append(.deviceDetails(device))
    }
}
