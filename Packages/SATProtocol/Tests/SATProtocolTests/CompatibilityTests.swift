import XCTest
import SATCatalog
import SATProtocolTesting
@testable import SATProtocol

/// Every exchange of the C++ implementation through the public interface: the request must have
/// the same bytes, and the answer must give the values that the C++ objects had.
final class CompatibilityTests: XCTestCase {
	private var used: Set<String> = []

	/// A client whose device knows only these exchanges, in this order.
	private func replay<Value>(_ names: String..., line: UInt = #line, _ operation: (SATClient) async throws -> Value) async throws -> Value {
		used.formUnion(names)
		let exchanges = names.map(Vectors.exchange)
		let script = Script(exchanges)
		let transport = TestTransport { try await script.answer(to: $0) }
		let first = exchanges[0].request
		let client = SATClient(transport: transport, timeout: 10, firstRequestID: UInt16(first[2]) | UInt16(first[3]) << 8)

		func check() async {
			let mismatch = await script.mismatch
			XCTAssertNil(mismatch, names.joined(separator: ", "), line: line)
			let left = await script.exchanges.count
			XCTAssertEqual(left, 0, "Requests not sent: \(names)", line: line)
		}
		do {
			let value = try await operation(client)
			await check()
			return value
		} catch {
			await check()
			throw error
		}
	}

	private actor Script {
		var exchanges: [(request: [UInt8], response: [UInt8])]
		var mismatch: String?

		init(_ exchanges: [(request: [UInt8], response: [UInt8])]) { self.exchanges = exchanges }

		func answer(to request: [UInt8]) throws -> [UInt8]? {
			guard let next = exchanges.first else { mismatch = "Extra request \(dump(request))"; return nil }

			exchanges.removeFirst()
			if request != next.request { mismatch = "\(dump(request)) instead of \(dump(next.request))" }
			return next.response
		}
	}

	private func refused<Value>(_ name: String, line: UInt = #line, _ operation: (SATClient) async throws -> Value) async -> SATError? {
		await failure({ try await replay(name, line: line, operation) }, line: line)
	}

	func testEveryExchange() async throws {
		try await lists()
		try await settingMetadata()
		try await otherMetadata()
		try await singleReads()
		try await seriesOfReads()
		try await errors()
		try await writes()
		try await commandForms()
		try await wifi()
		try await time()
		XCTAssertEqual(used, Set(Vectors.shared.exchanges.map(\.name)), "Exchanges without a test")
	}

	private func lists() async throws {
		var groups = try await replay("settings.list_groups") { try await $0.settings.listGroups() }
		XCTAssertEqual(groups, [.time, .values, .described, .huge])
		groups = try await replay("parameters.list_groups") { try await $0.parameters.listGroups() }
		XCTAssertEqual(groups, [.measured])
		groups = try await replay("errors.list_groups") { try await $0.errors.listGroups() }
		XCTAssertEqual(groups, [.wifi, SATGroup(rawValue: 9)])
		groups = try await replay("commands.list_groups") { try await $0.commands.listGroups() }
		XCTAssertEqual(groups, [.wifi, .time, .called])

		var ids = try await replay("settings.list_ids") { try await $0.settings.listIDs(.time) }
		XCTAssertEqual(ids, Array(1 ... 9))
		ids = try await replay("settings.list_ids.empty") { try await $0.settings.listIDs(SATGroup(rawValue: 99)) }
		XCTAssertEqual(ids, [])
		ids = try await replay("parameters.list_ids") { try await $0.parameters.listIDs(.measured) }
		XCTAssertEqual(ids, Array(1 ... 12) + [20])
		ids = try await replay("errors.list_ids") { try await $0.errors.listIDs(.wifi) }
		XCTAssertEqual(ids, Array(1 ... 6))
		ids = try await replay("commands.list_ids") { try await $0.commands.listIDs(.wifi) }
		XCTAssertEqual(ids, Array(1 ... 9))
		ids = try await replay("commands.list_ids.service") { try await $0.commands.listIDs(.wifi) }
		XCTAssertEqual(ids, [1, 5, 8])

		let error = await refused("settings.list_ids.no_room") { try await $0.settings.listIDs(.time) }
		XCTAssertEqual(error?.refusal, .bufferTooSmall)
	}

