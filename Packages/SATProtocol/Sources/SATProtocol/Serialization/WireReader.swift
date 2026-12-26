/// Why bytes could not be formed or understood.
public enum WireError: Error, Hashable, Sendable {
	/// The bytes end before the value does.
	case endOfData
	/// Bytes remain after the last expected value.
	case extraBytes(Int)
	/// A `Bool` other than 0 and 1.
	case invalidBool(UInt8)
	/// The number has no case in a closed Swift `enum`.
	case unknownEnumValue(type: String, value: String)
	/// The bytes are a valid string of the protocol but not UTF-8: read them as `WireString`.
	case invalidUTF8
	/// A string cannot contain a zero byte.
	case zeroInString
	/// The string with its zero byte is longer than the field.
	case stringTooLong(size: Int, capacity: Int)
	/// An array has more items than its field, or another number than a fixed one.
	case wrongCount(Int, expected: Int)
	/// The value has another `DataType` than the caller asked for.
	case typeMismatch(expected: DataType, actual: DataType)
	/// A field of a protocol structure has a value the specification forbids.
	case invalidField(String)
}

/// Takes values from received bytes, one after another.
public struct WireReader: Sendable {
	private let bytes: [UInt8]
	private var position = 0

	public init(_ bytes: [UInt8]) {
		self.bytes = bytes
	}

	/// The number of bytes not read yet.
	public var remaining: Int { bytes.count - position }

	public mutating func read<Value: WireCodable>(_ type: Value.Type = Value.self) throws -> Value {
		try Value(from: &self)
	}

	/// `count` may come from the message: a negative one is an error too.
	public mutating func readBytes(_ count: Int) throws -> ArraySlice<UInt8> {
		guard count >= 0, count <= remaining else { throw WireError.endOfData }

		defer { position += count }
		return bytes[position ..< position + count]
	}

	/// The bytes before the next zero byte. The zero byte is taken too.
	public mutating func readString() throws -> ArraySlice<UInt8> {
		guard let end = bytes[position...].firstIndex(of: 0) else { throw WireError.endOfData }

		defer { position = end + 1 }
		return bytes[position ..< end]
	}

	/// Checks that nothing follows the last value.
	public func finish() throws {
		guard remaining == 0 else { throw WireError.extraBytes(remaining) }
	}
}
