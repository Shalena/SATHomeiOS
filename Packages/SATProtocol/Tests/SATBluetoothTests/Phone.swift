#if SAT_FAKE_BLUETOOTH
import FakeCoreBluetooth
import Foundation
@testable import SATBluetooth

let serviceID = CBUUID(string: "AEB0B7B8-A70D-4E4E-A309-978294303E12")
let rxID = CBUUID(string: "AEB0B7B9-A70D-4E4E-A309-978294303E12")
let txID = CBUUID(string: "AEB0B7BA-A70D-4E4E-A309-978294303E12")

/// BLECentral with an imitated phone. Every event is reported by the test, step by step.
@MainActor
final class Phone {
	let central = BLECentral()
	var manager: CBCentralManager { central.manager }
	private(set) var ends: [String] = []

	init(_ state: CBManagerState = .poweredOn) {
		central.onDisconnect = { [unowned self] _, error in ends.append(errorName(error)) }
		if state != .unknown { turn(state) }
	}

	func turn(_ state: CBManagerState) {
		if state != .poweredOn { for peripheral in manager.known { peripheral.state = .disconnected } }
		manager.state = state
		manager.delegate?.centralManagerDidUpdateState(manager)
	}

	func device() -> CBPeripheral {
		let peripheral = CBPeripheral()
		let service = CBService(serviceID)
		service.characteristics = [CBCharacteristic(rxID, .write), CBCharacteristic(txID, .indicate)]
		service.characteristics!.forEach { $0.service = service }
		peripheral.services = [service]
		manager.known.append(peripheral)
		return peripheral
	}

	func connects(_ peripheral: CBPeripheral) {
		peripheral.state = .connected
		manager.delegate?.centralManager(manager, didConnect: peripheral)
	}

	func ends(_ peripheral: CBPeripheral, _ error: (any Error)? = nil) {
		peripheral.state = .disconnected
		manager.delegate?.centralManager(manager, didDisconnectPeripheral: peripheral, error: error)
	}

	func findsServices(_ peripheral: CBPeripheral, _ error: (any Error)? = nil) {
		peripheral.delegate?.peripheral(peripheral, didDiscoverServices: error)
	}

	func findsCharacteristics(_ peripheral: CBPeripheral, _ error: (any Error)? = nil) {
		peripheral.delegate?.peripheral(peripheral, didDiscoverCharacteristicsFor: peripheral.services![0], error: error)
	}

	func subscribes(_ peripheral: CBPeripheral, _ isNotifying: Bool = true, _ error: (any Error)? = nil) {
		peripheral.tx.isNotifying = isNotifying
		peripheral.delegate?.peripheral(peripheral, didUpdateNotificationStateFor: peripheral.tx, error: error)
	}

	func wrote(_ peripheral: CBPeripheral, _ error: (any Error)? = nil) {
		peripheral.delegate?.peripheral(peripheral, didWriteValueFor: peripheral.rx, error: error)
	}

	func receives(_ peripheral: CBPeripheral, _ value: [UInt8]?, _ error: (any Error)? = nil) {
		peripheral.tx.value = value.map { Data($0) }
		peripheral.delegate?.peripheral(peripheral, didUpdateValueFor: peripheral.tx, error: error)
	}

	/// All steps after the request to connect.
	func prepares(_ peripheral: CBPeripheral) {
		connects(peripheral)
		findsServices(peripheral)
		findsCharacteristics(peripheral)
		subscribes(peripheral)
	}

	func connected(_ peripheral: CBPeripheral) async -> BLETransport {
		let call = await connecting(peripheral)
		prepares(peripheral)
		return try! await call.get()
	}

	/// The call has reached the phone.
	func connecting(_ peripheral: CBPeripheral, timeout: Double = 20) async -> Call<BLETransport> {
		let count = count(.connect(peripheral.identifier))
		let call = connect(peripheral, timeout: timeout)
		await expect(self.count(.connect(peripheral.identifier)), count + 1)
		return call
	}

	func connect(_ peripheral: CBPeripheral, timeout: Double = 20) -> Call<BLETransport> {
		Call { try await self.central.connect(peripheral.identifier, timeout: timeout) }
	}

	func count(_ request: CBCentralManager.Request) -> Int { manager.requests.filter { $0 == request }.count }
}

extension CBPeripheral {
	var rx: CBCharacteristic { services![0].characteristics![0] }
	var tx: CBCharacteristic { services![0].characteristics![1] }
	var writes: [[UInt8]] { requests.compactMap { if case .write(let value) = $0 { return value } else { return nil } } }
}
#endif