	private func setting(_ type: DataType, _ kind: SettingKind = .plain, readable: Bool = true, writable: Bool = true, persistent: Bool = false,
		capacity: Int? = nil, _ description: SettingDescription? = nil) -> SettingInfo {
		SettingInfo(dataType: type, kind: kind, isReadable: readable, isWritable: writable, isPersistent: persistent, capacity: capacity, description: description)
	}

	private func settingMetadata() async throws {
		let mode = setting(.uint8, .enumeration, persistent: true, .enumeration(defaultValue: .uint8(1), values: [.uint8(0), .uint8(1)]))
		let server = setting(.string, persistent: true, capacity: 254)
		let interval = setting(.uint32, .numeric, persistent: true, .numeric(defaultValue: .uint32(12), min: .uint32(1), max: .uint32(24), step: .uint32(1), unit: .hour))
		var info = try await replay("settings.describe.time_mode") { try await $0.settings.describe(TimeSettings.mode.address) }
		XCTAssertEqual(info, mode)
		info = try await replay("settings.describe.sntp_server") { try await $0.settings.describe(TimeSettings.sntpServer.address) }
		XCTAssertEqual(info, server)
		info = try await replay("settings.describe.sntp_interval") { try await $0.settings.describe(TimeSettings.sntpInterval.address) }
		XCTAssertEqual(info, interval)

		var error = await refused("settings.describe.not_found") { try await $0.settings.describe(ObjectAddress(.time, 99)) }
		XCTAssertEqual(error?.accessResult, .notFound)
		error = await refused("settings.describe.denied") { try await $0.settings.describe(ObjectAddress(.wifi, 1)) }
		XCTAssertEqual(error?.accessResult, .denied)
		error = await refused("settings.describe.refused") { try await $0.settings.describe(ObjectAddress(.huge, 1)) }
		XCTAssertEqual(error?.refusal, .unsupported)

		let group = try await replay("settings.describe_group") { try await $0.settings.describeGroup(.described) }
		let expected: [(UInt8, SettingInfo)] = [
			(1, setting(.boolean, persistent: true, .plain(defaultValue: .boolean(true)))),
			(2, setting(.int8, .plain, .plain(defaultValue: .int8(-5)))),
			(5, setting(.uint16, .numeric, .numeric(defaultValue: .uint16(500), min: .uint16(100), max: .uint16(1000), step: .uint16(10), unit: .volt))),
			(6, setting(.int32, .numeric, .numeric(defaultValue: .int32(-70000), min: .int32(-100000), max: .int32(100000), step: .int32(1000), unit: .celsius))),
			(9, setting(.uint64, .numeric, .numeric(defaultValue: .uint64(0x0102030405060708), min: .uint64(0), max: .uint64(.max), step: .uint64(1), unit: .percent))),
			(10, setting(.float32, .numeric, .numeric(defaultValue: .float32(21.5), min: .float32(-40), max: .float32(125), step: .float32(0.5), unit: .celsius))),
			(11, setting(.float64, .numeric, .numeric(defaultValue: .float64(1.5), min: .float64(-1), max: .float64(2), step: .float64(0.25), unit: .kilowatt))),
			(12, setting(.string, capacity: 65535)),
			(20, setting(.int8, .enumeration, .enumeration(defaultValue: .int8(-1), values: [.int8(-1), .int8(5)]))),
			(21, setting(.uint16, .enumeration, .enumeration(defaultValue: .uint16(0x0203), values: [.uint16(1), .uint16(0x0203), .uint16(0xFFFF)]))),
			(22, setting(.int32, .enumeration, .enumeration(defaultValue: .int32(7), values: [.int32(-2), .int32(7)]))),
			(23, setting(.uint64, .enumeration, .enumeration(defaultValue: .uint64(1), values: [.uint64(1), .uint64(0x8000000000000000)]))),
			(31, setting(.none, .numeric)),
			(40, setting(.uint8, .numeric, readable: false, .numeric(defaultValue: .uint8(5), min: .uint8(0), max: .uint8(9), step: .uint8(1), unit: .percent))),
			(255, setting(.uint8, .enumeration, .enumeration(defaultValue: .uint8(0), values: [.uint8(0)]))),
		]
		XCTAssertEqual(group, expected.map { ObjectDescription(address: ObjectAddress(.described, $0), info: $1) })

		let pages = try await replay("settings.describe_group.page1", "settings.describe_group.page2") { try await $0.settings.describeGroup(.time) }
		XCTAssertEqual(pages.map(\.address.id), Array(1 ... 9))
		XCTAssertEqual([pages[0].info, pages[7].info, pages[8].info], [mode, server, interval])
		XCTAssertEqual(pages[2].info.description?.defaultValue, .uint8(3))

		error = await refused("settings.describe_group.no_room") { try await $0.settings.describeGroup(.time) }
		XCTAssertEqual(error?.refusal, .bufferTooSmall)
	}

