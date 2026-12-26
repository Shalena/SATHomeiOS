import SATProtocol

/// Commands of WifiManager, Golosock_lib/platform/esp32/wifi_manager/wifi_manager_commands.h.
/// A profile is addressed by its slot, 0...3.
public enum WifiCommands {
	public static let status = Command<NoData, WifiStatus>(.wifi, 1)
	/// Takes several seconds.
	public static let scan = Command<NoData, WifiScan>(.wifi, 2)
	/// The slot; the response is an ESP-IDF error code. `ok` means that the attempt has
	/// started: its outcome is in `status`.
	public static let connect = Command<UInt8, Int32>(.wifi, 3)
	public static let disconnect = Command<NoData, NoData>(.wifi, 4)
	public static let readProfile = Command<UInt8, WifiProfile>(.wifi, 5)
	public static let addProfile = Command<WifiAddProfile, WifiAddedProfile>(.wifi, 6)
	public static let removeProfile = Command<UInt8, WifiProfileResult>(.wifi, 7)
	public static let readIPConfig = Command<NoData, WifiIPConfig>(.wifi, 8)
	/// During a connection attempt the answer comes after its end, maybe after 15 s or more.
	public static let setIPConfig = Command<WifiIPConfig, WifiIPUpdate>(.wifi, 9)
}

/// Diagnostic points of WifiManager, `WifiErrorSource` in
/// Golosock_lib/platform/esp32/wifi_manager/wifi_manager.h.
public enum WifiErrors {
	/// The start of the Wi-Fi station and its restart between connections.
	public static let initialization = ObjectAddress(.wifi, 1)
	/// Loading of the saved profiles.
	public static let profilesStorage = ObjectAddress(.wifi, 2)
	/// Loading of the saved IP configuration.
	public static let ipStorage = ObjectAddress(.wifi, 3)
	/// Applying the IP configuration.
	public static let ipApply = ObjectAddress(.wifi, 4)
	/// The last connection attempt, or the loss of the connection.
	public static let connection = ObjectAddress(.wifi, 5)
	/// The last scan.
	public static let scan = ObjectAddress(.wifi, 6)
}

/// An IPv4 address: 192.0.2.10 has the octets 192, 0, 2, 10.
public struct WifiIPAddress: WireStructure, Hashable, CustomStringConvertible {
	public private(set) var octets: [UInt8] = [0, 0, 0, 0]

	/// 0.0.0.0
	public init() {}

	public init(_ a: UInt8, _ b: UInt8, _ c: UInt8, _ d: UInt8) {
		octets = [a, b, c, d]
	}

	/// `nil` unless the text has the form 192.0.2.10.
	public init?(_ text: String) {
		let parts = text.split(separator: ".", omittingEmptySubsequences: false)
		let octets = parts.compactMap { part in part.allSatisfy(\.isNumber) ? UInt8(part) : nil }
		guard parts.count == 4, octets.count == 4 else { return nil }

		self.octets = octets
	}

	public var description: String { octets.map(String.init).joined(separator: ".") }

	public static var wireFields: [WireField<WifiIPAddress>] {
		[.array(\.octets, count: 4)]
	}
}

/// `WifiStatusResponse`.
public struct WifiStatus: WireStructure, Hashable {
	public var isReady = false
	public var operation = WifiOperation.none
	public var isAssociated = false
	public var ip = WifiIPAddress()
	/// The slot of the last connection attempt, -1 without one.
	public var profile: Int8 = -1
	public var ssid = WireString()
	public var bssid = [UInt8](repeating: 0, count: 6)
	/// dBm, meaningful only with `isRSSIValid`.
	public var rssi: Int8 = 0
	public var isRSSIValid = false
	/// The number of the ESP-IDF driver.
	public var disconnectReason: UInt16 = 0

	public init() {}

	public static var wireFields: [WireField<WifiStatus>] {
		[
			.value(\.isReady),
			.value(\.operation),
			.value(\.isAssociated),
			.value(\.ip),
			.value(\.profile),
			.string(\.ssid, capacity: 33),
			.array(\.bssid, count: 6),
			.value(\.rssi),
			.value(\.isRSSIValid),
			.value(\.disconnectReason),
		]
	}
}

