/// A parameter whose type is known to the application.
public struct ParameterKey<Value: SATValueConvertible>: Hashable, Sendable {
	public let address: ObjectAddress

	public init(_ group: SATGroup, _ id: UInt8) {
		address = ObjectAddress(group, id)
	}
}

/// The metadata of a parameter.
public struct ParameterInfo: Hashable, Sendable {
	public let dataType: DataType
	public let unit: SATUnit
	/// Only for a string: its size in bytes now, with the final zero byte. It may change
	/// before the value is read; 0 means that the device does not know it.
	public let size: Int?

	init(from reader: inout WireReader) throws {
		dataType = try readDataType(from: &reader)
		unit = try reader.read()
		size = dataType == .string ? Int(try reader.read(UInt16.self)) : nil
	}
}

/// One of several parameters read by one call: every parameter has its own result. The type is not the
/// one of a setting, because the same address means another object there.
public struct ParameterRecord: Hashable, Sendable {
	public let address: ObjectAddress
	public let result: Result<SATValue, AccessFailure>

	init(_ address: ObjectAddress, from reader: inout WireReader) throws {
		self.address = address
		result = try readResult(.parameters, from: &reader, decode: readTypedValue)
	}

	/// The value as exactly this type. Throws the refusal of the device or a type mismatch.
	public func get<Value: SATValueConvertible>(_ type: Value.Type = Value.self) throws -> Value {
		try result.get().get()
	}
}

extension Sequence where Element == ParameterRecord {
	/// The value of this parameter among those already read; nothing is sent to the device.
	///
	/// - Returns: `nil` if there is no such record: the parameter does not exist or is not
	///   available to this client. If it was read several times, the first of its records:
	///   the others are in their places in the array.
	/// - Throws: ``AccessFailure`` if the device refused this parameter,
	///   ``WireError/typeMismatch(expected:actual:)`` if its type differs from the key.
	public func get<Value>(_ key: ParameterKey<Value>) throws -> Value? {
		try first { $0.address == key.address }?.get()
	}
}

/// Measured and computed values of the device. They cannot be written.
public struct ParametersClient: Sendable {
	let client: SATClient

	/// The groups that have parameters readable by this client.
	public func listGroups() async throws -> [SATGroup] {
		try await client.listGroups(.parameters)
	}

	/// The parameters of a group in ascending order. An unknown group is an empty one.
	public func listIDs(_ group: SATGroup) async throws -> [UInt8] {
		try await client.listIDs(.parameters, group)
	}

	public func describe(_ address: ObjectAddress) async throws -> ParameterInfo {
		try await client.get(.parameters, .describe, address, decode: ParameterInfo.init(from:))
	}

	/// The metadata of all parameters of a group.
	public func describeGroup(_ group: SATGroup) async throws -> [ObjectDescription<ParameterInfo>] {
		try await client.readPages(.parameters, .describeGroup, group) { ObjectDescription(address: $0, info: try ParameterInfo(from: &$1)) }
	}

	public func read<Value>(_ key: ParameterKey<Value>) async throws -> Value {
		try await client.get(.parameters, .read, key.address) { try $0.read() }
	}

	/// Reads a value of the type known from the metadata. The answer does not contain the
	/// type: a wrong one of the same width gives a wrong value.
	public func read(_ address: ObjectAddress, as type: DataType) async throws -> SATValue {
		try await client.get(.parameters, .read, address) { try SATValue(type: type, from: &$0) }
	}

	/// Reads the parameter with this description, so its type is always right.
	public func read(_ object: ObjectDescription<ParameterInfo>) async throws -> SATValue {
		try await read(object.address, as: object.info.dataType)
	}

	/// Reads several parameters, maybe of different groups, in the order of `addresses`.
	public func readMany(_ addresses: [ObjectAddress]) async throws -> [ParameterRecord] {
		try await client.readMany(.parameters, addresses, decode: ParameterRecord.init)
	}

	/// Reads all parameters of a group.
	public func readGroup(_ group: SATGroup) async throws -> [ParameterRecord] {
		try await client.readPages(.parameters, .readGroup, group, decode: ParameterRecord.init)
	}
}

extension SATClient {
	public nonisolated var parameters: ParametersClient { ParametersClient(client: self) }
}
