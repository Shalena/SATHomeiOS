#if SAT_FAKE_BLUETOOTH
import FakeCoreBluetooth
import XCTest
@testable import SATBluetooth

@MainActor
final class CentralTests: XCTestCase {
	func testConnection() async {
		let phone = Phone(), device = phone.device()
		let call = await phone.connecting(device)
		await expect(phone.manager.requests, [.connect(device.identifier)])
		phone.connects(device)
		await expect(device.requests, [.discoverServices])
		phone.findsServices(device)
		await expect(device.requests.last, .discoverCharacteristics)
		phone.findsCharacteristics(device)
		await expect(device.requests.last, .subscribe)
		await pause()
		XCTAssertNil(call.end)
		XCTAssertTrue(phone.central.connections.isEmpty)
		phone.subscribes(device)
		await pause()
		await expect(call.value?.deviceID, device.identifier)
		XCTAssertTrue(phone.central.connections[device.identifier] === call.value)

		// Both owners of a connection would read the same messages.
		let second = phone.connect(device)
		await expect(second.end, "alreadyConnected")

		call.value?.disconnect()
		await expect(phone.ends, ["nil"], "At once, not after the report of the phone")
		XCTAssertTrue(phone.central.connections.isEmpty)
		await expect(phone.count(.cancel(device.identifier)), 1)
		phone.ends(device)
		await expect(phone.ends.count, 1)
	}

	func testSecondCallWhileConnecting() async {
		let phone = Phone(), device = phone.device()
		let first = await phone.connecting(device), second = phone.connect(device)
		await expect([first.end, second.end], [nil, "alreadyConnected"])
		second.cancel()
		await pause()
		phone.prepares(device)
		await pause()
		await expect(first.end, "ok")
	}

	/// Whatever goes wrong before the channel is ready ends the call and the connection.
	func testFailedPreparation() async {
		let steps: [(expected: String, step: @MainActor (Phone, CBPeripheral) -> Void)] = [
			("connectionFailed", { $1.state = .disconnected; $0.manager.delegate?.centralManager($0.manager, didFailToConnect: $1, error: nil) }),
			("connectionFailed", { $0.connects($1); $0.ends($1, attError(6)) }),
			("connectionFailed", { $1.services = nil; $0.connects($1); $0.findsServices($1, attError(1)) }),
			("connectionFailed", { $0.connects($1); $0.findsServices($1, attError(1)) }),
			("connectionFailed", { $0.connects($1); $0.findsServices($1); $0.findsCharacteristics($1, attError(1)) }),
			("incompatibleDevice", { $1.services = []; $0.connects($1); $0.findsServices($1) }),
			("incompatibleDevice", { $1.services![0].characteristics!.removeLast(); $0.connects($1); $0.findsServices($1); $0.findsCharacteristics($1) }),
			("incompatibleDevice", {
				$1.services![0].characteristics = [CBCharacteristic(rxID, .write), CBCharacteristic(txID, .notify)]
				$0.connects($1); $0.findsServices($1); $0.findsCharacteristics($1)
			}),
			("connectionFailed", { $0.connects($1); $0.findsServices($1); $0.findsCharacteristics($1); $0.subscribes($1, false, attError(1)) }),
			("connectionFailed", { $0.connects($1); $0.findsServices($1); $0.findsCharacteristics($1); $0.ends($1) }),
		]
		for (index, (expected, step)) in steps.enumerated() {
			let phone = Phone(), device = phone.device(), healthy = device.services
			let call = await phone.connecting(device)
			step(phone, device)
			await pause()
			await expect(call.end, expected, "step \(index)")
			await expect(phone.count(.cancel(device.identifier)), device.state == .disconnected ? 0 : 1, "step \(index)")
			await expect(phone.ends, [], "There was no connection to end")

			if device.state != .disconnected { phone.ends(device) }
			device.services = healthy
			healthy?[0].characteristics = [CBCharacteristic(rxID, .write), CBCharacteristic(txID, .indicate)]
			healthy?[0].characteristics?.forEach { $0.service = healthy?[0] }
			let transport = await phone.connected(device)
			XCTAssertTrue(transport.isOpen, "step \(index): the next call must work")
		}
	}

	func testUnknownDevice() async {
		let phone = Phone()
		let call = Call { try await phone.central.connect(UUID()) }
		await pause()
		await expect(call.end, "unknownDevice")
	}

