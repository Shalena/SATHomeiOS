/// The state of one diagnostic point. Reading it successfully does not mean that the point
/// is `ok`: see ``state``.
public struct ErrorInfo: Hashable, Sendable {
	/// The ID is the source of the point in the firmware.
	public let address: ObjectAddress
	public let type: ErrorType
	public let state: ErrorState

	public var isActive: Bool { state != .ok }

	init(_ address: ObjectAddress, from reader: inout WireReader) throws {
		self.address = address
		type = try reader.read()
		state = try reader.read()
	}
}

/// One of several points read by one call: every point has its own result.
public struct ErrorRecord: Hashable, Sendable {
	public let address: ObjectAddress
	public let result: Result<ErrorInfo, AccessFailure>

	init(_ address: ObjectAddress, from reader: inout WireReader) throws {
		self.address = address
		result = try readResult(.errors, from: &reader) { try ErrorInfo(address, from: &$0) }
	}
}

/// The domain of a fault.
public struct ErrorType: WireEnum {
	public let rawValue: UInt8

	public init(rawValue: UInt8) {
		self.rawValue = rawValue
	}

	/// The firmware did not specify the domain.
	public static let unspecified = ErrorType(rawValue: 0)
	public static let initialization = ErrorType(rawValue: 1)
	public static let storage = ErrorType(rawValue: 2)
	public static let configuration = ErrorType(rawValue: 3)
	public static let connection = ErrorType(rawValue: 4)
	public static let operation = ErrorType(rawValue: 5)
}

public struct ErrorState: WireEnum {
	public let rawValue: UInt8

	public init(rawValue: UInt8) {
		self.rawValue = rawValue
	}

	public static let ok = ErrorState(rawValue: 0)
	public static let failed = ErrorState(rawValue: 1)
	public static let invalidData = ErrorState(rawValue: 2)
	public static let writeFailed = ErrorState(rawValue: 3)
	public static let timeout = ErrorState(rawValue: 4)
	public static let readFailed = ErrorState(rawValue: 5)
	public static let applyFailed = ErrorState(rawValue: 6)
	public static let requestFailed = ErrorState(rawValue: 7)
	public static let disconnected = ErrorState(rawValue: 8)
	public static let lostIP = ErrorState(rawValue: 9)
	public static let nameResolutionFailed = ErrorState(rawValue: 10)
	public static let socketFailed = ErrorState(rawValue: 11)
	public static let unsynchronized = ErrorState(rawValue: 12)
	public static let rateLimited = ErrorState(rawValue: 13)
	public static let accessDenied = ErrorState(rawValue: 14)
	public static let accessRestricted = ErrorState(rawValue: 15)
}

/// Diagnostic points of the device, inactive ones included. They have no descriptions: the
/// type of a point comes with its state.
public struct ErrorsClient: Sendable {
	let client: SATClient

	public func listGroups() async throws -> [SATGroup] {
		try await client.listGroups(.errors)
	}

	/// The points of a group in ascending order. An unknown group is an empty one.
	public func listIDs(_ group: SATGroup) async throws -> [UInt8] {
		try await client.listIDs(.errors, group)
	}

	public func read(_ address: ObjectAddress) async throws -> ErrorInfo {
		try await client.get(.errors, .read, address) { try ErrorInfo(address, from: &$0) }
	}

	/// Reads several points, maybe of different groups, in the order of `addresses`.
	public func readMany(_ addresses: [ObjectAddress]) async throws -> [ErrorRecord] {
		try await client.readMany(.errors, addresses, decode: ErrorRecord.init)
	}

	/// Reads all points of a group.
	public func readGroup(_ group: SATGroup) async throws -> [ErrorInfo] {
		try await client.readPages(.errors, .readGroup, group) { try ErrorInfo($0, from: &$1) }
	}
}

extension SATClient {
	public nonisolated var errors: ErrorsClient { ErrorsClient(client: self) }
}
