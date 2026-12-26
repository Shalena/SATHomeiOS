#if DEBUG
import Foundation

// SAT application protocol messages (Sandbox/SAT_Mobile_Integration/Application_Protocol.md).
// Foundation only, so the encoding is testable without Bluetooth.
// Header: Length u16, RequestID u16, Subsystem u8, Operation u8; little-endian.

enum SATSubsystem {
    static let settings: UInt8 = 1
    static let parameters: UInt8 = 2
    static let error: UInt8 = 3
    static let commands: UInt8 = 4
}

enum SATOperation {
    static let listGroups: UInt8 = 0x01
    static let read: UInt8 = 0x05
    static let readGroup: UInt8 = 0x07
    static let write: UInt8 = 0x08
    static let invoke: UInt8 = 0x0A
    static let responseBit: UInt8 = 0x80
}

/// First byte of every response body.
enum SATResult: UInt8, Equatable {
    case ok = 0x00
    case notFound = 0x01
    case denied = 0x02
    case unsupported = 0x03
    case bufferTooSmall = 0x04
    case rejected = 0x05
    case failed = 0x06
    case morePages = 0x40
    case unknownOperation = 0x83
    case responseTooLarge = 0x84
    case malformed = 0x85

    var name: String {
        switch self {
        case .ok: "ok"
        case .notFound: "not_found"
        case .denied: "denied"
        case .unsupported: "unsupported"
        case .bufferTooSmall: "buffer_too_small"
        case .rejected: "rejected"
        case .failed: "failed"
        case .morePages: "more_pages"
        case .unknownOperation: "protocol 83"
        case .responseTooLarge: "protocol 84"
        case .malformed: "protocol 85"
        }
    }
}

/// Why a request did not reach the device.
enum SATNotSentReason: Equatable {
    /// ATT 0x80 for 20 s: the device did not accept the fragment.
    case busy
    /// Another ATT error on a write.
    case att(Int)
    case noConnection
}

enum SATDecodeError: Error, Equatable {
    case tooShort
    case lengthMismatch
    case requestIDMismatch
    case subsystemMismatch
    case operationMismatch
    case unknownResult(UInt8)
    case truncated
    case trailingBytes
    case invalidBool(UInt8)
    case unterminatedString
    case invalidValue(String)
}

/// Bounds-checked little-endian reader; never maps Swift structs onto memory.
struct SATByteReader {
    private let bytes: [UInt8]
    private(set) var offset = 0

    init(_ data: Data) { bytes = Array(data) }

    var remaining: Int { bytes.count - offset }

    mutating func u8() throws -> UInt8 {
        guard remaining >= 1 else { throw SATDecodeError.truncated }
        defer { offset += 1 }
        return bytes[offset]
    }

    mutating func i8() throws -> Int8 { Int8(bitPattern: try u8()) }

    mutating func u16() throws -> UInt16 {
        let raw = try take(2)
        return UInt16(raw[0]) | UInt16(raw[1]) << 8
    }

    mutating func i32() throws -> Int32 {
        let raw = try take(4)
        let value = UInt32(raw[0]) | UInt32(raw[1]) << 8 | UInt32(raw[2]) << 16 | UInt32(raw[3]) << 24
        return Int32(bitPattern: value)
    }

    mutating func i64() throws -> Int64 {
        let raw = try take(8)
        var value: UInt64 = 0
        for (index, byte) in raw.enumerated() { value |= UInt64(byte) << (8 * UInt64(index)) }
        return Int64(bitPattern: value)
    }

    /// Only 00 or 01.
    mutating func bool() throws -> Bool {
        let value = try u8()
        guard value <= 1 else { throw SATDecodeError.invalidBool(value) }
        return value == 1
    }

    /// Four IPv4 octets in order.
    mutating func ipv4() throws -> [UInt8] { try take(4) }

    mutating func take(_ count: Int) throws -> [UInt8] {
        guard count >= 0, remaining >= count else { throw SATDecodeError.truncated }
        defer { offset += count }
        return Array(bytes[offset..<offset + count])
    }

