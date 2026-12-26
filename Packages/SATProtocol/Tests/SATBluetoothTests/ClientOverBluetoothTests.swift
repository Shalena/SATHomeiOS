#if SAT_FAKE_BLUETOOTH
import FakeCoreBluetooth
import SATCatalog
import SATProtocol
import XCTest
@testable import SATBluetooth

/// A device that behaves as the firmware does: it takes one message at a time, answers 0x80
/// until its answer has gone, and sends the answer by fragments.
@MainActor
private final class Device {
	let peripheral: CBPeripheral
	private let phone: Phone
	private var assembly = Assembly()
	/// How many more times to answer 0x80.
	var busy = 0
	/// Waits before the answer; `nil` is silence.
	var answer: @MainActor ([UInt8]) async -> [UInt8]?
	/// The answer overtakes the result of the last write.
	var isFast = false
	private(set) var received: [[UInt8]] = []

	init(_ phone: Phone, valueSize: Int = 20, _ answer: @escaping @MainActor ([UInt8]) async -> [UInt8]?) {
		self.phone = phone
		self.answer = answer
		peripheral = phone.device()
		peripheral.writeLengths.withoutResponse = valueSize
		peripheral.onRequest = { [unowned self] request in
			Task { @MainActor in await self.handle(request) }
		}
	}

	private func handle(_ request: CBPeripheral.Request) async {
		guard peripheral.state == .connected else { return }
		switch request {
		case .discoverServices: phone.findsServices(peripheral)
		case .discoverCharacteristics: phone.findsCharacteristics(peripheral)
		case .subscribe:
			assembly = Assembly()
			phone.subscribes(peripheral)
		case .write(let value):
			if busy > 0 { busy -= 1; return phone.wrote(peripheral, attError(0x80)) }

			switch assembly.accept(value) {
			case .invalid: phone.wrote(peripheral, attError(0x81))
			case .partial: phone.wrote(peripheral)
			case .message(let message):
				received.append(message)
				if !isFast { phone.wrote(peripheral) }
				if let answer = await answer(message) { send(answer) }
				if isFast { phone.wrote(peripheral) }
			}
		}
	}

	func send(_ message: [UInt8]) {
		guard peripheral.state == .connected else { return }
		var offset = 0
		while offset < message.count {
			let fragment = Fragment.make(message, from: offset, valueSize: peripheral.writeLengths.withoutResponse)
			offset += fragment.count - 2
			phone.receives(peripheral, fragment)
		}
	}
}

@MainActor
final class ClientOverBluetoothTests: XCTestCase {
	/// Read of any setting: the string "ab…" of `size` bytes.
	private static func string(_ request: [UInt8], size: Int) -> [UInt8] {
		let length = 8 + size
		return [UInt8(length & 0xFF), UInt8(length >> 8), request[2], request[3], request[4], request[5] | 0x80, 0] + (0 ..< size).map { UInt8(97 + $0 % 26) } + [0]
	}

	private func connect(_ phone: Phone, _ device: Device) async throws -> BLETransport {
		phone.manager.onRequest = { [unowned phone] request in
			Task { @MainActor in
				switch request {
				case .connect(let id): phone.manager.known.first { $0.identifier == id }.map(phone.connects)
				case .cancel(let id): phone.manager.known.first { $0.identifier == id }.map { phone.ends($0) }
				default: break
				}
			}
		}
		return try await phone.central.connect(device.peripheral.identifier)
	}

	func testExchange() async throws {
		for valueSize in [20, 182, 253, 512] {
			for isFast in [false, true] {
				let phone = Phone()
				let device = Device(phone, valueSize: valueSize) { Self.string($0, size: 900) }
				device.isFast = isFast
				device.busy = 2
				let client = SATClient(transport: try await connect(phone, device))
				for _ in 0 ..< 3 {
					let value = try await client.settings.read(TimeSettings.sntpServer)
					XCTAssertEqual(value.utf8.count, 900)
				}
				try? await client.settings.write(String(repeating: "x", count: 700), to: TimeSettings.sntpServer)
				XCTAssertEqual(device.received.map(\.count), [8, 8, 8, 709])
			}
		}
	}

	/// The task is cancelled while the device is busy, so the device must never get the command.
	func testCancelledCommandIsNotDelivered() async throws {
		let phone = Phone(), device = Device(phone) { Self.string($0, size: 1) }
		let client = SATClient(transport: try await connect(phone, device))
		device.busy = 1_000_000
		let command = Call { try await client.commands.invoke(WifiCommands.disconnect) }
		await expect(device.peripheral.writes.count > 2, true)
		command.cancel()
		await expect(command.end != nil, true)
		XCTAssertEqual(command.end, "cancelled")
		device.busy = 0
		let value = try await client.settings.read(TimeSettings.sntpServer)
		XCTAssertEqual(value, "a")
		XCTAssertEqual(device.received.map { $0[4] }, [1], "Only the reading")
	}

	func testTimeoutAndLateAnswer() async throws {
		let phone = Phone(), device = Device(phone) { _ in nil }
		let client = SATClient(transport: try await connect(phone, device), timeout: 0.05)
		let first = Call { try await client.settings.read(TimeSettings.sntpServer) }
		await expect(first.end != nil, true)
		XCTAssertEqual(first.end, "timeout")

		device.answer = { request in
			device.send(Self.string(device.received[0], size: 5))	// Late
			return Self.string(request, size: 2)
		}
		let value = try await client.settings.read(TimeSettings.sntpServer)
		XCTAssertEqual(value, "ab")
	}

	func testLossDuringCommandAndNewClient() async throws {
		let phone = Phone(), device = Device(phone) { _ in nil }
		let transport = try await connect(phone, device)
		let client = SATClient(transport: transport)
		let scan = Call { try await client.commands.invoke(WifiCommands.scan) }
		await expect(device.received.count == 1, true)
		phone.ends(device.peripheral, attError(6))
		await expect(scan.end != nil, true)
		XCTAssertEqual(scan.end, "connectionLost")
		XCTAssertEqual(phone.ends, ["connectionLost"])
		do {
			_ = try await client.settings.read(TimeSettings.sntpServer)
			XCTFail("The old client must not work")
		} catch SATError.notConnected {}

		device.answer = { Self.string($0, size: 3) }
		let next = SATClient(transport: try await connect(phone, device))
		let value = try await next.settings.read(TimeSettings.sntpServer)
		XCTAssertEqual(value, "abc")
	}

	func testTwoDevicesAtOnce() async throws {
		let phone = Phone()
		let slow = Device(phone) { try? await Task.sleep(nanoseconds: 30_000_000); return Self.string($0, size: 100) }
		let quick = Device(phone, valueSize: 253) { Self.string($0, size: 200) }
		let first = SATClient(transport: try await connect(phone, slow))
		let second = SATClient(transport: try await connect(phone, quick))
		let waiting = Call { try await first.settings.read(TimeSettings.sntpServer).utf8.count }
		for _ in 0 ..< 5 {
			let count = try await second.settings.read(TimeSettings.sntpServer).utf8.count
			XCTAssertEqual(count, 200)
		}
		XCTAssertNil(waiting.end, "One device does not wait for another")
		await expect(waiting.end != nil, true)
		XCTAssertEqual(waiting.value, 100)
	}
}
#endif
