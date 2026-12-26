/// Named values of a fixed-width integer, an `enum class` of the firmware.
///
/// A structure keeps a number that this version of the application does not know:
///
///	struct Mode: WireEnum {
///		let rawValue: UInt8
///		static let manual = Mode(rawValue: 0)
///		static let automatic = Mode(rawValue: 1)
///	}
///
/// A Swift `enum` with `UInt8` raw values also works, but an unknown number then makes the
/// whole message unreadable. Use it only for sets that can never grow.
public protocol WireEnum: RawRepresentable, Hashable, SATValueConvertible where RawValue: SATValueConvertible & FixedWidthInteger {}

extension WireEnum {
	public init(from reader: inout WireReader) throws {
		self = try Self.known(reader.read())
	}

	public func write(to writer: inout WireWriter) throws {
		try writer.write(rawValue)
	}

	public static var dataType: DataType { RawValue.dataType }

	public init(_ value: SATValue) throws {
		self = try Self.known(RawValue(value))
	}

	public var satValue: SATValue { get throws { try rawValue.satValue } }

	private static func known(_ rawValue: RawValue) throws -> Self {
		guard let value = Self(rawValue: rawValue) else {
			throw WireError.unknownEnumValue(type: "\(Self.self)", value: "\(rawValue)")
		}
		return value
	}
}
