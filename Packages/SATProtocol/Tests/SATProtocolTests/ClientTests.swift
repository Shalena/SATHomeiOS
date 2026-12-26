import XCTest
import SATCatalog
import SATProtocolTesting
@testable import SATProtocol

extension SATClient {
	fileprivate var queueLength: Int { queue.count }
	fileprivate func isWaiting(for id: UInt16) -> Bool { pending?.id == id }
}

/// The order of requests, timeouts, late answers and the end of a connection.
final class ClientTests: XCTestCase {
	private struct Broken: Error {}

	/// Requests received by a device.
	private actor Log {
		private(set) var requests: [[UInt8]] = []
		func add(_ request: [UInt8]) -> Int { requests.append(request); return requests.count }
		var ids: [Int] { requests.map { Int($0[2]) | Int($0[3]) << 8 } }
	}

	private static func answer(to request: [UInt8], result: UInt8 = 0, _ body: [UInt8] = []) -> [UInt8] {
		[UInt8(7 + body.count), 0] + request[2 ... 4] + [request[5] | 0x80, result] + body
	}

	/// Holds a `send` until the test lets it go.
	private actor Gate {
		private var isOpen = false
		private var waiting: [CheckedContinuation<Void, Never>] = []
		func wait() async { if !isOpen { await withCheckedContinuation { waiting.append($0) } } }
		func open() {
			isOpen = true
			waiting.forEach { $0.resume() }
			waiting = []
		}
	}

	private func wait(until condition: () async -> Bool) async throws {
		for _ in 0 ..< 500 {
			if await condition() { return }
			try await Task.sleep(nanoseconds: 10_000_000)
		}
		XCTFail("The condition has not become true")
	}

	func testRequestIDs() async throws {
		let log = Log()
		let transport = TestTransport { request in
			_ = await log.add(request)
			return Self.answer(to: request)
		}
		let client = SATClient(transport: transport, timeout: 5, firstRequestID: 0xFFFF)
		for _ in 0 ..< 3 { _ = try await client.settings.listGroups() }
		let ids = await log.ids
		XCTAssertEqual(ids, [0xFFFF, 0, 1])
	}

	/// Calls from many tasks: one message at a time, every caller gets its own answer.
	func testOneRequestAtATime() async throws {
		actor Counter {
			var active = 0, largest = 0
			func enter() { active += 1; largest = max(largest, active) }
			func leave() { active -= 1 }
		}
		let gate = Counter()
		let transport = TestTransport { request in
			await gate.enter()
			try await Task.sleep(nanoseconds: 200_000)
			await gate.leave()
			return Self.answer(to: request, [request[7]])
		}
		let client = SATClient(transport: transport, timeout: 20)
		try await withThrowingTaskGroup(of: Bool.self) { group in
			for id in UInt8(0) ..< 100 {
				group.addTask { try await client.settings.read(SettingKey<UInt8>(.values, id)) == id }
			}
			for try await isRight in group { XCTAssertTrue(isRight) }
		}
		let largest = await gate.largest
		XCTAssertEqual(largest, 1)
	}

	/// The answer to the first write arrives while the second one is waiting.
	func testLateAnswer() async throws {
		let log = Log()
		let transport = TestTransport { request in
			_ = await log.add(request)
			return nil
		}
		let client = SATClient(transport: transport, timeout: 0.1)
		let error = await failure { try await client.settings.write(12, to: TimeSettings.sntpInterval) }
		XCTAssertEqual(error?.isTimeout, true)
		XCTAssertEqual(error?.isOutcomeUnknown, true)
		var requests = await log.requests
		XCTAssertEqual(requests.count, 1)	// Not repeated

		let second = Task { try await client.settings.write(25, to: TimeSettings.sntpInterval) }
		try await wait { await log.requests.count == 2 }
		requests = await log.requests
		transport.deliver(Self.answer(to: requests[0]))				// ok for the first write
		transport.deliver(Self.answer(to: requests[1], result: 5))	// rejected for the second one
		let result = await failure { try await second.value }
		XCTAssertEqual(result?.accessResult, .rejected)
	}

