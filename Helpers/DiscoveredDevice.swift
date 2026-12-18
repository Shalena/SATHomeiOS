import Foundation
import CoreBluetooth

struct SATDiscoveryData: Equatable, Codable {
    let productID: UInt16
    let serialNumber: UInt32
    let flags: UInt8
    let homeHint: UInt16
    let protocolVersion: UInt8

    init?(data: Data) {
        let bytes = Array(data)
        guard bytes.count >= 13, bytes[0] == 1 else { return nil }
        productID = UInt16(bytes[1]) | UInt16(bytes[2]) << 8
        serialNumber = UInt32(bytes[3]) | UInt32(bytes[4]) << 8
            | UInt32(bytes[5]) << 16 | UInt32(bytes[6]) << 24
        flags = bytes[7]
        homeHint = UInt16(bytes[8]) | UInt16(bytes[9]) << 8
        protocolVersion = bytes[10]
    }

    // SC-001 cached identity for a locally saved device; never a trust proof.
    init(productID: UInt16, serialNumber: UInt32) {
        self.productID = productID
        self.serialNumber = serialNumber
        flags = 1
        homeHint = 0
        protocolVersion = 0
    }

    var isValid: Bool {
        serialNumber != 0 && flags & 0x03 != 0x03
    }

    var isOpenForAdding: Bool {
        isValid && flags & 0x03 == 0x02
    }
}

struct DiscoveredDevice: Identifiable, Hashable {
    let id: UUID
    let peripheral: CBPeripheral
    var metadata: SATDiscoveryData?
    var serviceData: Data?
    var isConnectable: Bool
    var rssi: Int

    var name: String? { peripheral.name }

    init(
        peripheral: CBPeripheral,
        serviceData: Data? = nil,
        isConnectable: Bool = true,
        rssi: Int = 0
    ) {
        self.peripheral = peripheral
        id = peripheral.identifier
        self.serviceData = serviceData
        metadata = serviceData.flatMap(SATDiscoveryData.init)
        self.isConnectable = isConnectable
        self.rssi = rssi
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
