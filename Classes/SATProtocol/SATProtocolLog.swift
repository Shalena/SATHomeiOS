#if DEBUG
import Foundation
import Observation

// Exchange journal of the SAT protocol. Trusted test environment: nothing is
// masked, add_profile shows the SSID and the password text (decided by the
// product owner). The journal lives only in memory until the app restarts;
// it is never written to UserDefaults, Keychain, files, print or the system log.
// The only exception is a file the user exports herself.

struct SATProtocolLogEntry: Identifiable, Equatable {
    enum Kind: String {
        case request = "→ запит"
        case response = "← відповідь"
        case fragmentOut = "RX фрагмент"
        case fragmentIn = "TX фрагмент"
        case att = "ATT"
        case connection = "BLE"
        case foreign = "чужа відповідь"
        case error = "помилка"
    }

    let id = UUID()
    let date: Date
    let kind: Kind
    let title: String
    var detail: String?
    var hex: String?
}

struct SATWriteLimitsSnapshot: Equatable {
    let withResponse: Int
    let withoutResponse: Int
}

@MainActor
@Observable
final class SATProtocolLog {
    static let capacity = 2000

    private(set) var entries: [SATProtocolLogEntry] = []
    /// `maximumWriteValueLength` of the last opened channel, for the export header.
    private(set) var writeLimits: SATWriteLimitsSnapshot?

    @ObservationIgnored private let now: () -> Date

    init(now: @escaping () -> Date = Date.init) {
        self.now = now
    }

    func add(_ kind: SATProtocolLogEntry.Kind, _ title: String, detail: String? = nil, hex: Data? = nil) {
        entries.append(SATProtocolLogEntry(date: now(), kind: kind, title: title,
                                           detail: detail, hex: hex.map(SATHex.string)))
        if entries.count > Self.capacity { entries.removeFirst(entries.count - Self.capacity) }
    }

    func clear() {
        entries.removeAll()
    }

    /// Transport-level events: raw fragments, ATT codes, 0x80 retries, channel changes.
    func record(_ event: SATTransportEvent) {
        switch event {
        case let .channelReady(withResponse, withoutResponse):
            writeLimits = SATWriteLimitsSnapshot(withResponse: withResponse, withoutResponse: withoutResponse)
            add(.connection, "Канал відкрито",
                detail: "maximumWriteValueLength: withResponse \(withResponse), withoutResponse \(withoutResponse)")
        case let .fragmentWritten(fragment, isLast):
            add(.fragmentOut, isLast ? "Записано останній фрагмент" : "Записано фрагмент",
                detail: Self.fragmentHeader(fragment), hex: fragment)
        case let .writeResponse(att):
            if let att {
                add(.att, att == 0x80 ? "ATT 0x80: фрагмент не прийнято, повтор" : "ATT \(Self.hex(att))")
            } else {
                add(.att, "Запис підтверджено")
            }
        case let .fragmentReceived(fragment):
            add(.fragmentIn, "Отримано фрагмент", detail: Self.fragmentHeader(fragment), hex: fragment)
        case let .messageReceived(message):
            add(.fragmentIn, "Повне повідомлення, \(message.count) Б", hex: message)
        case .assemblyFailed:
            add(.error, "Помилка збирання фрагментів, частину відкинуто")
        case .messageAccepted:
            add(.att, "Повідомлення повністю прийнято пристроєм")
        case let .transferFailed(reason):
            add(.error, "Передачу не завершено: \(Self.text(reason))")
        case .channelClosed:
            add(.connection, "Канал закрито")
        }
    }

    func exportText(header: [String]) -> String {
        SATProtocolLogFormat.text(header: header, entries: entries)
    }

    nonisolated static func hex(_ value: Int) -> String { String(format: "0x%02X", value) }

    static func text(_ reason: SATNotSentReason) -> String {
        switch reason {
        case .busy: "пристрій зайнятий, запит не прийнято (ATT 0x80 упродовж 20 с)"
        case let .att(code): "помилка ATT \(hex(code))"
        case .noConnection: "немає з'єднання"
        }
    }

    /// "START, 26 Б" or "зміщення 18".
    private static func fragmentHeader(_ fragment: Data) -> String? {
        guard fragment.count >= 2 else { return nil }
        let bytes = Array(fragment)
        let header = UInt16(bytes[0]) | UInt16(bytes[1]) << 8
        let number = Int(header & 0x7FFF)
        return header & 0x8000 != 0 ? "START, повідомлення \(number) Б" : "зміщення \(number)"
    }
}
/// Plain-text form of the journal, also used off the main actor by the export.
enum SATProtocolLogFormat {
    static func text(header: [String], entries: [SATProtocolLogEntry]) -> String {
        var lines = header
        lines.append("")
        for entry in entries { lines.append(line(entry)) }
        return lines.joined(separator: "\n") + "\n"
    }

    static func line(_ entry: SATProtocolLogEntry) -> String {
        var text = "\(timestamp(entry.date))  \(entry.kind.rawValue)  \(entry.title)"
        if let detail = entry.detail { text += "  |  \(detail)" }
        if let hex = entry.hex { text += "\n    \(hex)" }
        return text
    }

    static func timestamp(_ date: Date) -> String {
        date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits)
            .secondFraction(.fractional(3)))
    }
}
#endif