	/// An answer that comes before its request: the previous `send` has not returned yet.
	func testAnswerBeforeSending() async throws {
		let log = Log(), gate = Gate()
		let transport = TestTransport { request in
			if await log.add(request) == 1 { await gate.wait() }
			return nil
		}
		let client = SATClient(transport: transport, timeout: 20, firstRequestID: 1)

		// The rightful answer during its own `send`.
		let first = Task { try await client.settings.listGroups() }
		try await wait { await log.requests.count == 1 }
		transport.deliver(Self.answer(to: [6, 0, 1, 0, 1, 1]))
		_ = try await first.value

		let second = Task { try await client.commands.invoke(TestCommands.plain) }
		try await wait { await client.isWaiting(for: 2) }
		let early: [UInt8] = [8, 0, 2, 0, 4, 10]
		transport.deliver(Self.answer(to: early, result: 6))
		try await Task.sleep(nanoseconds: 50_000_000)
		var isWaiting = await client.isWaiting(for: 2)
		XCTAssertTrue(isWaiting, "The answer has come before the request")
		var ids = await log.ids
		XCTAssertEqual(ids, [1])

		await gate.open()
		try await wait { await log.requests.count == 2 }
		transport.deliver(Self.answer(to: early))
		let result = try await second.value
		XCTAssertTrue(result.isOK)
		isWaiting = await client.isWaiting(for: 2)
		XCTAssertFalse(isWaiting)
		ids = await log.ids
		XCTAssertEqual(ids, [1, 2])
	}

	/// A request that has ended before its turn to be sent is never sent.
	func testTimeoutBeforeSending() async throws {
		let log = Log(), gate = Gate()
		let transport = TestTransport { request in
			if await log.add(request) == 1 { await gate.wait() }
			return nil
		}
		let client = SATClient(transport: transport, timeout: 20, firstRequestID: 1)
		let first = Task { try await client.settings.listGroups() }
		try await wait { await log.requests.count == 1 }
		transport.deliver(Self.answer(to: [6, 0, 1, 0, 1, 1]))
		_ = try await first.value

		let error = await failure { try await client.commands.invoke(TestCommands.plain, timeout: 0.05) }
		XCTAssertEqual(error?.isTimeout, true)
		await gate.open()
		let third = Task { try await client.settings.listGroups() }
		try await wait { await log.requests.count == 2 }
		transport.deliver(Self.answer(to: [6, 0, 3, 0, 1, 1]))
		_ = try await third.value
		let ids = await log.ids
		XCTAssertEqual(ids, [1, 3])
	}

	/// A repeated or an unexpected message does not disturb the following request.
	func testUnexpectedMessages() async throws {
		let transport = TestTransport { Self.answer(to: $0, [$0[7]]) }
		let client = SATClient(transport: transport, timeout: 5, firstRequestID: 1)
		for id in UInt8(1) ... 20 {
			transport.deliver([])
			transport.deliver([1, 2, 3])
			transport.deliver(Self.answer(to: [8, 0, id &- 1, 0, 1, 5], [99]))
			let value = try await client.settings.read(SettingKey<UInt8>(.values, id))
			XCTAssertEqual(value, id)
		}
	}

	func testTimeoutOfOneCommand() async throws {
		let transport = TestTransport { request in
			try await Task.sleep(nanoseconds: 300_000_000)
			return Self.answer(to: request)
		}
		let client = SATClient(transport: transport, timeout: 0.05)
		let result = try await client.commands.invoke(TestCommands.plain, timeout: 10)
		XCTAssertTrue(result.isOK)
		let error = await failure { try await client.commands.invoke(TestCommands.plain) }
		XCTAssertEqual(error?.isTimeout, true)
		let unlimited = try await client.commands.invoke(TestCommands.plain, timeout: .infinity)
		XCTAssertTrue(unlimited.isOK)
	}

	/// After a timeout the next message waits until the transport has finished the previous one.
	func testTimeoutWhileSending() async throws {
		let log = Log()
		let transport = TestTransport { request in
			if await log.add(request) == 1 {
				try? await Task.sleep(nanoseconds: 10_000_000_000)	// Ends early by cancellation
				XCTAssertTrue(Task.isCancelled)
				return nil
			}
			return Self.answer(to: request)
		}
		let client = SATClient(transport: transport, timeout: 0.1)
		let error = await failure { try await client.settings.listGroups() }
		XCTAssertEqual(error?.isTimeout, true)
		_ = try await client.settings.listGroups()
		let count = await log.requests.count
		XCTAssertEqual(count, 2)
	}

	func testSendFailure() async throws {
		let log = Log()
		let transport = TestTransport { request in
			if await log.add(request) == 1 { throw Broken() }
			return Self.answer(to: request)
		}
		let client = SATClient(transport: transport, timeout: 5)
		let error = await failure { try await client.commands.invoke(TestCommands.plain) }
		guard case .sendFailed(let reason) = error else { return XCTFail("\(String(describing: error))") }
		XCTAssertTrue(reason is Broken)
		XCTAssertEqual(error?.isOutcomeUnknown, true)
		_ = try await client.settings.listGroups()	// The connection itself may still work.
	}