	private func otherMetadata() async throws {
		var parameter = try await replay("parameters.describe") { try await $0.parameters.describe(ObjectAddress(.measured, 4)) }
		XCTAssertEqual([parameter.dataType], [.int16])
		XCTAssertEqual(parameter.unit, .ampere)
		XCTAssertNil(parameter.size)
		parameter = try await replay("parameters.describe.string") { try await $0.parameters.describe(ObjectAddress(.measured, 12)) }
		XCTAssertEqual(parameter.dataType, .string)
		XCTAssertEqual(parameter.size, 4)

		let parameters = try await replay("parameters.describe_group") { try await $0.parameters.describeGroup(.measured) }
		XCTAssertEqual(parameters.map(\.address.id), Array(1 ... 12) + [20])
		XCTAssertEqual(parameters.map(\.info.dataType), [.boolean, .int8, .uint8, .int16, .uint16, .int32, .uint32, .int64, .uint64, .float32, .float64, .string, .uint8])
		XCTAssertEqual(parameters.map(\.info.unit), [.none, .none, .percent, .ampere, .minute, .volt, .second, .none, .watt, .celsius, .kilowatt, .none, .none])

		let command = try await replay("commands.describe") { try await $0.commands.describe(WifiCommands.connect.address) }
		XCTAssertTrue(command.hasRequest && command.hasResponse)
		let commands = try await replay("commands.describe_group") { try await $0.commands.describeGroup(.wifi) }
		XCTAssertEqual(commands.map(\.address.id), Array(1 ... 9))
		XCTAssertEqual(commands.map(\.info.hasRequest), [false, false, true, false, true, true, true, false, true])
		XCTAssertEqual(commands.map(\.info.hasResponse), [true, true, true, false, true, true, true, true, true])
	}

	private let settingValues: [SATValue] = [.boolean(true), .int8(-5), .uint8(200), .int16(-2), .uint16(0xF160), .int32(-70000), .uint32(0x12345678),
		.int64(.min), .uint64(.max), .float32(-0.25), .float64(1.5), .string("Сад")]
	private let parameterValues: [SATValue] = [.boolean(true), .int8(-1), .uint8(87), .int16(-300), .uint16(0xF160), .int32(0x102), .uint32(.max),
		.int64(-3), .uint64(0x0102030405060708), .float32(21.5), .float64(-6.5), .string("SAT")]
	private let typeNames = ["bool", "int8", "uint8", "int16", "uint16", "int32", "uint32", "int64", "uint64", "float32", "float64", "string"]

	/// The same exchange with the type from the caller and with the type from metadata.
	private func read<Value: SATValueConvertible & Equatable>(_ id: UInt8, _ setting: Value, _ parameter: Value) async throws {
		let name = typeNames[Int(id) - 1]
		var value = try await replay("settings.read.\(name)") { try await $0.settings.read(SettingKey<Value>(.values, id)) }
		XCTAssertEqual(value, setting)
		value = try await replay("parameters.read.\(name)") { try await $0.parameters.read(ParameterKey<Value>(.measured, id)) }
		XCTAssertEqual(value, parameter)

		var dynamic = try await replay("settings.read.\(name)") { try await $0.settings.read(ObjectAddress(.values, id), as: Value.dataType) }
		XCTAssertEqual(dynamic, settingValues[Int(id) - 1])
		dynamic = try await replay("parameters.read.\(name)") { client in
			var info = WireReader([Value.dataType.rawValue, 0, 0, 0].prefix(Value.dataType == .string ? 4 : 2).map { $0 })
			return try await client.parameters.read(ObjectDescription(address: ObjectAddress(.measured, id), info: ParameterInfo(from: &info)))
		}
		XCTAssertEqual(dynamic, parameterValues[Int(id) - 1])
	}