	func testTimeout() async {
		for steps in 0 ..< 4 {
			let phone = Phone(), device = phone.device()
			let call = await phone.connecting(device, timeout: 0.15)
			if steps > 0 { phone.connects(device) }
			if steps > 1 { phone.findsServices(device) }
			if steps > 2 { phone.findsCharacteristics(device) }
			await expect(call.end, "connectionTimeout")
			await expect(phone.count(.cancel(device.identifier)), 1)
			phone.findsServices(device)	// Late events
			phone.findsCharacteristics(device)
			phone.subscribes(device)
			await pause()
			XCTAssertTrue(phone.central.connections.isEmpty)
		}
		// The timer of a finished call does not touch the connection.
		let phone = Phone(), device = phone.device()
		let call = await phone.connecting(device, timeout: 0.2)
		phone.prepares(device)
		try? await Task.sleep(nanoseconds: 300_000_000)
		await expect(call.end, "ok")
		await expect(call.value?.isOpen, true)
	}

	func testCancellation() async {
		for steps in 0 ..< 5 {
			let phone = Phone(), device = phone.device()
			let call = phone.connect(device)
			if steps == 0 { call.cancel() }	// Before it has started
			await pause()
			if steps > 1 { phone.connects(device) }
			if steps > 2 { phone.findsServices(device) }
			if steps > 3 { phone.findsCharacteristics(device) }
			call.cancel()
			await pause()
			await expect(call.end, "cancelled")
			await expect(phone.count(.cancel(device.identifier)), steps == 0 ? 0 : 1)
			XCTAssertTrue(phone.central.connections.isEmpty)
		}
	}

	/// The request to cancel comes when the call is over and the next one goes on.
	func testLateCancellation() async {
		let phone = Phone(), device = phone.device()
		let first = await phone.connecting(device)
		let second = phone.connect(device)	// Runs before the cancellation comes.
		phone.ends(device)
		first.cancel()
		await pause()
		await expect([first.end, second.end], ["connectionFailed", nil])
		phone.prepares(device)
		await pause()
		await expect(second.end, "ok")
	}

	/// The channel became ready, but the task was cancelled or the connection lost before the
	/// task went on. Nobody would have ended such a connection.
	func testEndBeforeTheCallReturns() async {
		for isLost in [false, true] {
			let phone = Phone(), device = phone.device()
			let call = await phone.connecting(device)
			phone.prepares(device)
			if isLost { phone.ends(device) } else { call.cancel() }
			await pause()
			await expect(call.end, isLost ? "connectionLost" : "cancelled")
			await expect(phone.count(.cancel(device.identifier)), isLost ? 0 : 1)
			XCTAssertTrue(phone.central.connections.isEmpty)
			await expect(phone.ends, [], "The application never had this connection")
			if !isLost { phone.ends(device) }
			let next = await phone.connected(device)
			XCTAssertTrue(next.isOpen)
		}
	}

	// ---- The next connection with the same device ----

	func testReconnectWaitsForTheEnd() async throws {
		let phone = Phone(), device = phone.device()
		let old = await phone.connected(device)
		let send = Call { try await old.send([UInt8](repeating: 1, count: 40)) }
		await pause()
		old.disconnect()
		let call = phone.connect(device)
		await pause()
		await expect(phone.count(.connect(device.identifier)), 1, "The phone has not ended the old one")

		// Events of the old connection while the new one waits
		phone.wrote(device)
		phone.receives(device, [1, 0x80, 1])
		phone.subscribes(device)
		phone.findsServices(device)
		await pause()
		await expect([send.end, call.end], ["connectionLost", nil])
		await expect(device.writes.count, 1)

		phone.ends(device)
		await expect(phone.count(.connect(device.identifier)), 2)
		phone.prepares(device)
		await pause()
		let new = try await call.get()
		XCTAssertFalse(new === old)
		old.disconnect()	// Of no effect any more
		XCTAssertTrue(new.isOpen)
		XCTAssertTrue(phone.central.connections[device.identifier] === new)
		await expect(phone.ends, ["nil"])

		// A message of the new connection does not come to the old one.
		phone.receives(device, [1, 0x80, 7])
		new.disconnect()
		var messages: [[UInt8]] = []
		for try await message in old.messages { messages.append(message) }
		await expect(messages, [])
		for try await message in new.messages { messages.append(message) }
		await expect(messages, [[7]])
	}

