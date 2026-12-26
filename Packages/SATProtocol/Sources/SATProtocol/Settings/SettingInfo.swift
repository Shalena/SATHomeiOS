/// The metadata of a setting. The current value and the name are not a part of it.
public struct SettingInfo: Hashable, Sendable {
	/// `none`: the setting can be described only.
	public let dataType: DataType
	public let kind: SettingKind
	/// The rights of this client.
	public let isReadable: Bool
	public let isWritable: Bool
	/// `false`: the default value returns after a restart. `true` does not confirm that the
	/// current value has already been saved.
	public let isPersistent: Bool
	/// Only for a string: its largest size in bytes with the final zero byte.
	public let capacity: Int?
	/// Absent for strings and for settings of the type `none`.
	public let description: SettingDescription?
}

public enum SettingKind: UInt8, Sendable {
	case plain = 0
	case numeric = 1
	case enumeration = 2
}

/// The meaning of the values. All of them have the `dataType` of the setting.
public enum SettingDescription: Hashable, Sendable {
	case plain(defaultValue: SATValue)
	/// `step` is a hint for the user interface: the device does not check it.
	case numeric(defaultValue: SATValue, min: SATValue, max: SATValue, step: SATValue, unit: SATUnit)
	case enumeration(defaultValue: SATValue, values: [SATValue])

	public var defaultValue: SATValue {
		switch self {
		case .plain(let value), .numeric(let value, _, _, _, _), .enumeration(let value, _): return value
		}
	}
}

/// Units of numbers in the metadata of Settings and Parameters.
public struct SATUnit: WireEnum {
	public let rawValue: UInt8

	public init(rawValue: UInt8) {
		self.rawValue = rawValue
	}

	public static let none = SATUnit(rawValue: 0)
	public static let celsius = SATUnit(rawValue: 1)
	public static let percent = SATUnit(rawValue: 2)
	public static let second = SATUnit(rawValue: 3)
	public static let minute = SATUnit(rawValue: 4)
	public static let hour = SATUnit(rawValue: 5)
	public static let volt = SATUnit(rawValue: 6)
	public static let ampere = SATUnit(rawValue: 7)
	public static let watt = SATUnit(rawValue: 8)
	public static let kilowatt = SATUnit(rawValue: 9)
}

extension SettingInfo {
	/// DataType, Flags, then what the type and the flags require.
	init(from reader: inout WireReader) throws {
		let type = try readDataType(from: &reader)
		let flags = try reader.read(UInt8.self)
		guard flags & 0xC0 == 0, let kind = SettingKind(rawValue: flags & 3) else { throw WireError.invalidField("Flags") }

		let isDescribed = flags & 1 << 4 != 0
		if type == .string, isDescribed { throw WireError.invalidField("Flags") }

		dataType = type
		self.kind = kind
		isReadable = flags & 1 << 2 != 0
		isWritable = flags & 1 << 3 != 0
		isPersistent = flags & 1 << 5 != 0
		capacity = type == .string ? Int(try reader.read(UInt16.self)) : nil
		description = isDescribed ? try SettingDescription(kind, type, from: &reader) : nil
	}
}

extension SettingDescription {
	fileprivate init(_ kind: SettingKind, _ type: DataType, from reader: inout WireReader) throws {
		func value() throws -> SATValue { try SATValue(type: type, from: &reader) }

		let defaultValue = try value()
		switch kind {
		case .plain:
			self = .plain(defaultValue: defaultValue)
		case .numeric:
			self = .numeric(defaultValue: defaultValue, min: try value(), max: try value(), step: try value(), unit: try reader.read())
		case .enumeration:
			let count = try reader.read(UInt16.self)
			var values: [SATValue] = []	// No memory for a count not confirmed by the message.
			for _ in 0 ..< count { values.append(try value()) }
			self = .enumeration(defaultValue: defaultValue, values: values)
		}
	}
}