	private func singleReads() async throws {
		try await read(1, true, true)
		try await read(2, Int8(-5), -1)
		try await read(3, UInt8(200), 87)
		try await read(4, Int16(-2), -300)
		try await read(5, UInt16(0xF160), 0xF160)
		try await read(6, Int32(-70000), 0x102)
		try await read(7, UInt32(0x12345678), .max)
		try await read(8, Int64.min, -3)
		try await read(9, UInt64.max, 0x0102030405060708)
		try await read(10, Float(-0.25), 21.5)
		try await read(11, 1.5, -6.5)
		try await read(12, "Сад", "SAT")

		let bytes = try await replay("settings.read.bytes") { try await $0.settings.read(SettingKey<WireString>(.values, 13)) }
		XCTAssertEqual(bytes.bytes, [0xFF, 1])
		var error = await refused("settings.read.bytes") { try await $0.settings.read(SettingKey<String>(.values, 13)) }
		XCTAssertEqual(error?.responseError, .invalidUTF8)
		let empty = try await replay("settings.read.empty_string") { try await $0.settings.read(SettingKey<String>(.values, 255)) }
		XCTAssertEqual(empty, "")
		// Another width is noticed, the answer is not converted.
		error = await refused("settings.read.uint32") { try await $0.settings.read(SettingKey<UInt16>(.values, 7)) }
		XCTAssertEqual(error?.responseError, .extraBytes(2))

		error = await refused("settings.read.not_found") { try await $0.settings.read(SettingKey<UInt8>(.values, 99)) }
		XCTAssertEqual(error?.accessResult, .notFound)
		error = await refused("settings.read.denied") { try await $0.settings.read(SettingKey<UInt8>(.values, 21)) }
		XCTAssertEqual(error?.accessResult, .denied)
		error = await refused("settings.read.unsupported") { try await $0.settings.read(SettingKey<UInt8>(.values, 20)) }
		XCTAssertEqual(error?.accessResult, .unsupported)
		error = await refused("settings.read.too_large") { try await $0.settings.read(SettingKey<String>(.values, 12)) }
		if case .access(let failure) = error { XCTAssertEqual(failure, AccessFailure(.bufferTooSmall, requiredSize: 7)) } else { XCTFail("\(String(describing: error))") }
		error = await refused("settings.read.no_room") { try await $0.settings.read(SettingKey<String>(.values, 12)) }
		XCTAssertEqual(error?.refusal, .bufferTooSmall)
		error = await refused("parameters.read.denied") { try await $0.parameters.read(ParameterKey<UInt8>(.measured, 20)) }
		XCTAssertEqual(error?.accessResult, .denied)
	}

	private func seriesOfReads() async throws {
		let addresses = [ObjectAddress(.values, 12), ObjectAddress(.values, 1), ObjectAddress(.values, 21), ObjectAddress(.values, 20), ObjectAddress(.values, 99),
			TimeSettings.sntpInterval.address, ObjectAddress(.values, 1)]
		var many = try await replay("settings.read_many") { try await $0.settings.readMany(addresses) }
		XCTAssertEqual(many.map(\.address), addresses)
		XCTAssertEqual(many.map(\.result), [.success(.string("Сад")), .success(.boolean(true)), .failure(AccessFailure(.denied)), .failure(AccessFailure(.unsupported)),
			.failure(AccessFailure(.notFound)), .success(.uint32(12)), .success(.boolean(true))])
		XCTAssertEqual(try many[5].get(UInt32.self), 12)
		XCTAssertThrowsError(try many[2].get(UInt8.self)) { XCTAssertEqual($0 as? AccessFailure, AccessFailure(.denied)) }
		XCTAssertEqual(try many.get(TimeSettings.sntpInterval), 12)

		many = try await replay("settings.read_many.too_large") { try await $0.settings.readMany([ObjectAddress(.values, 12), ObjectAddress(.values, 3)]) }
		XCTAssertEqual(many.map(\.result), [.failure(AccessFailure(.bufferTooSmall, requiredSize: 7)), .success(.uint8(200))])
		many = try await replay("settings.read_many.empty") { try await $0.settings.readMany([]) }
		XCTAssertEqual(many, [])
		let error = await refused("settings.read_many.no_room") { try await $0.settings.readMany([ObjectAddress(.values, 9), ObjectAddress(.values, 9)]) }
		XCTAssertEqual(error?.refusal, .bufferTooSmall)

		let ids: [UInt8] = Array(1 ... 13) + [20, 22, 23, 255]
		let results: [Result<SATValue, AccessFailure>] = settingValues.map { .success($0) }
			+ [.success(.string(try WireString(bytes: [0xFF, 1]))), .failure(AccessFailure(.unsupported)), .success(.uint8(7)), .success(.uint8(5)), .success(.string(""))]
		func checkGroup(_ records: [SettingRecord], line: UInt = #line) {
			XCTAssertEqual(records.map(\.address), ids.map { ObjectAddress(.values, $0) }, line: line)
			XCTAssertEqual(records.map(\.result), results, line: line)
		}
		checkGroup(try await replay("settings.read_group") { try await $0.settings.readGroup(.values) })
		checkGroup(try await replay("settings.read_group.page1", "settings.read_group.page2", "settings.read_group.page3") { try await $0.settings.readGroup(.values) })
		// The public interface always begins with the first object.
		many = try await replay("settings.read_group.last") { client in
			let response = try await client.exchange(Request(subsystem: .settings, operation: .readGroup) { try $0.write(ObjectAddress(.values, 255)) })
			var body = response.body
			let record = try SettingRecord(ObjectAddress(.values, try body.read()), from: &body)
			try body.finish()
			return [record]
		}
		XCTAssertEqual(many.map(\.address.id), [255])
		XCTAssertEqual(many.map(\.result), [.success(.string(""))])

		var parameters = try await replay("parameters.read_many") { try await $0.parameters.readMany([ObjectAddress(.measured, 5), ObjectAddress(.measured, 99), ObjectAddress(.measured, 12)]) }
		XCTAssertEqual(parameters.map(\.result), [.success(.uint16(0xF160)), .failure(AccessFailure(.notFound)), .success(.string("SAT"))])
		parameters = try await replay("parameters.read_group") { try await $0.parameters.readGroup(.measured) }
		XCTAssertEqual(parameters.map(\.address.id), Array(1 ... 12) + [20])
		XCTAssertEqual(parameters.map(\.result), parameterValues.map { .success($0) } + [.success(.uint8(87))])
		XCTAssertEqual(try parameters.get(ParameterKey<Float>(.measured, 10)), 21.5)
	}

