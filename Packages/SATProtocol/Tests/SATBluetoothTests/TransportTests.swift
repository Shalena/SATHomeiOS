import XCTest
@testable import SATBluetooth

/// BLETransport alone: the test plays the phone and the device.
@MainActor
final class TransportTests: XCTestCase {
	private var written: [[UInt8]] = []
	private var valueSize = 20
	private var closed: [String] = []

	private func transport(_ timing: BLETransport.Timing = .init(busyPause: 0.001)) -> BLETransport {
		written = []
		closed = []
		valueSize = 20
		return BLETransport(deviceID: UUID(), timing: timing, valueSize: { self.valueSize }, write: { self.written.append($0) }, onClose: { self.closed.append(errorName($1)) })
	}

	private let long = [UInt8](0 ..< 40)	// Three fragments of 18, 18 and 4 bytes

	func testFragmentsOneByOne() async {
		let transport = transport()
		let call = Call { try await transport.send(self.long) }
		await expect(written.count, 1)
		await pause()
		XCTAssertEqual(written.count, 1, "Not before the result")
		transport.didWrite(.accepted)
		await expect(written.count, 2)
		valueSize = 185	// The size is asked for again before every fragment.
		transport.didWrite(.accepted)
		await expect(written.count, 3)
		XCTAssertNil(call.end)
		transport.didWrite(.accepted)
		await expect(call.end, "ok")
		XCTAssertEqual(written, [[40, 0x80] + long[..<18], [18, 0] + long[18 ..< 36], [36, 0] + long[36...]])
		XCTAssertEqual(closed, [])
	}

	func testRefusedCalls() async {
		let transport = transport()
		let empty = Call { try await transport.send([]) }
		let large = Call { try await transport.send([UInt8](repeating: 0, count: 1025)) }
		let first = Call { try await transport.send([1]) }
		await expect(written.count, 1)
		let second = Call { try await transport.send([2]) }
		await expect([empty.end, large.end, first.end, second.end], ["invalidSize", "invalidSize", nil, "sendInProgress"])
		transport.disconnect()
		await expect(first.end, "connectionLost")
		let late = Call { try await transport.send([3]) }
		await expect(late.end, "connectionLost")
		XCTAssertEqual(written, [[1, 0x80, 1]])
		XCTAssertEqual(closed, ["nil"])
		XCTAssertFalse(transport.isOpen)
	}

	func testBusyRepeatsTheSameFragment() async {
		let transport = transport()
		let call = Call { try await transport.send(self.long) }
		await expect(written.count, 1)
		transport.didWrite(.accepted)
		await expect(written.count, 2)
		valueSize = 185	// Must not change a fragment already made.
		for count in 3 ... 6 {
			transport.didWrite(.busy)
			await expect(written.count, count)
			XCTAssertEqual(written.last, written[1])
		}
		transport.didWrite(.accepted)
		await expect(written.count, 7)
		transport.didWrite(.accepted)
		await expect(call.end, "ok")
		XCTAssertEqual(written.last, [36, 0] + long[36...])
	}

	func testBusyForTooLong() async {
		let transport = transport(.init(busyPause: 0.001, busyLimit: 0.03))
		let start = Date()
		let call = Call { try await transport.send(self.long) }
		var answered = 0
		while call.end == nil, Date().timeIntervalSince(start) < 5 {
			if written.count > answered { answered += 1; transport.didWrite(.busy) }
			await Task.yield()
		}
		XCTAssertEqual(call.end, "deviceBusy")
		XCTAssertGreaterThan(Date().timeIntervalSince(start), 0.025)
		XCTAssertGreaterThan(written.count, 1)
		XCTAssertTrue(transport.isOpen, "The device is only busy")

		let next = Call { try await transport.send([1]) }
		await expect(written.count, answered + 1)
		transport.didWrite(.accepted)
		await expect(next.end, "ok")
	}

	/// Only the first repetition of a fragment comes without the pause.
	func testPauseBetweenRepetitions() async {
		let transport = transport(.init(busyPause: 0.3))
		let call = Call { try await transport.send(self.long) }
		for count in [1, 4] {
			await expect(written.count, count)
			let start = Date()
			transport.didWrite(.busy)
			await expect(written.count, count + 1)
			XCTAssertLessThan(Date().timeIntervalSince(start), 0.2)

			let second = Date()
			transport.didWrite(.busy)
			await expect(written.count, count + 2)
			XCTAssertGreaterThan(Date().timeIntervalSince(second), 0.25)
			transport.didWrite(.accepted)
		}
		await expect(written.count, 7)
		transport.didWrite(.accepted)
		await expect(call.end, "ok")
	}

