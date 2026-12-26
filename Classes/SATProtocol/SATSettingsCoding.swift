#if DEBUG
import Foundation

// Settings (Subsystem 1): ReadGroup 07, Read 05, Write 08
// (Application_Protocol.md, «Операції», «Сторінки групи», «Перевірка відповіді»).

/// `DataType` codes from Common_Types.md.
enum SATDataType: UInt8, Equatable {
    case none = 0, boolean, int8, uint8, int16, uint16, int32, uint32, int64, uint64, float32, float64, string

    /// Fixed width in bytes; nil for `none` and `string`.
    var width: Int? {
        switch self {
        case .none, .string: nil
        case .boolean, .int8, .uint8: 1
        case .int16, .uint16: 2
        case .int32, .uint32, .float32: 4
        case .int64, .uint64, .float64: 8
        }
    }
}

/// A Settings value. Types the screen does not use keep their raw bytes.
enum SATSettingValue: Equatable {
    case u8(UInt8)
    case u32(UInt32)
    /// Bytes before the terminating NUL.
    case string(Data)
    case other(SATDataType, Data)

    var type: SATDataType {
        switch self {
        case .u8: .uint8
        case .u32: .uint32
        case .string: .string
        case let .other(type, _): type
        }
    }

    /// Value without `DataType`, as written by Write.
    var encoded: Data {
        switch self {
        case let .u8(value): return Data([value])
        case let .u32(value): return Data((0..<4).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) })
        case let .string(bytes):
            var writer = SATByteWriter()
            writer.string(bytes)
            return writer.data
        case let .other(_, bytes): return bytes
        }
    }

    var text: String {
        switch self {
        case let .u8(value): "\(value)"
        case let .u32(value): "\(value)"
        case let .string(bytes): bytes.isEmpty ? "порожній рядок" : "«\(WiFiText.ssid(bytes))»"
        case let .other(type, bytes): "тип \(type.rawValue): \(SATHex.string(bytes))"
        }
    }
}

/// One record of a ReadGroup page.
struct SATSettingRecord: Equatable {
    let id: UInt8
    let result: SATResult
    /// With result 00.
    let value: SATSettingValue?
    /// With result 04.
    let requiredSize: UInt16?
}

struct SATSettingsGroupPage: Equatable {
    let records: [SATSettingRecord]
    /// Result 40: request again from the last ID + 1.
    let hasMore: Bool
}

enum SATSettingsCoding {
    /// Strings of Settings: up to 254 bytes with NUL (the largest capacity in the catalog).
    static let maxStringLength = 253

    static func readGroupBody(group: UInt8, firstID: UInt8) -> Data { Data([group, firstID]) }
    static func readBody(group: UInt8, id: UInt8) -> Data { Data([group, id]) }

    static func writeBody(group: UInt8, id: UInt8, value: SATSettingValue) -> Data {
        Data([group, id]) + value.encoded
    }

    /// Value of a known type. A string must end with NUL.
    static func value(of type: SATDataType, from reader: inout SATByteReader) throws -> SATSettingValue {
        switch type {
        case .uint8:
            return .u8(try reader.u8())
        case .uint32:
            let raw = try reader.take(4)
            return .u32(raw.enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << (8 * UInt32($1.offset)) })
        case .string:
            return .string(try reader.string(maxLength: maxStringLength))
        case .none:
            // No common representation: the bounds of the next fields are unknown.
            throw SATDecodeError.invalidValue("DataType none")
        default:
            guard let width = type.width else { throw SATDecodeError.invalidValue("DataType \(type.rawValue)") }
            return .other(type, Data(try reader.take(width)))
        }
    }

    /// ReadGroup page. Records go up to the end of the message: ID, Result,
    /// then `DataType` and value with 00, `RequiredSize` with 04, nothing otherwise.
    /// Result 84 throws `SATCallError.protocolRefused(0x84)`: read one by one.
    static func readGroupPage(_ response: SATProtocolResponse, firstID: UInt8) throws -> SATSettingsGroupPage {
        switch response.result {
        case .ok, .morePages:
            break
        default:
            guard response.body.isEmpty else { throw SATDecodeError.trailingBytes }
            throw SATCallError.refusal(response.result)
        }
        var reader = SATByteReader(response.body)
        var records: [SATSettingRecord] = []
        while reader.remaining > 0 {
            let id = try reader.u8()
            if let last = records.last {
                guard id > last.id else { throw SATDecodeError.invalidValue("ID \(id) after \(last.id)") }
            } else {
                guard id >= firstID else { throw SATDecodeError.invalidValue("ID \(id) before FirstID \(firstID)") }
            }
            let rawResult = try reader.u8()
            guard let result = SATResult(rawValue: rawResult) else { throw SATDecodeError.unknownResult(rawResult) }
            switch result {
            case .ok:
                let rawType = try reader.u8()
                guard let type = SATDataType(rawValue: rawType) else {
                    throw SATDecodeError.invalidValue("DataType \(rawType)")
                }
                records.append(SATSettingRecord(id: id, result: result, value: try value(of: type, from: &reader),
                                                requiredSize: nil))
            case .bufferTooSmall:
                records.append(SATSettingRecord(id: id, result: result, value: nil, requiredSize: try reader.u16()))
            default:
                records.append(SATSettingRecord(id: id, result: result, value: nil, requiredSize: nil))
            }
        }
        let hasMore = response.result == .morePages
        if hasMore {
            guard let last = records.last, last.id < 255 else {
                throw SATDecodeError.invalidValue("40 without records or with ID 255")
            }
        }
        return SATSettingsGroupPage(records: records, hasMore: hasMore)
    }

    /// Read: value without `DataType` and with nothing after it. 04 brings
    /// `RequiredSize` and throws `bufferTooSmall`.
    static func readValue(_ response: SATProtocolResponse, type: SATDataType) throws -> SATSettingValue {
        if response.result == .bufferTooSmall {
            var reader = SATByteReader(response.body)
            _ = try reader.u16()
            try reader.finish()
            throw SATCallError.bufferTooSmall
        }
        var reader = try response.payload(allowsFailed: false).reader
        let decoded = try value(of: type, from: &reader)
        try reader.finish()
        return decoded
    }

    /// Write: Result only.
    static func writeResult(_ response: SATProtocolResponse) throws {
        let reader = try response.payload(allowsFailed: false).reader
        try reader.finish()
    }
}
#endif
