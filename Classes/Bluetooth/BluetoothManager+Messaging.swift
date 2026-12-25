import Foundation
import CoreBluetooth

/// SAT message exchange and generic characteristic access.
extension BluetoothManager {
    func satRX(on peripheral: CBPeripheral) -> CBCharacteristic? {
        characteristicsByPeripheralID[peripheral.identifier]?[SATTransport.service.uuidString]?
            .first(where: isSATRX)
    }

    func isSATRX(_ characteristic: CBCharacteristic) -> Bool {
        characteristic.service?.uuid == SATTransport.service && characteristic.uuid == SATTransport.rx
    }

    func isSATTX(_ characteristic: CBCharacteristic) -> Bool {
        characteristic.service?.uuid == SATTransport.service && characteristic.uuid == SATTransport.tx
    }

    func canSend(to characteristic: CBCharacteristic, on peripheral: CBPeripheral) -> Bool {
        guard peripheral.state == .connected else { return false }
        return !isSATRX(characteristic)
            || (phase(on: peripheral) == .ready && satTransfers[peripheral.identifier] == nil)
    }

    @discardableResult
    func sendMessage(_ data: Data, on peripheral: CBPeripheral) -> Bool {
        guard let rx = satRX(on: peripheral) else { return false }
        return sendSAT(data, to: rx, on: peripheral)
    }

    func satWriteLimits(on peripheral: CBPeripheral) -> SATWriteLimits {
        SATWriteLimits(
            maximumWithResponse: peripheral.maximumWriteValueLength(for: .withResponse),
            maximumWithoutResponse: peripheral.maximumWriteValueLength(for: .withoutResponse)
        )
    }

    private func sendSAT(_ data: Data, to rx: CBCharacteristic, on peripheral: CBPeripheral) -> Bool {
        let id = peripheral.identifier
        let key = CharacteristicIdentifier(peripheral: peripheral, characteristic: rx)
        guard (1...1024).contains(data.count) else {
            characteristicStatuses[key] = "Messages must contain 1–1024 bytes."
            return false
        }
        guard canSend(to: rx, on: peripheral) else { return false }
        replyTasks[id]?.cancel()
        replyPhases[id] = .idle
        let message = ExchangeMessage(data: data, direction: .outgoing, delivery: .sending)
        appendMessage(message, on: id)
        satTransfers[id] = SATPendingWrite(message: data, messageID: message.id)
        sendNextFragment(to: rx, on: peripheral)
        writeTasks[id] = Task { [weak self, weak peripheral] in
            do { try await Task.sleep(for: .seconds(15)) } catch { return }
            guard let self, let peripheral,
                  self.satTransfers[id]?.messageID == message.id else { return }
            self.characteristicStatuses[key] = "Delivery could not be confirmed. Message not retried."
            self.failConnection(peripheral, message: "Delivery could not be confirmed. Reconnect to continue.")
        }
        return true
    }

    func sendNextFragment(to rx: CBCharacteristic, on peripheral: CBPeripheral) {
        let id = peripheral.identifier
        guard var transfer = satTransfers[id] else { return }
        // Refresh both API limits for every fragment. The no-response limit
        // bounds an ordinary ATT write; still send and acknowledge withResponse.
        let limits = satWriteLimits(on: peripheral)
        guard limits.payloadSize > 0 else {
            failConnection(peripheral, message: "The Bluetooth write limit is too small.")
            return
        }
        let end = min(transfer.offset + limits.payloadSize, transfer.message.count)
        let fragment = SATMessageAssembly.fragment(message: transfer.message, offset: transfer.offset, end: end)
        transfer.offset = end
        satTransfers[id] = transfer
        characteristicStatuses[CharacteristicIdentifier(peripheral: peripheral, characteristic: rx)] = "Sending…"
        peripheral.writeValue(fragment, for: rx, type: .withResponse)
    }

    func appendMessage(_ message: ExchangeMessage, on id: UUID) {
        exchangeMessages[id] = Array(((exchangeMessages[id] ?? []) + [message]).suffix(50))
        #if DEBUG
        devEventHandler?(.message(id, message))
        #endif
    }

    func updateDelivery(_ messageID: UUID, on id: UUID, to delivery: ExchangeMessage.Delivery) {
        #if DEBUG
        // Terminal transport outcomes must survive eviction from the 50-row UI history.
        devEventHandler?(.delivery(id, messageID, delivery))
        #endif
        guard var messages = exchangeMessages[id],
              let index = messages.firstIndex(where: { $0.id == messageID }) else { return }
        messages[index].delivery = delivery
        exchangeMessages[id] = messages
    }

    func incomingMessages(on peripheral: CBPeripheral) -> [BluetoothMessage] {
        deviceMessages[peripheral.identifier] ?? []
    }

    func value(for characteristic: CBCharacteristic, on peripheral: CBPeripheral) -> String? {
        characteristicValues[CharacteristicIdentifier(peripheral: peripheral, characteristic: characteristic)]
    }

    func status(for characteristic: CBCharacteristic, on peripheral: CBPeripheral) -> LocalizedStringResource? {
        characteristicStatuses[CharacteristicIdentifier(peripheral: peripheral, characteristic: characteristic)]
    }

    func responseCharacteristics(on peripheral: CBPeripheral) -> [CBCharacteristic] {
        (characteristicsByPeripheralID[peripheral.identifier] ?? [:]).values.flatMap { $0 }
            .filter { $0.properties.contains(.notify) || $0.properties.contains(.indicate) }
            .sorted { $0.uuid.uuidString < $1.uuid.uuidString }
    }

    func subscribeToResponseCharacteristics(on peripheral: CBPeripheral) {
        responseListeningPeripheralIDs.insert(peripheral.identifier)
        for characteristic in responseCharacteristics(on: peripheral) where !characteristic.isNotifying {
            setNotifications(enabled: true, for: characteristic, on: peripheral)
        }
    }

    func readValue(for characteristic: CBCharacteristic, from peripheral: CBPeripheral) {
        guard peripheral.state == .connected, characteristic.properties.contains(.read) else { return }
        peripheral.readValue(for: characteristic)
    }

    @discardableResult
    func writeValue(_ value: String, to characteristic: CBCharacteristic, on peripheral: CBPeripheral,
                    type: CBCharacteristicWriteType) -> Bool {
        if isSATRX(characteristic) {
            return sendSAT(Data(value.utf8), to: characteristic, on: peripheral)
        }
        let property: CBCharacteristicProperties = type == .withResponse ? .write : .writeWithoutResponse
        guard peripheral.state == .connected, characteristic.properties.contains(property),
              value.utf8.count <= peripheral.maximumWriteValueLength(for: type) else { return false }
        peripheral.writeValue(Data(value.utf8), for: characteristic, type: type)
        return true
    }

    func setNotifications(enabled: Bool, for characteristic: CBCharacteristic, on peripheral: CBPeripheral) {
        guard peripheral.state == .connected,
              characteristic.properties.contains(.indicate) || characteristic.properties.contains(.notify) else { return }
        peripheral.setNotifyValue(enabled, for: characteristic)
    }
}
