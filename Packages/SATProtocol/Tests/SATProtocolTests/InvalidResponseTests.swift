import XCTest
import SATCatalog
import SATProtocolTesting
@testable import SATProtocol

/// Answers that break the specification: none of them may give a value or stop the application.
final class InvalidResponseTests: XCTestCase {
	/// Answers with the header of the request, unless `change` spoils the whole message.
	private func client(_ result: UInt8, _ body: [UInt8] = [], change: @escaping @Sendable (inout [UInt8]) -> Void = { _ in }) -> SATClient {
		SATClient(transport: TestTransport { request in
			var answer = [UInt8(7 + body.count), 0] + request[2 ... 4] + [request[5] | 0x80, result] + body
			change(&answer)
			return answer
		}, timeout: 0.2)
	}

	private func assertInvalid<Value>(_ expected: WireError, _ client: SATClient, line: UInt = #line, _ operation: (SATClient) async throws -> Value) async {
		let error = await failure({ try await operation(client) }, line: line)
		XCTAssertEqual(error?.responseError, expected, "\(String(describing: error))", line: line)
		XCTAssertEqual(error?.isOutcomeUnknown, true, line: line)
	}

	func testEnvelope() async {
		let list: (SATClient) async throws -> [SATGroup] = { try await $0.settings.listGroups() }
		await assertInvalid(.invalidField("Length"), client(0) { $0[0] += 1 }, list)
		await assertInvalid(.invalidField("Length"), client(0, [1, 3]) { $0.removeLast() }, list)
		await assertInvalid(.invalidField("Subsystem"), client(0) { $0[4] = 2 }, list)
		await assertInvalid(.invalidField("Operation"), client(0) { $0[5] = 0x82 }, list)
		await assertInvalid(.invalidField("Operation"), client(0) { $0[5] = 0x01 }, list)
		await assertInvalid(.endOfData, client(0) { $0 = [6, 0] + $0[2 ... 5] }, list)

		// Not an answer to this request at all: only the timeout ends it.
		var error = await failure { try await list(client(0) { $0[2] &+= 1 }) }
		XCTAssertEqual(error?.isTimeout, true)
		error = await failure { try await list(client(0) { $0 = [5, 0, $0[2], $0[3], 1] }) }
		XCTAssertEqual(error?.isTimeout, true)
	}

	func testResultByte() async {
		let allowed: Set<UInt8> = [0, 1, 2, 3, 4, 5, 6, 0x40, 0x83, 0x84, 0x85]
		for byte in UInt8.min ... .max where !allowed.contains(byte) {
			await assertInvalid(.invalidField("Result"), client(byte)) { try await $0.errors.readGroup(.wifi) }
		}
		// A continuation outside of a group, and bytes after a refusal.
		await assertInvalid(.invalidField("Result"), client(0x40, [1])) { try await $0.settings.listGroups() }
		await assertInvalid(.invalidField("Result"), client(0x40)) { try await $0.commands.invoke(TestCommands.plain) }
		for refusal: UInt8 in [1, 2, 3, 5, 0x83, 0x84, 0x85] {
			await assertInvalid(.extraBytes(1), client(refusal, [0])) { try await $0.settings.read(TimeSettings.sntpInterval) }
		}
	}

