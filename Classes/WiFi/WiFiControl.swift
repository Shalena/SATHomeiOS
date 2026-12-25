#if DEBUG
import Foundation

// Contract of the device Wi-Fi commands (group wifi = 1). Implemented by the
// SC-003 simulator and by `WiFiBluetoothControl` (real device over the SAT
// protocol); the test screen works with either.

enum WiFiOperation: UInt8, Equatable {
    case none = 0, connecting = 1, disconnecting = 2
}

struct WiFiStatus: Equatable {
    /// false with `operation == .none`: Wi-Fi is still starting or unavailable.
    var ready: Bool
    var operation: WiFiOperation
    var associated: Bool
    /// Four octets; 0.0.0.0 means no address yet.
    var ip: [UInt8] = [0, 0, 0, 0]
    /// Slot 0…3, or −1.
    var profile: Int8 = -1
    var ssid = Data()
    var bssid: [UInt8] = [0, 0, 0, 0, 0, 0]
    var rssi: Int8 = 0
    var rssiValid = false
    /// Last recorded reason; never reset, so it may belong to an older event.
    var disconnectReason: UInt16 = 0

    var hasIP: Bool { ip.contains { $0 != 0 } }
}

struct WiFiAccessPoint: Equatable {
    /// 0–32 bytes; empty for a hidden network.
    let ssid: Data
    let rssi: Int8
    let auth: UInt8
    let bssid: [UInt8]
    let channel: UInt8
}

enum WiFiScanOutcome: Equatable {
    /// Up to 16 access points; `total` may be larger and there is no continuation.
    case found(accessPoints: [WiFiAccessPoint], total: Int)
    case failed
}

enum ProfileResult: UInt8, Equatable {
    case ok = 0, invalidIndex = 1, empty = 2, damaged = 3
}

enum AddProfileResult: UInt8, Equatable {
    case added = 0, invalidCredentials = 1, duplicateSSID = 2, noFreeSlot = 3
}

/// Thrown only when the call itself failed. A refusal by the device is an
/// ordinary return value.
enum WiFiCallError: Error, Equatable {
    /// The command was not executed.
    case notFound, denied, rejected, bufferTooSmall
    /// The response was lost; the result is unknown.
    case outcomeUnknown
    /// The request did not reach the device; nothing was executed.
    case notSent(SATNotSentReason)
    /// Protocol refusal 83, 84 or 85: nothing was executed.
    case protocolRefused(UInt8)
    /// A Result the command never returns (03, 40).
    case unexpectedResult(UInt8)
}

/// `connect` return codes.
enum WiFiConnectCode {
    static let started: Int32 = 0
    static let invalidIndex: Int32 = 0x102
    static let notNow: Int32 = 0x103
    static let emptySlot: Int32 = 0x105
}

/// `readWiFiError` sources and states.
enum WiFiErrorSource {
    static let start: UInt8 = 1
    static let connect: UInt8 = 5
    static let scan: UInt8 = 6
}

enum WiFiErrorState {
    static let none: UInt8 = 0
    static let failed: UInt8 = 1
    static let timeout: UInt8 = 4
    static let readFailed: UInt8 = 5
    static let requestFailed: UInt8 = 7
    static let disconnected: UInt8 = 8

    static func name(_ state: UInt8) -> String {
        switch state {
        case none: "none"
        case failed: "failed"
        case timeout: "timeout"
        case readFailed: "read_failed"
        case requestFailed: "request_failed"
        case disconnected: "disconnected"
        default: "\(state)"
        }
    }
}

@MainActor
protocol WiFiControlling: AnyObject {
    func status() async throws -> WiFiStatus
    func scan() async throws -> WiFiScanOutcome
    func connect(slot: UInt8) async throws -> Int32
    func disconnect() async throws -> Bool
    func readProfile(slot: UInt8) async throws -> (result: ProfileResult, ssid: Data)
    func addProfile(ssid: Data, password: String) async throws -> (result: AddProfileResult, slot: UInt8?)
    func removeProfile(slot: UInt8) async throws -> ProfileResult
    func readWiFiError(source: UInt8) async throws -> UInt8
}

