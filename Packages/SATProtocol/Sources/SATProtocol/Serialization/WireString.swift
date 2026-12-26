/// A string of the protocol: any bytes but zero. A message carries them with a final zero byte.
///
/// Devices do not check the encoding, and an SSID, for example, may be not UTF-8. This type
/// keeps the bytes as they are, so a value that was read can be sent back unchanged.
/// `String` has the same form but accepts only UTF-8.
public struct WireString: Hashable, Sendable {
	public let bytes: [UInt8]

	/// An empty string.
	public init() {
		bytes = []
	}

	public init(_ text: String) throws {
		try self.init(bytes: Array(text.utf8))
	}

	public init(bytes: [UInt8]) throws {
		guard !bytes.contains(0) else { throw WireError.zeroInString }

		self.bytes = bytes
	}

	/// The text, or `nil` if the bytes are not UTF-8.
	public var text: String? {
		let text = String(decoding: bytes, as: UTF8.self)	// Replaces the malformed bytes.
		return text.utf8.elementsEqual(bytes) ? text : nil
	}

	public var isEmpty: Bool { bytes.isEmpty }
}

/// For display only: malformed UTF-8 is shown as U+FFFD.
extension WireString: CustomStringConvertible {
	public var description: String { String(decoding: bytes, as: UTF8.self) }
}

extension WireString: ExpressibleByStringLiteral {
	public init(stringLiteral text: String) {
		precondition(!text.utf8.contains(0), "A string of the protocol cannot contain a zero byte")
		bytes = Array(text.utf8)
	}
}

extension WireString: WireCodable {
	public init(from reader: inout WireReader) throws {
		bytes = Array(try reader.readString())
	}

	public func write(to writer: inout WireWriter) throws {
		writer.writeBytes(bytes)
		writer.writeBytes([0])
	}
}

extension String: WireCodable {
	public init(from reader: inout WireReader) throws {
		guard let text = try reader.read(WireString.self).text else { throw WireError.invalidUTF8 }

		self = text
	}

	public func write(to writer: inout WireWriter) throws {
		try writer.write(try WireString(self))
	}
}
