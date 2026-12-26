import XCTest
@testable import SATBluetooth

/// Fragments and SAT Data against Vectors/gatt.vectors.json.
final class FormatTests: XCTestCase {
	private struct Vectors: Decodable {
		struct Advertising: Decodable {
			struct Data: Decodable { let productId: UInt16, serialNumber: UInt32, deviceFlags: UInt8, homeHint: UInt16, protocolVersion: UInt8 }
			let scanResponseHex: String, satData: Data?
		}
		struct RX: Decodable {
			struct Fragment: Decodable { let hex: String, att: Int }
			let id: String, channel: String, fragments: [Fragment], messageHex: String?
		}
		struct TX: Decodable { let id: String, mtu: Int, messageHex: String, indications: [String] }
		let advertising: [Advertising], rx: [RX], tx: [TX]
	}

	private func vectors() throws -> Vectors {
		let url = try XCTUnwrap(Bundle.module.url(forResource: "gatt.vectors", withExtension: "json", subdirectory: "Vectors"))
		return try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
	}

	private func split(_ message: [UInt8], _ valueSize: Int) -> [[UInt8]] {
		var fragments: [[UInt8]] = [], offset = 0
		while offset < message.count {
			fragments.append(Fragment.make(message, from: offset, valueSize: valueSize))
			offset += fragments.last!.count - 2
		}
		return fragments
	}

	func testVectors() throws {
		let vectors = try vectors()
		XCTAssertEqual(vectors.tx.count, 2)
		for vector in vectors.tx {
			XCTAssertEqual(split(bytes(vector.messageHex), vector.mtu - 3), vector.indications.map(bytes), vector.id)
		}

		let open = vectors.rx.filter { $0.channel == "open" }
		XCTAssertEqual(open.count, 6)
		for vector in open {
			var assembly = Assembly(), message: [UInt8]?
			for fragment in vector.fragments {
				let result = assembly.accept(bytes(fragment.hex))
				XCTAssertEqual(result == .invalid, fragment.att != 0, "\(vector.id) \(fragment.hex)")
				if case .message(let whole) = result { message = whole }
			}
			XCTAssertEqual(message, vector.messageHex.map(bytes), vector.id)
		}
	}

	func testEverySize() {
		for valueSize in [20, 182, 244, 253, 512] {
			for size in 1 ... BLETransport.maxMessageSize {
				let message = (0 ..< size).map { UInt8(truncatingIfNeeded: $0 &* 7) }
				let fragments = split(message, valueSize)
				XCTAssertLessThanOrEqual(fragments.map(\.count).max()!, valueSize)

				var assembly = Assembly()
				for fragment in fragments.dropLast() { XCTAssertEqual(assembly.accept(fragment), .partial) }
				XCTAssertEqual(assembly.accept(fragments.last!), .message(message))
			}
		}
		// A phone without a connection may tell any limit.
		XCTAssertEqual(Fragment.make([1, 2], from: 0, valueSize: 0), [2, 0x80, 1, 2])
		XCTAssertEqual(Fragment.make([UInt8](repeating: 0, count: 1024), from: 0, valueSize: 9999).count, 512)
	}

	func testInvalidFragments() {
		for wrong in ["", "05", "05 80", "00 80 41", "01 84 41", "01 80 41 42", "00 00 43", "02 00 43", "04 00 43", "03 00 43 44 45"] {
			var assembly = Assembly()
			XCTAssertEqual(assembly.accept(bytes("05 80 41 41 41")), .partial)
			XCTAssertEqual(assembly.accept(bytes(wrong)), .invalid, wrong)
			XCTAssertEqual(assembly.accept(bytes("03 00 43 44")), .invalid, "\(wrong): the message must be dropped")
			XCTAssertEqual(assembly.accept(bytes("01 80 45")), .message([0x45]))
		}
		var assembly = Assembly()
		XCTAssertEqual(assembly.accept([0, 0x84] + [UInt8](repeating: 0, count: 511)), .invalid)
	}

	func testAdvertisement() throws {
		var checked = 0
		for vector in try vectors().advertising {
			guard let expected = vector.satData else { continue }
			let data = Array(bytes(vector.scanResponseHex)[18...])	// Length, type and UUID go first.
			let advertisement = try XCTUnwrap(SATAdvertisement(serviceData: data))
			XCTAssertEqual(advertisement.productID, expected.productId)
			XCTAssertEqual(advertisement.serialNumber, expected.serialNumber)
			XCTAssertEqual(advertisement.flags.rawValue, expected.deviceFlags)
			XCTAssertEqual(advertisement.homeHint, expected.homeHint)
			XCTAssertEqual(advertisement.protocolVersion, expected.protocolVersion)
			checked += 1
		}
		XCTAssertEqual(checked, 1)

		// The board in GATT_Transport.md, then other fields.
		var data = bytes("01 05 04 01 00 00 FF 00 00 00 01 00 00")
		var advertisement = try XCTUnwrap(SATAdvertisement(serviceData: data))
		XCTAssertEqual(advertisement.deviceClass, 1)
		XCTAssertEqual(advertisement.model, 5)
		XCTAssertEqual(advertisement.serialNumber, 0xFF00_0001)
		XCTAssertTrue(advertisement.isValid)

		data[7] = 0x03
		data[8] = 0x34
		data[9] = 0x12
		advertisement = try XCTUnwrap(SATAdvertisement(serviceData: data + [1, 2]))
		XCTAssertEqual(advertisement.homeHint, 0x1234)
		XCTAssertEqual(advertisement.flags, [.claimed, .onboardingOpen])
		XCTAssertFalse(advertisement.isValid)
		advertisement.flags = .claimed
		XCTAssertTrue(advertisement.isValid)
		advertisement.serialNumber = 0
		XCTAssertFalse(advertisement.isValid)

		XCTAssertNil(SATAdvertisement(serviceData: Array(data.dropLast())))
		XCTAssertNil(SATAdvertisement(serviceData: [2] + data.dropFirst()))
		XCTAssertNil(SATAdvertisement(serviceData: []))
	}
}
