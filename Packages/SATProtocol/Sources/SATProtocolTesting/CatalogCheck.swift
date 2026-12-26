import SATCatalog
import SATProducts
import SATProtocol

/// A declared object of a device.
public enum CatalogObject: Hashable, Sendable {
	case setting(ObjectAddress)
	case parameter(ObjectAddress)
	case error(ObjectAddress)
	case command(ObjectAddress)
}

/// What a device says about the declarations of a catalog.
public struct CatalogReport: Sendable {
	/// The type or the form differs. This is always a mistake: the catalog does not belong to
	/// this firmware.
	public internal(set) var mismatches: [CatalogObject: String] = [:]
	/// The device refused to describe the object: `notFound` or `denied`. It may be right for
	/// this product, build profile or access level; the caller knows what must be there.
	public internal(set) var unavailable: [CatalogObject: AccessResult] = [:]
	/// Objects of the device, available to this client, that the catalog does not declare.
	public internal(set) var undeclared: Set<CatalogObject> = []
	/// Objects declared more than once. This is always a mistake, even if the types are equal.
	public internal(set) var duplicates: Set<CatalogObject> = []
}

/// Compares declarations in Swift with a device over its real connection. It only reads
/// metadata, lists and diagnostic points, so it changes nothing in the device.
///
/// The fields of command structures are not in the metadata: only known bytes can check them.
public struct CatalogCheck: Sendable {
	/// Returns the difference, if any.
	private typealias Check = @Sendable (SATClient) async throws -> String?
	private var checks: [(object: CatalogObject, check: Check)] = []

	public init() {}

	public mutating func add<Value>(_ key: SettingKey<Value>) {
		checks.append((.setting(key.address), { difference(Value.dataType, try await $0.settings.describe(key.address).dataType) }))
	}

	public mutating func add<Value>(_ key: ParameterKey<Value>) {
		checks.append((.parameter(key.address), { difference(Value.dataType, try await $0.parameters.describe(key.address).dataType) }))
	}

	public mutating func add<Request, Response>(_ command: Command<Request, Response>) {
		checks.append((.command(command.address), {
			let info = try await $0.commands.describe(command.address)
			return difference(Request.self != NoData.self, info.hasRequest, "request ") ?? difference(Response.self != NoData.self, info.hasResponse, "response ")
		}))
	}

	public mutating func add(error address: ObjectAddress) {
		checks.append((.error(address), { _ = try await $0.errors.read(address); return nil }))
	}

	public func run(on client: SATClient) async throws -> CatalogReport {
		var report = CatalogReport()
		var declared: Set<CatalogObject> = []
		for (object, check) in checks {
			if !declared.insert(object).inserted { report.duplicates.insert(object) }
			do {
				if let difference = try await check(client) { report.mismatches[object] = difference }
			}
			catch SATError.access(let failure) { report.unavailable[object] = failure.result }
		}

		var existing: Set<CatalogObject> = []
		for group in try await client.settings.listGroups() {
			for id in try await client.settings.listIDs(group) { existing.insert(.setting(ObjectAddress(group, id))) }
		}
		for group in try await client.parameters.listGroups() {
			for id in try await client.parameters.listIDs(group) { existing.insert(.parameter(ObjectAddress(group, id))) }
		}
		for group in try await client.errors.listGroups() {
			for id in try await client.errors.listIDs(group) { existing.insert(.error(ObjectAddress(group, id))) }
		}
		for group in try await client.commands.listGroups() {
			for id in try await client.commands.listIDs(group) { existing.insert(.command(ObjectAddress(group, id))) }
		}
		report.undeclared = existing.subtracting(declared)
		return report
	}
}

private func difference<Value: Equatable>(_ declared: Value, _ actual: Value, _ name: String = "") -> String? {
	declared == actual ? nil : "\(name)\(declared) in the catalog, \(actual) in the device"
}

extension CatalogCheck {
	/// All declarations of SATCatalog, common to all products.
	public static var satCatalog: CatalogCheck {
		var check = CatalogCheck()

		check.add(TimeSettings.mode)
		check.add(TimeSettings.priorityOther)
		check.add(TimeSettings.prioritySNTP)
		check.add(TimeSettings.priorityPhone)
		check.add(TimeSettings.priorityCoordinator)
		check.add(TimeSettings.priorityGPS)
		check.add(TimeSettings.priorityRTC)
		check.add(TimeSettings.sntpServer)
		check.add(TimeSettings.sntpInterval)

		check.add(TimeParameters.utc)
		check.add(TimeParameters.isValid)
		check.add(TimeParameters.source)
		check.add(TimeParameters.lastSync)
		check.add(TimeParameters.lastMeasurement)

		check.add(TimeCommands.readUTC)
		check.add(TimeCommands.setUTC)
		check.add(WifiCommands.status)
		check.add(WifiCommands.scan)
		check.add(WifiCommands.connect)
		check.add(WifiCommands.disconnect)
		check.add(WifiCommands.readProfile)
		check.add(WifiCommands.addProfile)
		check.add(WifiCommands.removeProfile)
		check.add(WifiCommands.readIPConfig)
		check.add(WifiCommands.setIPConfig)

		let errors = [
			WifiErrors.initialization, WifiErrors.profilesStorage, WifiErrors.ipStorage, WifiErrors.ipApply, WifiErrors.connection, WifiErrors.scan,
			SettingsErrors.load, SettingsErrors.store, SettingsErrors.flashInitialization,
			TimeErrors.initialization, TimeErrors.synchronization,
			BluetoothErrors.initialization, BluetoothErrors.host, BluetoothErrors.advertising, BluetoothErrors.disconnect, BluetoothErrors.transportUnavailable,
		]
		for error in errors { check.add(error: error) }

		return check
	}

	/// RGB Light: the common declarations and its own.
	public static var rgbLight: CatalogCheck {
		var check = satCatalog

		check.add(RGBLightSettings.isOn)
		check.add(RGBLightSettings.color)
		check.add(RGBLightSettings.brightness)
		check.add(RGBLightSettings.startupIsOn)
		check.add(RGBLightSettings.startupColor)
		check.add(RGBLightSettings.startupBrightness)
		check.add(error: RGBLightErrors.initialization)
		check.add(error: RGBLightErrors.output)

		return check
	}
}
