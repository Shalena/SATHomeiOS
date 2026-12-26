#if DEBUG
import Foundation
import Network
import Darwin

enum DevLANState: Equatable {
    case off, starting, waiting, authenticating, connected, suspended
    case error(String)
}

struct DevOutbox {
    static let byteLimit = 256 * 1024
    static let messageLimit = 256
    private(set) var messages: [Data] = []
    private(set) var byteCount = 0

    mutating func append(_ data: Data) throws {
        guard data.count <= DevJSONL.lineLimit + 1,
              messages.count < Self.messageLimit, byteCount + data.count <= Self.byteLimit else {
            throw DevFault(code: "outbound_overflow", message: "Output queue is full; session closed")
        }
        messages.append(data)
        byteCount += data.count
    }

    mutating func removeFirst() {
        guard !messages.isEmpty else { return }
        byteCount -= messages.removeFirst().count
    }
}

enum DevWiFiAddress {
    static func current() -> String? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return nil }
        defer { freeifaddrs(head) }
        var ipv6: String?
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let item = cursor {
            defer { cursor = item.pointee.ifa_next }
            let info = item.pointee
            guard String(cString: info.ifa_name) == "en0",
                  info.ifa_flags & UInt32(IFF_UP) != 0, let address = info.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_INET) || address.pointee.sa_family == UInt8(AF_INET6) else { continue }
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len),
                              &buffer, socklen_t(buffer.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let value = String(cString: buffer)
            if address.pointee.sa_family == UInt8(AF_INET) { return value }
            if !value.lowercased().hasPrefix("fe80:") { ipv6 = value }
        }
        return ipv6
    }
}

// Network.framework does asynchronous I/O. All callbacks are delivered on .main;
// bounded parsing and public Bluetooth operations share the main actor.
@MainActor
final class DevLANServer {
    var stateChanged: ((DevLANState) -> Void)?
    var addressChanged: ((String?) -> Void)?
    var peerReady: ((String) -> Void)?
    var bytesReceived: ((Data) -> Void)?
    var peerClosed: ((String) -> Void)?

    private var listener: NWListener?
    private var connection: NWConnection?
    private var monitor: NWPathMonitor?
    private var refreshTask: Task<Void, Never>?
    private var authTask: Task<Void, Never>?
    private var sendTask: Task<Void, Never>?
    private var outbox = DevOutbox()
    private var sending = false
    private var closeWhenDrained = false
    private var enabled = false
    private var foreground = true
    private var wifiAvailable = false
    private var port: NWEndpoint.Port?
    private var boundAddress: String?
    private var listenerReady = false

