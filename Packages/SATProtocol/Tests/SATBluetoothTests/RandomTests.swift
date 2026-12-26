#if SAT_FAKE_BLUETOOTH
import FakeCoreBluetooth
import XCTest
@testable import SATBluetooth

/// A phone that reports events by itself, each device in its own order and at any time.
@MainActor
private final class RandomPhone {
	let phone = Phone()
	private(set) var devices: [CBPeripheral] = []
	private var events: [[@MainActor () -> Void]] = []

	init(devices count: Int) {
		for index in 0 ..< count {
			let device = phone.device()
			devices.append(device)
			events.append([])
			device.onRequest = { [unowned self, unowned device] request in
				MainActor.assumeIsolated { self.requested(request, device, index) }
			}
		}
		phone.manager.onRequest = { [unowned self] request in MainActor.assumeIsolated { self.requested(request) } }
	}

	private func requested(_ request: CBCentralManager.Request) {
		switch request {
		case .connect(let id):
			let index = index(id), device = devices[index]
			events[index].append {
				// The connection may have been made although it was cancelled in the meantime.
				if device.state != .disconnected { self.phone.manager.delegate?.centralManager(self.phone.manager, didConnect: self.made(device)) }
			}
		case .cancel(let id):
			let index = index(id), device = devices[index]
			// A phone that forgets a pending connection still reports its end, only later.
			events[index].append {
				if device.state == .disconnecting { device.state = .disconnected }
				else if device.state != .connecting { return }
				self.phone.manager.delegate?.centralManager(self.phone.manager, didDisconnectPeripheral: device, error: nil)
			}
		case .scan, .stopScan: break
		}
	}

	private func made(_ device: CBPeripheral) -> CBPeripheral {
		if device.state == .connecting { device.state = .connected }
		return device
	}

	private func requested(_ request: CBPeripheral.Request, _ device: CBPeripheral, _ index: Int) {
		events[index].append {
			guard device.state == .connected || device.state == .disconnecting else { return }
			switch request {
			case .discoverServices: self.phone.findsServices(device)
			case .discoverCharacteristics: self.phone.findsCharacteristics(device)
			case .subscribe: self.phone.subscribes(device)
			case .write: self.phone.wrote(device)
			}
		}
	}

	private func index(_ id: UUID) -> Int { devices.firstIndex { $0.identifier == id }! }

	func report(_ index: Int) {
		if !events[index].isEmpty { events[index].removeFirst()() }
	}

	func loses(_ index: Int) {
		guard devices[index].state == .connected else { return }
		events[index] = []
		phone.ends(devices[index], attError(6))
	}

	func turn(_ state: CBManagerState) {
		if state != .poweredOn { for index in events.indices { events[index] = [] } }
		phone.turn(state)
	}

	/// Reports everything until all calls have ended and nothing more is requested.
	func drain(_ calls: [Call<BLETransport>]) async {
		let deadline = Date(timeIntervalSinceNow: 5)
		repeat {
			for index in devices.indices { while !events[index].isEmpty { report(index) } }
			await yields()
			await yields()
		} while (calls.contains { $0.end == nil } || events.contains { !$0.isEmpty }) && Date() < deadline
	}
}

@MainActor
final class RandomTests: XCTestCase {
	/// Any order of calls, cancellations, disconnections, losses and states of Bluetooth.
	func testRandomSequences() async {
		var succeeded = 0, failed: [String: Int] = [:]
		for seed in 0 ..< 100 {
			var random = Random(state: UInt64(seed))
			let world = RandomPhone(devices: 3), central = world.phone.central
			world.phone.manager.forgetsPending = seed % 2 == 0
			var calls: [(device: Int, call: Call<BLETransport>)] = []
			var ends: [ObjectIdentifier: Int] = [:]
			central.onDisconnect = { transport, _ in ends[ObjectIdentifier(transport), default: 0] += 1 }

			for _ in 0 ..< 120 {
				let index = Int.random(in: 0 ..< 3, using: &random)
				switch Int.random(in: 0 ..< 100, using: &random) {
				case 0 ..< 15: calls.append((index, world.phone.connect(world.devices[index], timeout: 1000)))
				case 15 ..< 23: calls.randomElement(using: &random)?.call.cancel()
				case 23 ..< 29: calls.randomElement(using: &random)?.call.value?.disconnect()
				case 29 ..< 31: world.loses(index)
				case 31: world.turn([.poweredOff, .resetting].randomElement(using: &random)!)
				case 32 ..< 38: if central.state != .poweredOn { world.turn(.poweredOn) }
				case 38 ..< 80: world.report(index)
				default: await yields()
				}
				if Bool.random(using: &random) { await Task.yield() }
				for (id, transport) in central.connections {
					XCTAssertTrue(transport.isOpen && transport.deviceID == id, "seed \(seed): a closed connection is listed")
				}
			}

			if central.state != .poweredOn { world.turn(.poweredOn) }
			await world.drain(calls.map(\.call))
			XCTAssertEqual(calls.filter { $0.call.end == nil }.count, 0, "seed \(seed): a call did not end")

			// Every connection given to the application is either listed or reported as ended, once.
			for (index, call) in calls {
				failed[call.end!, default: 0] += 1
				guard let transport = call.value else { continue }
				succeeded += 1
				XCTAssertEqual(central.connections[world.devices[index].identifier] === transport, transport.isOpen, "seed \(seed)")
				XCTAssertEqual(ends[ObjectIdentifier(transport)] ?? 0, transport.isOpen ? 0 : 1, "seed \(seed)")
			}
			// The phone has no connection that the application does not know of.
			for device in world.devices {
				XCTAssertEqual(device.state == .connected, central.connections[device.identifier] != nil, "seed \(seed): \(device.state)")
			}

			// And everything still works.
			for transport in Array(central.connections.values) { transport.disconnect() }
			let last = world.devices.map { world.phone.connect($0) }
			await world.drain(last)
			XCTAssertEqual(last.map(\.end), ["ok", "ok", "ok"], "seed \(seed)")
		}
		print("Random calls of connect:", failed)
		XCTAssertGreaterThan(succeeded, 100)
	}
}
#endif
