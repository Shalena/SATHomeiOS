import SATProtocol

/// Commands of the time subsystem, Golosock_lib/common/time/time_commands.h. The time is a Unix
/// timestamp: whole seconds, UTC.
public enum TimeCommands {
	/// `failed` with 0: the time has not been set since the start of the device.
	public static let readUTC = Command<NoData, Int64>(.time, 1)
	/// `failed`: the mode is automatic, or the time is not within 1970...2199.
	public static let setUTC = Command<Int64, NoData>(.time, 2)
}

/// Settings of the time subsystem. A priority of 0 excludes the source from automatic choice.
public enum TimeSettings {
	public static let mode = SettingKey<TimeMode>(.time, 1)
	public static let priorityOther = SettingKey<UInt8>(.time, 2)
	public static let prioritySNTP = SettingKey<UInt8>(.time, 3)
	public static let priorityPhone = SettingKey<UInt8>(.time, 4)
	public static let priorityCoordinator = SettingKey<UInt8>(.time, 5)
	public static let priorityGPS = SettingKey<UInt8>(.time, 6)
	public static let priorityRTC = SettingKey<UInt8>(.time, 7)
	/// The address of the SNTP server, at most 253 bytes.
	public static let sntpServer = SettingKey<String>(.time, 8)
	/// Hours, 1...24.
	public static let sntpInterval = SettingKey<UInt32>(.time, 9)
}

/// What the clock of the device shows, Golosock_lib/common/time/time_parameters.h. The moments are
/// Unix timestamps: whole seconds, UTC. While `isValid` is `false`, the others are 0 and mean
/// nothing. Read them together, by `readGroup(.time)`.
public enum TimeParameters {
	public static let utc = ParameterKey<Int64>(.time, 1)
	/// `false`: the time has not been set since the start of the device.
	public static let isValid = ParameterKey<Bool>(.time, 2)
	/// Who set the time last, by hand included.
	public static let source = ParameterKey<TimeSource>(.time, 3)
	/// When that happened, on the present clock.
	public static let lastSync = ParameterKey<Int64>(.time, 4)
	/// When the source measured the time it gave. It is earlier than `lastSync` if the device
	/// took a measurement that the source already had.
	public static let lastMeasurement = ParameterKey<Int64>(.time, 5)
}

/// Diagnostic points of the SNTP client, `ntp::Source` in Golosock_lib/common/sntp/ntp_clock.h.
public enum TimeErrors {
	/// The start of the SNTP client.
	public static let initialization = ObjectAddress(.time, 1)
	/// Synchronization with the server.
	public static let synchronization = ObjectAddress(.time, 2)
}

/// `TimeService::Mode`.
public struct TimeMode: WireEnum {
	public let rawValue: UInt8

	public init(rawValue: UInt8) {
		self.rawValue = rawValue
	}

	/// The device accepts the time only from `TimeCommands.setUTC`.
	public static let manual = TimeMode(rawValue: 0)
	public static let automatic = TimeMode(rawValue: 1)
}

/// `TimeSourceType`.
public struct TimeSource: WireEnum {
	public let rawValue: UInt8

	public init(rawValue: UInt8) {
		self.rawValue = rawValue
	}

	public static let other = TimeSource(rawValue: 0)
	public static let rtc = TimeSource(rawValue: 1)
	public static let manual = TimeSource(rawValue: 2)
	public static let sntp = TimeSource(rawValue: 3)
	public static let phone = TimeSource(rawValue: 4)
	public static let coordinator = TimeSource(rawValue: 5)
	public static let gps = TimeSource(rawValue: 6)
}
