// The operations that several subsystems share. A subsystem adds only the form of its data.
extension SATClient {
	nonisolated func listGroups(_ subsystem: Subsystem) async throws -> [SATGroup] {
		try await perform(subsystem, .listGroups) { _ in } decode: { try readAscending(&$0, "Group").map(SATGroup.init(rawValue:)) }
	}

	nonisolated func listIDs(_ subsystem: Subsystem, _ group: SATGroup) async throws -> [UInt8] {
		try await perform(subsystem, .listIDs) { try $0.write(group) } decode: { try readAscending(&$0, "ID") }
	}

	/// Describe, Read and any other operation with the address of one object.
	nonisolated func get<Value>(
		_ subsystem: Subsystem, _ operation: Operation, _ address: ObjectAddress, decode: (inout WireReader) throws -> Value
	) async throws -> Value {
		try await perform(subsystem, operation, encode: { try $0.write(address) }, decode: decode)
	}

	/// `decode` reads one record with its Result.
	nonisolated func readMany<Record>(
		_ subsystem: Subsystem, _ addresses: [ObjectAddress], decode: (ObjectAddress, inout WireReader) throws -> Record
	) async throws -> [Record] {
		try await perform(subsystem, .readMany) { writer in
			for address in addresses { try writer.write(address) }
		} decode: { reader in
			try addresses.map { try decode($0, &reader) }
		}
	}

	/// All pages of DescribeGroup or ReadGroup. `decode` reads one record after its ID.
	nonisolated func readPages<Record>(
		_ subsystem: Subsystem, _ operation: Operation, _ group: SATGroup, decode: (ObjectAddress, inout WireReader) throws -> Record
	) async throws -> [Record] {
		var records: [Record] = []
		var next: UInt8? = 0
		while let first = next {
			let response = try await exchange(Request(subsystem: subsystem, operation: operation) { try $0.write(ObjectAddress(group, first)) })
			try response.check()
			next = try decoding {
				var reader = response.body
				var last: UInt8?
				while reader.remaining != 0 {
					let id = try reader.read(UInt8.self)
					// Ascending IDs also guarantee that the pages end.
					guard id >= first, last.map({ id > $0 }) ?? true else { throw WireError.invalidField("ID") }

					records.append(try decode(ObjectAddress(group, id), &reader))
					last = id
				}
				guard response.code == .more else { return nil }
				guard let last, last < .max else { throw WireError.invalidField("Result") }

				return last + 1
			}
		}
		return records
	}

	/// One exchange whose body is present only for `ok`.
	nonisolated func perform<Value>(
		_ subsystem: Subsystem, _ operation: Operation, encode: (inout WireWriter) throws -> Void, decode: (inout WireReader) throws -> Value
	) async throws -> Value {
		let response = try await exchange(Request(subsystem: subsystem, operation: operation, encode: encode))
		try response.check()
		return try decoding {
			var reader = response.body
			let value = try decode(&reader)
			try reader.finish()
			return value
		}
	}
}

extension Request {
	init(subsystem: Subsystem, operation: Operation, encode: (inout WireWriter) throws -> Void) throws {
		var writer = WireWriter()
		do { try encode(&writer) } catch { throw SATError.invalidRequest(error) }

		self.init(subsystem: subsystem, operation: operation, body: writer.bytes)
	}
}

extension Response {
	/// Throws the refusal, if it is one.
	func check() throws {
		switch code {
		case .access(.ok), .more: return
		case .access(let result):
			throw SATError.access(try decoding {
				var reader = body
				let failure = try readFailure(result, from: &reader)
				try reader.finish()
				return failure
			})
		case .refusal(let refusal): throw SATError.refused(refusal)
		}
	}
}

/// Turns any error of decoding, also of a type of the application, into an error of the response.
func decoding<Value>(_ body: () throws -> Value) throws -> Value {
	do { return try body() } catch { throw SATError.invalidResponse(error) }
}

/// The result of one record: Result, then the value for `ok` or RequiredSize.
func readResult<Value>(
	_ subsystem: Subsystem, from reader: inout WireReader, decode: (inout WireReader) throws -> Value
) throws -> Result<Value, AccessFailure> {
	let result = try readAccessResult(of: .read, in: subsystem, from: &reader)
	return result == .ok ? .success(try decode(&reader)) : .failure(try readFailure(result, from: &reader))
}

/// Result of one record for this operation with one object.
func readAccessResult(of operation: Operation, in subsystem: Subsystem, from reader: inout WireReader) throws -> AccessResult {
	guard let result = AccessResult(rawValue: try reader.read()), operation.allows(result, in: subsystem) else { throw WireError.invalidField("Result") }

	return result
}

private func readFailure(_ result: AccessResult, from reader: inout WireReader) throws -> AccessFailure {
	AccessFailure(result, requiredSize: result == .bufferTooSmall ? Int(try reader.read(UInt16.self)) : nil)
}

/// DataType, then the value.
func readTypedValue(from reader: inout WireReader) throws -> SATValue {
	try SATValue(type: readDataType(from: &reader), from: &reader)
}

func readDataType(from reader: inout WireReader) throws -> DataType {
	guard let type = DataType(rawValue: try reader.read()) else { throw WireError.invalidField("DataType") }

	return type
}

/// Groups or IDs until the end of the message: ascending, so without repetitions.
private func readAscending(_ reader: inout WireReader, _ field: String) throws -> [UInt8] {
	let numbers = Array(try reader.readBytes(reader.remaining))
	guard zip(numbers, numbers.dropFirst()).allSatisfy({ $0 < $1 }) else { throw WireError.invalidField(field) }

	return numbers
}
