/// A type with a binary form in SAT messages.
///
/// Ready types: fixed-width integers, `Bool`, `Float`, `Double`, `String`, `WireString`.
/// An own number with names conforms to ``WireEnum``, an own structure to ``WireStructure``.
/// `Int` and `UInt` have no form: their width depends on the platform.
///
/// The form has no padding, and multibyte numbers are little-endian.
public protocol WireCodable: Sendable {
	init(from reader: inout WireReader) throws
	func write(to writer: inout WireWriter) throws
}

extension WireCodable where Self: FixedWidthInteger {
	public init(from reader: inout WireReader) throws {
		var value: Self = 0
		for byte in try reader.readBytes(Self.bitWidth / 8).reversed() {
			value = value << 8 | Self(truncatingIfNeeded: byte)
		}
		self = value
	}

	public func write(to writer: inout WireWriter) throws {
		writer.writeBytes((0 ..< Self.bitWidth / 8).map { UInt8(truncatingIfNeeded: self >> ($0 * 8)) })
	}
}

extension Int8: WireCodable {}
extension UInt8: WireCodable {}
extension Int16: WireCodable {}
extension UInt16: WireCodable {}
extension Int32: WireCodable {}
extension UInt32: WireCodable {}
extension Int64: WireCodable {}
extension UInt64: WireCodable {}

extension Bool: WireCodable {
	public init(from reader: inout WireReader) throws {
		let byte = try reader.read(UInt8.self)
		guard byte <= 1 else { throw WireError.invalidBool(byte) }

		self = byte == 1
	}

	public func write(to writer: inout WireWriter) throws {
		try writer.write(UInt8(self ? 1 : 0))
	}
}

/// IEEE 754 binary32.
extension Float: WireCodable {
	public init(from reader: inout WireReader) throws {
		self.init(bitPattern: try reader.read())
	}

	public func write(to writer: inout WireWriter) throws {
		try writer.write(bitPattern)
	}
}

/// IEEE 754 binary64.
extension Double: WireCodable {
	public init(from reader: inout WireReader) throws {
		self.init(bitPattern: try reader.read())
	}

	public func write(to writer: inout WireWriter) throws {
		try writer.write(bitPattern)
	}
}