	func testConnectionLoss() async throws {
		let log = Log()
		let transport = TestTransport { request in
			_ = await log.add(request)
			return nil
		}
		let client = SATClient(transport: transport, timeout: 20)
		let first = Task { try await client.commands.invoke(TestCommands.plain) }
		try await wait { await log.requests.count == 1 }
		let second = Task { try await client.settings.listGroups() }
		transport.disconnect(Broken())

		var error = await failure { try await first.value }
		guard case .connectionLost(let reason) = error else { return XCTFail("\(String(describing: error))") }
		XCTAssertTrue(reason is Broken)
		XCTAssertEqual(error?.isOutcomeUnknown, true)
		error = await failure { try await second.value }
		guard case .notConnected = error else { return XCTFail("\(String(describing: error))") }
		XCTAssertEqual(error?.isOutcomeUnknown, false)
		let count = await log.requests.count
		XCTAssertEqual(count, 1)
	}

	/// Cancelling a waiting task and a queued one does not stop the others.
	func testCancellation() async throws {
		let log = Log()
		let transport = TestTransport { request in
			await log.add(request) == 1 ? nil : Self.answer(to: request)
		}
		let client = SATClient(transport: transport, timeout: 20)
		let waiting = Task { try await client.settings.listGroups() }
		try await wait { await log.requests.count == 1 }
		let queued = Task { try await client.settings.listGroups() }
		queued.cancel()
		waiting.cancel()
		for task in [waiting, queued] {
			do {
				_ = try await task.value
				XCTFail("No error")
			} catch { XCTAssertTrue(error is CancellationError, "\(error)") }
		}
		_ = try await client.settings.listGroups()
		let count = await log.requests.count
		XCTAssertEqual(count, 2)
	}

	/// The transport must know of the cancellation when `cancel` returns: it may be about to
	/// write the last fragment of a command.
	func testCancellationReachesTransportAtOnce() async throws {
		final class Flag: @unchecked Sendable {
			private let lock = NSLock()
			private var isSet = false
			var value: Bool { lock.withLock { isSet } }
			func set() { lock.withLock { isSet = true } }
		}
		for _ in 0 ..< 20 {
			let started = Flag(), cancelled = Flag()
			let transport = TestTransport { _ in
				try await withTaskCancellationHandler {
					started.set()
					try await Task.sleep(nanoseconds: 10_000_000_000)
				} onCancel: { cancelled.set() }
				return nil
			}
			let client = SATClient(transport: transport)
			let call = Task { try await client.settings.listGroups() }
			try await wait { started.value }
			call.cancel()
			XCTAssertTrue(cancelled.value)
			do { _ = try await call.value; XCTFail("No error") } catch { XCTAssertTrue(error is CancellationError, "\(error)") }
		}
	}

	/// Cancelled callers leave the queue while the first request is still waiting; the others keep
	/// their order.
	func testCancellationInQueue() async throws {
		let log = Log()
		let transport = TestTransport { request in
			await log.add(request) == 1 ? nil : Self.answer(to: request, [request[7]])
		}
		let client = SATClient(transport: transport, timeout: 20, firstRequestID: 1)
		func read(_ id: UInt8) -> Task<UInt8, any Error> { Task { try await client.settings.read(SettingKey<UInt8>(.values, id)) } }

		let first = read(1)
		try await wait { await log.requests.count == 1 }
		var queued: [Task<UInt8, any Error>] = []
		for id in UInt8(2) ... 6 {
			queued.append(read(id))
			try await wait { await client.queueLength == Int(id) - 1 }
		}
		for index in [0, 2, 4] {
			queued[index].cancel()
			do { _ = try await queued[index].value; XCTFail("No error") } catch { XCTAssertTrue(error is CancellationError, "\(error)") }
		}
		var requests = await log.requests
		XCTAssertEqual(requests.count, 1, "The first request must still be waiting")

		transport.deliver(Self.answer(to: requests[0], [1]))
		let values = [try await first.value, try await queued[1].value, try await queued[3].value]
		XCTAssertEqual(values, [1, 3, 5])
		requests = await log.requests
		XCTAssertEqual(requests.map { $0[7] }, [1, 3, 5])
	}

