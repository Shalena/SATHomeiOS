import Foundation
import CoreBluetooth

extension BluetoothManager: @preconcurrency CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothAvailable = central.state == .poweredOn
        switch central.state {
        case .poweredOn: statusMessage = "Bluetooth is ready."
        case .poweredOff: statusMessage = "Turn on Bluetooth to find devices."
        case .unauthorized: statusMessage = "Allow Bluetooth access in Settings."
        case .unsupported: statusMessage = "Bluetooth is not available on this device."
        case .resetting: statusMessage = "Bluetooth is restarting…"
        default: statusMessage = "Waiting for Bluetooth…"
        }
        if bluetoothAvailable {
            beginScanIfPossible()
        } else {
            central.stopScan()
            isScanning = false
            scanTask?.cancel()
            for peripheral in activePeripherals.values {
                clearChannel(peripheral)
            }
            activePeripherals.removeAll()
            for id in Array(connectionPhases.keys) {
                connectionPhases[id] = .disconnected
                connectionTasks[id]?.cancel()
            }
            connectedPeripheralIDs = []
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard isScanning else { return }
        let old = discoveredDevices.first(where: { $0.id == peripheral.identifier })
        let payload = (advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data])?[SATTransport.service]
            ?? old?.serviceData
        let device = DiscoveredDevice(
            peripheral: peripheral, serviceData: payload,
            isConnectable: (advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue
                ?? old?.isConnectable ?? true,
            rssi: RSSI.intValue
        )
        if let index = discoveredDevices.firstIndex(where: { $0.id == device.id }) {
            discoveredDevices[index] = device
        } else {
            discoveredDevices.append(device)
        }
        // Keep conflicting transport candidates separate; never silently merge their identities.
        let groups = Dictionary(grouping: discoveredDevices.filter { $0.metadata?.isValid == true }) {
            $0.metadata?.serialNumber
        }
        identityConflicts = Set(groups.values.filter { $0.count > 1 }.flatMap { $0.map(\.id) })
        #if DEBUG
        devEventHandler?(.discovery)
        #endif
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard phase(on: peripheral) == .connecting else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        connectedPeripheralIDs.insert(peripheral.identifier)
        connectionPhases[peripheral.identifier] = .preparing
        peripheral.discoverServices([SATTransport.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        failConnection(peripheral, message: "Could not connect. Check the device and try again.")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let failed = phase(on: peripheral) == .failed
        clearChannel(peripheral)
        connectedPeripheralIDs.remove(peripheral.identifier)
        activePeripherals[peripheral.identifier] = nil
        connectionTasks[peripheral.identifier]?.cancel()
        if !failed { connectionPhases[peripheral.identifier] = .disconnected }
        #if DEBUG
        if error != nil { devEventHandler?(.error(peripheral.identifier, "BLE connection lost")) }
        #endif
    }
}

extension BluetoothManager: @preconcurrency CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard phase(on: peripheral) == .preparing else { return }
        guard error == nil, let service = peripheral.services?.first(where: { $0.uuid == SATTransport.service }) else {
            failConnection(peripheral, message: "The SAT service is unavailable.")
            return
        }
        servicesByPeripheralID[peripheral.identifier] = [service]
        peripheral.discoverCharacteristics([SATTransport.rx, SATTransport.tx], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard phase(on: peripheral) == .preparing else { return }
        guard error == nil,
              let rx = service.characteristics?.first(where: isSATRX),
              let tx = service.characteristics?.first(where: isSATTX),
              rx.properties.contains(.write), tx.properties.contains(.indicate) else {
            failConnection(peripheral, message: "The device does not provide the required data channel.")
            return
        }
        characteristicsByPeripheralID[peripheral.identifier] = [service.uuid.uuidString: [rx, tx]]
        peripheral.setNotifyValue(true, for: tx)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        let key = CharacteristicIdentifier(peripheral: peripheral, characteristic: characteristic)
        guard isSATTX(characteristic) else { return }
        guard error == nil, characteristic.isNotifying else {
            failConnection(peripheral, message: "The data channel closed. Reconnect to continue.")
            return
        }
        guard phase(on: peripheral) == .preparing else { return }
        connectionTasks[peripheral.identifier]?.cancel()
        connectionPhases[peripheral.identifier] = .ready
        characteristicStatuses[key] = "Ready to receive messages."
        #if DEBUG
        protocolEventHandler?(peripheral.identifier, .channelReady(
            withResponse: peripheral.maximumWriteValueLength(for: .withResponse),
            withoutResponse: peripheral.maximumWriteValueLength(for: .withoutResponse)))
        #endif
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        let id = peripheral.identifier
        let key = CharacteristicIdentifier(peripheral: peripheral, characteristic: characteristic)
        guard isSATRX(characteristic), let transfer = satTransfers[id] else { return }
        #if DEBUG
        if transfer.isProtocol { protocolEventHandler?(id, .writeResponse(att: error.map { ($0 as NSError).code })) }
        #endif
        if let error {
            let code = (error as NSError).code
            // The fragment was not accepted: repeat it instead of dropping the connection.
            if code == 0x80 {
                retryBusyFragment(to: characteristic, on: peripheral)
                return
            }
            writeTasks[id]?.cancel()
            satTransfers[id] = nil
            if transfer.isProtocol {
                #if DEBUG
                protocolEventHandler?(id, .transferFailed(.att(code)))
                #endif
            } else {
                updateDelivery(transfer.messageID, on: id, to: .unknown)
                replyPhases[id] = .unknown
            }
            switch code {
            case 0xFD: characteristicStatuses[key] = "The data channel is not ready. Reconnect to continue."
            case 0x81: characteristicStatuses[key] = "The device rejected a message fragment."
            case 0x82: characteristicStatuses[key] = "The device rejected the message length."
            default: characteristicStatuses[key] = "Sending failed: \(error.localizedDescription)"
            }
            // Reset the logical channel before another attempt; never continue an uncertain assembly.
            failConnection(peripheral, message: characteristicStatuses[key] ?? "Sending failed.")
            return
        }
        if transfer.offset < transfer.message.count {
            sendNextFragment(to: characteristic, on: peripheral)
        } else {
            satTransfers[id] = nil
            writeTasks[id]?.cancel()
            characteristicStatuses[key] = "All fragments received. This does not confirm a device response."
            if transfer.isProtocol {
                #if DEBUG
                protocolEventHandler?(id, .messageAccepted)
                #endif
                return
            }
            updateDelivery(transfer.messageID, on: id, to: .acknowledged)
            let messages = exchangeMessages[id] ?? []
            let outgoingIndex = messages.firstIndex(where: { $0.id == transfer.messageID })
            let alreadyReceived = outgoingIndex.map { index in
                messages.dropFirst(index + 1).contains { $0.direction == .incoming }
            } ?? false
            replyPhases[id] = alreadyReceived ? .received : .waiting
            guard !alreadyReceived else { return }
            replyTasks[id] = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(10)) } catch { return }
                if self?.replyPhases[id] == .waiting { self?.replyPhases[id] = .noResponse }
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        let id = peripheral.identifier
        let key = CharacteristicIdentifier(peripheral: peripheral, characteristic: characteristic)
        guard isSATTX(characteristic), phase(on: peripheral) == .ready else { return }
        guard error == nil, let data = characteristic.value else {
            satAssemblies[id] = nil
            characteristicStatuses[key] = "Could not receive a message."
            #if DEBUG
            protocolEventHandler?(id, .assemblyFailed)
            devEventHandler?(.error(id, "Could not receive a message"))
            #endif
            return
        }
        #if DEBUG
        protocolEventHandler?(id, .fragmentReceived(data))
        #endif
        var assembly = satAssemblies[id] ?? SATMessageAssembly()
        do {
            let message = try assembly.accept(data)
            satAssemblies[id] = assembly
            guard let message else { return }
            #if DEBUG
            // Checked before the hook: delivering the response ends the busy state.
            let protocolOwned = protocolBusyPeripheralIDs.contains(id)
            protocolEventHandler?(id, .messageReceived(message))
            // A protocol response does not belong to «Обмін даними» or the dev console.
            if protocolOwned { return }
            #endif
            let incoming = ExchangeMessage(data: message, direction: .incoming, delivery: .acknowledged)
            appendMessage(incoming, on: id)
            characteristicValues[key] = incoming.value
            replyTasks[id]?.cancel()
            replyPhases[id] = .received
            let entry = BluetoothMessage(characteristicUUID: characteristic.uuid.uuidString, value: incoming.value)
            deviceMessages[id] = Array(((deviceMessages[id] ?? []) + [entry]).suffix(50))
        } catch {
            satAssemblies[id] = nil
            characteristicStatuses[key] = "Invalid message fragment. Waiting for a new message."
            #if DEBUG
            protocolEventHandler?(id, .assemblyFailed)
            devEventHandler?(.error(id, "Invalid SAT message fragment"))
            #endif
        }
    }
}
