#if DEBUG
import Foundation

/// What the Bluetooth transport reports about the SAT channel of one device.
enum SATTransportEvent: Equatable {
    /// TX indications enabled; write limits of the connection.
    case channelReady(withResponse: Int, withoutResponse: Int)
    /// A protocol fragment was written to RX (header included).
    case fragmentWritten(Data, isLast: Bool)
    /// Result of a write: nil is success, otherwise the ATT code.
    case writeResponse(att: Int?)
    case fragmentReceived(Data)
    case messageReceived(Data)
    case assemblyFailed
    /// The last fragment of a protocol message was accepted by the device.
    case messageAccepted
    /// A protocol message was not completely written.
    case transferFailed(SATNotSentReason)
    case channelClosed
}

enum SATClientError: Error, Equatable {
    /// The request did not reach the device; the command was not executed.
    case notSent(SATNotSentReason)
    /// No response within the deadline; the result is unknown.
    case noResponse
    /// The channel closed after the last fragment was written; the result is unknown.
    case channelClosed
    /// The response was discarded; the result is unknown.
    case corrupted(SATDecodeError)
    /// The response could not be assembled; the result is unknown.
    case assemblyFailed
    case messageTooLong
}

/// One per device connection: a FIFO queue, one request at a time.
/// No automatic retries (only the transport repeats a fragment refused with ATT 0x80).
@MainActor
final class SATProtocolClient {
    enum Deadline {
        static let scan: Duration = .seconds(30)
        static let standard: Duration = .seconds(20)
        /// set_ip_config may wait for a running Wi-Fi connection attempt.
        static let ipConfig: Duration = .seconds(30)
    }

    private struct Pending {
        let subsystem: UInt8
        let operation: UInt8
        let body: Data
        let name: String
        let detail: String?
        let deadline: Duration
        let continuation: CheckedContinuation<SATProtocolResponse, Error>
        var request: SATProtocolRequest?
        var startedAt = Date()
        var lastFragmentWritten = false
        var accepted = false
    }

    /// Starts writing a whole message; false when there is no channel.
    private let send: (Data) -> Bool
    private let sleep: (Duration) async throws -> Void
    private let now: () -> Date
    private let log: SATProtocolLog?
    /// Called when `isBusy` changes; Bluetooth blocks other senders meanwhile.
    var onBusyChange: ((Bool) -> Void)?

    private var queue: [Pending] = []
    private var current: Pending?
    /// Grows by 1, after 65535 starts again at 1. Internal for tests.
    var nextRequestID: UInt16 = 1
    private var deadlineTask: Task<Void, Never>?
    private var deadlineToken = 0
    private var startScheduled = false
    private var wasBusy = false

    init(send: @escaping (Data) -> Bool,
         sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
         now: @escaping () -> Date = Date.init,
         log: SATProtocolLog? = nil) {
        self.send = send
        self.sleep = sleep
        self.now = now
        self.log = log
    }

    /// A request is being sent or waits for its response, or more are queued.
    var isBusy: Bool { current != nil || !queue.isEmpty }

    /// `detail` goes to the journal next to the request (e.g. SSID and password of add_profile).
    func request(subsystem: UInt8, operation: UInt8, body: Data = Data(), name: String,
                 detail: String? = nil, deadline: Duration = Deadline.standard) async throws -> SATProtocolResponse {
        try await withCheckedThrowingContinuation { continuation in
            queue.append(Pending(subsystem: subsystem, operation: operation, body: body, name: name,
                                 detail: detail, deadline: deadline, continuation: continuation))
            updateBusy()
            startNextIfIdle()
        }
    }

    func handle(_ event: SATTransportEvent) {
        switch event {
        case let .fragmentWritten(_, isLast):
            if isLast { current?.lastFragmentWritten = true }
        case .messageAccepted:
            guard current != nil, current?.accepted == false else { return }
            current?.accepted = true
            armDeadline()
        case let .transferFailed(reason):
            guard let current, !current.accepted else { return }
            finish(.failure(SATClientError.notSent(reason)))
        case let .messageReceived(message):
            receive(message)
        case .assemblyFailed:
            if current != nil { finish(.failure(SATClientError.assemblyFailed)) }
        case .channelClosed:
            closeChannel()
        case .channelReady, .writeResponse, .fragmentReceived:
            break
        }
    }

    // MARK: - Queue