	/// The phone forgot a connection being made at once, and reports that only later or never.
	func testLateReportOfTheEnd() async {
		let phone = Phone(), device = phone.device()
		phone.manager.forgetsPending = true
		let first = await phone.connecting(device)
		first.cancel()
		await pause()
		let second = await phone.connecting(device)
		await expect([first.end, second.end], ["cancelled", nil])
		await expect(phone.count(.connect(device.identifier)), 2)

		phone.manager.delegate?.centralManager(phone.manager, didDisconnectPeripheral: device, error: nil)
		await pause()
		XCTAssertNil(second.end, "The report belongs to the first one")
		phone.prepares(device)
		await pause()
		await expect(second.end, "ok")
	}

	/// The report about the end is lost, but the phone knows that there is no connection.
	func testNoReportOfTheEnd() async {
		let phone = Phone(), device = phone.device()
		let first = await phone.connecting(device)
		first.cancel()
		await pause()
		device.state = .disconnected
		let second = await phone.connected(device)
		XCTAssertTrue(second.isOpen)
	}

	/// The device was connected in the moment of cancelling.
	func testLateConnection() async {
		let phone = Phone(), device = phone.device()
		phone.manager.forgetsPending = true
		let call = await phone.connecting(device)
		call.cancel()
		await pause()
		phone.connects(device)
		await expect(phone.count(.cancel(device.identifier)), 2)
		await expect(device.requests, [])
	}

	func testWaitingForTheEndCanBeCancelled() async {
		let phone = Phone(), device = phone.device()
		let old = await phone.connected(device)
		old.disconnect()
		let call = phone.connect(device), slow = phone.connect(device, timeout: 0.02)
		await expect(slow.end, "alreadyConnected")
		call.cancel()
		await pause()
		await expect(call.end, "cancelled")
		let late = phone.connect(device, timeout: 0.02)
		await expect(late.end, "connectionTimeout")
		await expect(phone.count(.connect(device.identifier)), 1)
		await expect(phone.count(.cancel(device.identifier)), 1)
		phone.ends(device)
		await expect(phone.count(.connect(device.identifier)), 1, "Nobody waits any more")
		let next = await phone.connected(device)
		XCTAssertTrue(next.isOpen)
	}

	func testRepeatedReports() async {
		let phone = Phone(), device = phone.device()
		let transport = await phone.connected(device)
		phone.manager.delegate?.centralManager(phone.manager, didConnect: device)
		phone.subscribes(device)
		phone.findsServices(device)
		XCTAssertTrue(transport.isOpen)
		await expect(device.requests.count, 3)
		phone.ends(device, attError(6))
		phone.ends(device)
		await expect(phone.ends, ["connectionLost"])
	}

	// ---- The state of Bluetooth ----

	func testConnectBeforeBluetoothIsReady() async {
		let phone = Phone(.unknown), device = phone.device()
		let call = phone.connect(device), slow = phone.connect(phone.device(), timeout: 0.02)
		await expect(slow.end, "connectionTimeout")
		await expect([call.end, slow.end], [nil, "connectionTimeout"])
		phone.turn(.poweredOn)
		await expect(phone.manager.requests, [.connect(device.identifier)])
		phone.prepares(device)
		await pause()
		await expect(call.end, "ok")

		for state in [CBManagerState.poweredOff, .unauthorized, .unsupported] {
			let phone = Phone(.unknown), device = phone.device()
			let early = phone.connect(device)
			await pause()
			phone.turn(state)
			let late = phone.connect(device)
			await expect([early.end, late.end], ["bluetoothUnavailable", "bluetoothUnavailable"])
		}
	}

	func testBluetoothTurnedOff() async {
		let phone = Phone(), ready = phone.device(), connecting = phone.device(), closing = phone.device()
		var states: [CBManagerState] = []
		phone.central.onStateChange = { states.append($0) }
		let transport = await phone.connected(ready)
		let old = await phone.connected(closing)
		old.disconnect()
		let send = Call { try await transport.send([1]) }
		let first = phone.connect(connecting), second = phone.connect(closing)
		await expect(phone.count(.connect(connecting.identifier)), 1)
		await pause()

		phone.turn(.poweredOff)
		await pause()
		await expect([send.end, first.end, second.end], [String](repeating: "bluetoothUnavailable", count: 3))
		XCTAssertFalse(transport.isOpen)
		await expect(phone.ends, ["nil", "bluetoothUnavailable"])
		XCTAssertTrue(phone.central.connections.isEmpty)
		for device in [ready, connecting, closing] { phone.ends(device) }	// Reports may still come.

		phone.turn(.poweredOn)
		await expect(states, [.poweredOff, .poweredOn])
		await expect(phone.manager.requests.filter { if case .connect = $0 { return true } else { return false } }.count, 3, "Nothing connects by itself")
		for device in [ready, connecting, closing] {
			let transport = await phone.connected(device)
			XCTAssertTrue(transport.isOpen)
		}
	}

