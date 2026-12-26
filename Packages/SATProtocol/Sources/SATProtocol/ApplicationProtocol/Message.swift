// The envelope of a message, the counterpart of message.h of the firmware.

enum Subsystem: UInt8, Sendable {
	case settings = 1
	case parameters = 2
	case errors = 3
	case commands = 4
}

enum Operation: UInt8, Sendable {
	case listGroups = 1
	case listIDs = 2
	case describe = 3
	case describeGroup = 4
	case read = 5
	case readMany = 6
	case readGroup = 7
	case write = 8
	case writeMany = 9
	case invoke = 10

	/// Answers by pages.
	var isPaged: Bool { self == .describeGroup || self == .readGroup }

	/// The results of one object, sections 3 and 10.2 of the specification. Another one says
	/// nothing certain about the outcome. A record of ReadMany or ReadGroup is a `read`, one
	/// of WriteMany is a `write`; the messages with records have only `ok`.
	func allows(_ result: AccessResult, in subsystem: Subsystem) -> Bool {
		switch (self, subsystem) {
		case (.read, .settings): return result != .failed
		case (.read, .parameters): return result != .failed && result != .unsupported
		case (.read, _), (.describe, _): return [.ok, .notFound, .denied].contains(result)
		case (.write, _): return result != .failed && result != .bufferTooSmall
		case (.invoke, _): return [.ok, .notFound, .denied, .failed].contains(result)
		default: return result == .ok
		}
	}
}

/// The byte after the header of a response.
enum ResultCode: Hashable, Sendable {
	case access(AccessResult)
	/// The page is full, the group has more objects.
	case more
	case refusal(ProtocolRefusal)

	init?(_ byte: UInt8) {
		if let result = AccessResult(rawValue: byte) { self = .access(result) }
		else if byte == 0x40 { self = .more }
		else if let refusal = ProtocolRefusal(rawValue: byte) { self = .refusal(refusal) }
		else { return nil }
	}
}

struct Header: Hashable, Sendable, WireStructure {
	static let size = 6
	static let responseFlag: UInt8 = 0x80

	var length: UInt16 = 0	// Of the whole message
	var requestID: UInt16 = 0
	var subsystem: UInt8 = 0
	var operation: UInt8 = 0

	static var wireFields: [WireField<Header>] {
		[.value(\.length), .value(\.requestID), .value(\.subsystem), .value(\.operation)]
	}
}

struct Request: Sendable {
	var subsystem: Subsystem
	var operation: Operation
	var body: [UInt8] = []

	func message(id: UInt16) throws -> [UInt8] {
		let size = Header.size + body.count
		guard let length = UInt16(exactly: size) else { throw WireError.invalidField("Length") }

		var writer = WireWriter()
		try writer.write(Header(length: length, requestID: id, subsystem: subsystem.rawValue, operation: operation.rawValue))
		writer.writeBytes(body)
		return writer.bytes
	}

	/// Checks everything that does not depend on the operation. The caller has already matched
	/// the RequestID.
	func response(from message: [UInt8]) throws -> Response {
		var reader = WireReader(message)
		let header = try reader.read(Header.self)
		guard Int(header.length) == message.count else { throw WireError.invalidField("Length") }
		guard header.subsystem == subsystem.rawValue else { throw WireError.invalidField("Subsystem") }
		guard header.operation == operation.rawValue | Header.responseFlag else { throw WireError.invalidField("Operation") }

		guard let code = ResultCode(try reader.read()) else { throw WireError.invalidField("Result") }
		switch code {
		case .access(let result): guard operation.allows(result, in: subsystem) else { throw WireError.invalidField("Result") }
		case .more: guard operation.isPaged else { throw WireError.invalidField("Result") }
		case .refusal: try reader.finish()
		}
		return Response(code: code, body: reader)
	}
}

struct Response: Sendable {
	var code: ResultCode
	var body: WireReader
}