	/// Every code of the first byte and of a record, section 3 of the specification. An impossible
	/// one must not promise that nothing was executed. 0x40 needs records: see testPages.
	func testResultsOfEveryOperation() async {
		let address = TimeSettings.sntpInterval.address, item = SettingWrite(TimeSettings.sntpInterval.address, .uint32(1))
		let list: Set<UInt8> = [0], read: Set<UInt8> = [0, 1, 2, 3, 4, 5], describe: Set<UInt8> = [0, 1, 2], write: Set<UInt8> = [0, 1, 2, 3, 5]
		typealias Call = (SATClient) async throws -> Void
		let messages: [(String, Set<UInt8>, Call)] = [
			("list groups", list, { _ = try await $0.settings.listGroups() }),
			("list IDs", list, { _ = try await $0.errors.listIDs(.wifi) }),
			("describe setting", describe, { _ = try await $0.settings.describe(address) }),
			("describe command", describe, { _ = try await $0.commands.describe(address) }),
			("describe group", list, { _ = try await $0.settings.describeGroup(.time) }),
			("read setting", read, { _ = try await $0.settings.read(TimeSettings.sntpInterval) }),
			("read parameter", read.subtracting([3]), { _ = try await $0.parameters.read(ParameterKey<UInt8>(.time, 1)) }),
			("read error", describe, { _ = try await $0.errors.read(address) }),
			("read many", list, { _ = try await $0.settings.readMany([address]) }),
			("read group", list, { _ = try await $0.parameters.readGroup(.time) }),
			("write", write, { try await $0.settings.write(1, to: TimeSettings.sntpInterval) }),
			("write many", list, { _ = try await $0.settings.writeMany([item]) }),
			("invoke", [0, 1, 2, 6], { _ = try await $0.commands.invoke(TestCommands.plain) }),
		]
		for (name, allowed, call) in messages {
			for code in UInt8.min ... .max where !(0x83 ... 0x85).contains(code) {
				let isRejected = await isResultRejected(client(code), call)
				XCTAssertEqual(isRejected, !allowed.contains(code), "\(name) \(code)")
			}
		}

		let records: [(String, Set<UInt8>, Call)] = [
			("setting", read, { _ = try await $0.settings.readMany([address]) }),
			("parameter", read.subtracting([3]), { _ = try await $0.parameters.readMany([address]) }),
			("error", describe, { _ = try await $0.errors.readMany([address]) }),
			("write", write, { _ = try await $0.settings.writeMany([item]) }),
		]
		for (name, allowed, call) in records {
			for code in UInt8.min ... .max {
				let isRejected = await isResultRejected(client(0, [code]), call)
				XCTAssertEqual(isRejected, !allowed.contains(code), "record of \(name) \(code)")
			}
		}
	}

	private func isResultRejected(_ client: SATClient, _ call: (SATClient) async throws -> Void) async -> Bool {
		do { try await call(client) } catch let error as SATError { return error.isOutcomeUnknown && error.responseError == .invalidField("Result") } catch { XCTFail("\(error)") }
		return false
	}

	func testLists() async {
		for body: [UInt8] in [[3, 1], [1, 1], [1, 2, 2, 3], [UInt8](repeating: 1, count: 200)] {
			await assertInvalid(.invalidField("ID"), client(0, body)) { try await $0.settings.listIDs(.time) }
			await assertInvalid(.invalidField("Group"), client(0, body)) { try await $0.commands.listGroups() }
		}
	}

	/// An own codec of the application may throw anything: the stage tells what has happened.
	func testErrorsOfOwnCodecs() async {
		struct Fault: Error {}
		struct Broken: WireCodable {
			init() {}
			init(from reader: inout WireReader) throws { throw Fault() }
			func write(to writer: inout WireWriter) throws { throw Fault() }
		}
		struct NegativeSize: WireCodable {
			init(from reader: inout WireReader) throws { _ = try reader.readBytes(Int(try reader.read(Int8.self))) }
			func write(to writer: inout WireWriter) throws {}
		}
		var error = await failure { try await client(6).commands.invoke(Command<NoData, Broken>(.called, 3)) }
		guard case .invalidResponse(let reason) = error, reason is Fault else { return XCTFail("\(String(describing: error))") }
		XCTAssertEqual(error?.isOutcomeUnknown, true)

		let unused = SATClient(transport: TestTransport { _ in XCTFail("Nothing must be sent"); return nil })
		error = await failure { try await unused.commands.invoke(Command<Broken, NoData>(.called, 2), Broken()) }
		guard case .invalidRequest(let reason) = error, reason is Fault else { return XCTFail("\(String(describing: error))") }
		XCTAssertEqual(error?.isOutcomeUnknown, false)

		await assertInvalid(.endOfData, client(0, [0xFF, 1, 2])) { try await $0.commands.invoke(Command<NoData, NegativeSize>(.called, 3)) }
	}

