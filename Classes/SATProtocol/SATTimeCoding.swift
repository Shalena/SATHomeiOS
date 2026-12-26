#if DEBUG
import Foundation

// Time commands (Time_API.md): Subsystem 4, Invoke 0A, group time = 3.
// Time is a Unix timestamp: whole seconds UTC, int64; no time zone in the device.

enum SATTimeCommand: UInt8 {
    case readUTC = 1, setUTC = 2

    var name: String {
        switch self {
        case .readUTC: "read_utc"
        case .setUTC: "set_utc"
        }
    }
}

enum DeviceUTC: Equatable {
    case set(Int64)
    /// Result 06: not set since power-on; the 0 in the body is never shown.
    case notSet
}

enum SATTimeCoding {
    static let group: UInt8 = 3
    /// 1970-01-01 … 2199-12-31 23:59:59.
    static let range: ClosedRange<Int64> = 0...7_258_118_399

    static func invokeBody(_ command: SATTimeCommand, request: Data = Data()) -> Data {
        Data([group, command.rawValue]) + request
    }

    static func setUTCRequest(_ seconds: Int64) -> Data {
        var writer = SATByteWriter()
        writer.i64(seconds)
        return writer.data
    }

    /// 00 with the time; 06 with 0 means "not set".
    static func readUTC(_ response: SATProtocolResponse) throws -> DeviceUTC {
        var (failed, reader) = try response.payload()
        let seconds = try reader.i64()
        try reader.finish()
        return failed ? .notSet : .set(seconds)
    }

    /// No body: 00 set, 06 refused (automatic mode or out of range).
    static func setUTC(_ response: SATProtocolResponse) throws -> Bool {
        let (failed, reader) = try response.payload()
        try reader.finish()
        return !failed
    }

    static func text(_ seconds: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(seconds))) + " UTC"
    }
}
#endif
