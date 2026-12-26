#if DEBUG
import Foundation
import SATCatalog
import SATProtocol

// Device time and the time settings group (Time_API.md, Object_Catalog.md
// «Settings — time (3)»). Contract and the implementation through SATClient
// (TimeCommands, TimeSettings, TimeErrors of SATCatalog). There is no time simulator.

/// One of the nine time settings: type, initial value and limits from the catalog.
struct DeviceTimeSetting: Identifiable, Equatable {
    static let modeID: UInt8 = 1
    static let serverID: UInt8 = 8
    static let intervalID: UInt8 = 9
    static let manual: UInt8 = 0
    static let automatic: UInt8 = 1

    let id: UInt8
    let title: String
    let type: SATDataType
    let initial: SATSettingValue
    let limits: String

    var isPriority: Bool { (2...7).contains(id) }

    static let all: [DeviceTimeSetting] = [
        DeviceTimeSetting(id: 1, title: "Режим часу", type: .uint8, initial: .u8(1),
                          limits: "0 — ручний, 1 — автоматичний"),
        priority(2, "Пріоритет інших джерел", 0),
        priority(3, "Пріоритет SNTP", 3),
        priority(4, "Пріоритет телефона", 2),
        priority(5, "Пріоритет координатора", 4),
        priority(6, "Пріоритет GPS", 5),
        priority(7, "Пріоритет RTC", 1),
        DeviceTimeSetting(id: 8, title: "Сервер SNTP", type: .string, initial: .string(Data()),
                          limits: "до 253 байтів"),
        DeviceTimeSetting(id: 9, title: "Інтервал SNTP, год", type: .uint32, initial: .u32(12),
                          limits: "від 1 до 24")
    ]

    private static func priority(_ id: UInt8, _ title: String, _ initial: UInt8) -> DeviceTimeSetting {
        DeviceTimeSetting(id: id, title: title, type: .uint8, initial: .u8(initial), limits: "від 0 до 255")
    }

    static func setting(_ id: UInt8) -> DeviceTimeSetting? { all.first { $0.id == id } }

    /// Checked before sending; nil when the value may be written.
    func problem(_ value: SATSettingValue) -> String? {
        guard value.type == type else { return "Неправильний тип значення." }
        switch value {
        case let .u8(number) where id == Self.modeID:
            return number <= 1 ? nil : "Режим: 0 або 1."
        case let .u32(hours):
            return (1...24).contains(hours) ? nil : "Інтервал від 1 до 24 годин."
        case let .string(bytes):
            if bytes.contains(0) { return "Назва не може містити нульовий байт." }
            return bytes.count <= SATSettingValue.maxStringLength
                ? nil : "Не більше 253 байтів, зараз \(bytes.count)."
        default:
            return nil
        }
    }

    /// Value text for the journal and the screen.
    func text(_ value: SATSettingValue) -> String {
        switch value {
        case let .u8(number) where id == Self.modeID:
            number == Self.manual ? "0 (ручний)" : number == Self.automatic ? "1 (автоматичний)" : "\(number)"
        case let .string(bytes) where bytes.isEmpty:
            "порожній (ntp.satsys.com.ua)"
        default:
            value.text
        }
    }
}

enum DeviceTimeSettingState: Equatable {
    case unknown
    case value(SATSettingValue)
    /// The device refused to read this setting.
    case refused(SATCallError)
}

/// `Error / time`: 1 SNTP start, 2 SNTP synchronization.
enum DeviceTimeErrorSource {
    static let sntpInit: UInt8 = 1
    static let sntpSync: UInt8 = 2
}

@MainActor
protocol DeviceTimeControlling: AnyObject {
    func readUTC() async throws -> DeviceUTC
    /// true: set; false: refused (06). Out of range is not sent.
    func setUTC(_ seconds: Int64) async throws -> Bool
    /// ReadGroup with continuation; after 84 reads IDs 1…9 one by one.
    func readAllSettings() async throws -> [UInt8: DeviceTimeSettingState]
    func readSetting(_ id: UInt8) async throws -> SATSettingValue
    /// Returns on 00; a refusal throws `SATCallError`.
    func writeSetting(_ id: UInt8, _ value: SATSettingValue) async throws
    func readTimeError(source: UInt8) async throws -> UInt8
}