	func testPages() async {
		let read: (SATClient) async throws -> [ErrorInfo] = { try await $0.errors.readGroup(.wifi) }
		await assertInvalid(.invalidField("Result"), client(0x40), read)						// Nothing to continue from
		await assertInvalid(.invalidField("Result"), client(0x40, [255, 1, 0]), read)			// Nothing can follow
		await assertInvalid(.invalidField("ID"), client(0, [2, 1, 0, 2, 1, 0]), read)
		await assertInvalid(.invalidField("ID"), client(0, [2, 1, 0, 1, 1, 0]), read)
		await assertInvalid(.invalidField("ID"), client(0x40, [1, 1, 0]), read)				// The second page repeats the first one.
		await assertInvalid(.endOfData, client(0, [1, 1]), read)
	}

	func testRecords() async {
		let address = TimeSettings.sntpInterval.address
		let readMany: (SATClient) async throws -> [SettingRecord] = { try await $0.settings.readMany([address, address]) }
		await assertInvalid(.endOfData, client(0, [1]), readMany)								// One result for two addresses
		await assertInvalid(.extraBytes(1), client(0, [1, 1, 1]), readMany)
		for type: UInt8 in [0, 13, 14, 255] { await assertInvalid(.invalidField("DataType"), client(0, [0, type, 0, 1]), readMany) }
		for result: UInt8 in [7, 0x40, 0x85] { await assertInvalid(.invalidField("Result"), client(0, [result, 1]), readMany) }
		await assertInvalid(.endOfData, client(0, [1, 4, 1]), readMany)						// RequiredSize is cut.
		await assertInvalid(.invalidBool(2), client(0, [0, 1, 2, 1]), readMany)
		await assertInvalid(.endOfData, client(0, [1, 0, 12, 0x61]), readMany)				// A string without its end

		let write = SettingWrite(address, .uint32(1))
		await assertInvalid(.endOfData, client(0, [0])) { try await $0.settings.writeMany([write, write]) }
		await assertInvalid(.extraBytes(1), client(0, [0, 0])) { try await $0.settings.writeMany([write]) }
		await assertInvalid(.invalidField("Result"), client(0, [0x85])) { try await $0.settings.writeMany([write]) }
		await assertInvalid(.extraBytes(1), client(0, [0])) { try await $0.settings.write(1, to: TimeSettings.sntpInterval) }
	}

	func testMetadata() async {
		let describe: (SATClient) async throws -> SettingInfo = { try await $0.settings.describe(TimeSettings.mode.address) }
		for flags: UInt8 in [0x03, 0x4C, 0x8C] { await assertInvalid(.invalidField("Flags"), client(0, [3, flags]), describe) }
		await assertInvalid(.invalidField("Flags"), client(0, [12, 0x1C, 1, 0]), describe)			// A string has no description.
		await assertInvalid(.invalidField("DataType"), client(0, [0, 0x1C, 1]), describe)			// Neither has a value without a type.
		await assertInvalid(.invalidField("DataType"), client(0, [13, 0x0C]), describe)
		await assertInvalid(.endOfData, client(0, [3, 0x1E, 1, 3, 0, 0, 1]), describe)				// 3 values announced
		await assertInvalid(.extraBytes(1), client(0, [3, 0x0C, 1]), describe)
		await assertInvalid(.invalidField("Flags"), client(0, [4])) { try await $0.commands.describe(WifiCommands.scan.address) }
		await assertInvalid(.endOfData, client(0, [12, 0, 1])) { try await $0.parameters.describe(ObjectAddress(.time, 1)) }
	}

	func testCommandResponse() async {
		for result: UInt8 in [0, 6] {
			await assertInvalid(.endOfData, client(result)) { try await $0.commands.invoke(TimeCommands.readUTC) }
			await assertInvalid(.extraBytes(1), client(result, [0])) { try await $0.commands.invoke(TestCommands.plain) }
		}
		await assertInvalid(.wrongCount(17, expected: 16), client(0, [17, 0, 17, 0])) { try await $0.commands.invoke(WifiCommands.scan) }
	}