	/// The Bluetooth service of the phone restarts: a call of `connect` survives that.
	func testReset() async {
		let phone = Phone(), device = phone.device()
		let call = await phone.connecting(device)
		phone.connects(device)
		phone.turn(.resetting)
		await pause()
		XCTAssertNil(call.end)
		phone.turn(.poweredOn)
		await expect(phone.count(.connect(device.identifier)), 2)
		phone.prepares(device)
		await pause()
		await expect(call.end, "ok")
	}

	// ---- An open connection ----

	func testMessages() async throws {
		let phone = Phone(), device = phone.device()
		device.writeLengths = (withResponse: 512, withoutResponse: 253)
		let transport = await phone.connected(device)
		let message = [UInt8](repeating: 5, count: 300)
		let call = Call { try await transport.send(message) }
		await pause()
		await expect(device.writes, [[0x2C, 0x81] + message[..<251]])
		phone.wrote(device, attError(0x80))
		await expect(device.writes.count, 2)
		await expect(device.writes[1], device.writes[0])
		phone.wrote(device)
		await expect(device.writes.count, 3)
		phone.receives(device, [2, 0x80, 8])
		phone.receives(device, [1, 0, 9])	// The answer comes before the result of the last fragment.
		phone.wrote(device)
		await pause()
		await expect(call.end, "ok")

		phone.receives(device, nil, attError(1))
		await expect(transport.invalidFragments, 1)
		transport.disconnect()
		var messages: [[UInt8]] = []
		for try await message in transport.messages { messages.append(message) }
		await expect(messages, [[8, 9]])
	}

	/// 0x80 is "busy" only as an error of ATT.
	func testErrorsOfWriting() async {
		for error in [attError(0xFD), attError(0x81), NSError(domain: CBErrorDomain, code: 0x80)] {
			let phone = Phone(), device = phone.device()
			let transport = await phone.connected(device)
			let call = Call { try await transport.send([1]) }
			await pause()
			phone.wrote(device, error)
			await pause()
			await expect(call.end, "writeFailed")
			await expect(phone.ends, ["writeFailed"])
			await expect(phone.count(.cancel(device.identifier)), 1)
			await expect(device.writes.count, 1)
		}
	}

	func testChannelClosedByTheDevice() async {
		let events: [@MainActor (Phone, CBPeripheral) -> Void] = [
			{ $0.subscribes($1, false) },
			{ $1.delegate?.peripheral($1, didModifyServices: $1.services!) },
			{ $0.ends($1, attError(6)) },
		]
		for event in events {
			let phone = Phone(), device = phone.device()
			let transport = await phone.connected(device)
			device.delegate?.peripheral(device, didModifyServices: [CBService(CBUUID(string: "180A"))])
			XCTAssertTrue(transport.isOpen, "Not our service")
			event(phone, device)
			await expect(phone.ends, ["connectionLost"])
			await expect(phone.count(.cancel(device.identifier)), device.state == .disconnected ? 0 : 1)
		}
	}

	/// The phone may still report the subscription to a characteristic that is no longer valid.
	func testServicesModifiedDuringPreparation() async {
		for steps in 1 ... 3 {
			let phone = Phone(), device = phone.device()
			let call = await phone.connecting(device)
			phone.connects(device)
			if steps > 1 { phone.findsServices(device) }
			if steps > 2 { phone.findsCharacteristics(device) }
			let requests = device.requests
			device.delegate?.peripheral(device, didModifyServices: device.services!)
			phone.findsServices(device)
			phone.findsCharacteristics(device)
			phone.subscribes(device)
			await expect(call.end, "connectionFailed")
			await expect(device.requests, requests)
			await expect(phone.count(.cancel(device.identifier)), 1)

			let next = phone.connect(device)
			await pause()
			device.delegate?.peripheral(device, didModifyServices: device.services!)
			phone.ends(device)
			await expect(phone.count(.connect(device.identifier)), 2, "The next call only waits for the end")
			phone.prepares(device)
			await expect(next.end, "ok")
		}
	}