/// `DeviceTimeControlling` through the `SATClient` of the current control session.
/// Write and Invoke are never repeated.
@MainActor
final class DeviceTimeSATControl: DeviceTimeControlling {
    private let caller: SATProtocolCaller

    /// `client` is asked for every call: after a reconnection it returns the new client.
    init(client: @escaping @MainActor () -> SATClient?, log: SATProtocolLog? = nil) {
        caller = SATProtocolCaller(client: client, log: log)
    }

    /// `failed` with 0 means "not set"; the 0 is never shown.
    func readUTC() async throws -> DeviceUTC {
        switch try await caller.call("time.read_utc", { try await $0.commands.invoke(TimeCommands.readUTC) }) {
        case let .ok(seconds): .set(seconds)
        case .failed: .notSet
        }
    }

    func setUTC(_ seconds: Int64) async throws -> Bool {
        guard SATTimeFormat.range.contains(seconds) else { throw SATCallError.rejected }
        return try await caller.call("time.set_utc", detail: "\(SATTimeFormat.text(seconds)) (\(seconds))") {
            try await $0.commands.invoke(TimeCommands.setUTC, seconds)
        }.isOK
    }

    /// ReadGroup collects the pages itself; after 84 reads IDs 1…9 one by one.
    func readAllSettings() async throws -> [UInt8: DeviceTimeSettingState] {
        let name = "settings.time.read_group"
        let records: [SettingRecord]
        do {
            records = try await caller.call(name) { try await $0.settings.readGroup(.time) }
        } catch SATCallError.protocolRefused(ProtocolRefusal.bufferTooSmall.rawValue) {
            return try await readOneByOne()
        }
        var states: [UInt8: DeviceTimeSettingState] = [:]
        for record in records {
            switch record.result {
            case let .success(value):
                // The type must match the catalog table.
                if let setting = DeviceTimeSetting.setting(record.address.id), value.dataType != setting.type {
                    throw caller.discard(name, "ID \(record.address.id): DataType \(value.dataType.rawValue)")
                }
                states[record.address.id] = .value(SATSettingValue(value))
            case let .failure(failure):
                states[record.address.id] = .refused(SATCallError(SATError.access(failure)))
            }
        }
        return states
    }

    func readSetting(_ id: UInt8) async throws -> SATSettingValue {
        guard let setting = DeviceTimeSetting.setting(id) else { throw SATCallError.notFound }
        return SATSettingValue(try await caller.call("settings.time/\(id).read") {
            try await $0.settings.read(ObjectAddress(.time, id), as: setting.type)
        })
    }

    func writeSetting(_ id: UInt8, _ value: SATSettingValue) async throws {
        guard let setting = DeviceTimeSetting.setting(id) else { throw SATCallError.notFound }
        guard setting.problem(value) == nil, let satValue = value.satValue else { throw SATCallError.rejected }
        try await caller.call("settings.time/\(id).write", detail: "\(setting.title): \(setting.text(value))") {
            try await $0.settings.write(satValue, to: ObjectAddress(.time, id))
        }
    }

    func readTimeError(source: UInt8) async throws -> UInt8 {
        try await caller.readErrorState(ObjectAddress(.time, source), name: "error.time/\(source)")
    }

    private func readOneByOne() async throws -> [UInt8: DeviceTimeSettingState] {
        var states: [UInt8: DeviceTimeSettingState] = [:]
        for setting in DeviceTimeSetting.all {
            do {
                states[setting.id] = .value(try await readSetting(setting.id))
            } catch let error as SATCallError where error.resultCode != nil {
                states[setting.id] = .refused(error)
            }
        }
        return states
    }
}

enum DeviceUTC: Equatable {
    case set(Int64)
    /// Not set since power-on.
    case notSet
}
#endif
