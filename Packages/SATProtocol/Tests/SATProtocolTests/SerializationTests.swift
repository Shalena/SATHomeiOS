import XCTest
@testable import SATProtocol

final class SerializationTests: XCTestCase {
	private var checked: Set<String> = []

	/// The bytes of C++ in both directions, every cut of them and a byte after them.
	private func check<Value: WireCodable & Equatable>(_ name: String, _ value: Value, line: UInt = #line) throws {
		let expected = Vectors.bytes(name)
		checked.insert(name)

		var writer = WireWriter()
		try writer.write(value)
		XCTAssertEqual(dump(writer.bytes), dump(expected), name, line: line)

		var reader = WireReader(expected + [0xA5])
		XCTAssertEqual(try reader.read(Value.self), value, name, line: line)
		XCTAssertEqual(reader.remaining, 1, name, line: line)
		XCTAssertThrowsError(try reader.finish(), name, line: line)

		for size in 0 ..< expected.count {
			var reader = WireReader(Array(expected.prefix(size)))
			XCTAssertThrowsError(try reader.read(Value.self), "\(name) cut to \(size)", line: line) { XCTAssertEqual($0 as? WireError, .endOfData) }
		}
	}

	func testValuesMatchCpp() throws {
		try check("bool.false", false)
		try check("bool.true", true)
		try check("int8.min", Int8.min)
		try check("int8.max", Int8.max)
		try check("uint8.max", UInt8.max)
		try check("int16.min", Int16.min)
		try check("int16.max", Int16.max)
		try check("uint16.0x1234", UInt16(0x1234))
		try check("uint16.max", UInt16.max)
		try check("int32.min", Int32.min)
		try check("int32.max", Int32.max)
		try check("uint32.0x12345678", UInt32(0x12345678))
		try check("uint32.max", UInt32.max)
		try check("int64.min", Int64.min)
		try check("int64.max", Int64.max)
		try check("uint64.0x0102030405060708", UInt64(0x0102030405060708))
		try check("uint64.max", UInt64.max)
		try check("float32.1", Float(1))
		try check("float32.negative_zero", Float(bitPattern: 0x80000000))
		try check("float32.negative_infinity", -Float.infinity)
		try check("float64.-6.5", -6.5)
		try check("string.empty", "")
		try check("string.ascii", "abc")
		try check("string.utf8", "Сад")
		try check("string.utf8", WireString("Сад"))
		try check("string.bytes", WireString(bytes: [0xFF, 1]))
		try check("enum.uint8", Shape.area)
		try check("structure", Point(x: 300, y: -300))
		try check("nested", Drawing.roof)
		try check("nested.empty", Drawing())

		// NaN is not equal to itself.
		var reader = WireReader(Vectors.bytes("float64.nan"))
		XCTAssertTrue(try reader.read(Double.self).isNaN)
		checked.insert("float64.nan")
		var zero = WireReader(Vectors.bytes("float32.negative_zero"))
		XCTAssertEqual(try zero.read(Float.self).sign, .minus)

		XCTAssertEqual(checked, Set(Vectors.shared.serialization.map(\.name)), "Vectors without a test")
	}

	private func decode<Value: WireCodable>(_ type: Value.Type, _ bytes: [UInt8]) throws -> Value {
		var reader = WireReader(bytes)
		let value = try reader.read(type)
		try reader.finish()
		return value
	}

	private func assertError<Value>(_ expected: WireError, _ body: @autoclosure () throws -> Value, line: UInt = #line) {
		XCTAssertThrowsError(try body(), line: line) { XCTAssertEqual($0 as? WireError, expected, line: line) }
	}

	private func encode<Value: WireCodable>(_ value: Value) throws -> [UInt8] {
		var writer = WireWriter()
		try writer.write(value)
		return writer.bytes
	}

	func testMalformedBytes() {
		for byte in UInt8(2) ... 255 { assertError(.invalidBool(byte), try decode(Bool.self, [byte])) }
		assertError(.endOfData, try decode(WireString.self, [0x61, 0x62]))
		assertError(.extraBytes(1), try decode(WireString.self, [0x61, 0, 0]))
		assertError(.invalidUTF8, try decode(String.self, [0xFF, 1, 0]))
		assertError(.unknownEnumValue(type: "Shape", value: "3"), try decode(Shape.self, [3]))
		XCTAssertEqual(try decode(SATUnit.self, [77]), SATUnit(rawValue: 77))	// An open set keeps an unknown number.
	}

	func testFieldLimits() throws {
		// The name has room for 8 bytes and the zero byte, points for 4 items.
		var drawing = Drawing()
		drawing.name = "12345678"
		drawing.points = Array(repeating: Point(), count: 4)
		XCTAssertEqual(try decode(Drawing.self, try encode(drawing)), drawing)

		drawing.name = "123456789"
		assertError(.stringTooLong(size: 10, capacity: 9), try encode(drawing))
		drawing.name = "Садовник"	// 8 letters, 16 bytes
		assertError(.stringTooLong(size: 17, capacity: 9), try encode(drawing))
		drawing.name = "a\0b"
		assertError(.zeroInString, try encode(drawing))
		drawing.name = ""
		drawing.points.append(Point())
		assertError(.wrongCount(5, expected: 4), try encode(drawing))
		drawing.points = []
		drawing.color = [1, 2]
		assertError(.wrongCount(2, expected: 3), try encode(drawing))

		var bytes = try encode(Drawing())
		let count = 1 + 1 + 4 + 3 + 8	// The offset of the number of points.
		bytes[count] = 5
		assertError(.wrongCount(5, expected: 4), try decode(Drawing.self, bytes + [UInt8](repeating: 0, count: 20)))
		bytes = [0] + [UInt8](repeating: 0x61, count: 9) + [0]
		assertError(.stringTooLong(size: 10, capacity: 9), try decode(Drawing.self, bytes))
	}

	func testStrings() throws {
		assertError(.zeroInString, try WireString(String("a\0")))
		assertError(.zeroInString, try "a\0".satValue)
		XCTAssertNil(try WireString(bytes: [0xC3, 0x28]).text)
		XCTAssertEqual(try WireString(bytes: [0xC3, 0x28]).description, "\u{FFFD}(")
		XCTAssertEqual(WireString("\u{FFFD}").text, "\u{FFFD}")	// Valid by itself.
		XCTAssertEqual(WireString("Сад").bytes.count, 6)
	}

	/// The type of a value is never converted, also not to a wider one.
	func testValuesKeepTheirType() throws {
		XCTAssertEqual(try SATValue.uint32(12).get(UInt32.self), 12)
		assertError(.typeMismatch(expected: .uint32, actual: .uint8), try SATValue.uint8(12).get(UInt32.self))
		assertError(.typeMismatch(expected: .int32, actual: .uint32), try SATValue.uint32(12).get(Int32.self))
		assertError(.typeMismatch(expected: .float64, actual: .float32), try SATValue.float32(1).get(Double.self))
		assertError(.typeMismatch(expected: .boolean, actual: .uint8), try SATValue.uint8(1).get(Bool.self))
		XCTAssertEqual(try SATValue.uint8(2).get(Shape.self), .area)	// The type of its number.
		assertError(.unknownEnumValue(type: "Shape", value: "9"), try SATValue.uint8(9).get(Shape.self))
		XCTAssertEqual(try SATValue.string("Lab").get(String.self), "Lab")
		assertError(.invalidUTF8, try SATValue.string(WireString(bytes: [0xFF])).get(String.self))
	}
}
