import SwiftUI
import CoreBluetooth

private struct CharacteristicIdentifier: Hashable {
    let peripheralID: UUID
    let serviceUUID: String
    let characteristicUUID: String

    init(peripheral: CBPeripheral, characteristic: CBCharacteristic) {
        peripheralID = peripheral.identifier
        serviceUUID = characteristic.service?.uuid.uuidString ?? "unknown-service"
        characteristicUUID = characteristic.uuid.uuidString
    }
}

struct BluetoothMessage: Identifiable {
    let id: UUID
    let characteristicUUID: String
    let value: String
    let receivedAt: Date

    init(characteristicUUID: String, value: String) {
        id = UUID()
        self.characteristicUUID = characteristicUUID
        self.value = value
        receivedAt = Date()
    }
}

class BluetoothManager: NSObject, ObservableObject {
    var centralManager: CBCentralManager!
    @Published var statusMessage: LocalizedStringResource = "Waiting for Bluetooth…"
    @Published var discoveredDevices: [DiscoveredDevice] = []
    @Published private(set) var connectedPeripheralIDs = Set<UUID>()
    @Published private(set) var servicesByPeripheralID: [UUID: [CBService]] = [:]
    @Published private(set) var characteristicsByPeripheralID:
        [UUID: [String: [CBCharacteristic]]] = [:]
    @Published private(set) var discoveryErrorsByPeripheralID: [UUID: [LocalizedStringResource]] = [:]
    @Published private var characteristicValues: [CharacteristicIdentifier: String] = [:]
    @Published private var characteristicStatuses: [CharacteristicIdentifier: LocalizedStringResource] = [:]
    @Published private var deviceMessages: [UUID: [BluetoothMessage]] = [:]
    private var satTransfers: [UUID: SATPendingWrite] = [:]
    private var satAssemblies: [UUID: SATMessageAssembly] = [:]
    private var satReadyPeripheralIDs = Set<UUID>()
    private var responseListeningPeripheralIDs = Set<UUID>()

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    func connect(_ peripheral: CBPeripheral) {
        guard centralManager.state == .poweredOn,
              peripheral.state == .disconnected else { return }
        centralManager.connect(peripheral, options: nil)
    }

    func disconnect(_ peripheral: CBPeripheral) {
        guard peripheral.state == .connected else { return }
        centralManager.cancelPeripheralConnection(peripheral)
    }

    func startScan() {
        if centralManager.state == .poweredOn {
            discoveredDevices.removeAll()
            centralManager.scanForPeripherals(withServices: nil, options: nil)
            print("Начато сканирование")
        } else {
            print("State raw value: \(centralManager.state.rawValue)")
            print("State description: \(centralManager.state)")
            print("Bluetooth не готов к сканированию")
        }
    }

    func readValue(for characteristic: CBCharacteristic, from peripheral: CBPeripheral) {
        guard canUse(characteristic, on: peripheral, requiring: .read) else { return }
        let identifier = identifier(for: characteristic, on: peripheral)
        characteristicValues[identifier] = nil
        characteristicStatuses[identifier] = "Reading…"
        peripheral.readValue(for: characteristic)
    }

    @discardableResult
    func writeValue(
        _ value: String,
        to characteristic: CBCharacteristic,
        on peripheral: CBPeripheral,
        type: CBCharacteristicWriteType
    ) -> Bool {
        let property: CBCharacteristicProperties = type == .withResponse ? .write : .writeWithoutResponse
        guard canUse(characteristic, on: peripheral, requiring: property) else { return false }

        let data = Data(value.utf8)
        if isSATRX(characteristic) {
            return sendSAT(data, to: characteristic, on: peripheral)
        }
        guard data.count <= peripheral.maximumWriteValueLength(for: type) else {
            characteristicStatuses[identifier(for: characteristic, on: peripheral)] =
                "Message is too long for this characteristic."
            return false
        }

        let identifier = identifier(for: characteristic, on: peripheral)
        characteristicStatuses[identifier] = type == .withResponse
            ? BluetoothStatusText.writing
            : BluetoothStatusText.sentWithoutResponse
        peripheral.writeValue(data, for: characteristic, type: type)
        return true
    }

    func setNotifications(
        enabled: Bool,
        for characteristic: CBCharacteristic,
        on peripheral: CBPeripheral
    ) {
        let supportsNotifications = characteristic.properties.contains(.notify)
            || characteristic.properties.contains(.indicate)
        guard supportsNotifications,
              canUse(characteristic, on: peripheral, requiring: nil) else {
            if !supportsNotifications {
                characteristicStatuses[identifier(for: characteristic, on: peripheral)] =
                    "This characteristic does not support notifications or indications."
            }
            return
        }

        characteristicStatuses[identifier(for: characteristic, on: peripheral)] =
            enabled ? BluetoothStatusText.enablingSubscription : BluetoothStatusText.disablingSubscription
        peripheral.setNotifyValue(enabled, for: characteristic)
    }