	/// The limit belongs to one fragment, not to the message.
	func testBusyLimitStartsAgain() async {
		let transport = transport(.init(busyPause: 0.2, busyLimit: 0.3))
		let call = Call { try await transport.send(self.long) }
		for count in [1, 4, 7] {
			await expect(written.count, count)
			transport.didWrite(.busy)
			await expect(written.count, count + 1)
			transport.didWrite(.busy)
			await expect(written.count, count + 2)
			transport.didWrite(.accepted)
		}
		await expect(call.end, "ok")
	}

	func testFailedWriteCloses() async {
		let transport = transport()
		let call = Call { try await transport.send(self.long) }
		await expect(written.count, 1)
		transport.didWrite(.failed(attError(0xFD)))
		XCTAssertEqual(closed, ["writeFailed"])
		await expect(call.end, "writeFailed")
		XCTAssertEqual(written.count, 1)
	}

	func testNoResultOfWriting() async {
		let transport = transport(.init(busyPause: 0.001, writeLimit: 0.02))
		let call = Call { try await transport.send(self.long) }
		await expect(call.end, "writeTimeout")
		XCTAssertEqual(closed, ["writeTimeout"])

		// The time starts again with every fragment, and stops after the last one.
		let other = self.transport(.init(busyPause: 0.001, writeLimit: 0.5))
		let good = Call { try await other.send(self.long) }
		for count in 1 ... 3 {
			await expect(written.count, count)
			try? await Task.sleep(nanoseconds: 200_000_000)
			other.didWrite(.accepted)
		}
		await expect(good.end, "ok")
		try? await Task.sleep(nanoseconds: 550_000_000)
		XCTAssertTrue(other.isOpen)
	}

	// ---- Cancellation ----

	func testCancelBeforeStart() async {
		let transport = transport()
		let call = Call { try await transport.send([1]) }
		call.cancel()
		await expect(call.end, "cancelled")
		XCTAssertEqual(written, [])
	}

	/// The result comes right after the cancellation or some time later. Nothing may be written
	/// after it in both cases.
	func testCancelWhileWriting() async {
		for isAtOnce in [true, false] {
			for result in ["accepted", "busy", "failed", "close"] {
				let transport = transport()
				let call = Call { try await transport.send(self.long) }
				await expect(written.count, 1)
				call.cancel()
				if !isAtOnce {
					let early = Call { try await transport.send([1]) }
					await expect(early.end, "sendInProgress")
					await pause()
					XCTAssertNil(call.end, "The fragment is still on its way")
				}

				switch result {
				case "accepted": transport.didWrite(.accepted)
				case "busy": transport.didWrite(.busy)
				case "failed": transport.didWrite(.failed(attError(0x0E)))
				default: transport.close(BLEError.connectionLost(nil))
				}
				await expect(call.end, ["failed": "writeFailed", "close": "connectionLost"][result] ?? "cancelled")
				await pause()
				XCTAssertEqual(written.count, 1, "No further fragment after \(result)")

				guard transport.isOpen else { continue }
				let next = Call { try await transport.send([1]) }
				await expect(written.count, 2)
				transport.didWrite(.accepted)
				await expect(next.end, "ok")
			}
		}
	}

	/// The device has the whole message, so the call must not say that it was stopped.
	func testCancelWithTheLastFragment() async {
		let transport = transport()
		let call = Call { try await transport.send([1]) }
		await expect(written.count, 1)
		call.cancel()
		transport.didWrite(.accepted)
		await expect(call.end, "ok")
	}

	func testCancelBetweenRepetitions() async {
		let transport = transport(.init(busyPause: 0.3))
		let call = Call { try await transport.send([1]) }
		await expect(written.count, 1)
		transport.didWrite(.busy)
		await expect(written.count, 2)
		transport.didWrite(.busy)
		await pause()
		let start = Date()
		call.cancel()
		await expect(call.end, "cancelled")
		XCTAssertLessThan(Date().timeIntervalSince(start), 0.2, "At once, not after the pause")
		let next = Call { try await transport.send([2]) }
		await expect(written.count, 3)
		try? await Task.sleep(nanoseconds: 350_000_000)
		XCTAssertEqual(written, [[1, 0x80, 1], [1, 0x80, 1], [1, 0x80, 2]], "The old repetition must not write")
		transport.didWrite(.accepted)
		await expect(next.end, "ok")
	}