    /// Bytes up to the terminating NUL, which is consumed. `maxLength` excludes the NUL.
    /// The bytes are returned as is: invalid UTF-8 does not break decoding.
    mutating func string(maxLength: Int) throws -> Data {
        guard let end = bytes[offset...].firstIndex(of: 0) else { throw SATDecodeError.unterminatedString }
        guard end - offset <= maxLength else { throw SATDecodeError.invalidValue("string longer than \(maxLength)") }
        let value = Data(bytes[offset..<end])
        offset = end + 1
        return value
    }

    func finish() throws {
        guard remaining == 0 else { throw SATDecodeError.trailingBytes }
    }
}

struct SATByteWriter {
    private(set) var data = Data()

    mutating func u8(_ value: UInt8) { data.append(value) }
    mutating func u16(_ value: UInt16) { data.append(contentsOf: [UInt8(value & 0xFF), UInt8(value >> 8)]) }

    mutating func i32(_ value: Int32) {
        let raw = UInt32(bitPattern: value)
        data.append(contentsOf: (0..<4).map { UInt8(truncatingIfNeeded: raw >> (8 * $0)) })
    }

    mutating func i64(_ value: Int64) {
        let raw = UInt64(bitPattern: value)
        data.append(contentsOf: (0..<8).map { UInt8(truncatingIfNeeded: raw >> (8 * UInt64($0))) })
    }

    /// String bytes plus the terminating NUL.
    mutating func string(_ value: Data) {
        data.append(value)
        data.append(0)
    }

    mutating func bytes(_ value: Data) { data.append(value) }
}

struct SATProtocolRequest: Equatable {
    static let headerSize = 6
    /// GATT limit for a whole message.
    static let maximumLength = 1024

    let requestID: UInt16
    let subsystem: UInt8
    let operation: UInt8
    let body: Data

    var encoded: Data {
        var writer = SATByteWriter()
        writer.u16(UInt16(Self.headerSize + body.count))
        writer.u16(requestID)
        writer.u8(subsystem)
        writer.u8(operation)
        writer.bytes(body)
        return writer.data
    }

    var isValidLength: Bool { Self.headerSize + body.count <= Self.maximumLength }
}

struct SATProtocolHeader: Equatable {
    let length: UInt16
    let requestID: UInt16
    let subsystem: UInt8
    let operation: UInt8

    /// nil when the message is shorter than a header.
    init?(_ data: Data) {
        var reader = SATByteReader(data)
        guard let length = try? reader.u16(), let requestID = try? reader.u16(),
              let subsystem = try? reader.u8(), let operation = try? reader.u8() else { return nil }
        self.length = length
        self.requestID = requestID
        self.subsystem = subsystem
        self.operation = operation
    }
}

struct SATProtocolResponse: Equatable {
    let requestID: UInt16
    let subsystem: UInt8
    /// Operation code with bit 7 set.
    let operation: UInt8
    let result: SATResult
    /// Everything after the Result byte.
    let body: Data

    /// Checks the header against the request; any mismatch discards the whole response.
    static func decode(_ data: Data, for request: SATProtocolRequest) throws -> SATProtocolResponse {
        guard let header = SATProtocolHeader(data), data.count >= SATProtocolRequest.headerSize + 1 else {
            throw SATDecodeError.tooShort
        }
        guard Int(header.length) == data.count else { throw SATDecodeError.lengthMismatch }
        guard header.requestID == request.requestID else { throw SATDecodeError.requestIDMismatch }
        guard header.subsystem == request.subsystem else { throw SATDecodeError.subsystemMismatch }
        guard header.operation == request.operation | SATOperation.responseBit else {
            throw SATDecodeError.operationMismatch
        }
        let raw = data[data.startIndex + SATProtocolRequest.headerSize]
        guard let result = SATResult(rawValue: raw) else { throw SATDecodeError.unknownResult(raw) }
        let body = Data(data.dropFirst(SATProtocolRequest.headerSize + 1))
        return SATProtocolResponse(requestID: header.requestID, subsystem: header.subsystem,
                                   operation: header.operation, result: result, body: body)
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
#endif