/// `WifiScanResponse`.
public struct WifiScan: WireStructure, Hashable {
	/// The number of networks found, maybe more than the 16 that `networks` can hold.
	public var total: UInt16 = 0
	public var networks: [WifiNetwork] = []

	public init() {}

	public static var wireFields: [WireField<WifiScan>] {
		[.count(of: \.networks, as: UInt16.self, capacity: 16), .value(\.total), .items(\.networks)]
	}
}

/// `WifiManager::Scan_result`. A hidden network has an empty SSID.
public struct WifiNetwork: WireStructure, Hashable {
	public var ssid = WireString()
	/// dBm
	public var rssi: Int8 = 0
	public var security = WifiSecurity.open
	public var bssid = [UInt8](repeating: 0, count: 6)
	public var channel: UInt8 = 0

	public init() {}

	public static var wireFields: [WireField<WifiNetwork>] {
		[.string(\.ssid, capacity: 33), .value(\.rssi), .value(\.security), .array(\.bssid, count: 6), .value(\.channel)]
	}
}

/// `WifiProfileResponse`.
public struct WifiProfile: WireStructure, Hashable {
	public var result = WifiProfileResult.ok
	/// Empty unless `result` is `ok`.
	public var ssid = WireString()

	public init() {}

	public static var wireFields: [WireField<WifiProfile>] {
		[.value(\.result), .string(\.ssid, capacity: 33)]
	}
}

/// `WifiAddProfileRequest`. Neither `print` nor `dump` shows the password.
public struct WifiAddProfile: WireStructure, Hashable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
	/// At most 32 bytes.
	public var ssid = WireString()
	/// Empty for an open network, 8...63 bytes, or 64 hexadecimal digits of a key.
	public var password = ""

	public init() {}

	public init(ssid: WireString, password: String) {
		self.ssid = ssid
		self.password = password
	}

	public var description: String { "WifiAddProfile(ssid: \(ssid), password: hidden)" }
	public var debugDescription: String { description }
	public var customMirror: Mirror { Mirror(self, children: ["ssid": ssid, "password": "hidden"]) }

	public static var wireFields: [WireField<WifiAddProfile>] {
		[.string(\.ssid, capacity: 33), .string(\.password, capacity: 65)]
	}
}

/// `WifiAddProfileResponse`.
public struct WifiAddedProfile: WireStructure, Hashable {
	public var result = WifiAddProfileResult.added
	/// The slot, meaningful only for `added`.
	public var index: UInt8 = 0

	public init() {}

	public static var wireFields: [WireField<WifiAddedProfile>] {
		[.value(\.result), .value(\.index)]
	}
}

/// `WifiIpConfig`. The addresses are also kept in the DHCP mode.
public struct WifiIPConfig: WireStructure, Hashable {
	public var mode = WifiIPMode.dhcp
	public var ip = WifiIPAddress()
	public var netmask = WifiIPAddress()
	public var gateway = WifiIPAddress()
	public var dns = WifiIPAddress()

	/// DHCP.
	public init() {}

	/// A static address.
	public init(ip: WifiIPAddress, netmask: WifiIPAddress, gateway: WifiIPAddress, dns: WifiIPAddress) {
		mode = .staticIP
		self.ip = ip
		self.netmask = netmask
		self.gateway = gateway
		self.dns = dns
	}

	public static var wireFields: [WireField<WifiIPConfig>] {
		[.value(\.mode), .value(\.ip), .value(\.netmask), .value(\.gateway), .value(\.dns)]
	}
}

/// `WifiIpUpdateResponse`.
public struct WifiIPUpdate: WireStructure, Hashable {
	public var outcome = WifiIPOutcome.rejected
	/// An ESP-IDF error code, 0 for `deferred` and `applied`.
	public var error: Int32 = 0

	public init() {}