	private struct NoMorePages: Error {}

	/// Every cut of every answer of C++, with a correct Length. Only a list, or a group cut exactly
	/// between two records, is still a valid answer.
	func testEveryCut() async throws {
		for exchange in Vectors.shared.exchanges {
			let request = hex(exchange.request), response = hex(exchange.response)
			guard let subsystem = Subsystem(rawValue: request[4]), let operation = SATProtocol.Operation(rawValue: request[5]) else { return XCTFail(exchange.name) }

			let recordEnds = operation.isPaged && response[6] & 0x80 == 0 ? ends(of: response, subsystem, operation) : []
			for size in 7 ..< response.count {
				var cut = Array(response.prefix(size))
				cut[0] = UInt8(truncatingIfNeeded: size)
				cut[1] = UInt8(size >> 8)
				let message = cut
				let first = request[2 ... 3]
				let transport = TestTransport { request in
					if request[2 ... 3] != first { throw NoMorePages() }
					return message
				}
				let client = SATClient(transport: transport, timeout: 5, firstRequestID: UInt16(request[2]) | UInt16(request[3]) << 8)
				let error = try await outcome(client, subsystem, operation, request)
				let isList = operation == .listGroups || operation == .listIDs
				let isValid = isList || operation.isPaged && (size > 7 || response[6] == 0) && recordEnds.contains(size)
				if !isValid { XCTAssertNotNil(error?.responseError, "\(exchange.name) cut to \(size): \(String(describing: error))") }
				// The next page is asked for only after a valid page.
				else if response[6] == 0x40 { guard case .sendFailed? = error else { return XCTFail("\(exchange.name) cut to \(size): \(String(describing: error))") } }
				else { XCTAssertNil(error, "\(exchange.name) cut to \(size)") }
			}
		}
	}

	/// The offsets after every record, found without the code under test.
	private func ends(of response: [UInt8], _ subsystem: Subsystem, _ operation: SATProtocol.Operation) -> Set<Int> {
		func size(of type: UInt8, at offset: Int) -> Int {
			if type == 12 { return response[offset...].firstIndex(of: 0)! + 1 - offset }
			return [0, 1, 1, 1, 2, 2, 4, 4, 8, 8, 4, 8][Int(type)]
		}
		var ends: Set<Int> = [7], offset = 7
		while offset < response.count {
			switch (subsystem, operation) {
			case (.errors, _): offset += 3
			case (.commands, _): offset += 2
			case (.parameters, .describeGroup): offset += response[offset + 1] == 12 ? 5 : 3
			case (.settings, .describeGroup):
				let type = response[offset + 1], flags = response[offset + 2], width = type == 12 ? 0 : size(of: type, at: 0)
				offset += 3
				if type == 12 { offset += 2 }
				else if flags & 0x10 != 0 {
					switch flags & 3 {
					case 0: offset += width
					case 1: offset += 4 * width + 1
					default: offset += width + 2 + width * (Int(response[offset + width]) | Int(response[offset + width + 1]) << 8)
					}
				}
			default:
				let result = response[offset + 1]
				offset += 2
				if result == 0 { offset += 1 + size(of: response[offset], at: offset + 1) } else if result == 4 { offset += 2 }
			}
			ends.insert(offset)
		}
		XCTAssertEqual(offset, response.count)
		return ends
	}

