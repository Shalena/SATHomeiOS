/// A setting whose type is known to the application:
///
///	static let interval = SettingKey<UInt32>(.time, 9)
public struct SettingKey<Value: SATValueConvertible>: Hashable, Sendable {
	public let address: ObjectAddress

	public init(_ group: SATGroup, _ id: UInt8) {
		address = ObjectAddress(group, id)
	}
}

/// One value for ``SettingsClient/writeMany(_:)``.
public struct SettingWrite: Hashable, Sendable {
	public let address: ObjectAddress
	public let value: SATValue

	public init(_ address: ObjectAddress, _ value: SATValue) {
		self.address = address
		self.value = value
	}

	public init<Value>(_ key: SettingKey<Value>, _ value: Value) throws {
		self.init(key.address, try value.satValue)
	}
}

/// One of several settings read by one call: every setting has its own result. The type is not the
/// one of a parameter, because the same address means another object there.
public struct SettingRecord: Hashable, Sendable {
	public let address: ObjectAddress
	public let result: Result<SATValue, AccessFailure>

	init(_ address: ObjectAddress, from reader: inout WireReader) throws {
		self.address = address
		result = try readResult(.settings, from: &reader, decode: readTypedValue)
	}

	/// The value as exactly this type. Throws the refusal of the device or a type mismatch.
	public func get<Value: SATValueConvertible>(_ type: Value.Type = Value.self) throws -> Value {
		try result.get().get()
	}
}

extension Sequence where Element == SettingRecord {
	/// The value of this setting among those already read; nothing is sent to the device.
	///
	/// - Returns: `nil` if there is no such record: the setting does not exist or is not
	///   available to this client. If it was read several times, the first of its records:
	///   the others are in their places in the array.
	/// - Throws: ``AccessFailure`` if the device refused this setting,
	///   ``WireError/typeMismatch(expected:actual:)`` if its type differs from the key.
	public func get<Value>(_ key: SettingKey<Value>) throws -> Value? {
		try first { $0.address == key.address }?.get()
	}
}

/// The configuration of the device.
public struct SettingsClient: Sendable {
	let client: SATClient

	/// The groups that have settings available to this client.
	public func listGroups() async throws -> [SATGroup] {
		try await client.listGroups(.settings)
	}

	/// The settings of a group in ascending order. An unknown group is an empty one.
	public func listIDs(_ group: SATGroup) async throws -> [UInt8] {
		try await client.listIDs(.settings, group)
	}

	public func describe(_ address: ObjectAddress) async throws -> SettingInfo {
		try await client.get(.settings, .describe, address, decode: SettingInfo.init(from:))
	}

	/// The metadata of all settings of a group.
	public func describeGroup(_ group: SATGroup) async throws -> [ObjectDescription<SettingInfo>] {
		try await client.readPages(.settings, .describeGroup, group) { ObjectDescription(address: $0, info: try SettingInfo(from: &$1)) }
	}

	public func read<Value>(_ key: SettingKey<Value>) async throws -> Value {
		try await client.get(.settings, .read, key.address) { try $0.read() }
	}

	/// Reads a value of the type known from the metadata. The answer does not contain the
	/// type: a wrong one of the same width gives a wrong value.
	public func read(_ address: ObjectAddress, as type: DataType) async throws -> SATValue {
		try await client.get(.settings, .read, address) { try SATValue(type: type, from: &$0) }
	}

	/// Reads the setting with this description, so its type is always right.
	public func read(_ object: ObjectDescription<SettingInfo>) async throws -> SATValue {
		try await read(object.address, as: object.info.dataType)
	}

	/// Reads several settings, maybe of different groups, in the order of `addresses`.
	public func readMany(_ addresses: [ObjectAddress]) async throws -> [SettingRecord] {
		try await client.readMany(.settings, addresses, decode: SettingRecord.init)
	}

	/// Reads all readable settings of a group.
	public func readGroup(_ group: SATGroup) async throws -> [SettingRecord] {
		try await client.readPages(.settings, .readGroup, group, decode: SettingRecord.init)
	}

	public func write<Value>(_ value: Value, to key: SettingKey<Value>) async throws {
		try await write(key.address) { try $0.write(value) }
	}

	/// The type of the value must be the type of the setting.
	public func write(_ value: SATValue, to address: ObjectAddress) async throws {
		try await write(address, value.write)
	}

	private func write(_ address: ObjectAddress, _ encode: (inout WireWriter) throws -> Void) async throws {
		try await client.perform(.settings, .write) { writer in
			try writer.write(address)
			try encode(&writer)
		} decode: { _ in }
	}

	/// Writes several settings in the given order, and returns the result of each one. This is
	/// not a transaction: some may be written and others refused. If a type is wrong, the
	/// device refuses the message and writes nothing.
	public func writeMany(_ items: [SettingWrite]) async throws -> [AccessResult] {
		try await client.perform(.settings, .writeMany) { writer in
			for item in items {
				try writer.write(item.address)
				try writer.write(item.value.dataType.rawValue)
				try item.value.write(to: &writer)
			}
		} decode: { reader in
			try items.map { _ in try readAccessResult(of: .write, in: .settings, from: &reader) }
		}
	}
}

extension SATClient {
	public nonisolated var settings: SettingsClient { SettingsClient(client: self) }
}
