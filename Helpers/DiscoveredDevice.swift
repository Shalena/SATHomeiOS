import Foundation
import SATBluetooth

/// SAT Data of the advertisement, filled from `SATAdvertisement` of the library.
/// It is not proved: it helps to choose a device, not to trust it.
struct SATDiscoveryData: Equatable, Codable {
    let productID: UInt16
    let serialNumber: UInt32
    let flags: UInt8
    let homeHint: UInt16
    let protocolVersion: UInt8

    init(_ advertisement: SATAdvertisement) {
        productID = advertisement.productID
        serialNumber = advertisement.serialNumber
        flags = advertisement.flags.rawValue
        homeHint = advertisement.homeHint
        protocolVersion = advertisement.protocolVersion
    }

    /// `nil` for a format the library does not know.
    init?(serviceData: Data) {
        guard let advertisement = SATAdvertisement(serviceData: Array(serviceData)) else { return nil }
        self.init(advertisement)
    }

    var isValid: Bool {
        serialNumber != 0 && flags & 0x03 != 0x03
    }

    var isOpenForAdding: Bool {
        isValid && flags & 0x03 == 0x02
    }
}

struct DiscoveredDevice: Identifiable, Hashable {
    /// Given by this phone (`BLEDevice.id`), used to connect.
    let id: UUID
    var name: String?
    var metadata: SATDiscoveryData?
    var serviceData: Data?
    var isConnectable: Bool
    var rssi: Int?

    init(id: UUID, name: String? = nil, serviceData: Data? = nil, isConnectable: Bool = true, rssi: Int? = nil) {
        self.id = id
        self.name = name
        self.serviceData = serviceData
        metadata = serviceData.flatMap(SATDiscoveryData.init(serviceData:))
        self.isConnectable = isConnectable
        self.rssi = rssi
    }

    init(_ device: BLEDevice) {
        id = device.id
        name = device.name
        serviceData = device.serviceData.map { Data($0) }
        metadata = device.advertisement.map(SATDiscoveryData.init)
        isConnectable = device.isConnectable
        rssi = device.rssi
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
