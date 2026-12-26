/// The result of an operation with one object, `AccessResult` of the firmware.
public enum AccessResult: UInt8, Sendable {
	case ok = 0
	/// There is no such object.
	case notFound = 1
	/// The client has no right for this operation.
	case denied = 2
	/// The object has no general representation.
	case unsupported = 3
	/// The value does not fit into a message of this channel.
	case bufferTooSmall = 4
	/// The owner of the object has refused the value.
	case rejected = 5
	/// The owner of the command was called and has failed.
	case failed = 6
}

/// The device understood the message and refused the operation with this object.
public struct AccessFailure: Error, Hashable, Sendable {
	/// Never `ok`.
	public let result: AccessResult
	/// The size of the value in bytes, only for `bufferTooSmall`.
	public let requiredSize: Int?

	init(_ result: AccessResult, requiredSize: Int? = nil) {
		self.result = result
		self.requiredSize = requiredSize
	}
}

/// The device refused the message as a whole. Nothing was written and no command was called.
public enum ProtocolRefusal: UInt8, Sendable {
	/// The operation is unknown to the device, or a size exceeds 65535 bytes.
	case unsupported = 0x83
	/// The answer does not fit into a message of this channel: ask for less at once.
	case bufferTooSmall = 0x84
	/// The form of the message is wrong, for example because a value has another type.
	case malformed = 0x85
}

/// Why an operation gave no result. A cancelled task gets `CancellationError` instead: its
/// request may have been sent, as after ``timeout``.
public enum SATError: Error, Sendable {
	/// The refusal of the owner or of its access rights.
	case access(AccessFailure)
	/// The refusal of the protocol.
	case refused(ProtocolRefusal)

	/// The request could not be formed. Nothing was sent. The reason is a ``WireError`` or an
	/// error of the application's own ``WireCodable``.
	case invalidRequest(any Error)
	/// The answer breaks the specification or does not match the request. The reason is as above.
	case invalidResponse(any Error)

	/// No answer in time. A late one will be ignored.
	case timeout
	/// The transport could not deliver the request.
	case sendFailed(any Error)
	/// The connection ended before the answer.
	case connectionLost((any Error)?)
	/// The connection had already ended. Nothing was sent.
	case notConnected

	/// The request may have been executed although there is no valid answer. After a write or
	/// a command read the state of the device; never repeat the request blindly.
	public var isOutcomeUnknown: Bool {
		switch self {
		case .timeout, .sendFailed, .connectionLost, .invalidResponse: return true
		case .access, .refused, .invalidRequest, .notConnected: return false
		}
	}
}
