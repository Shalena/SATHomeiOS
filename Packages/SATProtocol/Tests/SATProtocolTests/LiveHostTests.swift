#if os(macOS) || os(Linux) || os(Windows)	// iOS has no processes.
import Foundation
import XCTest
import SATCatalog
import SATProtocolTesting
@testable import SATProtocol

/// A conversation with the C++ implementation of the protocol, built for the PC.
/// SAT_PROTOCOL_HOST is the path of sat_protocol_host, see verification/protocol_vectors.
final class LiveHostTests: XCTestCase {
	/// One request in a line of hexadecimal digits, one answer in a line.
	private final class Host: @unchecked Sendable {
		private let process = Process()
		private let input = Pipe()
		private let output = Pipe()
		private var received: [UInt8] = []

		/// `variable` holds the program and maybe its arguments, separated by spaces.
		init(_ variable: String, _ arguments: [String] = []) throws {
			guard let command = ProcessInfo.processInfo.environment[variable]?.split(separator: " ").map(String.init), !command.isEmpty else { throw XCTSkip("\(variable) is not set") }

			process.executableURL = URL(fileURLWithPath: command[0])
			process.arguments = command.dropFirst() + arguments
			process.standardInput = input
			process.standardOutput = output
			try process.run()
		}

		/// The client sends one message at a time, so there is no other caller.
		func answer(to request: [UInt8]) -> [UInt8]? {
			input.fileHandleForWriting.write(Data((dump(request).filter { $0 != " " } + "\n").utf8))
			while !received.contains(UInt8(ascii: "\n")) {
				let data = output.fileHandleForReading.availableData
				if data.isEmpty { return nil }
				received += data
			}
			let end = received.firstIndex(of: UInt8(ascii: "\n"))!
			let line = String(decoding: received[..<end], as: UTF8.self).trimmingCharacters(in: .whitespaces)
			received.removeSubrange(...end)
			return line == "-" ? nil : hex(line)
		}

		deinit {
			try? input.fileHandleForWriting.close()
			process.waitUntilExit()
		}
	}

	private func connect(capacity: Int = 1024, level: Int = 3) throws -> SATClient {
		let host = try Host("SAT_PROTOCOL_HOST", ["serve", String(capacity), String(level)])
		return SATClient(transport: TestTransport { host.answer(to: $0) }, timeout: 10)
	}

	/// The result does not depend on how many pages the buffer of the device needs.
	func testPagesOfEverySize() async throws {
		let large = try connect(capacity: 4096)
		let settings = try await large.settings.readGroup(.values)
		let metadata = try await large.settings.describeGroup(.time)
		let errors = try await large.errors.readGroup(.wifi)
		XCTAssertEqual([settings.count, metadata.count, errors.count], [17, 9, 6])

		for capacity in stride(from: 40, through: 200, by: 7) {
			let client = try connect(capacity: capacity)
			let sameSettings = try await client.settings.readGroup(.values)
			XCTAssertEqual(sameSettings, settings, "\(capacity)")
			let sameMetadata = try await client.settings.describeGroup(.time)
			XCTAssertEqual(sameMetadata, metadata, "\(capacity)")
			let sameErrors = try await client.errors.readGroup(.wifi)
			XCTAssertEqual(sameErrors, errors, "\(capacity)")
		}
	}

	/// Everything that metadata promises can be read and written back with the types from it.
	func testDiscovery() async throws {
		let client = try connect()
		for group in try await client.settings.listGroups() where group != .huge {
			let ids = try await client.settings.listIDs(group)
			for id in ids {
				let address = ObjectAddress(group, id)
				let info = try await client.settings.describe(address)
				guard info.isReadable, info.dataType != .none else { continue }

				do {
					let value = try await client.settings.read(address, as: info.dataType)
					if info.isWritable { try await client.settings.write(value, to: address) }
				} catch let error as SATError {
					XCTAssertEqual(error.accessResult, .unsupported, "\(address)")
				}
			}
		}
	}

	func testWritesReadBack() async throws {
		let client = try connect()
		try await client.settings.write(24, to: TimeSettings.sntpInterval)
		let interval = try await client.settings.read(TimeSettings.sntpInterval)
		XCTAssertEqual(interval, 24)
		try await client.settings.write("time.example", to: TimeSettings.sntpServer)
		let server = try await client.settings.read(TimeSettings.sntpServer)
		XCTAssertEqual(server, "time.example")
		let error = await failure { try await client.settings.write(25, to: TimeSettings.sntpInterval) }
		XCTAssertEqual(error?.accessResult, .rejected)
		let unchanged = try await client.settings.read(TimeSettings.sntpInterval)
		XCTAssertEqual(unchanged, 24)

		let limits: [SATValue] = [.boolean(false), .int8(.min), .uint8(.max), .int16(.min), .uint16(.max), .int32(.min), .uint32(.max), .int64(.max), .uint64(0),
			.float32(-.infinity), .float64(.leastNonzeroMagnitude), .string(try WireString(String(repeating: "я", count: 49)))]
		let results = try await client.settings.writeMany(limits.enumerated().map { SettingWrite(ObjectAddress(.values, UInt8($0 + 1)), $1) })
		XCTAssertEqual(results, Array(repeating: .ok, count: 12))
		let values = try await client.settings.readMany((1 ... 12).map { ObjectAddress(.values, $0) })
		XCTAssertEqual(values.map(\.result), limits.map { .success($0) })
	}

