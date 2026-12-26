import Foundation
import Observation
import SATBluetooth
import SATProtocol

struct ExchangeMessage: Identifiable {
    enum Direction { case outgoing, incoming }
    enum Delivery { case sending, acknowledged, failed, unknown }
    let id = UUID()
    let data: Data
    let direction: Direction
    let date = Date()
    var delivery: Delivery

    var value: String {
        String(data: data, encoding: .utf8)
            ?? data.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

enum SATReplyPhase {
    case idle, waiting, received, noResponse, unknown
}

/// «Обмін даними» history of one device: the last 50 messages and the reply state.
/// `SATDeviceSessions` keeps it, so it survives reconnections.
@MainActor
@Observable
final class SATExchangeHistory {
    static let capacity = 50

    private(set) var messages: [ExchangeMessage] = []
    fileprivate(set) var replyPhase: SATReplyPhase = .idle

    fileprivate func append(_ message: ExchangeMessage) {
        messages = Array((messages + [message]).suffix(Self.capacity))
    }

    fileprivate func update(_ messageID: UUID, to delivery: ExchangeMessage.Delivery) {
        guard let index = messages.firstIndex(where: { $0.id == messageID }) else { return }
        messages[index].delivery = delivery
    }

    /// A message from the device came after this outgoing one.
    fileprivate func hasReply(after messageID: UUID) -> Bool {
        guard let index = messages.firstIndex(where: { $0.id == messageID }) else { return false }
        return messages.dropFirst(index + 1).contains { $0.direction == .incoming }
    }
}

/// The raw owner of one connection: the only reader of `messages` and the only sender.
/// It never repeats a message by itself.
@MainActor
@Observable
final class SATRawTerminal {
    enum Event {
        case message(ExchangeMessage)
        case delivery(UUID, ExchangeMessage.Delivery)
    }

    static let replyWait: Duration = .seconds(10)

    let deviceID: UUID
    let history: SATExchangeHistory
    /// The message being sent now.
    private(set) var activeMessageID: UUID?
    var isSending: Bool { activeMessageID != nil }
    private(set) var isOpen = true
    /// The line under the connection card of «Обмін даними».
    private(set) var status: LocalizedStringResource? = "Ready to receive messages."

    /// DEBUG console: outgoing and incoming messages and delivery results.
    @ObservationIgnored var onEvent: ((Event) -> Void)?

    @ObservationIgnored private let transport: any MessageTransport
    @ObservationIgnored private var reader: Task<Void, Never>?
    @ObservationIgnored private var replyTimer: Task<Void, Never>?

    init(deviceID: UUID, transport: any MessageTransport, history: SATExchangeHistory) {
        self.deviceID = deviceID
        self.transport = transport
        self.history = history
        reader = Task { [weak self, messages = transport.messages] in
            do {
                for try await message in messages {
                    self?.received(Data(message))
                }
            } catch {}
            self?.channelEnded()
        }
    }

    var canSend: Bool { isOpen && !isSending }

    /// Sends one whole message. `nil` if it was not started: the channel is closed,
    /// another message is being sent or the size is not 1…1024 bytes.
    @discardableResult
    func send(_ data: Data) -> UUID? {
        guard canSend, (1...BLETransport.maxMessageSize).contains(data.count) else { return nil }
        replyTimer?.cancel()
        history.replyPhase = .idle
        let message = ExchangeMessage(data: data, direction: .outgoing, delivery: .sending)
        history.append(message)
        onEvent?(.message(message))
        activeMessageID = message.id
        status = "Sending…"
        Task { [weak self, transport] in
            let outcome: ExchangeMessage.Delivery
            do {
                try await transport.send(Array(data))
                outcome = .acknowledged
            } catch BLEError.deviceBusy {
                outcome = .failed // Not delivered; the connection stays.
            } catch {
                outcome = .unknown
            }
            self?.finishSending(message.id, outcome)
        }
        return message.id
    }

    /// The owner ends the connection; a reply that was awaited stays unknown.
    func close() {
        guard isOpen else { return }
        isOpen = false
        reader?.cancel()
        replyTimer?.cancel()
        if history.replyPhase == .waiting { history.replyPhase = .unknown }
    }

    private func finishSending(_ messageID: UUID, _ outcome: ExchangeMessage.Delivery) {
        activeMessageID = nil
        status = switch outcome {
        case .acknowledged: "All fragments received. This does not confirm a device response."
        case .failed: "The device is busy. Message not retried."
        case .unknown, .sending: "Delivery could not be confirmed. Message not retried."
        }
        history.update(messageID, to: outcome)
        onEvent?(.delivery(messageID, outcome))
        switch outcome {
        case .acknowledged:
            // A reply may come before `send` returns.
            if history.hasReply(after: messageID) {
                history.replyPhase = .received
            } else {
                history.replyPhase = .waiting
                replyTimer = Task { [weak self] in
                    do { try await Task.sleep(for: Self.replyWait) } catch { return }
                    if self?.history.replyPhase == .waiting { self?.history.replyPhase = .noResponse }
                }
            }
        case .failed:
            history.replyPhase = .idle
        case .unknown, .sending:
            history.replyPhase = .unknown
        }
    }

    private func received(_ data: Data) {
        guard isOpen else { return }
        let message = ExchangeMessage(data: data, direction: .incoming, delivery: .acknowledged)
        history.append(message)
        onEvent?(.message(message))
        replyTimer?.cancel()
        history.replyPhase = .received
    }

    private func channelEnded() {
        guard isOpen else { return }
        isOpen = false
        replyTimer?.cancel()
        if history.replyPhase == .waiting { history.replyPhase = .unknown }
    }
}
