import Foundation
import XCTest
import SATProtocolTesting
@testable import SATProtocol

/// The reference messages of the C++ implementation, see verification/protocol_vectors.
struct Vectors: Decodable {
	struct Value: Decodable {
		let name: String
		let bytes: String
	}

	struct Exchange: Decodable {
		let name: String
		let request: String
		let response: String
	}

	let serialization: [Value]
	let exchanges: [Exchange]

	static let shared: Vectors = {
		let url = Bundle.module.url(forResource: "application_protocol", withExtension: "json", subdirectory: "Vectors")!
		return try! JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
	}()

	static func bytes(_ name: String) -> [UInt8] {
		hex(shared.serialization.first { $0.name == name }!.bytes)
	}

	static func exchange(_ name: String) -> (request: [UInt8], response: [UInt8]) {
		let exchange = shared.exchanges.first { $0.name == name }!
		return (hex(exchange.request), hex(exchange.response))
	}
}

func hex(_ text: String) -> [UInt8] {
	let digits = Array(text.filter { !$0.isWhitespace })
	return stride(from: 0, to: digits.count, by: 2).map { UInt8(String(digits[$0 ... $0 + 1]), radix: 16)! }
}

func dump(_ bytes: [UInt8]) -> String {
	bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
}

/// The Swift counterparts of the types in verification/protocol_vectors/objects.h.
struct Point: WireStructure, Hashable {
	var x: Int16 = 0
	var y: Int16 = 0

	static var wireFields: [WireField<Point>] { [.value(\.x), .value(\.y)] }
}

/// A closed set: a Swift enumeration also has a wire form.
enum Shape: UInt8, WireEnum {
	case none, line, area
}

struct Drawing: WireStructure, Hashable {
	var shape = Shape.none
	var name = ""
	var origin = Point()
	var color: [UInt8] = [0, 0, 0]
	var corners = [Point(), Point()]
	var isClosed = false
	var points: [Point] = []
	var scale: Float = 0
	var angle = 0.0
	var stamp: UInt64 = 0

	static var wireFields: [WireField<Drawing>] {
		[
			.value(\.shape),
			.string(\.name, capacity: 9),
			.value(\.origin),
			.array(\.color, count: 3),
			.array(\.corners, count: 2),
			.count(of: \.points, as: UInt8.self, capacity: 4),
			.value(\.isClosed),
			.items(\.points),
			.value(\.scale),
			.value(\.angle),
			.value(\.stamp),
		]
	}

	static let roof = Drawing(shape: .area, name: "roof", origin: Point(x: -1, y: 2), color: [1, 2, 3], corners: [Point(), Point(x: 300, y: -300)],
		isClosed: true, points: [Point(x: 1, y: 2), Point(x: -3, y: -4)], scale: 0.5, angle: -6.5, stamp: 0x0102030405060708)
}

struct Summary: WireStructure, Hashable {
	var shape = Shape.none
	var name = ""
	var count: UInt8 = 0
	var sum: Int32 = 0

	static var wireFields: [WireField<Summary>] { [.value(\.shape), .string(\.name, capacity: 9), .value(\.count), .value(\.sum)] }
}

extension SATGroup {
	static let values = SATGroup(rawValue: 200)
	static let described = SATGroup(rawValue: 202)
	static let huge = SATGroup(rawValue: 204)
	static let measured = SATGroup(rawValue: 210)
	static let called = SATGroup(rawValue: 220)
}

enum TestCommands {
	static let plain = Command<NoData, NoData>(.called, 1)
	static let store = Command<Drawing, NoData>(.called, 2)
	static let report = Command<NoData, Drawing>(.called, 3)
	static let summarize = Command<Drawing, Summary>(.called, 4)
	static let refuse = Command<NoData, NoData>(.called, 5)
}

/// The error of a failed operation. Anything else fails the test.
func failure<Value>(_ operation: () async throws -> Value, file: StaticString = #filePath, line: UInt = #line) async -> SATError? {
	do {
		let value = try await operation()
		XCTFail("No error: \(value)", file: file, line: line)
	} catch let error as SATError {
		return error
	} catch {
		XCTFail("Unexpected error: \(error)", file: file, line: line)
	}
	return nil
}

extension SATError {
	var accessResult: AccessResult? { if case .access(let failure) = self { return failure.result } else { return nil } }
	var refusal: ProtocolRefusal? { if case .refused(let refusal) = self { return refusal } else { return nil } }
	var responseError: WireError? { if case .invalidResponse(let error) = self { return error as? WireError } else { return nil } }
	var requestError: WireError? { if case .invalidRequest(let error) = self { return error as? WireError } else { return nil } }
	var isTimeout: Bool { if case .timeout = self { return true } else { return false } }
}
