#if DEBUG
import Foundation
import CoreBluetooth

/// Connects the Bluetooth transport with protocol clients and the journal.
/// One client per device: its queue survives closing and reopening the screen.
@MainActor
final class SATProtocolHub {
    let log = SATProtocolLog()
    private let bluetooth: BluetoothManager
    private var clients: [UUID: SATProtocolClient] = [:]

    init(bluetooth: BluetoothManager) {
        self.bluetooth = bluetooth
        bluetooth.protocolEventHandler = { [weak self] id, event in
            self?.handle(id, event)
        }
    }

    /// The client keeps only the identifier: every send takes the current
    /// connected object, which may change after Bluetooth restarts.
    func client(for id: UUID) -> SATProtocolClient {
        if let client = clients[id] { return client }
        let bluetooth = self.bluetooth
        let client = SATProtocolClient(send: { data in
            guard let peripheral = bluetooth.activePeripherals[id],
                  let rx = bluetooth.satRX(on: peripheral) else { return false }
            return bluetooth.sendSAT(data, to: rx, on: peripheral, isProtocol: true)
        }, log: log)
        client.onBusyChange = { busy in
            if busy {
                bluetooth.protocolBusyPeripheralIDs.insert(id)
            } else {
                bluetooth.protocolBusyPeripheralIDs.remove(id)
            }
        }
        clients[id] = client
        return client
    }

    private func handle(_ id: UUID, _ event: SATTransportEvent) {
        log.record(event)
        clients[id]?.handle(event)
    }
}
#endif
