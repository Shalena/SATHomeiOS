#if DEBUG
import Foundation
import SATCatalog
import SATProtocol

// Wi-Fi commands of a real SAT device through SATClient (SC-003): WifiCommands and
// WifiErrors of SATCatalog. Library types become the types of the test screen here.

enum WiFiCommand: UInt8, CaseIterable {
    case status = 1, scan, connect, disconnect, readProfile, addProfile, removeProfile, readIPConfig, setIPConfig

    var name: String {
        switch self {
        case .status: "status"
        case .scan: "scan"
        case .connect: "connect"
        case .disconnect: "disconnect"
        case .readProfile: "read_profile"
        case .addProfile: "add_profile"
        case .removeProfile: "remove_profile"
        case .readIPConfig: "read_ip_config"
        case .setIPConfig: "set_ip_config"
        }
    }
}

/// `WiFiControlling` through the `SATClient` of the current control session. Credential
/// checks run before sending. Commands are never repeated.
@MainActor
final class WiFiSATControl: WiFiControlling {
    private let caller: SATProtocolCaller

    /// `client` is asked for every call: after a reconnection it returns the new client,
    /// and `nil` without a control session.
    init(client: @escaping @MainActor () -> SATClient?, log: SATProtocolLog? = nil) {
        caller = SATProtocolCaller(client: client, log: log)
    }

    func status() async throws -> WiFiStatus {
        let name = Self.name(.status)
        let result = try await caller.call(name) { try await $0.commands.invoke(WifiCommands.status) }
        guard case let .ok(status) = result else { throw SATCallError.unexpectedResult(AccessResult.failed.rawValue) }
        guard let operation = WiFiOperation(rawValue: status.operation.rawValue) else {
            throw caller.discard(name, "operation \(status.operation.rawValue)")
        }
        return WiFiStatus(ready: status.isReady, operation: operation, associated: status.isAssociated,
                          ip: status.ip.octets, profile: status.profile, ssid: Data(status.ssid.bytes),
                          bssid: status.bssid, rssi: status.rssi, rssiValid: status.isRSSIValid,
                          disconnectReason: status.disconnectReason)
    }

    func scan() async throws -> WiFiScanOutcome {
        let result = try await caller.call(Self.name(.scan)) {
            try await $0.commands.invoke(WifiCommands.scan, timeout: SATProtocolCaller.Timeout.long)
        }
        // On failure the counters are zero and the contents are not used.
        guard case let .ok(scan) = result else { return .failed }
        let points = scan.networks.map {
            WiFiAccessPoint(ssid: Data($0.ssid.bytes), rssi: $0.rssi, auth: $0.security.rawValue,
                            bssid: $0.bssid, channel: $0.channel)
        }
        return .found(accessPoints: points, total: Int(scan.total))
    }

    func connect(slot: UInt8) async throws -> Int32 {
        try await caller.call(Self.name(.connect), detail: "слот \(slot)") {
            try await $0.commands.invoke(WifiCommands.connect, slot)
        }.response
    }

    /// 00 is true, 06 is false.
    func disconnect() async throws -> Bool {
        try await caller.call(Self.name(.disconnect)) { try await $0.commands.invoke(WifiCommands.disconnect) }.isOK
    }

    func readProfile(slot: UInt8) async throws -> (result: ProfileResult, ssid: Data) {
        let name = Self.name(.readProfile)
        let profile = try await caller.call(name, detail: "слот \(slot)") {
            try await $0.commands.invoke(WifiCommands.readProfile, slot)
        }.response
        guard let result = ProfileResult(rawValue: profile.result.rawValue) else {
            throw caller.discard(name, "profile result \(profile.result.rawValue)")
        }
        return (result, Data(profile.ssid.bytes))
    }