	private func errors() async throws {
		var info = try await replay("errors.read") { try await $0.errors.read(ObjectAddress(.wifi, 5)) }
		XCTAssertEqual(info.address, ObjectAddress(.wifi, 5))
		XCTAssertEqual(info.type, .connection)
		XCTAssertEqual(info.state, .disconnected)
		XCTAssertTrue(info.isActive)
		info = try await replay("errors.read.unknown_codes") { try await $0.errors.read(ObjectAddress(SATGroup(rawValue: 9), 255)) }
		XCTAssertEqual([info.type.rawValue, info.state.rawValue], [77, 99])
		let error = await refused("errors.read.not_found") { try await $0.errors.read(ObjectAddress(.wifi, 77)) }
		XCTAssertEqual(error?.accessResult, .notFound)

		let many = try await replay("errors.read_many") { try await $0.errors.readMany([ObjectAddress(.wifi, 5), ObjectAddress(.wifi, 77), ObjectAddress(.wifi, 6)]) }
		XCTAssertEqual(many.map(\.address.id), [5, 77, 6])
		XCTAssertEqual(many.map { try? $0.result.get().state }, [.disconnected, nil, .ok])
		XCTAssertEqual(many[1].result, .failure(AccessFailure(.notFound)))

		for names in [["errors.read_group"], ["errors.read_group.page1", "errors.read_group.page2"]] {
			let group = names.count == 1
				? try await replay(names[0]) { try await $0.errors.readGroup(.wifi) }
				: try await replay(names[0], names[1]) { try await $0.errors.readGroup(.wifi) }
			XCTAssertEqual(group.map(\.address.id), Array(1 ... 6))
			XCTAssertEqual(group.map(\.type), [.initialization, .storage, .storage, .configuration, .connection, .operation])
			XCTAssertEqual(group.map(\.state), [.ok, .ok, .ok, .ok, .disconnected, .ok])
		}
	}

	private func write<Value: SATValueConvertible>(_ name: String, _ group: SATGroup, _ id: UInt8, _ value: Value) async throws {
		try await replay("settings.write.\(name)") { try await $0.settings.write(value, to: SettingKey<Value>(group, id)) }
		try await replay("settings.write.\(name)") { try await $0.settings.write(try value.satValue, to: ObjectAddress(group, id)) }
	}

