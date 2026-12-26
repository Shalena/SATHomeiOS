#if DEBUG
import Foundation

// Shared by Wi-Fi commands, time commands and Settings: Result byte → error,
// client errors → call errors, decoding with "discard the whole response".

/// Thrown only when the call itself failed. A refusal reported inside an
/// informative body (Result 06 of a command) is an ordinary return value.
enum SATCallError: Error, Equatable {
    /// Results 01–05: nothing was executed.
    case notFound, denied, unsupported, bufferTooSmall, rejected
    /// The response was lost or discarded; the result is unknown.
    case outcomeUnknown
    /// The request did not reach the device; nothing was executed.
    case notSent(SATNotSentReason)
    /// Protocol refusal 83, 84 or 85: nothing was executed.
    case protocolRefused(UInt8)
    /// A Result the operation never returns here.
    case unexpectedResult(UInt8)

    /// A Result without an informative body.
    static func refusal(_ result: SATResult) -> SATCallError {
        switch result {
        case .notFound: .notFound
        case .denied: .denied
        case .unsupported: .unsupported
        case .bufferTooSmall: .bufferTooSmall
        case .rejected: .rejected
        case .unknownOperation, .responseTooLarge, .malformed: .protocolRefused(result.rawValue)
        case .ok, .failed, .morePages: .unexpectedResult(result.rawValue)
        }
    }

    init(_ error: SATClientError) {
        switch error {
        case let .notSent(reason): self = .notSent(reason)
        case .messageTooLong: self = .notSent(.noConnection)
        case .noResponse, .channelClosed, .corrupted, .assemblyFailed: self = .outcomeUnknown
        }
    }

    /// Code in HEX for texts, e.g. "05" or "85".
    var resultCode: String? {
        switch self {
        case .notFound: "01"
        case .denied: "02"
        case .unsupported: "03"
        case .bufferTooSmall: "04"
        case .rejected: "05"
        case let .protocolRefused(code), let .unexpectedResult(code): String(format: "%02X", code)
        case .outcomeUnknown, .notSent: nil
        }
    }
}

extension SATProtocolResponse {
    /// 00 and (when allowed) 06 return a reader of the body; any other Result
    /// throws `SATCallError`. Assumption: other results carry no body.
    func payload(allowsFailed: Bool = true) throws -> (failed: Bool, reader: SATByteReader) {
        switch result {
        case .ok:
            return (false, SATByteReader(body))
        case .failed where allowsFailed:
            return (true, SATByteReader(body))
        default:
            guard body.isEmpty else { throw SATDecodeError.trailingBytes }
            throw SATCallError.refusal(result)
        }
    }
}

/// Error points: Subsystem 3, Read, body `Group`, `Source`; response `Type`, `State`.
enum SATErrorCoding {
    static func readBody(group: UInt8, source: UInt8) -> Data { Data([group, source]) }

    static func point(_ response: SATProtocolResponse) throws -> (type: UInt8, state: UInt8) {
        var reader = try response.payload(allowsFailed: false).reader
        let point = (type: try reader.u8(), state: try reader.u8())
        try reader.finish()
        return point
    }

    /// `ErrorState` names from Error_API.md; unknown codes as a number.
    static func stateName(_ state: UInt8) -> String {
        let names = ["ok", "failed", "invalid_data", "write_failed", "timeout", "read_failed",
                     "apply_failed", "request_failed", "disconnected", "lost_ip",
                     "name_resolution_failed", "socket_failed", "unsynchronized", "rate_limited",
                     "access_denied", "access_restricted"]
        return Int(state) < names.count ? names[Int(state)] : "\(state)"
    }
}

/// Sends through a protocol client and turns client and decoding errors into
/// `SATCallError`. Never repeats a request.
@MainActor
struct SATProtocolCaller {
    let client: SATProtocolClient
    let log: SATProtocolLog?

    func request(subsystem: UInt8, operation: UInt8, body: Data, name: String, detail: String? = nil,
                 deadline: Duration = SATProtocolClient.Deadline.standard) async throws -> SATProtocolResponse {
        do {
            return try await client.request(subsystem: subsystem, operation: operation, body: body,
                                            name: name, detail: detail, deadline: deadline)
        } catch let error as SATClientError {
            throw SATCallError(error)
        }
    }

    /// A broken response is discarded whole: the result is unknown.
    func decode<T>(_ name: String, _ response: SATProtocolResponse,
                   _ decoder: (SATProtocolResponse) throws -> T) throws -> T {
        do {
            return try decoder(response)
        } catch let error as SATDecodeError {
            log?.add(.error, "\(name): відповідь відкинуто (\(error))")
            throw SATCallError.outcomeUnknown
        }
    }

    /// State of an Error point.
    func readErrorState(group: UInt8, source: UInt8, name: String) async throws -> UInt8 {
        let response = try await request(subsystem: SATSubsystem.error, operation: SATOperation.read,
                                         body: SATErrorCoding.readBody(group: group, source: source), name: name)
        return try decode(name, response, SATErrorCoding.point).state
    }
}
#endif
