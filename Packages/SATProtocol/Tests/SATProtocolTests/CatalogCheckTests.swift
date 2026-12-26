import XCTest
import SATProtocolTesting
@testable import SATProtocol

final class CatalogCheckTests: XCTestCase {
	/// A device with a setting 200/1 `uint32`, a parameter 200/1 `int16` and a command 200/1 with
	/// a request only. Everything else does not exist.
	private let client = SATClient(transport: TestTransport { request in
		let subsystem = request[4], body = Array(request[6...])
		var answer: [UInt8]
		switch request[5] {
		case 1: answer = subsystem == 3 ? [0] : [0, 200]
		case 2: answer = [0, 1]
		case 3 where body == [200, 1]: answer = [[], [0, 7, 0x0C], [0, 4, 0], [], [0, 1]][Int(subsystem)]
		default: answer = [1]
		}
		return [UInt8(6 + answer.count), 0] + request[2 ... 4] + [request[5] | 0x80] + answer
	}, timeout: 5)

	func testRightCatalog() async throws {
		var check = CatalogCheck()
		check.add(SettingKey<UInt32>(.values, 1))
		check.add(ParameterKey<Int16>(.values, 1))
		check.add(Command<UInt8, NoData>(.values, 1))
		let report = try await check.run(on: client)
		XCTAssertEqual(report.mismatches, [:])
		XCTAssertEqual(report.unavailable, [:])
		XCTAssertEqual(report.undeclared, [])
	}

	/// The mistake that reading of one value cannot notice, and the others.
	func testWrongCatalog() async throws {
		var check = CatalogCheck()
		check.add(SettingKey<Int32>(.values, 1))
		check.add(Command<UInt8, UInt8>(.values, 1))
		check.add(ParameterKey<Int16>(.values, 2))
		check.add(error: ObjectAddress(.values, 1))
		let report = try await check.run(on: client)
		let address = ObjectAddress(.values, 1)
		XCTAssertEqual(report.mismatches, [
			.setting(address): "int32 in the catalog, uint32 in the device",
			.command(address): "response true in the catalog, false in the device",
		])
		XCTAssertEqual(report.unavailable, [.parameter(ObjectAddress(.values, 2)): .notFound, .error(address): .notFound])
		XCTAssertEqual(report.undeclared, [.parameter(address)])
	}

	/// A right declaration must not hide a wrong one of the same object, in any order.
	func testDuplicates() async throws {
		let wrong = SettingKey<Int32>(.values, 1), right = SettingKey<UInt32>(.values, 1)
		for wrongFirst in [true, false] {
			var check = CatalogCheck()
			if wrongFirst { check.add(wrong) }
			check.add(right)
			if !wrongFirst { check.add(wrong) }
			check.add(ParameterKey<Int16>(.values, 1))	// The same address in another subsystem is another object
			let report = try await check.run(on: client)
			XCTAssertEqual(report.duplicates, [.setting(wrong.address)])
			XCTAssertEqual(Array(report.mismatches.keys), [.setting(wrong.address)])
		}
		let report = try await CatalogCheck.rgbLight.run(on: client)
		XCTAssertEqual(report.duplicates, [])
	}
}