    func value(for characteristic: CBCharacteristic, on peripheral: CBPeripheral) -> String? {
        characteristicValues[identifier(for: characteristic, on: peripheral)]
    }

    func status(for characteristic: CBCharacteristic, on peripheral: CBPeripheral) -> LocalizedStringResource? {
        characteristicStatuses[identifier(for: characteristic, on: peripheral)]
    }

    func incomingMessages(on peripheral: CBPeripheral) -> [BluetoothMessage] {
        deviceMessages[peripheral.identifier] ?? []
    }

    func responseCharacteristics(on peripheral: CBPeripheral) -> [CBCharacteristic] {
        (characteristicsByPeripheralID[peripheral.identifier] ?? [:])
            .values
            .flatMap { $0 }
            .filter { $0.properties.contains(.notify) || $0.properties.contains(.indicate) }
            .sorted { $0.uuid.uuidString < $1.uuid.uuidString }
    }

    func subscribeToResponseCharacteristics(on peripheral: CBPeripheral) {
        responseListeningPeripheralIDs.insert(peripheral.identifier)
        for characteristic in responseCharacteristics(on: peripheral) where !characteristic.isNotifying {
            setNotifications(enabled: true, for: characteristic, on: peripheral)
        }
    }

    func isSATRX(_ characteristic: CBCharacteristic) -> Bool {
        characteristic.service?.uuid == SATTransport.service && characteristic.uuid == SATTransport.rx
    }

    private func isSATTX(_ characteristic: CBCharacteristic) -> Bool {
        characteristic.service?.uuid == SATTransport.service && characteristic.uuid == SATTransport.tx
    }

    func canSend(to characteristic: CBCharacteristic, on peripheral: CBPeripheral) -> Bool {
        guard connectedPeripheralIDs.contains(peripheral.identifier) else { return false }
        guard isSATRX(characteristic) else { return true }
        return satReadyPeripheralIDs.contains(peripheral.identifier) && satTransfers[peripheral.identifier] == nil
    }

    private func sendSAT(_ data: Data, to characteristic: CBCharacteristic, on peripheral: CBPeripheral) -> Bool {
        let key = identifier(for: characteristic, on: peripheral)
        guard (1...1024).contains(data.count) else {
            characteristicStatuses[key] = "SAT messages must contain 1–1024 UTF-8 bytes."
            return false
        }
        guard canSend(to: characteristic, on: peripheral) else {
            characteristicStatuses[key] = "Wait for the TX subscription and the current send to finish."
            return false
        }
        satTransfers[peripheral.identifier] = SATPendingWrite(message: data)
        sendNextSATFragment(to: characteristic, on: peripheral)
        return true
    }

    private func sendNextSATFragment(to characteristic: CBCharacteristic, on peripheral: CBPeripheral) {
        guard var transfer = satTransfers[peripheral.identifier] else { return }
        // Keep initial experiments within the default ATT value size, avoiding long writes.
        let valueLimit = min(20, peripheral.maximumWriteValueLength(for: .withResponse))
        guard valueLimit > 2 else {
            satTransfers[peripheral.identifier] = nil
            characteristicStatuses[identifier(for: characteristic, on: peripheral)] = "The BLE write limit is too small."
            return
        }
        let end = min(transfer.offset + valueLimit - 2, transfer.message.count)
        let fragment = SATMessageAssembly.fragment(
            message: transfer.message, offset: transfer.offset, end: end
        )
        transfer.offset = end
        satTransfers[peripheral.identifier] = transfer
        characteristicStatuses[identifier(for: characteristic, on: peripheral)] = "Writing SAT message…"
        peripheral.writeValue(fragment, for: characteristic, type: .withResponse)
    }

    private func resetSAT(on peripheral: CBPeripheral) {
        satTransfers[peripheral.identifier] = nil
        satAssemblies[peripheral.identifier] = nil
        satReadyPeripheralIDs.remove(peripheral.identifier)
        for characteristic in responseCharacteristics(on: peripheral) where isSATTX(characteristic) {
            characteristicValues[identifier(for: characteristic, on: peripheral)] = nil
        }
        let rx = (characteristicsByPeripheralID[peripheral.identifier] ?? [:]).values
            .flatMap { $0 }.first(where: isSATRX)
        if let rx {
            characteristicStatuses[identifier(for: rx, on: peripheral)] =
                "SAT channel closed. Any unfinished send has an unknown result."
        }
    }

