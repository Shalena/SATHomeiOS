import Foundation
import CoreBluetooth

struct BluetoothMessage: Identifiable {
    let id = UUID()
    let characteristicUUID: String
    let value: String
    let receivedAt = Date()
}

struct ExchangeMessage: Identifiable {
    enum Direction { case outgoing, incoming }
    enum Delivery { case sending, acknowledged, failed, unknown }
    let id = UUID()
    let data: Data
    let direction: Direction
    let date = Date()
    var delivery: Delivery

    var value: String {
        String(data: data, encoding: .utf8)
            ?? data.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

enum SATConnectionPhase {
    case disconnected, connecting, preparing, ready, failed
}

enum SATReplyPhase {
    case idle, waiting, received, noResponse, unknown
}

/// Key for per-characteristic values and statuses inside `BluetoothManager`.
struct CharacteristicIdentifier: Hashable {
    let peripheralID: UUID
    let serviceUUID: String
    let characteristicUUID: String

    init(peripheral: CBPeripheral, characteristic: CBCharacteristic) {
        peripheralID = peripheral.identifier
        serviceUUID = characteristic.service?.uuid.uuidString ?? "unknown-service"
        characteristicUUID = characteristic.uuid.uuidString
    }
}
