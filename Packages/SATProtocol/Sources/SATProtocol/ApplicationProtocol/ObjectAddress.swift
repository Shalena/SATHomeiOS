/// A functional group of objects. Groups are numbered once for all products; their names
/// belong to the catalogs of products, for example `SATGroup.wifi` of SATCatalog.
public struct SATGroup: WireEnum {
	public let rawValue: UInt8

	public init(rawValue: UInt8) {
		self.rawValue = rawValue
	}
}

/// The address of a setting, a parameter, a diagnostic point or a command. Every subsystem
/// has its own objects: the same address means different objects in Settings and Commands.
public struct ObjectAddress: Hashable, Sendable {
	public var group: SATGroup
	public var id: UInt8

	public init(_ group: SATGroup, _ id: UInt8) {
		self.group = group
		self.id = id
	}
}

extension ObjectAddress: CustomStringConvertible {
	public var description: String { "\(group.rawValue)/\(id)" }
}

extension ObjectAddress: WireCodable {
	public init(from reader: inout WireReader) throws {
		self.init(try reader.read(), try reader.read())
	}

	public func write(to writer: inout WireWriter) throws {
		try writer.write(group)
		try writer.write(id)
	}
}

/// The metadata of one object of a group.
public struct ObjectDescription<Info: Hashable & Sendable>: Hashable, Sendable {
	public let address: ObjectAddress
	public let info: Info
}
