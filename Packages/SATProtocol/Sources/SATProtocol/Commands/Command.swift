/// The request of a command without a request, and the response of one without a response.
public struct NoData: WireStructure, Hashable {
	public init() {}
	public static var wireFields: [WireField<NoData>] { [] }
}

/// A command of the device: its address and the types of its data. This description is all
/// that a new command needs.
///
///	static let connect = Command<UInt8, Int32>(.wifi, 3)
///	static let disconnect = Command<NoData, NoData>(.wifi, 4)
public struct Command<Request: WireCodable, Response: WireCodable>: Hashable, Sendable {
	public let address: ObjectAddress

	public init(_ group: SATGroup, _ id: UInt8) {
		address = ObjectAddress(group, id)
	}
}

/// The device has executed the command. Its owner reports success or failure, and the
/// response comes in both cases.
public enum CommandResult<Response> {
	case ok(Response)
	case failed(Response)

	public var response: Response {
		switch self {
		case .ok(let response), .failed(let response): return response
		}
	}

	public var isOK: Bool {
		if case .ok = self { return true }
		return false
	}
}

extension CommandResult: Equatable where Response: Equatable {}
extension CommandResult: Sendable where Response: Sendable {}

/// The metadata of a command. The types of its data are known only from its description in
/// the application.
public struct CommandInfo: Hashable, Sendable {
	public let hasRequest: Bool
	public let hasResponse: Bool

	init(from reader: inout WireReader) throws {
		let flags = try reader.read(UInt8.self)
		guard flags & 0xFC == 0 else { throw WireError.invalidField("Flags") }

		hasRequest = flags & 1 != 0
		hasResponse = flags & 2 != 0
	}
}
