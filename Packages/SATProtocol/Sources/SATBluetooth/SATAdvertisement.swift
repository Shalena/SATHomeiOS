import SATProtocol

/// What a SAT device says about itself before a connection: SAT Data of BLE Discovery, format 1.
///
/// Nobody has proved that this is true. It helps to choose a device, not to trust it.
public struct SATAdvertisement: Hashable, Sendable {
	/// The class of the device and the model within the class.
	public var productID: UInt16
	/// The permanent number of the device. 0 means not assigned, `0xFF000000` and above are
	/// devices of developers.
	public var serialNumber: UInt32
	public var flags: Flags
	/// A hint which home the device belongs to, 0 if none.
	public var homeHint: UInt16
	public var protocolVersion: UInt8

	public struct Flags: OptionSet, Hashable, Sendable {
		public let rawValue: UInt8
		public init(rawValue: UInt8) { self.rawValue = rawValue }

		public static let claimed			= Flags(rawValue: 1 << 0)
		public static let onboardingOpen	= Flags(rawValue: 1 << 1)
		public static let coordinator		= Flags(rawValue: 1 << 2)
		public static let wifiConfigured	= Flags(rawValue: 1 << 3)
		public static let lanAvailable		= Flags(rawValue: 1 << 4)
		public static let fault				= Flags(rawValue: 1 << 5)
		public static let updating			= Flags(rawValue: 1 << 6)
	}

	public var deviceClass: UInt8 { UInt8(productID >> 10) }
	public var model: UInt16 { productID & 0x3FF }

	/// `false` if the device must not be offered for adding: it has no number, or it says both
	/// that it has an owner and that it waits for one.
	public var isValid: Bool { serialNumber != 0 && !flags.isSuperset(of: [.claimed, .onboardingOpen]) }

	/// `nil` if the format is not 1 or the data is too short. More bytes than expected are fine.
	public init?(serviceData: [UInt8]) {
		var reader = WireReader(serviceData)
		guard serviceData.count >= 13, serviceData[0] == 1,
			(try? reader.read(UInt8.self)) != nil,
			let productID = try? reader.read(UInt16.self),
			let serialNumber = try? reader.read(UInt32.self),
			let flags = try? reader.read(UInt8.self),
			let homeHint = try? reader.read(UInt16.self),
			let protocolVersion = try? reader.read(UInt8.self) else { return nil }

		self.productID = productID
		self.serialNumber = serialNumber
		self.flags = Flags(rawValue: flags)
		self.homeHint = homeHint
		self.protocolVersion = protocolVersion
	}
}