	func testCloseBetweenRepetitions() async {
		let transport = transport(.init(busyPause: 0.3))
		let call = Call { try await transport.send([1]) }
		await expect(written.count, 1)
		transport.didWrite(.busy)
		await expect(written.count, 2)
		transport.didWrite(.busy)
		await pause()
		transport.close(BLEError.connectionLost(nil))
		await expect(call.end, "connectionLost")
		XCTAssertEqual(written.count, 2)
	}

	// ---- Receiving ----

	func testMessagesWithoutClient() async throws {
		let transport = transport()
		transport.didReceive([3, 0x80, 1, 2])
		transport.didReceive([9, 0, 3])
		transport.didReceive([])
		transport.didReceive([2, 0x80, 4])
		transport.didReceive([1, 0, 5])
		transport.didReceive([1, 0x80, 6])
		XCTAssertEqual(transport.invalidFragments, 2)
		transport.disconnect()
		transport.didReceive([1, 0x80, 7])

		var messages: [[UInt8]] = []
		for try await message in transport.messages { messages.append(message) }
		XCTAssertEqual(messages, [[4, 5], [6]])
	}

	func testEndOfMessages() async {
		let transport = transport()
		let reader = Call { for try await _ in transport.messages {} }
		transport.close(BLEError.connectionLost(attError(6)))
		transport.close(BLEError.writeTimeout)
		transport.disconnect()
		await expect(reader.end, "connectionLost")
		XCTAssertEqual(closed, ["connectionLost"], "Once")
	}

	/// Any order of results, cancellations and losses. A call that says "ok" was delivered
	/// once, a cancelled one was not, and there is never more than one write at a time. Only
	/// a loss leaves the outcome open: the last fragment may have been on its way.
	func testRandomSequences() async {
		for seed in 0 ..< 100 {
			var random = Random(state: UInt64(seed))
			let transport = transport(.init(busyPause: 0, busyLimit: 1000, writeLimit: 1000))
			var device = Assembly(), delivered: [UInt8] = [], answered = 0
			var calls: [(id: UInt8, call: Call<Void>)] = []
			var cancelled: [(id: UInt8, writes: Int)] = []

			func answer(_ busy: Bool) {
				guard written.count > answered else { return }
				XCTAssertEqual(written.count, answered + 1, "seed \(seed): two writes at once")
				answered = written.count
				if busy { transport.didWrite(.busy); return }
				let result = device.accept(written.last!)
				XCTAssertNotEqual(result, .invalid, "seed \(seed)")
				if case .message(let message) = result { delivered.append(message[0]) }
				transport.didWrite(.accepted)
			}

			for step in 0 ..< 60 {
				switch Int.random(in: 0 ..< 100, using: &random) {
				case 0 ..< 25:
					let id = UInt8(step), size = Int.random(in: 1 ... 60, using: &random)
					calls.append((id, Call { try await transport.send([UInt8](repeating: id, count: size)) }))
				case 25 ..< 70: answer(false)
				case 70 ..< 80: answer(true)
				case 80 ..< 90:
					guard let (id, call) = calls.randomElement(using: &random) else { break }
					call.cancel()
					cancelled.append((id, written.count))
				case 90 ..< 91: transport.close(BLEError.connectionLost(nil))
				default: await yields()
				}
				if Bool.random(using: &random) { await Task.yield() }
			}
			let deadline = Date(timeIntervalSinceNow: 5)
			while calls.contains(where: { $0.call.end == nil }), Date() < deadline { answer(false); await yields() }

			XCTAssertEqual(calls.filter { $0.call.end == nil }.count, 0, "seed \(seed): a call did not end")
			for (id, writes) in cancelled {
				XCTAssertFalse(written[writes...].contains { $0[2] == id }, "seed \(seed): written after the cancellation")
			}
			XCTAssertEqual(Set(delivered).count, delivered.count, "seed \(seed): delivered twice")
			for (id, call) in calls where call.end != "connectionLost" {
				XCTAssertEqual(delivered.contains(id), call.end == "ok", "seed \(seed), message \(id): \(call.end ?? "")")
			}
		}
	}
}