	private func writes() async throws {
		try await write("bool", .values, 1, false)
		try await write("int8", .values, 2, Int8.min)
		try await write("uint8", .values, 3, UInt8(0))
		try await write("int16", .values, 4, Int16(-300))
		try await write("uint16", .values, 5, UInt16.max)
		try await write("int32", .values, 6, Int32(-1))
		try await write("uint32", .values, 7, UInt32(0x01020304))
		try await write("int64", .values, 8, Int64(-3))
		try await write("uint64", .values, 9, UInt64(0x0102030405060708))
		try await write("float32", .values, 10, Float(21.5))
		try await write("float64", .values, 11, -6.5)
		try await write("string", .values, 12, "hi")
		try await write("empty_string", .values, 12, "")
		try await write("enum", .time, 1, TimeMode.manual)

		var error = await refused("settings.write.rejected") { try await $0.settings.write(25, to: TimeSettings.sntpInterval) }
		XCTAssertEqual(error?.accessResult, .rejected)
		XCTAssertEqual(error?.isOutcomeUnknown, false)
		error = await refused("settings.write.denied") { try await $0.settings.write(1, to: SettingKey<UInt8>(.values, 22)) }
		XCTAssertEqual(error?.accessResult, .denied)
		error = await refused("settings.write.not_found") { try await $0.settings.write(1, to: SettingKey<UInt8>(.values, 99)) }
		XCTAssertEqual(error?.accessResult, .notFound)
		error = await refused("settings.write.unsupported") { try await $0.settings.write(1, to: SettingKey<UInt8>(.values, 20)) }
		XCTAssertEqual(error?.accessResult, .unsupported)
		error = await refused("settings.write.malformed") { try await $0.settings.write(.uint8(12), to: TimeSettings.sntpInterval.address) }
		XCTAssertEqual(error?.refusal, .malformed)
		XCTAssertEqual(error?.isOutcomeUnknown, false)

		var items = [try SettingWrite(TimeSettings.sntpInterval, 24), SettingWrite(ObjectAddress(.values, 12), .string("new")), SettingWrite(ObjectAddress(.values, 99), .uint8(120)),
			SettingWrite(ObjectAddress(.values, 22), .uint8(1)), try SettingWrite(TimeSettings.sntpInterval, 25)]
		var results = try await replay("settings.write_many") { try await $0.settings.writeMany(items) }
		XCTAssertEqual(results, [.ok, .ok, .notFound, .denied, .rejected])
		items = settingValues.enumerated().map { SettingWrite(ObjectAddress(.values, UInt8($0 + 1)), $0 == 11 ? .string("SAT") : $1) }
		results = try await replay("settings.write_many.every_type") { try await $0.settings.writeMany(items) }
		XCTAssertEqual(results, Array(repeating: .ok, count: 12))
		error = await refused("settings.write_many.malformed") { try await $0.settings.writeMany([SettingWrite(TimeSettings.sntpInterval.address, .uint8(12))]) }
		XCTAssertEqual(error?.refusal, .malformed)
	}

	private func commandForms() async throws {
		let plain = try await replay("commands.invoke.plain") { try await $0.commands.invoke(TestCommands.plain) }
		XCTAssertEqual(plain, .ok(NoData()))
		let request = try await replay("commands.invoke.request") { try await $0.commands.invoke(TestCommands.store, .roof) }
		XCTAssertTrue(request.isOK)
		let response = try await replay("commands.invoke.response") { try await $0.commands.invoke(TestCommands.report) }
		XCTAssertEqual(response, .ok(.roof))
		var both = try await replay("commands.invoke.both") { try await $0.commands.invoke(TestCommands.summarize, .roof) }
		XCTAssertEqual(both, .ok(Summary(shape: .area, name: "roof", count: 2, sum: -4)))

		let failed = try await replay("commands.invoke.failed") { try await $0.commands.invoke(TestCommands.refuse) }
		XCTAssertEqual(failed, .failed(NoData()))
		let failedRequest = try await replay("commands.invoke.failed_request") { try await $0.commands.invoke(TestCommands.store, Drawing()) }
		XCTAssertFalse(failedRequest.isOK)
		both = try await replay("commands.invoke.failed_response") { try await $0.commands.invoke(TestCommands.summarize, Drawing()) }
		XCTAssertEqual(both, .failed(Summary()))

		var error = await refused("commands.invoke.not_found") { try await $0.commands.invoke(Command<NoData, NoData>(.called, 99)) }
		XCTAssertEqual(error?.accessResult, .notFound)
		error = await refused("commands.invoke.denied") { try await $0.commands.invoke(TestCommands.refuse) }
		XCTAssertEqual(error?.accessResult, .denied)
		error = await refused("commands.invoke.no_room") { try await $0.commands.invoke(TestCommands.report) }
		XCTAssertEqual(error?.refusal, .bufferTooSmall)
		error = await refused("commands.invoke.malformed") { try await $0.commands.invoke(Command<NoData, NoData>(.called, 2)) }
		XCTAssertEqual(error?.refusal, .malformed)
	}

