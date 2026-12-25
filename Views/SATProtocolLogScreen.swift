#if DEBUG
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// SC-003 exchange journal: newest first, last 2000 entries in memory.
// Passwords are shown unmasked (trusted test environment); the text leaves the
// app only when the user copies or exports it herself.

struct SATProtocolLogScreen: View {
    let log: SATProtocolLog
    @State private var confirmsClear = false

    private static let title = "Журнал обміну"

    var body: some View {
        SATSettingsPage(topSpacing: SATLayout.Settings.pageTopInset) {
            LazyVStack(alignment: .leading, spacing: SATLayout.Screen.cardSpacing) {
                SATCard {
                    Text(verbatim: "Записів: \(log.entries.count) із \(SATProtocolLog.capacity), до перезапуску застосунку")
                        .satFont(.secondary)
                        .foregroundStyle(SATStyle.secondary)
                    Text(verbatim: "У журналі є паролі Wi-Fi.")
                        .satFont(.secondary)
                        .foregroundStyle(SATStyle.warningBody)
                    HStack(spacing: SATLayout.Card.padding) {
                        Button { UIPasteboard.general.string = exportText } label: {
                            Text(verbatim: "Копіювати").satFont(.smallButton)
                        }
                        ShareLink(item: SATProtocolLogExport(header: exportHeader, entries: log.entries),
                                  preview: SharePreview(SATProtocolLogExport.fileName)) {
                            Text(verbatim: "Експортувати").satFont(.smallButton)
                        }
                        Button(role: .destructive) { confirmsClear = true } label: {
                            Text(verbatim: "Очистити").satFont(.smallButton)
                        }
                    }
                    .disabled(log.entries.isEmpty)
                }
                if log.entries.isEmpty {
                    SATCard {
                        Text(verbatim: "Журнал порожній").satFont(.secondary).foregroundStyle(SATStyle.secondary)
                    }
                }
                ForEach(log.entries.reversed()) { entry in
                    SATProtocolLogRow(entry: entry)
                }
            }
        }
        .modifier(SATNavigationTitle(title: LocalizedStringKey(Self.title)))
        .confirmationDialog(Text(verbatim: "Очистити журнал?"), isPresented: $confirmsClear, titleVisibility: .visible) {
            Button(role: .destructive) { log.clear() } label: { Text(verbatim: "Очистити") }
            Button(role: .cancel) {} label: { Text(verbatim: "Скасувати") }
        }
    }

    private var exportText: String { log.exportText(header: exportHeader) }

    /// iPhone model, iOS and app versions, write limits of the last channel.
    private var exportHeader: [String] {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        let limits = log.writeLimits.map {
            "withResponse \($0.withResponse), withoutResponse \($0.withoutResponse)"
        } ?? "канал ще не відкривався"
        return [
            "SAT Home — журнал обміну SAT protocol",
            "iPhone: \(Self.modelIdentifier)",
            "iOS: \(UIDevice.current.systemVersion)",
            "Застосунок: \(version) (\(build))",
            "maximumWriteValueLength: \(limits)",
            "Експортовано: \(Date().formatted(.iso8601))",
            "У журналі є паролі Wi-Fi."
        ]
    }

    /// Hardware identifier such as "iPhone16,1".
    private static var modelIdentifier: String {
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: &system.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}

private struct SATProtocolLogRow: View {
    let entry: SATProtocolLogEntry

    var body: some View {
        VStack(alignment: .leading, spacing: SATLayout.Spacing.textLines) {
            Text(verbatim: "\(SATProtocolLogFormat.timestamp(entry.date))  \(entry.kind.rawValue)")
                .satFont(.caption)
                .foregroundStyle(SATStyle.secondary)
            Text(verbatim: entry.title)
                .satFont(.secondary)
                .foregroundStyle(entry.kind == .error ? SATStyle.warningBody : SATStyle.ink)
            if let detail = entry.detail {
                Text(verbatim: detail).satFont(.caption).foregroundStyle(SATStyle.secondary)
            }
            if let hex = entry.hex {
                Text(verbatim: hex)
                    .font(.caption.monospaced())
                    .foregroundStyle(SATStyle.ink)
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(SATLayout.Card.padding)
        .satCardSurface()
    }
}

/// The .txt file is produced only when the user exports it.
struct SATProtocolLogExport: Transferable {
    static let fileName = "sat-protocol-log.txt"
    let header: [String]
    let entries: [SATProtocolLogEntry]

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { export in
            Data(SATProtocolLogFormat.text(header: export.header, entries: export.entries).utf8)
        }
        .suggestedFileName(fileName)
    }
}
#endif
