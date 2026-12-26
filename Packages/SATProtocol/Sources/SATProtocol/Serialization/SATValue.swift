/// Types of the values of Settings and Parameters. The numbers are a part of the protocol.
public enum DataType: UInt8, Sendable {
	/// The object has no general representation: it can be described but not read or written.
	case none = 0
	case boolean = 1
	case int8 = 2
	case uint8 = 3
	case int16 = 4
	case uint16 = 5
	case int32 = 6
	case uint32 = 7
	case int64 = 8
	case uint64 = 9
	case float32 = 10
	case float64 = 11
	case string = 12
	// 13 is reserved: a device never sends it.
}

/// A value whose type is known only at run time, from metadata or from the message.
public enum SATValue: Hashable, Sendable {
	case boolean(Bool)
	case int8(Int8)
	case uint8(UInt8)
	case int16(Int16)
	case uint16(UInt16)
	case int32(Int32)
	case uint32(UInt32)
	case int64(Int64)
	case uint64(UInt64)
	case float32(Float)
	case float64(Double)
	case string(WireString)

	public var dataType: DataType { content.type }

	/// The value as exactly this type. Another type is an error, never a conversion.
	public func get<Value: SATValueConvertible>(_ type: Value.Type = Value.self) throws -> Value {
		try Value(self)
	}

	/// Reads a value of the given type, without the type itself.
	init(type: DataType, from reader: inout WireReader) throws {
		switch type {
		case .none: throw WireError.invalidField("DataType")
		case .boolean: self = .boolean(try reader.read())
		case .int8: self = .int8(try reader.read())
		case .uint8: self = .uint8(try reader.read())
		case .int16: self = .int16(try reader.read())
		case .uint16: self = .uint16(try reader.read())
		case .int32: self = .int32(try reader.read())
		case .uint32: self = .uint32(try reader.read())
		case .int64: self = .int64(try reader.read())
		case .uint64: self = .uint64(try reader.read())
		case .float32: self = .float32(try reader.read())
		case .float64: self = .float64(try reader.read())
		case .string: self = .string(try reader.read())
		}
	}

	/// Writes the value without its type.
	func write(to writer: inout WireWriter) throws {
		try content.value.write(to: &writer)
	}

	private var content: (type: DataType, value: any WireCodable) {
		switch self {
		case .boolean(let value): return (.boolean, value)
		case .int8(let value): return (.int8, value)
		case .uint8(let value): return (.uint8, value)
		case .int16(let value): return (.int16, value)
		case .uint16(let value): return (.uint16, value)
		case .int32(let value): return (.int32, value)
		case .uint32(let value): return (.uint32, value)
		case .int64(let value): return (.int64, value)
		case .uint64(let value): return (.uint64, value)
		case .float32(let value): return (.float32, value)
		case .float64(let value): return (.float64, value)
		case .string(let value): return (.string, value)
		}
	}
}

extension SATValue: CustomStringConvertible {
	public var description: String { "\(content.value)" }
}

/// A Swift type that corresponds to exactly one ``DataType``.
public protocol SATValueConvertible: WireCodable {
	static var dataType: DataType { get }
	/// Throws ``WireError/typeMismatch(expected:actual:)`` for a value of another type.
	init(_ value: SATValue) throws
	/// Throws only for a `String` that contains a zero byte.
	var satValue: SATValue { get throws }
}

private func mismatch<Value: SATValueConvertible>(_ type: Value.Type, _ value: SATValue) -> WireError {
	.typeMismatch(expected: Value.dataType, actual: value.dataType)
}

extension Bool: SATValueConvertible {
	public static var dataType: DataType { .boolean }
	public init(_ value: SATValue) throws {
		guard case .boolean(let content) = value else { throw mismatch(Self.self, value) }

		self = content
	}
	public var satValue: SATValue { .boolean(self) }
}

extension Int8: SATValueConvertible {
	public static var dataType: DataType { .int8 }
	public init(_ value: SATValue) throws {
		guard case .int8(let content) = value else { throw mismatch(Self.self, value) }

		self = content
	}
	public var satValue: SATValue { .int8(self) }
}

extension UInt8: SATValueConvertible {
	public static var dataType: DataType { .uint8 }
	public init(_ value: SATValue) throws {
		guard case .uint8(let content) = value else { throw mismatch(Self.self, value) }

		self = content
	}
	public var satValue: SATValue { .uint8(self) }
}

extension Int16: SATValueConvertible {
	public static var dataType: DataType { .int16 }
	public init(_ value: SATValue) throws {
		guard case .int16(let content) = value else { throw mismatch(Self.self, value) }

		self = content
	}
	public var satValue: SATValue { .int16(self) }
}

extension UInt16: SATValueConvertible {
	public static var dataType: DataType { .uint16 }
	public init(_ value: SATValue) throws {
		guard case .uint16(let content) = value else { throw mismatch(Self.self, value) }

		self = content
	}
	public var satValue: SATValue { .uint16(self) }
}

extension Int32: SATValueConvertible {
	public static var dataType: DataType { .int32 }
	public init(_ value: SATValue) throws {
		guard case .int32(let content) = value else { throw mismatch(Self.self, value) }

		self = content
	}
	public var satValue: SATValue { .int32(self) }
}

extension UInt32: SATValueConvertible {
	public static var dataType: DataType { .uint32 }
	public init(_ value: SATValue) throws {
		guard case .uint32(let content) = value else { throw mismatch(Self.self, value) }

		self = content
	}
	public var satValue: SATValue { .uint32(self) }
}

extension Int64: SATValueConvertible {
	public static var dataType: DataType { .int64 }
	public init(_ value: SATValue) throws {
		guard case .int64(let content) = value else { throw mismatch(Self.self, value) }

		self = content
	}
	public var satValue: SATValue { .int64(self) }
}

extension UInt64: SATValueConvertible {
	public static var dataType: DataType { .uint64 }
	public init(_ value: SATValue) throws {
		guard case .uint64(let content) = value else { throw mismatch(Self.self, value) }

		self = content
	}
	public var satValue: SATValue { .uint64(self) }
}

extension Float: SATValueConvertible {
	public static var dataType: DataType { .float32 }
	public init(_ value: SATValue) throws {
		guard case .float32(let content) = value else { throw mismatch(Self.self, value) }

		self = content
	}
	public var satValue: SATValue { .float32(self) }
}

extension Double: SATValueConvertible {
	public static var dataType: DataType { .float64 }
	public init(_ value: SATValue) throws {
		guard case .float64(let content) = value else { throw mismatch(Self.self, value) }

		self = content
	}
	public var satValue: SATValue { .float64(self) }
}

extension WireString: SATValueConvertible {
	public static var dataType: DataType { .string }
	public init(_ value: SATValue) throws {
		guard case .string(let content) = value else { throw mismatch(Self.self, value) }

		self = content
	}
	public var satValue: SATValue { .string(self) }
}


/// Text that is always UTF-8. For arbitrary bytes ask for `WireString`.
extension String: SATValueConvertible {
	public static var dataType: DataType { .string }
	public init(_ value: SATValue) throws {
		guard let text = try WireString(value).text else { throw WireError.invalidUTF8 }

		self = text
	}
	public var satValue: SATValue { get throws { .string(try WireString(self)) } }
}