	/// The same operation as in the request, with types from the fixtures.
	private func outcome(_ client: SATClient, _ subsystem: Subsystem, _ operation: SATProtocol.Operation, _ request: [UInt8]) async throws -> SATError? {
		let body = Array(request.dropFirst(6))
		let addresses = stride(from: 0, to: body.count - 1, by: 2).map { ObjectAddress(SATGroup(rawValue: body[$0]), body[$0 + 1]) }
		do {
			switch (subsystem, operation) {
			case (.settings, .describe): _ = try await client.settings.describe(addresses[0])
			case (.parameters, .describe): _ = try await client.parameters.describe(addresses[0])
			case (.commands, .describe): _ = try await client.commands.describe(addresses[0])
			case (.settings, .describeGroup): _ = try await client.settings.describeGroup(addresses[0].group)
			case (.parameters, .describeGroup): _ = try await client.parameters.describeGroup(addresses[0].group)
			case (.commands, .describeGroup): _ = try await client.commands.describeGroup(addresses[0].group)
			case (.settings, .readGroup): _ = try await client.settings.readGroup(addresses[0].group)
			case (.parameters, .readGroup): _ = try await client.parameters.readGroup(addresses[0].group)
			case (.errors, .readGroup): _ = try await client.errors.readGroup(addresses[0].group)
			case (_, .listGroups): _ = try await client.listGroups(subsystem)
			case (_, .listIDs): _ = try await client.listIDs(subsystem, SATGroup(rawValue: body[0]))
			case (.errors, .read): _ = try await client.errors.read(addresses[0])
			case (.errors, .readMany): _ = try await client.errors.readMany(addresses)
			case (.parameters, .readMany): _ = try await client.parameters.readMany(addresses)
			case (_, .readMany): _ = try await client.settings.readMany(addresses)
			case (_, .read):
				let types: [DataType] = [.boolean, .int8, .uint8, .int16, .uint16, .int32, .uint32, .int64, .uint64, .float32, .float64, .string, .string]
				let id = Int(addresses[0].id)
				_ = try await client.get(subsystem, .read, addresses[0]) { try SATValue(type: id <= types.count ? types[id - 1] : .string, from: &$0) }
			case (_, .writeMany): _ = try await client.settings.writeMany(Array(repeating: SettingWrite(addresses[0], .uint8(0)), count: addresses[0].group == .values ? 12 : 5))
			case (_, .write): _ = try await client.settings.write(.uint8(0), to: addresses[0])
			case (_, .invoke): try await invoke(client, addresses[0])
			default: XCTFail("Not an operation of the protocol: \(subsystem) \(operation)")
			}
			return nil
		} catch let error as SATError {
			return error
		}
	}

	private func invoke(_ client: SATClient, _ address: ObjectAddress) async throws {
		func call<Response>(_ command: Command<NoData, Response>) async throws { _ = try await client.commands.invoke(command) }

		switch (address.group, address.id) {
		case (.wifi, 1): try await call(WifiCommands.status)
		case (.wifi, 2): try await call(WifiCommands.scan)
		case (.wifi, 3): try await call(Command<NoData, Int32>(.wifi, 3))
		case (.wifi, 5): try await call(Command<NoData, WifiProfile>(.wifi, 5))
		case (.wifi, 6): try await call(Command<NoData, WifiAddedProfile>(.wifi, 6))
		case (.wifi, 7): try await call(Command<NoData, WifiProfileResult>(.wifi, 7))
		case (.wifi, 8): try await call(WifiCommands.readIPConfig)
		case (.wifi, 9): try await call(Command<NoData, WifiIPUpdate>(.wifi, 9))
		case (.time, 1): try await call(TimeCommands.readUTC)
		case (.called, 3): try await call(TestCommands.report)
		case (.called, 4): try await call(Command<NoData, Summary>(.called, 4))
		default: XCTFail("A response without a type: \(address)")
		}
	}

	func testRandomAnswers() async {
		var random = SystemRandomNumberGenerator()
		for _ in 0 ..< 3000 {
			let body = (0 ..< Int.random(in: 0 ... 40, using: &random)).map { _ in UInt8.random(in: 0 ... (Bool.random() ? 15 : 255), using: &random) }
			let client = client(Bool.random() ? 0 : 6, body)
			_ = try? await client.settings.describe(TimeSettings.mode.address)
			_ = try? await client.settings.readMany([TimeSettings.mode.address, TimeSettings.sntpInterval.address])
			_ = try? await client.settings.readGroup(.time)
			_ = try? await client.commands.invoke(WifiCommands.scan)
			_ = try? await client.commands.invoke(TestCommands.report)
		}
	}
}
