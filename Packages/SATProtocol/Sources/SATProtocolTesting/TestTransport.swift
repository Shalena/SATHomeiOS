import SATProtocol

/// A device in memory, for unit tests and previews of an application without Bluetooth.
///
/// The handler gets every request message and returns the answer, or `nil` for silence. It may
/// wait, and it may throw as a transport that cannot deliver the message.
public final class TestTransport: MessageTransport {
	public let messages: AsyncThrowingStream<[UInt8], any Error>
	private let input: AsyncThrowingStream<[UInt8], any Error>.Continuation
	private let handler: @Sendable ([UInt8]) async throws -> [UInt8]?

	public init(_ handler: @escaping @Sendable ([UInt8]) async throws -> [UInt8]?) {
		self.handler = handler
		(messages, input) = AsyncThrowingStream.makeStream()
	}

	public func send(_ message: [UInt8]) async throws {
		if let answer = try await handler(message) { deliver(answer) }
	}

	/// A message from the device at any time, for example a late one.
	public func deliver(_ message: [UInt8]) {
		input.yield(message)
	}

	/// The end of the connection.
	public func disconnect(_ error: (any Error)? = nil) {
		input.finish(throwing: error)
	}
}