    private func startNextIfIdle() {
        guard current == nil, !queue.isEmpty else { return }
        var next = queue.removeFirst()
        let requestID = nextRequestID
        nextRequestID = requestID == UInt16.max ? 1 : requestID + 1
        let request = SATProtocolRequest(requestID: requestID, subsystem: next.subsystem,
                                         operation: next.operation, body: next.body)
        next.request = request
        next.startedAt = now()
        current = next
        log?.add(.request, "\(next.name) · RequestID \(requestID)", detail: next.detail, hex: request.encoded)
        guard request.isValidLength else {
            finish(.failure(SATClientError.messageTooLong))
            return
        }
        if !send(request.encoded) {
            finish(.failure(SATClientError.notSent(.noConnection)))
        }
    }

    /// The next request starts after the current call stack unwinds, so the
    /// transport can finish its own reaction (for example closing the channel).
    private func scheduleNext() {
        guard !startScheduled else { return }
        startScheduled = true
        Task { [weak self] in
            guard let self else { return }
            self.startScheduled = false
            self.startNextIfIdle()
        }
    }

    private func receive(_ message: Data) {
        guard let header = SATProtocolHeader(message) else {
            if current != nil {
                finish(.failure(SATClientError.corrupted(.tooShort)))
            } else {
                log?.add(.foreign, "Повідомлення без заголовка", hex: message)
            }
            return
        }
        guard let current, let request = current.request, header.requestID == request.requestID else {
            // Someone else's or a late response: journal only, the current request goes on.
            let expected = self.current?.request.map { ", очікувався \($0.requestID)" } ?? ""
            log?.add(.foreign, "RequestID \(header.requestID)\(expected)", hex: message)
            return
        }
        do {
            let response = try SATProtocolResponse.decode(message, for: request)
            log?.add(.response, "\(current.name) · RequestID \(request.requestID) · \(response.result.name) · \(elapsed(current))",
                     hex: message)
            finish(.success(response), logged: true)
        } catch let error as SATDecodeError {
            log?.add(.error, "\(current.name) · RequestID \(request.requestID): відповідь відкинуто (\(error))",
                     hex: message)
            finish(.failure(SATClientError.corrupted(error)), logged: true)
        } catch {
            finish(.failure(SATClientError.assemblyFailed))
        }
    }

    private func armDeadline() {
        guard let current else { return }
        deadlineToken += 1
        let token = deadlineToken
        let deadline = current.deadline
        let sleep = self.sleep
        deadlineTask?.cancel()
        deadlineTask = Task { [weak self] in
            do { try await sleep(deadline) } catch { return }
            guard let self, self.deadlineToken == token, self.current != nil else { return }
            self.finish(.failure(SATClientError.noResponse))
        }
    }

    private func finish(_ result: Result<SATProtocolResponse, Error>, logged: Bool = false) {
        guard let finished = current else { return }
        deadlineTask?.cancel()
        deadlineTask = nil
        deadlineToken += 1
        current = nil
        if !logged, case let .failure(error) = result {
            let id = finished.request.map { "RequestID \($0.requestID)" } ?? "—"
            log?.add(.error, "\(finished.name) · \(id): \(Self.text(error)) · \(elapsed(finished))")
        }
        updateBusy()
        finished.continuation.resume(with: result)
        scheduleNext()
    }

    private func closeChannel() {
        let waiting = queue
        queue.removeAll()
        if let current {
            // Before the last fragment the device could not have executed the command.
            finish(.failure(current.lastFragmentWritten ? SATClientError.channelClosed
                                                         : SATClientError.notSent(.noConnection)))
        }
        for pending in waiting {
            log?.add(.error, "\(pending.name): не надіслано, канал закрито")
            pending.continuation.resume(throwing: SATClientError.notSent(.noConnection))
        }
        updateBusy()
    }

    private func updateBusy() {
        guard wasBusy != isBusy else { return }
        wasBusy = isBusy
        onBusyChange?(isBusy)
    }

    private func elapsed(_ pending: Pending) -> String {
        "\(Int((now().timeIntervalSince(pending.startedAt) * 1000).rounded())) мс"
    }

    static func text(_ error: Error) -> String {
        switch error as? SATClientError {
        case let .notSent(reason): "не надіслано: \(SATProtocolLog.text(reason))"
        case .noResponse: "немає відповіді в строк, результат невідомий"
        case .channelClosed: "канал закрито після надсилання, результат невідомий"
        case let .corrupted(decode): "зіпсована відповідь (\(decode)), результат невідомий"
        case .assemblyFailed: "помилка збирання відповіді, результат невідомий"
        case .messageTooLong: "повідомлення довше за 1024 Б"
        case nil: "\(error)"
        }
    }
}
#endif
