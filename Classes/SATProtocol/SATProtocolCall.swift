#if DEBUG
import Foundation
import SATBluetooth
import SATProtocol

// Types of the DEBUG Wi-Fi and time screens, without any byte coding: requests,
// responses and errors come from SATProtocol (SATClient, SATCatalog).

enum SATNotSentReason: Equatable {
    /// The device did not accept the request for 20 s.
    case busy
    case noConnection
}

/// Thrown only when the call itself failed. A refusal reported inside an
/// informative body (`CommandResult.failed`) is an ordinary return value.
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

    /// The table of iteration 30: `SATError` → `SATCallError`.
    init(_ error: any Error) {
        if let error = error as? SATCallError {
            self = error
            return
        }
        switch error as? SATError {
        case let .access(failure)?:
            switch failure.result {
            case .notFound: self = .notFound
            case .denied: self = .denied
            case .unsupported: self = .unsupported
            case .bufferTooSmall: self = .bufferTooSmall
            case .rejected: self = .rejected
            case .ok, .failed: self = .unexpectedResult(failure.result.rawValue)
            }
        case let .refused(refusal)?:
            self = .protocolRefused(refusal.rawValue)
        case let .sendFailed(reason)? where (reason as? BLEError).map(Self.isBusy) == true:
            self = .notSent(.busy)
        case .notConnected?, .invalidRequest?:
            self = .notSent(.noConnection)
        default:
            // timeout, connectionLost, invalidResponse, other sendFailed, cancellation.
            self = .outcomeUnknown
        }
    }

    private static func isBusy(_ error: BLEError) -> Bool {
        if case .deviceBusy = error { return true }
        return false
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

/// `ErrorState` names from Error_API.md; unknown codes as a number.
enum SATErrorStateName {
    static func name(_ state: UInt8) -> String {
        let names = ["ok", "failed", "invalid_data", "write_failed", "timeout", "read_failed",
                     "apply_failed", "request_failed", "disconnected", "lost_ip",
                     "name_resolution_failed", "socket_failed", "unsynchronized", "rate_limited",
                     "access_denied", "access_restricted"]
        return Int(state) < names.count ? names[Int(state)] : "\(state)"
    }
}

/// `DataType` codes from Common_Types.md, for the screens.
typealias SATDataType = DataType

/// A Settings value of the time screen. Types the screen does not edit keep the library value.
enum SATSettingValue: Equatable {
    case u8(UInt8)
    case u32(UInt32)
    /// Bytes without the terminating NUL.
    case string(Data)
    case other(SATValue)

    /// Strings of Settings: up to 254 bytes with NUL (the largest capacity in the catalog).
    static let maxStringLength = 253

    init(_ value: SATValue) {
        switch value {
        case let .uint8(number): self = .u8(number)
        case let .uint32(number): self = .u32(number)
        case let .string(text): self = .string(Data(text.bytes))
        default: self = .other(value)
        }
    }

    /// `nil` for a string with a zero byte; such a value is never sent.
    var satValue: SATValue? {
        switch self {
        case let .u8(number): .uint8(number)
        case let .u32(number): .uint32(number)
        case let .string(bytes): (try? WireString(bytes: Array(bytes))).map(SATValue.string)
        case let .other(value): value
        }
    }

    var type: SATDataType {
        switch self {
        case .u8: .uint8
        case .u32: .uint32
        case .string: .string
        case let .other(value): value.dataType
        }
    }

    var text: String {
        switch self {
        case let .u8(value): "\(value)"
        case let .u32(value): "\(value)"
        case let .string(bytes): bytes.isEmpty ? "порожній рядок" : "«\(WiFiText.ssid(bytes))»"
        case let .other(value): "тип \(value.dataType.rawValue): \(value)"
        }
    }
}

/// Time limits and format of the screens (Time_API.md). Time is a Unix timestamp:
/// whole seconds UTC; no time zone in the device.
enum SATTimeFormat {
    /// 1970-01-01 … 2199-12-31 23:59:59.
    static let range = DeviceClockService.timestampRange
    static let dateRange = DeviceClockService.dateRange

    static func text(_ seconds: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(seconds))) + " UTC"
    }
}

enum SATHex {
    static func string(_ data: Data) -> String {
        data.map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    /// "1A 00 10" → bytes; nil on any invalid pair.
    static func data(_ text: String) -> Data? {
        let parts = text.split(whereSeparator: \.isWhitespace)
        var result = Data()
        for part in parts {
            guard part.count == 2, let byte = UInt8(part, radix: 16) else { return nil }
            result.append(byte)
        }
        return result
    }
}

/// One typed call through the `SATClient` of the current control session. The client is
/// taken for every call, so a reconnection brings a new one. Names and details go to the
/// journal; errors become `SATCallError`. Never repeats a request.
@MainActor
struct SATProtocolCaller {
    enum Timeout {
        static let standard: Double = 30
        /// `scan` and `setIPConfig`: the library deadline includes sending.
        static let long: Double = 40
    }

    let client: @MainActor () -> SATClient?
    let log: SATProtocolLog?

    func call<T>(_ name: String, detail: String? = nil,
                 _ body: (SATClient) async throws -> T) async throws -> T {
        guard let client = client() else {
            log?.add(.error, "\(name): немає з'єднання, не надіслано")
            throw SATCallError.notSent(.noConnection)
        }
        log?.add(.request, name, detail: detail)
        do {
            let value = try await body(client)
            log?.add(.response, name)
            return value
        } catch {
            let callError = SATCallError(error)
            log?.add(.error, "\(name): \(callError)", detail: "\(error)")
            throw callError
        }
    }

    /// The state of an Error point.
    func readErrorState(_ address: ObjectAddress, name: String) async throws -> UInt8 {
        try await call(name) { try await $0.errors.read(address).state.rawValue }
    }

    /// A response that breaks the contract of the screen is discarded whole.
    func discard(_ name: String, _ reason: String) -> SATCallError {
        log?.add(.error, "\(name): відповідь відкинуто (\(reason))")
        return .outcomeUnknown
    }
}
#endif