    private func identifier(
        for characteristic: CBCharacteristic,
        on peripheral: CBPeripheral
    ) -> CharacteristicIdentifier {
        CharacteristicIdentifier(peripheral: peripheral, characteristic: characteristic)
    }

    private func canUse(
        _ characteristic: CBCharacteristic,
        on peripheral: CBPeripheral,
        requiring property: CBCharacteristicProperties?
    ) -> Bool {
        let identifier = identifier(for: characteristic, on: peripheral)
        guard peripheral.state == .connected else {
            characteristicStatuses[identifier] = "Connect to the device before using this characteristic."
            return false
        }

        guard let service = characteristic.service,
              let discoveredCharacteristic = peripheral.services?
            .first(where: { $0.uuid == service.uuid })?
            .characteristics?
            .first(where: { $0.uuid == characteristic.uuid }) else {
            characteristicStatuses[identifier] = "This characteristic is no longer available."
            return false
        }

        if let property, !discoveredCharacteristic.properties.contains(property) {
            characteristicStatuses[identifier] = "This characteristic does not support this action."
            return false
        }
        return true
    }
}

// MARK: - CBCentralManagerDelegate
extension BluetoothManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            statusMessage = "Bluetooth is on — ready to scan"
        case .poweredOff:
            statusMessage = "Bluetooth is off — turn on Bluetooth"
        case .unsupported:
            statusMessage = "This device does not support Bluetooth"
        case .unauthorized:
            statusMessage = "Bluetooth access is not authorized"
        case .resetting:
            statusMessage = "Bluetooth is resetting — please wait…"
        case .unknown:
            fallthrough
        @unknown default:
            statusMessage = "Unknown Bluetooth state"
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String : Any], rssi RSSI: NSNumber) {
        DispatchQueue.main.async {
            if !self.discoveredDevices.contains(where: { $0.id == peripheral.identifier }) {
                self.discoveredDevices.append(DiscoveredDevice(peripheral: peripheral))
                print("Найдено устройство: \(peripheral.name ?? "Без имени")")
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        resetSAT(on: peripheral)
        peripheral.delegate = self
        peripheral.discoverServices(nil)  // Запрос всех сервисов
        connectedPeripheralIDs.insert(peripheral.identifier)
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        resetSAT(on: peripheral)
        connectedPeripheralIDs.remove(peripheral.identifier)
        responseListeningPeripheralIDs.remove(peripheral.identifier)
    }
    
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        print("Не удалось подключиться к устройству \(peripheral.name ?? ""): \(error?.localizedDescription ?? "нет ошибки")")
    }
}