	public static var wireFields: [WireField<WifiIPUpdate>] {
		[.value(\.outcome), .value(\.error)]
	}
}

// ---- Enumerations of WifiManager ----

/// `WifiManager::Operation`.
public struct WifiOperation: WireEnum {
	public let rawValue: UInt8

	public init(rawValue: UInt8) {
		self.rawValue = rawValue
	}

	public static let none = WifiOperation(rawValue: 0)
	public static let connecting = WifiOperation(rawValue: 1)
	public static let disconnecting = WifiOperation(rawValue: 2)
}

/// `WifiManager::ProfileResult`.
public struct WifiProfileResult: WireEnum {
	public let rawValue: UInt8

	public init(rawValue: UInt8) {
		self.rawValue = rawValue
	}

	public static let ok = WifiProfileResult(rawValue: 0)
	public static let invalidIndex = WifiProfileResult(rawValue: 1)
	public static let empty = WifiProfileResult(rawValue: 2)
	public static let damaged = WifiProfileResult(rawValue: 3)
}

/// `WifiManager::AddProfileResult`.
public struct WifiAddProfileResult: WireEnum {
	public let rawValue: UInt8

	public init(rawValue: UInt8) {
		self.rawValue = rawValue
	}

	public static let added = WifiAddProfileResult(rawValue: 0)
	public static let invalidCredentials = WifiAddProfileResult(rawValue: 1)
	public static let duplicateSSID = WifiAddProfileResult(rawValue: 2)
	public static let noFreeSlot = WifiAddProfileResult(rawValue: 3)
}

/// `WifiManager::Ip_mode`.
public struct WifiIPMode: WireEnum {
	public let rawValue: UInt8

	public init(rawValue: UInt8) {
		self.rawValue = rawValue
	}

	public static let dhcp = WifiIPMode(rawValue: 0)
	public static let staticIP = WifiIPMode(rawValue: 1)
}

/// `WifiManager::Ip_update`. `deferred` applies to the next connection; after `applyFailed`
/// the configuration is saved but not in use.
public struct WifiIPOutcome: WireEnum {
	public let rawValue: UInt8

	public init(rawValue: UInt8) {
		self.rawValue = rawValue
	}

	public static let rejected = WifiIPOutcome(rawValue: 0)
	public static let deferred = WifiIPOutcome(rawValue: 1)
	public static let applied = WifiIPOutcome(rawValue: 2)
	public static let applyFailed = WifiIPOutcome(rawValue: 3)
}

/// `WifiManager::Auth_mode`.
public struct WifiSecurity: WireEnum {
	public let rawValue: UInt8

	public init(rawValue: UInt8) {
		self.rawValue = rawValue
	}

	public static let open = WifiSecurity(rawValue: 0)
	public static let wep = WifiSecurity(rawValue: 1)
	public static let wpaPSK = WifiSecurity(rawValue: 2)
	public static let wpa2PSK = WifiSecurity(rawValue: 3)
	public static let wpaWPA2PSK = WifiSecurity(rawValue: 4)
	public static let enterprise = WifiSecurity(rawValue: 5)
	public static let wpa3PSK = WifiSecurity(rawValue: 6)
	public static let wpa2WPA3PSK = WifiSecurity(rawValue: 7)
	public static let wapiPSK = WifiSecurity(rawValue: 8)
	public static let owe = WifiSecurity(rawValue: 9)
	public static let wpa3Enterprise192 = WifiSecurity(rawValue: 10)
	public static let wpa3ExtPSK = WifiSecurity(rawValue: 11)
	public static let wpa3ExtPSKMixedMode = WifiSecurity(rawValue: 12)
	public static let dpp = WifiSecurity(rawValue: 13)
	public static let wpa3Enterprise = WifiSecurity(rawValue: 14)
	public static let wpa2WPA3Enterprise = WifiSecurity(rawValue: 15)
	public static let wpaEnterprise = WifiSecurity(rawValue: 16)
	public static let unknown = WifiSecurity(rawValue: 17)
}