    func start(port: UInt16) {
        guard !enabled else { return }
        enabled = true
        self.port = NWEndpoint.Port(rawValue: port)
        stateChanged?(.starting)
        let monitor = NWPathMonitor(requiredInterfaceType: .wifi)
        self.monitor = monitor
        monitor.pathUpdateHandler = { [weak self] path in
            MainActor.assumeIsolated {
                guard let self, self.enabled else { return }
                self.wifiAvailable = path.status == .satisfied
                self.refresh()
            }
        }
        monitor.start(queue: .main)
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                guard let self else { return }
                self.refresh()
            }
        }
    }

    func stop() {
        enabled = false
        monitor?.cancel()
        monitor = nil
        refreshTask?.cancel()
        refreshTask = nil
        cancelListener(reason: "Консоль вимкнено")
        port = nil
        stateChanged?(.off)
    }

    func setForeground(_ active: Bool) {
        foreground = active
        guard enabled else { return }
        if active { refresh() }
        else {
            cancelListener(reason: "Застосунок перейшов у фоновий режим")
            stateChanged?(.suspended)
        }
    }

    private func refresh() {
        let address = DevWiFiAddress.current()
        addressChanged?(address)
        guard enabled, foreground else { return }
        guard wifiAvailable, let address, let port else {
            cancelListener(reason: "Wi-Fi недоступна")
            stateChanged?(.error("Wi-Fi недоступна"))
            return
        }
        if listener != nil, boundAddress == address { return }
        cancelListener(reason: "IP-адреса Wi-Fi змінилася")
        do {
            let tcpOptions = NWProtocolTCP.Options()
            tcpOptions.noDelay = true
            let parameters = NWParameters(tls: nil, tcp: tcpOptions)
            parameters.requiredInterfaceType = .wifi
            parameters.requiredLocalEndpoint = .hostPort(host: NWEndpoint.Host(address), port: port)
            // The port is already in requiredLocalEndpoint; passing it again
            // through on: conflicts with that endpoint and throws EINVAL.
            let newListener = try NWListener(using: parameters)
            listener = newListener
            boundAddress = address
            stateChanged?(.starting)
            newListener.stateUpdateHandler = { [weak self, weak newListener] state in
                MainActor.assumeIsolated {
                    guard let self, let newListener, self.listener === newListener else { return }
                    switch state {
                    case .ready:
                        self.listenerReady = true
                        self.stateChanged?(self.connection == nil ? .waiting : .authenticating)
                    case .waiting(let error):
                        self.listenerReady = false
                        self.closePeer(reason: "Сервер недоступний")
                        self.stateChanged?(.error("Очікування мережі: \(error.localizedDescription)"))
                    case .failed(let error):
                        self.cancelListener(reason: "Помилка сервера")
                        self.stateChanged?(.error("Не вдалося запустити сервер: \(error.localizedDescription)"))
                    case .cancelled:
                        self.listenerReady = false
                    default: break
                    }
                }
            }
            newListener.newConnectionHandler = { [weak self] peer in
                MainActor.assumeIsolated { self?.accept(peer) ?? peer.cancel() }
            }
            newListener.start(queue: .main)
        } catch {
            stateChanged?(.error("Не вдалося запустити сервер: \(error.localizedDescription)"))
        }
    }

    private func accept(_ peer: NWConnection) {
        // Reserve the only slot before authentication starts.
        guard enabled, listenerReady, connection == nil else { peer.cancel(); return }
        connection = peer
        stateChanged?(.authenticating)
        peer.stateUpdateHandler = { [weak self, weak peer] state in
            MainActor.assumeIsolated {
                guard let self, let peer, self.connection === peer else { return }
                switch state {
                case .ready:
                    let address: String
                    if case .hostPort(let host, _) = peer.endpoint { address = "\(host)" }
                    else { address = "\(peer.endpoint)" }
                    self.peerReady?(address)
                    self.authTask = Task { [weak self, weak peer] in
                        do { try await Task.sleep(for: .seconds(10)) } catch { return }
                        guard let self, let peer, self.connection === peer else { return }
                        self.closePeer(reason: "Час очікування авторизації вичерпано")
                    }
                    self.receive(peer)
                case .failed, .cancelled:
                    self.closePeer(reason: "Керуюче з’єднання закрито")
                case .waiting:
                    self.closePeer(reason: "Керуюче з’єднання недоступне")
                default: break
                }
            }
        }
        peer.start(queue: .main)
    }

    func authenticated() {
        guard connection != nil, listenerReady else { return }
        authTask?.cancel()
        authTask = nil
        stateChanged?(.connected)
    }

    private func receive(_ peer: NWConnection) {
        peer.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self, weak peer] data, _, complete, error in
            MainActor.assumeIsolated {
                guard let self, let peer, self.connection === peer else { return }
                if let data, !data.isEmpty { self.bytesReceived?(data) }
                guard self.connection === peer else { return }
                if complete || error != nil { self.closePeer(reason: "Керуюче з’єднання закрито") }
                else if !self.closeWhenDrained { self.receive(peer) }
            }
        }
    }

    func send(_ value: DevValue) {
        guard connection != nil, !closeWhenDrained else { return }
        do {
            try outbox.append(value.line())
            flush()
        } catch {
            // No silent loss of terminal events: end this session and show a diagnostic.
            closePeer(reason: "Перевищено розмір черги надсилання")
        }
    }

    private func flush() {
        guard !sending, let peer = connection, let data = outbox.messages.first else {
            if closeWhenDrained && !sending { closePeer(reason: "Відхилено авторизацію або протокол") }
            return
        }
        sending = true
        sendTask = Task { [weak self, weak peer] in
            do { try await Task.sleep(for: .seconds(10)) } catch { return }
            guard let self, let peer, self.connection === peer else { return }
            self.closePeer(reason: "Час очікування надсилання вичерпано")
        }
        peer.send(content: data, completion: .contentProcessed { [weak self, weak peer] error in
            MainActor.assumeIsolated {
                guard let self, let peer, self.connection === peer else { return }
                self.sendTask?.cancel()
                self.sendTask = nil
                self.sending = false
                if error != nil { self.closePeer(reason: "Не вдалося надіслати дані"); return }
                self.outbox.removeFirst()
                self.flush()
            }
        })
    }

    func closeAfterSending() {
        closeWhenDrained = true
        flush()
    }

    private func closePeer(reason: String) {
        let hadPeer = connection != nil
        let old = connection
        connection = nil
        old?.cancel()
        authTask?.cancel()
        authTask = nil
        sendTask?.cancel()
        sendTask = nil
        outbox = DevOutbox()
        sending = false
        closeWhenDrained = false
        if hadPeer { peerClosed?(reason) }
        if enabled, foreground, listenerReady { stateChanged?(.waiting) }
    }

    private func cancelListener(reason: String) {
        listenerReady = false
        let old = listener
        listener = nil
        boundAddress = nil
        old?.cancel()
        closePeer(reason: reason)
    }
}
#endif