/// The only credential checks, shared by the screen and the simulator.
/// Lengths are in UTF-8 bytes; SSIDs are compared byte by byte.
enum WiFiCredentials {
    /// 1–32 bytes, no zero byte.
    static func isValidSSID(_ ssid: Data) -> Bool {
        (1...32).contains(ssid.count) && !ssid.contains(0)
    }

    /// Empty (open network), 8–63 bytes, or exactly 64 hex digits; no zero byte.
    static func isValidPassword(_ password: String) -> Bool {
        let bytes = Array(password.utf8)
        if bytes.isEmpty { return true }
        if bytes.contains(0) { return false }
        if (8...63).contains(bytes.count) { return true }
        return bytes.count == 64 && bytes.allSatisfy(isHexDigit)
    }

    static func isValid(ssid: Data, password: String) -> Bool {
        isValidSSID(ssid) && isValidPassword(password)
    }

    private static func isHexDigit(_ byte: UInt8) -> Bool {
        (0x30...0x39).contains(byte) || (0x41...0x46).contains(byte) || (0x61...0x66).contains(byte)
    }
}

enum WiFiAuth {
    static let open: UInt8 = 0
    static let owe: UInt8 = 9
    private static let enterprise: Set<UInt8> = [5, 10, 14, 15, 16]

    static func isEnterprise(_ auth: UInt8) -> Bool { enterprise.contains(auth) }
    static func needsPassword(_ auth: UInt8) -> Bool { auth != open && auth != owe }

    /// Unknown codes are shown as a number.
    static func name(_ auth: UInt8) -> String {
        switch auth {
        case 0: "OPEN"
        case 1: "WEP"
        case 2: "WPA"
        case 3: "WPA2"
        case 4: "WPA/WPA2"
        case 5: "WPA2 Enterprise"
        case 6: "WPA3"
        case 7: "WPA2/WPA3"
        case 8: "WAPI"
        case 9: "OWE"
        case 10: "WPA3 Enterprise 192"
        case 11: "WPA3 EXT PSK"
        case 12: "WPA3 EXT PSK mixed"
        case 13: "DPP"
        case 14: "WPA3 Enterprise"
        case 15: "WPA2/WPA3 Enterprise"
        case 16: "WPA Enterprise"
        case 17: "невідомо"
        default: "\(auth)"
        }
    }
}

enum WiFiText {
    /// UTF-8 text, or HEX when the bytes are not valid UTF-8.
    static func ssid(_ ssid: Data) -> String {
        if let text = String(data: ssid, encoding: .utf8) { return text }
        return "HEX " + ssid.map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    static func ip(_ octets: [UInt8]) -> String {
        octets.map(String.init).joined(separator: ".")
    }

    static func hex(_ code: Int32) -> String {
        "0x" + String(code, radix: 16, uppercase: true)
    }
}

/// Access points merged by SSID and security for the found-networks list.
struct WiFiNetworkGroup: Identifiable, Equatable {
    let ssid: Data
    let auth: UInt8
    /// Strongest signal among the merged access points.
    let rssi: Int8
    /// Channel of the strongest access point.
    let channel: UInt8
    let accessPointCount: Int

    var id: String { ssid.map { String(format: "%02X", $0) }.joined() + "-\(auth)" }
    var isHidden: Bool { ssid.isEmpty }

    /// One row per SSID and security, strongest signal first.
    static func groups(_ accessPoints: [WiFiAccessPoint]) -> [WiFiNetworkGroup] {
        var merged: [String: WiFiNetworkGroup] = [:]
        var order: [String] = []
        for point in accessPoints {
            let candidate = WiFiNetworkGroup(ssid: point.ssid, auth: point.auth, rssi: point.rssi,
                                             channel: point.channel, accessPointCount: 1)
            if let existing = merged[candidate.id] {
                let stronger = point.rssi > existing.rssi
                merged[candidate.id] = WiFiNetworkGroup(ssid: point.ssid, auth: point.auth,
                                                        rssi: stronger ? point.rssi : existing.rssi,
                                                        channel: stronger ? point.channel : existing.channel,
                                                        accessPointCount: existing.accessPointCount + 1)
            } else {
                merged[candidate.id] = candidate
                order.append(candidate.id)
            }
        }
        return order.compactMap { merged[$0] }.sorted { $0.rssi > $1.rssi }
    }
}
#endif