	/// The device computes its answer from the request, so both directions are checked by its code.
	func testCommands() async throws {
		let client = try connect()
		let drawing = Drawing(shape: .line, name: "Дача", origin: Point(x: .min, y: .max), color: [255, 0, 128], corners: [Point(x: 1, y: 2), Point(x: 3, y: 4)],
			isClosed: false, points: [Point(x: 10, y: 0), Point(x: 20, y: 0), Point(x: -5, y: 0)], scale: .pi, angle: -1e300, stamp: .max)
		let summary = try await client.commands.invoke(TestCommands.summarize, drawing)
		XCTAssertEqual(summary.response.shape, .line)
		XCTAssertEqual(summary.response.name, "Дача")
		XCTAssertEqual(summary.response.count, 3)

		var added = try await client.commands.invoke(WifiCommands.addProfile, WifiAddProfile(ssid: "Office", password: "12345678"))
		XCTAssertTrue(added.isOK)
		let slot = added.response.index
		added = try await client.commands.invoke(WifiCommands.addProfile, WifiAddProfile(ssid: "Office", password: "12345678"))
		XCTAssertEqual(added.response.result, .duplicateSSID)
		var profile = try await client.commands.invoke(WifiCommands.readProfile, slot)
		XCTAssertEqual(profile.response.ssid, "Office")
		let removed = try await client.commands.invoke(WifiCommands.removeProfile, slot)
		XCTAssertTrue(removed.isOK)
		profile = try await client.commands.invoke(WifiCommands.readProfile, slot)
		XCTAssertEqual(profile.response.result, .empty)
	}

	/// The host has the real commands of Wi-Fi and time. Its settings of time are a copy made for
	/// tests, it has no parameters of time, and of the diagnostic points it has only Wi-Fi: this is
	/// not a check of the firmware.
	func testCatalogOfHost() async throws {
		let check = CatalogCheck.satCatalog
		var report = try await check.run(on: connect())
		XCTAssertEqual(report.mismatches, [:])
		let missing: [CatalogObject] = [
			TimeParameters.utc.address, TimeParameters.isValid.address, TimeParameters.source.address, TimeParameters.lastSync.address, TimeParameters.lastMeasurement.address,
		].map { .parameter($0) } + [
			SettingsErrors.load, SettingsErrors.store, SettingsErrors.flashInitialization, TimeErrors.initialization, TimeErrors.synchronization,
			BluetoothErrors.initialization, BluetoothErrors.host, BluetoothErrors.advertising, BluetoothErrors.disconnect, BluetoothErrors.transportUnavailable,
		].map { .error($0) }
		XCTAssertEqual(report.unavailable, Dictionary(uniqueKeysWithValues: missing.map { ($0, .notFound) }))
		XCTAssertTrue(report.undeclared.contains(.parameter(ObjectAddress(.measured, 1))))
		XCTAssertFalse(report.undeclared.contains(.command(WifiCommands.scan.address)))

		// With the level `service` the commands of the owner are denied, not wrong.
		report = try await check.run(on: connect(level: 2))
		XCTAssertEqual(report.mismatches, [:])
		XCTAssertEqual(report.unavailable[.command(WifiCommands.scan.address)], .denied)
		XCTAssertNil(report.unavailable[.command(WifiCommands.status.address)])
	}

	/// The catalog and the real firmware, only by reading. SAT_PROTOCOL_DEVICE is the command of a
	/// bridge to a device with the stock DEV firmware for ESP32, where every client is an owner:
	/// all objects of RGB Light must be there. DEV adds diagnostic points for tests in the
	/// groups 254 and 255.
	func testCatalogOfDevice() async throws {
		let device = try Host("SAT_PROTOCOL_DEVICE")
		let client = SATClient(transport: TestTransport { device.answer(to: $0) }, timeout: 40)
		let report = try await CatalogCheck.rgbLight.run(on: client)
		print("Undeclared:", report.undeclared)
		XCTAssertEqual(report.mismatches, [:])
		XCTAssertEqual(report.unavailable, [:])
		XCTAssertEqual(report.undeclared.filter { object in
			if case .error(let address) = object { return address.group.rawValue < 254 }
			return true
		}, [])

		// The metadata has a unit and limits too: compare them with the comments of the catalog.
		let interval = try await client.settings.describe(TimeSettings.sntpInterval.address)
		guard case .numeric(_, .uint32(1), .uint32(24), _, .hour)? = interval.description else { return XCTFail("\(interval)") }

		let light = try await client.settings.describeGroup(.lightTest).map(\.info)
		XCTAssertEqual(light.map(\.isPersistent), [false, false, false, true, true, true])
		for (now, startup) in zip(light, light.dropFirst(3)) { XCTAssertEqual(now.description, startup.description) }
		guard light.count == 6, case .numeric(_, .uint32(0), .uint32(0xFFFFFF), _, _)? = light[1].description,
			case .numeric(_, .uint8(0), .uint8(100), _, .percent)? = light[2].description else { return XCTFail("\(light)") }
	}

	/// The scenario of the manual: the clock is set by hand.
	func testManualTime() async throws {
		let client = try connect()
		try await client.settings.write(TimeMode.automatic, to: TimeSettings.mode)
		var isSet = try await client.commands.invoke(TimeCommands.setUTC, 1_782_000_000).isOK
		XCTAssertFalse(isSet)
		try await client.settings.write(TimeMode.manual, to: TimeSettings.mode)
		isSet = try await client.commands.invoke(TimeCommands.setUTC, 1_782_000_000).isOK
		XCTAssertTrue(isSet)
		let time = try await client.commands.invoke(TimeCommands.readUTC)
		XCTAssertEqual(time, .ok(1_782_000_000))
	}
}
#endif
