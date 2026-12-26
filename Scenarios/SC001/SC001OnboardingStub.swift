import Foundation

// SC-001 stubs: stand-ins that let the first-device scenario run before the
// real passport, membership and authorization exist. Keep every scenario stub
// under `Scenarios/`; production code calls them but must not grow its own.
// Details: Sandbox/SC-001-first-device-ble.md.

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

    /// Local removal only: the device itself is not told to leave the home.
    func removeDevice(serialNumber: UInt32, from home: SATHome) -> SATHome {
        var updated = home
        updated.devices.removeAll { $0.serialNumber == serialNumber }
        return updated
    }
}

extension SATDiscoveryData {
    /// SC-001 cached identity for a locally saved device; never a trust proof.
    init(productID: UInt16, serialNumber: UInt32) {
        self.productID = productID
        self.serialNumber = serialNumber
        flags = 1
        homeHint = 0
        protocolVersion = 0
    }
}