	private func wifi() async throws {
		let bssid: [UInt8] = [2, 1, 2, 3, 4, 6]
		var expected = WifiStatus()
		expected.isReady = true
		var status = try await replay("wifi.status.idle") { try await $0.commands.invoke(WifiCommands.status) }
		XCTAssertEqual(status, .ok(expected))
		expected.operation = .connecting
		expected.disconnectReason = 201
		status = try await replay("wifi.status.connecting") { try await $0.commands.invoke(WifiCommands.status) }
		XCTAssertEqual(status, .ok(expected))
		status = try await replay("wifi.status.connected") { try await $0.commands.invoke(WifiCommands.status) }
		let connected = status.response
		XCTAssertTrue(connected.isReady && connected.isAssociated && connected.isRSSIValid)
		XCTAssertEqual(connected.ip.description, "192.0.2.10")
		XCTAssertEqual(connected.profile, 2)
		XCTAssertEqual(connected.ssid.text, "Lab")
		XCTAssertEqual(connected.bssid, bssid)
		XCTAssertEqual(connected.rssi, -55)

		var scan = try await replay("wifi.scan") { try await $0.commands.invoke(WifiCommands.scan) }
		var network = WifiNetwork()
		network.ssid = "Lab"
		network.rssi = -55
		network.security = .wpa2PSK
		network.bssid = bssid
		network.channel = 6
		XCTAssertEqual(scan.response.networks, [network])
		XCTAssertEqual(scan.response.total, 1)
		scan = try await replay("wifi.scan.truncated") { try await $0.commands.invoke(WifiCommands.scan) }
		XCTAssertEqual(scan.response.total, 18)
		XCTAssertEqual(scan.response.networks.count, 16)
		XCTAssertEqual(scan.response.networks[1].ssid.bytes, [0xC3, 0x28])	// One strange name does not spoil the others.
		XCTAssertNil(scan.response.networks[1].ssid.text)
		XCTAssertTrue(scan.response.networks[15].ssid.isEmpty)
		XCTAssertEqual(scan.response.networks[15].rssi, -70)
		XCTAssertEqual(scan.response.networks[15].security, .wpa2WPA3Enterprise)
		scan = try await replay("wifi.scan.none") { try await $0.commands.invoke(WifiCommands.scan) }
		XCTAssertEqual(scan, .ok(WifiScan()))
		scan = try await replay("wifi.scan.failed") { try await $0.commands.invoke(WifiCommands.scan) }
		XCTAssertEqual(scan, .failed(WifiScan()))

		func add(_ name: String, _ ssid: WireString, _ password: String) async throws -> CommandResult<WifiAddedProfile> {
			try await replay(name) { try await $0.commands.invoke(WifiCommands.addProfile, WifiAddProfile(ssid: ssid, password: password)) }
		}
		var added = try await add("wifi.add_profile", "Lab", "password")
		XCTAssertEqual(added.response.result, .added)
		XCTAssertEqual(added.response.index, 0)
		added = try await add("wifi.add_profile.open", "Guest", "")
		XCTAssertEqual(added.response.index, 1)
		added = try await add("wifi.add_profile.duplicate", "Lab", "")
		XCTAssertFalse(added.isOK)
		XCTAssertEqual(added.response.result, .duplicateSSID)
		added = try await add("wifi.add_profile.invalid", "Other", "key")
		XCTAssertEqual(added.response.result, .invalidCredentials)
		added = try await add("wifi.add_profile.longest", try WireString(String(repeating: "s", count: 32)), String(repeating: "p", count: 64))
		XCTAssertEqual(added.response.index, 2)

		func profile(_ name: String, _ slot: UInt8) async throws -> CommandResult<WifiProfile> {
			try await replay(name) { try await $0.commands.invoke(WifiCommands.readProfile, slot) }
		}
		var read = try await profile("wifi.read_profile", 0)
		XCTAssertTrue(read.isOK)
		XCTAssertEqual(read.response.ssid, "Lab")
		read = try await profile("wifi.read_profile.empty", 3)
		XCTAssertEqual(read.response.result, .empty)
		read = try await profile("wifi.read_profile.invalid_index", 4)
		XCTAssertEqual(read.response.result, .invalidIndex)
		read = try await profile("wifi.read_profile.damaged", 3)
		XCTAssertEqual(read.response.result, .damaged)

		var connection = try await replay("wifi.connect") { try await $0.commands.invoke(WifiCommands.connect, 0) }
		XCTAssertEqual(connection, .ok(0))
		connection = try await replay("wifi.connect.empty") { try await $0.commands.invoke(WifiCommands.connect, 3) }
		XCTAssertEqual(connection, .failed(0x105))
		var disconnection = try await replay("wifi.disconnect") { try await $0.commands.invoke(WifiCommands.disconnect) }
		XCTAssertTrue(disconnection.isOK)
		disconnection = try await replay("wifi.disconnect.failed") { try await $0.commands.invoke(WifiCommands.disconnect) }
		XCTAssertFalse(disconnection.isOK)
		var removal = try await replay("wifi.remove_profile") { try await $0.commands.invoke(WifiCommands.removeProfile, 1) }
		XCTAssertEqual(removal, .ok(.ok))
		removal = try await replay("wifi.remove_profile.invalid_index") { try await $0.commands.invoke(WifiCommands.removeProfile, 4) }
		XCTAssertEqual(removal, .failed(.invalidIndex))

		var config = WifiIPConfig(ip: WifiIPAddress(192, 0, 2, 10), netmask: WifiIPAddress("255.255.255.0")!, gateway: WifiIPAddress(192, 0, 2, 1), dns: WifiIPAddress(192, 0, 2, 53))
		func set(_ name: String, _ config: WifiIPConfig) async throws -> CommandResult<WifiIPUpdate> {
			try await replay(name) { try await $0.commands.invoke(WifiCommands.setIPConfig, config) }
		}
		var update = try await set("wifi.set_ip_config.deferred", config)
		XCTAssertTrue(update.isOK)
		XCTAssertEqual(update.response.outcome, .deferred)
		let current = try await replay("wifi.read_ip_config") { try await $0.commands.invoke(WifiCommands.readIPConfig) }
		XCTAssertEqual(current, .ok(config))
		update = try await set("wifi.set_ip_config.apply_failed", config)
		XCTAssertFalse(update.isOK)
		XCTAssertEqual(update.response.outcome, .applyFailed)
		XCTAssertEqual(update.response.error, -1)
		update = try await set("wifi.set_ip_config.dhcp", WifiIPConfig())
		XCTAssertEqual(update.response.outcome, .applied)
		config.mode = WifiIPMode(rawValue: 7)
		update = try await set("wifi.set_ip_config.rejected", config)
		XCTAssertEqual(update.response.outcome, .rejected)
		XCTAssertEqual(update.response.error, 0x102)

		// The library refuses a too long SSID before sending; without its limit the device does.
		let long = try WireString(String(repeating: "s", count: 33))
		let local = await failure { try await self.unused().commands.invoke(WifiCommands.addProfile, WifiAddProfile(ssid: long, password: "")) }
		XCTAssertEqual(local?.requestError, .stringTooLong(size: 34, capacity: 33))
		struct Unlimited: WireStructure {
			var ssid = WireString()
			var password = WireString()
			static var wireFields: [WireField<Unlimited>] { [.value(\.ssid), .value(\.password)] }
		}
		let error = await refused("wifi.add_profile.malformed") { try await $0.commands.invoke(Command<Unlimited, NoData>(.wifi, 6), Unlimited(ssid: long)) }
		XCTAssertEqual(error?.refusal, .malformed)
	}

	private func unused() -> SATClient {
		SATClient(transport: TestTransport { _ in XCTFail("Nothing must be sent"); return nil })
	}

	private func time() async throws {
		var utc = try await replay("time.read_utc.not_set") { try await $0.commands.invoke(TimeCommands.readUTC) }
		XCTAssertEqual(utc, .failed(0))
		utc = try await replay("time.read_utc") { try await $0.commands.invoke(TimeCommands.readUTC) }
		XCTAssertEqual(utc, .ok(1_782_000_000))
		for (name, seconds, isOK) in [("automatic", 1_782_000_000, false), ("", 1_782_000_000, true), ("out_of_range", 7_258_118_400, false)] as [(String, Int64, Bool)] {
			let result = try await replay(name.isEmpty ? "time.set_utc" : "time.set_utc.\(name)") { try await $0.commands.invoke(TimeCommands.setUTC, seconds) }
			XCTAssertEqual(result.isOK, isOK)
		}
	}
}