	func testSeveralDevices() async {
		let phone = Phone(), devices = (0 ..< 3).map { _ in phone.device() }
		let calls = devices.map { phone.connect($0) }
		await pause()
		for device in devices.reversed() { phone.connects(device) }	// Steps of different devices are mixed.
		for device in devices { phone.findsServices(device) }
		for device in devices.reversed() { phone.findsCharacteristics(device) }
		for device in devices { phone.subscribes(device) }
		await pause()
		let transports = calls.compactMap(\.value)
		await expect(transports.map(\.deviceID), devices.map(\.identifier))

		let sends = transports.enumerated().map { index, transport in Call { try await transport.send([UInt8(index)]) } }
		await pause()
		phone.ends(devices[1], attError(6))
		phone.wrote(devices[2])
		await pause()
		await expect(sends.map(\.end), [nil, "connectionLost", "ok"])
		phone.wrote(devices[0])
		await pause()
		await expect(sends[0].end, "ok")
		await expect(transports.map(\.isOpen), [true, false, true])
		await expect(Set(phone.central.connections.keys), [devices[0].identifier, devices[2].identifier])
	}

	func testLifeOfCentral() async {
		var phone: Phone? = Phone()
		let device = phone!.device()
		weak var central: BLECentral?
		central = phone!.central
		var transport: BLETransport? = await phone!.connected(device)
		phone!.central.onDisconnect = nil
		phone = nil
		await pause()
		XCTAssertNotNil(central, "It has an open connection")
		transport!.disconnect()
		transport = nil
		await pause()
		XCTAssertNil(central)
	}

	// ---- Scanning ----

	private func advertise(_ phone: Phone, _ device: CBPeripheral, _ serviceData: [UInt8]?, rssi: Int = -50, _ more: [String: Any] = [:]) {
		var data = more
		if let serviceData { data[CBAdvertisementDataServiceDataKey] = [serviceID: Data(serviceData)] }
		phone.manager.delegate?.centralManager(phone.manager, didDiscover: device, advertisementData: data, rssi: NSNumber(value: rssi))
	}

	func testScan() async {
		let phone = Phone(.unknown), device = CBPeripheral()
		var seen: [BLEDevice] = []
		let reader = Task { for await device in phone.central.scan() { seen.append(device) } }
		await pause()
		phone.turn(.poweredOn)
		await expect(phone.manager.requests, [.scan])

		let data = bytes("01 05 04 01 00 00 FF 00 00 00 01 00 00")
		advertise(phone, device, nil, [CBAdvertisementDataLocalNameKey: "SATheat", CBAdvertisementDataIsConnectable: NSNumber(value: false)])
		advertise(phone, device, data)
		advertise(phone, device, nil, rssi: 127)
		advertise(phone, device, [2, 1])
		await pause()
		await expect(seen.map(\.serviceData), [nil, data, data, [2, 1]], "SAT Data is kept until it changes")
		await expect(seen.map { $0.advertisement?.serialNumber }, [nil, 0xFF00_0001, 0xFF00_0001, nil])
		await expect(seen.map(\.rssi), [-50, -50, nil, -50])
		await expect(seen.map(\.isConnectable), [false, true, true, true])
		await expect(seen[0].name, "SATheat")

		// The phone does not have to know the device otherwise.
		let call = Call { try await phone.central.connect(device.identifier) }
		await pause()
		await expect(phone.count(.connect(device.identifier)), 1)
		call.cancel()

		phone.turn(.poweredOff)
		phone.turn(.poweredOn)
		await expect(phone.count(.scan), 2)
		reader.cancel()
		await pause()
		await expect(phone.count(.stopScan), 1)
		advertise(phone, device, data)
		await expect(seen.count, 4)
	}

	func testEndOfScan() async {
		let phone = Phone()
		let first = Call { for await _ in phone.central.scan() {} }
		await pause()
		let second = Call { for await _ in phone.central.scan() {} }
		await pause()
		await expect([first.end, second.end], ["ok", nil], "The new one must not be ended by the old one")
		await expect(phone.manager.requests, [.scan, .stopScan, .scan])
		phone.central.stopScan()
		phone.central.stopScan()
		await pause()
		await expect(second.end, "ok")
		_ = phone.central.scan()	// Nobody reads it.
		await pause()
		await expect(phone.manager.requests.last, .stopScan)
	}
}
#endif
