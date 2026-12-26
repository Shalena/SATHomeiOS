#if DEBUG
import Foundation

// Device time and the time settings group (Time_API.md, Object_Catalog.md
// «Settings — time (3)»). Contract and the Bluetooth implementation; the
// encoding lives in Classes/SATProtocol/. There is no time simulator.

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
            return bytes.count <= SATSettingsCoding.maxStringLength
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

/// `DeviceTimeControlling` over the SAT protocol. Write and Invoke are never repeated.
@MainActor
final class DeviceTimeBluetoothControl: DeviceTimeControlling {
    private let caller: SATProtocolCaller
    private static let group = SATTimeCoding.group
    private static let groupName = "settings.time.read_group"

    init(client: SATProtocolClient, log: SATProtocolLog? = nil) {
        caller = SATProtocolCaller(client: client, log: log)
    }

    func readUTC() async throws -> DeviceUTC {
        let response = try await invoke(.readUTC)
        return try caller.decode("time.read_utc", response, SATTimeCoding.readUTC)
    }

    func setUTC(_ seconds: Int64) async throws -> Bool {
        guard SATTimeCoding.range.contains(seconds) else { throw SATCallError.rejected }
        let response = try await invoke(.setUTC, request: SATTimeCoding.setUTCRequest(seconds),
                                        detail: "\(SATTimeCoding.text(seconds)) (\(seconds))")
        return try caller.decode("time.set_utc", response, SATTimeCoding.setUTC)
    }

    func readAllSettings() async throws -> [UInt8: DeviceTimeSettingState] {
        var states: [UInt8: DeviceTimeSettingState] = [:]
        var firstID: UInt8 = 0
        while true {
            let response = try await caller.request(
                subsystem: SATSubsystem.settings, operation: SATOperation.readGroup,
                body: SATSettingsCoding.readGroupBody(group: Self.group, firstID: firstID),
                name: Self.groupName, detail: "FirstID \(firstID)")
            let page: SATSettingsGroupPage
            do {
                page = try caller.decode(Self.groupName, response) { response in
                    let page = try SATSettingsCoding.readGroupPage(response, firstID: firstID)
                    for record in page.records {
                        // The type must match the catalog table.
                        if let value = record.value, let setting = DeviceTimeSetting.setting(record.id),
                           value.type != setting.type {
                            throw SATDecodeError.invalidValue("ID \(record.id): DataType \(value.type.rawValue)")
                        }
                    }
                    return page
                }
            } catch SATCallError.protocolRefused(0x84) {
                return try await readOneByOne()
            }
            for record in page.records {
                states[record.id] = record.value.map(DeviceTimeSettingState.value)
                    ?? .refused(SATCallError.refusal(record.result))
            }
            guard page.hasMore, let last = page.records.last else { return states }
            firstID = last.id + 1
        }
    }

    func readSetting(_ id: UInt8) async throws -> SATSettingValue {
        guard let setting = DeviceTimeSetting.setting(id) else { throw SATCallError.notFound }
        let name = "settings.time/\(id).read"
        let response = try await caller.request(subsystem: SATSubsystem.settings, operation: SATOperation.read,
                                                body: SATSettingsCoding.readBody(group: Self.group, id: id),
                                                name: name)
        return try caller.decode(name, response) { try SATSettingsCoding.readValue($0, type: setting.type) }
    }

    func writeSetting(_ id: UInt8, _ value: SATSettingValue) async throws {
        guard let setting = DeviceTimeSetting.setting(id) else { throw SATCallError.notFound }
        guard setting.problem(value) == nil else { throw SATCallError.rejected }
        let name = "settings.time/\(id).write"
        let response = try await caller.request(
            subsystem: SATSubsystem.settings, operation: SATOperation.write,
            body: SATSettingsCoding.writeBody(group: Self.group, id: id, value: value),
            name: name, detail: "\(setting.title): \(setting.text(value))")
        try caller.decode(name, response, SATSettingsCoding.writeResult)
    }

    func readTimeError(source: UInt8) async throws -> UInt8 {
        try await caller.readErrorState(group: Self.group, source: source, name: "error.time/\(source)")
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

    private func invoke(_ command: SATTimeCommand, request: Data = Data(),
                        detail: String? = nil) async throws -> SATProtocolResponse {
        try await caller.request(subsystem: SATSubsystem.commands, operation: SATOperation.invoke,
                                 body: SATTimeCoding.invokeBody(command, request: request),
                                 name: "time.\(command.name)", detail: detail)
    }
}
#endif
