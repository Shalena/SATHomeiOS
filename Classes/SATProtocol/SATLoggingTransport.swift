#if DEBUG
import Foundation
import SATBluetooth
import SATProtocol

/// DEBUG journal around the transport of a `SATClient`: every whole message in both
/// directions, send errors, opening and closing of the channel. It is the only reader of
/// the `BLETransport` messages and passes them on in its own stream, which ends with the
/// same error. Fragments, ATT codes and write limits are not available from the library.
@MainActor
final class SATLoggingTransport: MessageTransport {
    nonisolated let messages: AsyncThrowingStream<[UInt8], any Error>

    private let transport: BLETransport
    private let log: SATProtocolLog
    private var reader: Task<Void, Never>?

    init(_ transport: BLETransport, log: SATProtocolLog) {
        self.transport = transport
        self.log = log
        let (stream, output) = AsyncThrowingStream<[UInt8], any Error>.makeStream()
        messages = stream
        log.add(.connection, "Канал відкрито")
        reader = Task { [log, source = transport.messages] in
            do {
                for try await message in source {
                    log.add(.response, "Отримано повідомлення, \(message.count) Б", hex: Data(message))
                    output.yield(message)
                }
                log.add(.connection, "Канал закрито")
                output.finish()
            } catch {
                log.add(.connection, "Канал закрито: \(error)")
                output.finish(throwing: error)
            }
        }
        output.onTermination = { [weak self] _ in
            Task { @MainActor in self?.reader?.cancel() }
        }
    }

    func send(_ message: [UInt8]) async throws {
        log.add(.request, "Надіслано повідомлення, \(message.count) Б", hex: Data(message))
        do {
            try await transport.send(message)
        } catch {
            log.add(.error, "Не надіслано: \(error)")
            throw error
        }
    }
}
#endif
