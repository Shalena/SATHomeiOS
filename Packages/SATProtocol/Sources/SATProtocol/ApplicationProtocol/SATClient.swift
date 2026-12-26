/// The client side of the SAT application protocol over one connection.
///
/// Operations are in ``settings``, ``parameters``, ``errors`` and ``commands``. They may be
/// called from any task; the client sends one request at a time, in the order of the calls,
/// and never repeats a request by itself.
///
/// One client owns the messages of one connection until the connection ends, also after a
/// timeout. A second client on the same connection could take a late answer to the first one
/// for its own.
public actor SATClient {
	struct Pending {
		let id: UInt16
		let continuation: CheckedContinuation<[UInt8], any Error>
		let timer: Task<Void, Never>
		/// The transport has the request. Nothing can be its answer before that.
		var isSent = false
	}

	private let transport: any MessageTransport
	private let timeout: Double

	private var nextID: UInt16
	private(set) var pending: Pending?
	private var sending: Task<Void, Never>?
	private var receiving: Task<Void, Never>?
	private var isClosed = false

	private var isBusy = false
	private(set) var queue: [(ticket: UInt64, continuation: CheckedContinuation<Void, any Error>)] = []
	private var nextTicket: UInt64 = 0

	/// - Parameter timeout: How long to wait for an answer, in seconds. One task of the device
	///   serves all its clients, so any answer may wait for a long command of another client.
	public init(transport: any MessageTransport, timeout: Double = 30) {
		// The first number is random only to make a message from outside of this connection
		// less likely to match. It does not replace the rule of one client.
		self.init(transport: transport, timeout: timeout, firstRequestID: .random(in: .min ... .max))
	}

	init(transport: any MessageTransport, timeout: Double, firstRequestID: UInt16) {
		self.transport = transport
		self.timeout = timeout
		nextID = firstRequestID
	}

	deinit {
		receiving?.cancel()
	}

	/// Sends a request and waits for its answer.
	func exchange(_ request: Request, timeout: Double? = nil) async throws -> Response {
		try await acquire()
		defer { release() }

		startReceiving()
		try Task.checkCancellation()
		if isClosed { throw SATError.notConnected }

		// The numbers come round after 65536 requests: an answer cannot be that late.
		let id = nextID
		nextID &+= 1

		let message: [UInt8]
		do { message = try request.message(id: id) } catch { throw SATError.invalidRequest(error) }

		let answer = try await answer(to: message, id: id, timeout: timeout ?? self.timeout)
		return try decoding { try request.response(from: answer) }
	}

	private func answer(to message: [UInt8], id: UInt16, timeout: Double) async throws -> [UInt8] {
		let sending = send(message, id: id)
		self.sending = sending
		return try await withTaskCancellationHandler {
			try await withCheckedThrowingContinuation { continuation in
				let timer = Task { [weak self] in
					let nanoseconds = UInt64((timeout > 0 ? min(timeout, 1e9) : 0) * 1e9)	// Also for .infinity and .nan
					guard (try? await Task.sleep(nanoseconds: nanoseconds)) != nil else { return }

					await self?.finish(id, .failure(SATError.timeout))
				}
				pending = Pending(id: id, continuation: continuation, timer: timer)
			}
		} onCancel: {
			sending.cancel()	// At once, so that the transport starts nothing more.
			Task { await self.finish(id, .failure(CancellationError())) }
		}
	}

	/// The answer may arrive before `transport.send` returns, so sending has its own task.
	private func send(_ message: [UInt8], id: UInt16) -> Task<Void, Never> {
		Task { [weak self, transport, previous = sending] in
			await previous?.value	// A cancelled one may still be stopping.
			guard await self?.beginSending(id) == true else { return }

			do { try await transport.send(message) }
			catch { await self?.finish(id, .failure(Task.isCancelled ? CancellationError() : SATError.sendFailed(error))) }
		}
	}

	/// `false` if the request has ended while the previous message was still being sent.
	private func beginSending(_ id: UInt16) -> Bool {
		guard pending?.id == id else { return false }

		pending?.isSent = true
		return true
	}

	/// Ends the request with this number. A late event of an earlier request changes nothing.
	private func finish(_ id: UInt16, _ result: Result<[UInt8], any Error>) {
		guard let request = pending, request.id == id else { return }

		pending = nil
		request.timer.cancel()
		if case .failure = result { sending?.cancel() }
		request.continuation.resume(with: result)
	}

	// ---- Messages from the device ----

	private func startReceiving() {
		guard receiving == nil else { return }

		receiving = Task { [weak self, messages = transport.messages] in
			do {
				for try await message in messages { await self?.receive(message) }
				await self?.close(nil)
			} catch {
				await self?.close(error)
			}
		}
	}

	/// A message with another RequestID is the late answer to a request given up before. One
	/// with the number of a request not sent yet is not an answer either.
	private func receive(_ message: [UInt8]) {
		var reader = WireReader(message)
		guard let header = try? reader.read(Header.self), pending?.isSent == true else { return }

		finish(header.requestID, .success(message))
	}

	private func close(_ error: (any Error)?) {
		isClosed = true
		if let id = pending?.id { finish(id, .failure(SATError.connectionLost(error))) }
	}

	// ---- One request at a time ----

	/// Returns when it is the turn of the caller, who must then call `release`. A cancelled
	/// caller leaves the queue at once.
	private func acquire() async throws {
		try Task.checkCancellation()
		guard isBusy else { isBusy = true; return }

		let ticket = nextTicket
		nextTicket += 1
		try await withTaskCancellationHandler {
			try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
				if Task.isCancelled { continuation.resume(throwing: CancellationError()) }
				else { queue.append((ticket: ticket, continuation: continuation)) }
			}
		} onCancel: {
			Task { await self.leaveQueue(ticket) }
		}
	}

	/// Changes nothing if the turn has already come: `exchange` checks the cancellation itself.
	private func leaveQueue(_ ticket: UInt64) {
		guard let index = queue.firstIndex(where: { $0.ticket == ticket }) else { return }

		queue.remove(at: index).continuation.resume(throwing: CancellationError())
	}

	/// The next caller gets the turn directly, so `isBusy` stays `true`.
	private func release() {
		if queue.isEmpty { isBusy = false } else { queue.removeFirst().continuation.resume() }
	}
}
