/// Carries whole messages of the application protocol over one connection.
///
/// An object lives as long as its connection: a new connection needs a new transport and a
/// new ``SATClient``, because requests of the old one are void. Splitting a message into
/// fragments, joining them, and the largest message of a channel belong to the transport.
public protocol MessageTransport: Sendable {
	/// Delivers one message, and returns when the device has accepted all of it.
	///
	/// ``SATClient`` never starts a second `send` before the first one has returned. It cancels
	/// the task of a `send` whose request has timed out: stop then, or finish soon.
	func send(_ message: [UInt8]) async throws

	/// The messages from the device. Finish the stream when the connection is lost, with an
	/// error if there is one. It is read once, by one client.
	var messages: AsyncThrowingStream<[UInt8], any Error> { get }
}