	/// Cancellation at any moment of passing the turn: every call ends once, and the client works on.
	func testCancellationRace() async throws {
		let transport = TestTransport { Self.answer(to: $0, [$0[7]]) }
		let client = SATClient(transport: transport, timeout: 20)
		for round in 0 ..< 300 {
			let tasks = (UInt8(0) ..< 8).map { id in Task { try await client.settings.read(SettingKey<UInt8>(.values, id)) } }
			for _ in 0 ..< round % 7 { await Task.yield() }
			for index in stride(from: round % 2, to: 8, by: 2) { tasks[index].cancel() }
			for (id, task) in tasks.enumerated() {
				do {
					let value = try await task.value
					XCTAssertEqual(Int(value), id)
				} catch { XCTAssertTrue(error is CancellationError && id % 2 == round % 2, "\(error)") }
			}
		}
		let length = await client.queueLength
		XCTAssertEqual(length, 0)
		let value = try await client.settings.read(SettingKey<UInt8>(.values, 42))
		XCTAssertEqual(value, 42)
	}

	func testSpecialTimeouts() async {
		for timeout in [Double.nan, 0, -1, -Double.infinity] {
			let error = await failure { try await SATClient(transport: TestTransport { _ in nil }, timeout: timeout).settings.listGroups() }
			XCTAssertEqual(error?.isTimeout, true, "\(timeout)")
		}
	}

	/// The value of a key among records already read. That a key of another subsystem does not
	/// compile cannot be shown by a test.
	func testValuesOfRecords() async throws {
		let transport = TestTransport { request in	// 200/1 twice with different values, then a refusal
			Self.answer(to: request, request[5] == 6 ? [0, 3, 7, 0, 3, 8, 2] : [1, 0, 3, 7, 2, 2])
		}
		let client = SATClient(transport: transport, timeout: 5)
		let present = ObjectAddress(.values, 1), refused = ObjectAddress(.values, 2)

		let settings = try await client.settings.readMany([present, present, refused])
		XCTAssertEqual(try settings.get(SettingKey<UInt8>(.values, 1)), 7)
		XCTAssertEqual(settings.map { try? $0.get(UInt8.self) }, [7, 8, nil])
		XCTAssertNil(try settings.get(SettingKey<UInt8>(.values, 9)))
		XCTAssertThrowsError(try settings.get(SettingKey<UInt8>(.values, 2))) { XCTAssertEqual($0 as? AccessFailure, AccessFailure(.denied)) }
		XCTAssertThrowsError(try settings.get(SettingKey<Int8>(.values, 1))) { XCTAssertEqual($0 as? WireError, .typeMismatch(expected: .int8, actual: .uint8)) }

		let parameters = try await client.parameters.readGroup(.values)
		XCTAssertEqual(try parameters.get(ParameterKey<UInt8>(.values, 1)), 7)
		XCTAssertNil(try parameters.get(ParameterKey<UInt8>(.values, 9)))
		XCTAssertThrowsError(try parameters.get(ParameterKey<UInt8>(.values, 2))) { XCTAssertEqual($0 as? AccessFailure, AccessFailure(.denied)) }
	}

	func testTooLongRequest() async {
		let transport = TestTransport { _ in XCTFail("Nothing must be sent"); return nil }
		let client = SATClient(transport: transport)
		let error = await failure { try await client.settings.write(String(repeating: "x", count: 65527), to: TimeSettings.sntpServer) }
		XCTAssertEqual(error?.requestError, .invalidField("Length"))
	}

	/// The client does not keep itself alive while it listens.
	func testLifetime() async throws {
		let transport = TestTransport { Self.answer(to: $0) }
		weak var client: SATClient?
		do {
			let strong = SATClient(transport: transport)
			client = strong
			_ = try await strong.settings.listGroups()
		}
		try await wait { client == nil }
	}

	func testPasswordIsNotPrinted() {
		let request = WifiAddProfile(ssid: "Lab", password: "secret-word")
		var dumped = ""
		dump([request], to: &dumped)
		for text in [dumped, "\(request)", String(describing: request), String(reflecting: request), "\([request])"] { XCTAssertFalse(text.contains("secret"), text) }
	}

	func testIPAddress() {
		XCTAssertEqual(WifiIPAddress("192.0.2.10"), WifiIPAddress(192, 0, 2, 10))
		for text in ["", "1.2.3", "1.2.3.4.5", "1.2.3.256", "1..3.4", "+1.2.3.4", "1.2.3.4 "] { XCTAssertNil(WifiIPAddress(text), text) }
	}
}
