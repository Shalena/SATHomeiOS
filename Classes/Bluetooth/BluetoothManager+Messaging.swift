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
        #if DEBUG
        // «Обмін даними» and the dev console wait while a protocol request awaits its response.
        if isSATRX(characteristic), protocolBusyPeripheralIDs.contains(peripheral.identifier) { return false }
        #endif
        return !isSATRX(characteristic) || isSATChannelFree(on: peripheral)
    }

    func isSATChannelFree(on peripheral: CBPeripheral) -> Bool {
        peripheral.state == .connected && phase(on: peripheral) == .ready && satTransfers[peripheral.identifier] == nil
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

    /// `isProtocol`: a DEBUG protocol request, kept out of «Обмін даними» and the dev console.
    func sendSAT(_ data: Data, to rx: CBCharacteristic, on peripheral: CBPeripheral, isProtocol: Bool = false) -> Bool {
        let id = peripheral.identifier
        let key = CharacteristicIdentifier(peripheral: peripheral, characteristic: rx)
        guard (1...1024).contains(data.count) else {
            characteristicStatuses[key] = "Messages must contain 1–1024 bytes."
            return false
        }
        let messageID: UUID
        if isProtocol {
            guard isSATChannelFree(on: peripheral) else { return false }
            messageID = UUID()
        } else {
            guard canSend(to: rx, on: peripheral) else { return false }
            replyTasks[id]?.cancel()
            replyPhases[id] = .idle
            let message = ExchangeMessage(data: data, direction: .outgoing, delivery: .sending)
            appendMessage(message, on: id)
            messageID = message.id
        }
        satTransfers[id] = SATPendingWrite(message: data, messageID: messageID, isProtocol: isProtocol)
        sendNextFragment(to: rx, on: peripheral)
        return true
    }

    /// 15 s without any write result, counted from the last written fragment;
    /// ATT 0x80 retries keep re-arming it.
    private func armWriteTimeout(to rx: CBCharacteristic, on peripheral: CBPeripheral) {
        let id = peripheral.identifier
        let key = CharacteristicIdentifier(peripheral: peripheral, characteristic: rx)
        guard let messageID = satTransfers[id]?.messageID else { return }
        writeTasks[id]?.cancel()
        writeTasks[id] = Task { [weak self, weak peripheral] in
            do { try await Task.sleep(for: .seconds(15)) } catch { return }
            guard let self, let peripheral,
                  self.satTransfers[id]?.messageID == messageID else { return }
            self.characteristicStatuses[key] = "Delivery could not be confirmed. Message not retried."
            self.failConnection(peripheral, message: "Delivery could not be confirmed. Reconnect to continue.")
        }
    }

    /// Writes `transfer.fragment` (first time or a repeat after ATT 0x80).
    func writeCurrentFragment(to rx: CBCharacteristic, on peripheral: CBPeripheral) {
        let id = peripheral.identifier
        guard let transfer = satTransfers[id] else { return }
        characteristicStatuses[CharacteristicIdentifier(peripheral: peripheral, characteristic: rx)] = "Sending…"
        peripheral.writeValue(transfer.fragment, for: rx, type: .withResponse)
        armWriteTimeout(to: rx, on: peripheral)
        #if DEBUG
        if transfer.isProtocol {
            protocolEventHandler?(id, .fragmentWritten(transfer.fragment, isLast: transfer.offset == transfer.message.count))
        }
        #endif
    }

    /// ATT 0x80: the fragment was not accepted. Repeat the same bytes after
    /// 50–100 ms for up to 20 s; then give up without dropping the connection.
    func retryBusyFragment(to rx: CBCharacteristic, on peripheral: CBPeripheral) {
        let id = peripheral.identifier
        guard let transfer = satTransfers[id] else { return }
        writeTasks[id]?.cancel()
        guard let retry = SATBusyRetry.next(after: transfer, now: Date()) else {
            writeTasks[id] = nil
            satTransfers[id] = nil
            characteristicStatuses[CharacteristicIdentifier(peripheral: peripheral, characteristic: rx)] =
                "The device is busy. Message not retried."
            if transfer.isProtocol {
                #if DEBUG
                protocolEventHandler?(id, .transferFailed(.busy))
                #endif
            } else {
                updateDelivery(transfer.messageID, on: id, to: .failed)
                replyPhases[id] = .idle
            }
            return
        }
        satTransfers[id] = retry
        let messageID = retry.messageID
        writeTasks[id] = Task { [weak self, weak peripheral] in
            do { try await Task.sleep(for: SATBusyRetry.delay) } catch { return }
            guard let self, let peripheral, self.satTransfers[id]?.messageID == messageID,
                  let rx = self.satRX(on: peripheral) else { return }
            self.writeCurrentFragment(to: rx, on: peripheral)
        }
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
        transfer.fragment = SATMessageAssembly.fragment(message: transfer.message, offset: transfer.offset, end: end)
        transfer.offset = end
        transfer.busySince = nil
        satTransfers[id] = transfer
        writeCurrentFragment(to: rx, on: peripheral)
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