// MARK: - CBPeripheralDelegate
extension BluetoothManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            discoveryErrorsByPeripheralID[peripheral.identifier] = [
                "Service discovery failed: \(error.localizedDescription)"
            ]
            print("Service discovery failed: \(error.localizedDescription)")
            return
        }
        discoveryErrorsByPeripheralID[peripheral.identifier] = []
        let services = peripheral.services ?? []
        servicesByPeripheralID[peripheral.identifier] = services
        characteristicsByPeripheralID[peripheral.identifier] = [:]
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        servicesByPeripheralID[peripheral.identifier] = peripheral.services ?? []
        if let error {
            var errors = discoveryErrorsByPeripheralID[peripheral.identifier] ?? []
            errors.append(
                "Characteristic discovery failed for \(service.uuid.uuidString): \(error.localizedDescription)"
            )
            discoveryErrorsByPeripheralID[peripheral.identifier] = errors
            return
        }

        var discovered = characteristicsByPeripheralID[peripheral.identifier] ?? [:]
        discovered[service.uuid.uuidString] = service.characteristics ?? []
        characteristicsByPeripheralID[peripheral.identifier] = discovered
        if service.uuid == SATTransport.service,
           let tx = service.characteristics?.first(where: { isSATTX($0) }),
           tx.properties.contains(.indicate), !tx.isNotifying {
            setNotifications(enabled: true, for: tx, on: peripheral)
        }
        if responseListeningPeripheralIDs.contains(peripheral.identifier), service.uuid != SATTransport.service {
            subscribeToResponseCharacteristics(on: peripheral)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        let identifier = identifier(for: characteristic, on: peripheral)
        if let error {
            if isSATTX(characteristic) { satAssemblies[peripheral.identifier] = nil }
            characteristicStatuses[identifier] =
                "Value update failed: \(error.localizedDescription)"
            return
        }

        guard let data = characteristic.value else {
            characteristicStatuses[identifier] = "No value was returned."
            return
        }

        var messageData = data
        if isSATTX(characteristic) {
            var assembly = satAssemblies[peripheral.identifier] ?? SATMessageAssembly()
            do {
                let complete = try assembly.accept(data)
                satAssemblies[peripheral.identifier] = assembly
                guard let complete else { return }
                messageData = complete
            } catch {
                satAssemblies[peripheral.identifier] = nil
                characteristicStatuses[identifier] = "Invalid SAT fragment. Waiting for a new message."
                return
            }
        }
        let value = String(data: messageData, encoding: .utf8) ?? messageData.map { String(format: "%02X", $0) }.joined(separator: " ")
        characteristicValues[identifier] = value
        if characteristic.isNotifying {
            var messages = deviceMessages[peripheral.identifier] ?? []
            messages.append(
                BluetoothMessage(
                    characteristicUUID: characteristic.uuid.uuidString,
                    value: value
                )
            )
            deviceMessages[peripheral.identifier] = Array(messages.suffix(50))
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        let identifier = identifier(for: characteristic, on: peripheral)
        if isSATRX(characteristic), let transfer = satTransfers[peripheral.identifier] {
            if let error {
                satTransfers[peripheral.identifier] = nil
                let code = (error as NSError).code
                characteristicStatuses[identifier] = "SAT write failed (code \(code)): \(error.localizedDescription). Message not retried."
            } else if transfer.offset < transfer.message.count {
                sendNextSATFragment(to: characteristic, on: peripheral)
            } else {
                satTransfers[peripheral.identifier] = nil
                characteristicStatuses[identifier] = "All SAT fragments acknowledged. This does not confirm a device response."
            }
            return
        }
        if let error {
            characteristicStatuses[identifier] = "Write failed: \(error.localizedDescription)"
        } else {
            characteristicStatuses[identifier] =
                "BLE write acknowledged by the peripheral (transport only)."
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if isSATTX(characteristic) {
            if error == nil && characteristic.isNotifying {
                satReadyPeripheralIDs.insert(peripheral.identifier)
            } else {
                resetSAT(on: peripheral)
            }
        }
        let identifier = identifier(for: characteristic, on: peripheral)
        if let error {
            characteristicStatuses[identifier] =
                "Subscription failed: \(error.localizedDescription)"
        } else {
            characteristicStatuses[identifier] = characteristic.isNotifying
                ? BluetoothStatusText.subscribed
                : BluetoothStatusText.subscriptionDisabled
        }
    }
}

private enum BluetoothStatusText {
    static let writing: LocalizedStringResource = "Writing…"
    static let sentWithoutResponse: LocalizedStringResource = "Sent without response; delivery is not confirmed."
    static let enablingSubscription: LocalizedStringResource = "Enabling subscription…"
    static let disablingSubscription: LocalizedStringResource = "Disabling subscription…"
    static let subscribed: LocalizedStringResource = "Subscribed. Waiting for device messages."
    static let subscriptionDisabled: LocalizedStringResource = "Subscription disabled."
}

// SAT GATT framing is independent of the application payload and BLE connection.
enum SATTransport {
    static let service = CBUUID(string: "aeb0b7b8-a70d-4e4e-a309-978294303e12")
    static let rx = CBUUID(string: "aeb0b7b9-a70d-4e4e-a309-978294303e12")
    static let tx = CBUUID(string: "aeb0b7ba-a70d-4e4e-a309-978294303e12")
}

private struct SATPendingWrite {
    let message: Data
    var offset = 0
}

struct SATMessageAssembly {
    static func fragment(message: Data, offset: Int, end: Int) -> Data {
        let header = UInt16(offset == 0 ? message.count : offset) | (offset == 0 ? 0x8000 : 0)
        var result = Data([UInt8(truncatingIfNeeded: header), UInt8(header >> 8)])
        result.append(message.subdata(in: offset..<end))
        return result
    }

    private var expectedLength = 0
    private var bytes = Data()

    enum FragmentError: Error { case invalid }

    mutating func accept(_ fragment: Data) throws -> Data? {
        let value = Array(fragment)
        guard (3...512).contains(value.count) else { return try reject() }
        let header = UInt16(value[0]) | UInt16(value[1]) << 8
        let number = Int(header & 0x7fff)
        if header & 0x8000 != 0 {
            guard (1...1024).contains(number) else { return try reject() }
            expectedLength = number
            bytes.removeAll(keepingCapacity: true)
        } else {
            guard expectedLength > 0, number > 0, number == bytes.count else { return try reject() }
        }
        guard value.count - 2 <= expectedLength - bytes.count else { return try reject() }
        bytes.append(contentsOf: value.dropFirst(2))
        guard bytes.count == expectedLength else { return nil }
        let message = bytes
        self = SATMessageAssembly()
        return message
    }

    private mutating func reject() throws -> Data? {
        self = SATMessageAssembly()
        throw FragmentError.invalid
    }
}