    func addProfile(ssid: Data, password: String) async throws -> (result: AddProfileResult, slot: UInt8?) {
        guard WiFiCredentials.isValid(ssid: ssid, password: password),
              let wireSSID = try? WireString(bytes: Array(ssid)) else { return (.invalidCredentials, nil) }
        let name = Self.name(.addProfile)
        // Trusted test environment: the journal shows the password text (product decision).
        let detail = "SSID «\(WiFiText.ssid(ssid))», пароль «\(password)»"
        let added = try await caller.call(name, detail: detail) {
            try await $0.commands.invoke(WifiCommands.addProfile, WifiAddProfile(ssid: wireSSID, password: password))
        }.response
        guard let result = AddProfileResult(rawValue: added.result.rawValue) else {
            throw caller.discard(name, "add result \(added.result.rawValue)")
        }
        guard result == .added else { return (result, nil) }
        guard added.index <= 3 else { throw caller.discard(name, "slot \(added.index)") }
        return (result, added.index)
    }

    func removeProfile(slot: UInt8) async throws -> ProfileResult {
        let name = Self.name(.removeProfile)
        let removed = try await caller.call(name, detail: "слот \(slot)") {
            try await $0.commands.invoke(WifiCommands.removeProfile, slot)
        }.response
        guard let result = ProfileResult(rawValue: removed.rawValue) else {
            throw caller.discard(name, "profile result \(removed.rawValue)")
        }
        return result
    }

    func readWiFiError(source: UInt8) async throws -> UInt8 {
        try await caller.readErrorState(ObjectAddress(.wifi, source), name: "error.wifi/\(source)")
    }

    func readIPConfig() async throws -> WiFiIPConfig {
        let name = Self.name(.readIPConfig)
        let result = try await caller.call(name) { try await $0.commands.invoke(WifiCommands.readIPConfig) }
        guard case let .ok(config) = result else { throw SATCallError.unexpectedResult(AccessResult.failed.rawValue) }
        guard let mode = WiFiIPMode(rawValue: config.mode.rawValue) else {
            throw caller.discard(name, "ip mode \(config.mode.rawValue)")
        }
        return WiFiIPConfig(mode: mode, ip: config.ip.octets, netmask: config.netmask.octets,
                            gateway: config.gateway.octets, dns: config.dns.octets)
    }

    /// Checked before sending; an invalid set is not sent. The device may wait for a running
    /// connection attempt before it answers.
    func setIPConfig(_ config: WiFiIPConfig) async throws -> WiFiIPUpdate {
        guard WiFiIPValidation.problems(config).isEmpty,
              let ip = Self.address(config.ip), let netmask = Self.address(config.netmask),
              let gateway = Self.address(config.gateway), let dns = Self.address(config.dns) else {
            throw SATCallError.rejected
        }
        var request = WifiIPConfig(ip: ip, netmask: netmask, gateway: gateway, dns: dns)
        if config.mode == .dhcp { request.mode = .dhcp }
        let name = Self.name(.setIPConfig)
        let result = try await caller.call(name, detail: WiFiText.ipConfig(config)) {
            try await $0.commands.invoke(WifiCommands.setIPConfig, request, timeout: SATProtocolCaller.Timeout.long)
        }
        let update = result.response
        guard let outcome = WiFiIPUpdateOutcome(rawValue: update.outcome.rawValue) else {
            throw caller.discard(name, "ip outcome \(update.outcome.rawValue)")
        }
        // deferred and applied come only with 00, rejected and apply_failed only with 06.
        let failedOutcome = outcome == .rejected || outcome == .applyFailed
        guard failedOutcome != result.isOK else {
            throw caller.discard(name, "ip outcome \(update.outcome.rawValue) with result \(result.isOK ? "ok" : "failed")")
        }
        return WiFiIPUpdate(outcome: outcome, error: update.error)
    }

    private static func name(_ command: WiFiCommand) -> String { "wifi.\(command.name)" }

    private static func address(_ octets: [UInt8]) -> WifiIPAddress? {
        guard octets.count == 4 else { return nil }
        return WifiIPAddress(octets[0], octets[1], octets[2], octets[3])
    }
}
#endif
