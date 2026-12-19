#if DEBUG
import Foundation
import Observation
import UIKit

struct DevJournalEntry: Identifiable, Equatable {
    let id = UUID()
    let date = Date()
    let text: String
}

@MainActor
@Observable
final class DevConsoleModel {
    var portText = "8765"
    var token = ""
    var keepAwake = true {
        didSet { applyIdlePolicy() }
    }
    private(set) var enabled = false
    private(set) var state = DevLANState.off
    private(set) var address: String?
    private(set) var peerAddress: String?
    private(set) var journal: [DevJournalEntry] = []
    private(set) var validationError: LocalizedStringResource?

    @ObservationIgnored private let console = DevConsole()
    @ObservationIgnored private let server = DevLANServer()
    @ObservationIgnored private var ble: DevBLEModule?
    @ObservationIgnored private var session: DevSession?
    @ObservationIgnored private var previousIdlePolicy: Bool?

    init(bluetooth: BluetoothManager) {
        address = DevWiFiAddress.current()
        let module = DevBLEModule(bluetooth: bluetooth, console: console)
        ble = module
        module.sessionID = { [weak self] in self?.session?.id }
        module.publish = { [weak self] name, data in self?.session?.event(name, data: data) }
        server.addressChanged = { [weak self] in self?.address = $0 }
        server.stateChanged = { [weak self] in self?.state = $0 }
        server.bytesReceived = { [weak self] in self?.session?.receive($0) }
        server.peerClosed = { [weak self] reason in
            self?.session?.invalidate()
            self?.session = nil
            self?.peerAddress = nil
            self?.record(reason)
        }
        server.peerReady = { [weak self] address in self?.beginSession(peer: address) }
    }

    var stateTitle: LocalizedStringResource {
        switch state {
        case .off: "Консоль вимкнена"
        case .starting: "Запуск сервера…"
        case .waiting: "Очікує підключення"
        case .authenticating: "Авторизація…"
        case .connected: "Керуючий сеанс підключено"
        case .suspended: "Призупинено у фоні"
        case .error: "Помилка мережі"
        }
    }

    var networkError: String? {
        if case .error(let reason) = state { reason } else { nil }
    }

    func refreshAddress() { address = DevWiFiAddress.current() }

    func enable() {
        guard !enabled else { return }
        guard let port = UInt16(portText), port > 0 else {
            validationError = "Порт має бути числом від 1 до 65535."
            return
        }
        guard !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, token.utf8.count <= 256 else {
            validationError = "Введіть токен сеансу (до 256 байтів)."
            return
        }
        validationError = nil
        journal = []
        enabled = true
        applyIdlePolicy()
        record("DEV Console enabled")
        server.start(port: port)
    }

    func disable() {
        server.stop()
        enabled = false
        applyIdlePolicy()
        record("DEV Console disabled")
    }

    func setForeground(_ foreground: Bool) { server.setForeground(foreground) }

    private func beginSession(peer: String) {
        journal = []
        peerAddress = peer
        record("TCP connected: \(peer)")
        let session = DevSession(token: token, console: console, output: { [weak self] value in
            self?.server.send(value)
            self?.recordOutput(value)
        }, close: { [weak self] in self?.server.closeAfterSending() })
        self.session = session
        session.didAuthenticate = { [weak self] in
            self?.server.authenticated()
            self?.record("Session authenticated · protocol 1")
        }
        session.commandAccepted = { [weak self] command in self?.record("Request: \(command)") }
        session.hello()
    }

    private func recordOutput(_ value: DevValue) {
        // Summaries only: never log raw auth messages, token, arbitrary request
        // strings or payloads. Full byte diagnostics belong in the PC JSONL log.
        if value["type"] == .string("event"), let name = value["name"].string {
            let size = value["data"]["size"]
            let suffix: String
            if case .number(let count) = size { suffix = " · \(Int(count)) bytes" } else { suffix = "" }
            record("#\(session?.sequence ?? 0) \(name)\(suffix)")
        } else if value["ok"] == .bool(false) {
            record("Rejected: \(value["error"]["code"].string ?? "error")")
        }
    }

    private func record(_ text: String) {
        journal = Array((journal + [DevJournalEntry(text: text)]).suffix(200))
    }

    private func applyIdlePolicy() {
        if enabled, keepAwake {
            if previousIdlePolicy == nil { previousIdlePolicy = UIApplication.shared.isIdleTimerDisabled }
            UIApplication.shared.isIdleTimerDisabled = true
        } else if let previousIdlePolicy {
            UIApplication.shared.isIdleTimerDisabled = previousIdlePolicy
            self.previousIdlePolicy = nil
        }
    }
}
#endif
