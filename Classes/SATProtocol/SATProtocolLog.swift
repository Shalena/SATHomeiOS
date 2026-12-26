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
        case connection = "BLE"
        case error = "помилка"
    }

    let id = UUID()
    let date: Date
    let kind: Kind
    let title: String
    var detail: String?
    var hex: String?
}

/// Whole messages, send errors and channel changes come from `SATLoggingTransport`;
/// command names and details from the Wi-Fi and time implementations.
@MainActor
@Observable
final class SATProtocolLog {
    static let capacity = 2000

    private(set) var entries: [SATProtocolLogEntry] = []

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

    func exportText(header: [String]) -> String {
        SATProtocolLogFormat.text(header: header, entries: entries)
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
