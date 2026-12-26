import Foundation
import SATProtocol

/// The message channel of one BLE connection, made by ``BLECentral/connect(_:timeout:)``.
///
/// It belongs to one user: either a ``SATClient`` or a diagnostic tool that sends and reads
/// raw messages. It is over together with its connection; a new connection has a new object.
@MainActor
public final class BLETransport: MessageTransport {
	public nonisolated static let maxMessageSize = 1024

	/// The identifier of the device on this phone.
	public nonisolated let deviceID: UUID

	/// Whole messages from the device. The stream ends with the connection: without an error
	/// after ``disconnect()``, otherwise with a ``BLEError``.
	public nonisolated let messages: AsyncThrowingStream<[UInt8], any Error>

	/// `false` after the end of the connection, for ever.
	public private(set) var isOpen = true

	/// Fragments from the device that did not fit together. Their messages are lost. Not 0
	/// means a mistake in the transport of the device or of the phone.
	public private(set) var invalidFragments = 0

	/// In seconds.
	struct Timing {
		var busyPause = 0.075	// Before every repetition of a fragment except the first.
		var busyLimit = 20.0
		var writeLimit = 15.0
	}

	enum WriteResult {
		case accepted
		/// ATT error 0x80: the fragment was not accepted, so repeating it is safe.
		case busy
		case failed(any Error)
	}

	private let input: AsyncThrowingStream<[UInt8], any Error>.Continuation
	private let timing: Timing
	private let valueSize: @MainActor () -> Int
	private let write: @MainActor ([UInt8]) -> Void
	private var onClose: (@MainActor (BLETransport, (any Error)?) -> Void)?

	private var assembly = Assembly()
	private var isSending = false
	/// Waits for the result of the fragment being written.
	private var writing: CheckedContinuation<WriteResult, Never>?
	/// Why the connection has ended.
	private(set) var closeError: any Error = BLEError.connectionLost(nil)

	/// - Parameters:
	///   - valueSize: The largest value of a characteristic for one ordinary write now.
	///   - write: Starts to write a value. Its result comes to ``didWrite(_:)``.
	///   - onClose: Called once at the end; ends the connection if it still exists.
	init(
		deviceID: UUID, timing: Timing, valueSize: @escaping @MainActor () -> Int, write: @escaping @MainActor ([UInt8]) -> Void,
		onClose: @escaping @MainActor (BLETransport, (any Error)?) -> Void
	) {
		self.deviceID = deviceID
		self.timing = timing
		self.valueSize = valueSize
		self.write = write
		self.onClose = onClose
		(messages, input) = AsyncThrowingStream.makeStream()
	}

	/// Sends one message and returns when the device has accepted all of it. This is not yet
	/// the answer of the device.
	///
	/// A cancelled call writes nothing more. It returns after the result of the fragment being
	/// written, so the next message cannot mix with it; if that fragment was the last one, the
	/// message has been delivered and there is no error.
	public func send(_ message: [UInt8]) async throws {
		guard (1 ... Self.maxMessageSize).contains(message.count) else { throw BLEError.invalidSize(message.count) }
		guard !isSending else { throw BLEError.sendInProgress }

		isSending = true
		defer { isSending = false }

		var offset = 0
		while offset < message.count {
			// The phone may agree a larger size with the device during the connection.
			let fragment = Fragment.make(message, from: offset, valueSize: valueSize())
			try await deliver(fragment)
			offset += fragment.count - Fragment.headerSize
		}
	}

	/// Ends the connection. A message being sent fails, ``messages`` ends without an error.
	public func disconnect() {
		close(nil)
	}

	// ---- Sending ----

	/// Repeats the fragment while the device is busy. The first time at once: usually the device
	/// only had no time to free its buffer after the reply before.
	private func deliver(_ fragment: [UInt8]) async throws {
		var busyUntil: UInt64?
		while true {
			try Task.checkCancellation()	// Nothing can come between this and the writing.
			guard isOpen else { throw closeError }

			switch await result(of: fragment) {
			case .accepted: return
			case .failed(let error): throw error
			case .busy:
				let now = DispatchTime.now().uptimeNanoseconds
				let until = busyUntil ?? now + UInt64(timing.busyLimit * 1e9)
				guard now < until else { throw BLEError.deviceBusy }

				if busyUntil != nil { try await Task.sleep(nanoseconds: UInt64(timing.busyPause * 1e9)) }
				busyUntil = until
			}
		}
	}

	/// Writes the fragment and waits for the report of the phone, also if the task is cancelled.
	private func result(of fragment: [UInt8]) async -> WriteResult {
		let timer = Task { [weak self, limit = timing.writeLimit] in
			try? await Task.sleep(nanoseconds: UInt64(limit * 1e9))
			if !Task.isCancelled, self?.writing != nil { self?.close(BLEError.writeTimeout) }
		}
		defer { timer.cancel() }

		return await withCheckedContinuation {
			writing = $0
			write(fragment)
		}
	}

	/// The result of the last `write`.
	func didWrite(_ result: WriteResult) {
		if case .failed(let error) = result { close(BLEError.writeFailed(error)) } else { report(result) }
	}

	private func report(_ result: WriteResult) {
		let writing = writing
		self.writing = nil
		writing?.resume(returning: result)
	}

	// ---- Receiving and the end ----

	func didReceive(_ fragment: [UInt8]) {
		guard isOpen else { return }

		switch assembly.accept(fragment) {
		case .partial: break
		case .message(let message): input.yield(message)
		case .invalid: invalidFragments += 1
		}
	}

	func close(_ error: (any Error)?) {
		guard isOpen else { return }

		isOpen = false
		if let error { closeError = error }
		report(.failed(closeError))
		input.finish(throwing: error)
		let onClose = onClose
		self.onClose = nil
		onClose?(self, error)
	}
}
