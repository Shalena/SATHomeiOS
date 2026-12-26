/// Messages are carried in fragments: a 16-bit little-endian header and at least one byte of
/// data. The header of the first one is START and the size of the message, of the others the
/// offset of their data. The same rules as `common/gatt_transport/fragment.cpp` of the firmware.
enum Fragment {
	static let headerSize = 2
	/// The smallest ATT packet of 23 bytes always has room for it.
	static let minValueSize = 20
	static let maxValueSize = 512
	static let start: UInt16 = 0x8000

	/// The fragment of `message` with the data from `offset`. `valueSize` limits it with its header.
	static func make(_ message: [UInt8], from offset: Int, valueSize: Int) -> [UInt8] {
		let end = min(offset + max(minValueSize, min(valueSize, maxValueSize)) - headerSize, message.count)
		let header = offset == 0 ? start | UInt16(message.count) : UInt16(offset)
		return [UInt8(truncatingIfNeeded: header), UInt8(header >> 8)] + message[offset ..< end]
	}
}

/// Joins the fragments of incoming messages.
struct Assembly {
	enum Result: Equatable {
		case partial
		case message([UInt8])
		/// The fragment does not continue the message, which is dropped. The next START begins a new one.
		case invalid
	}

	private var size = 0
	private var bytes: [UInt8] = []

	mutating func accept(_ value: [UInt8]) -> Result {
		guard value.count > Fragment.headerSize, value.count <= Fragment.maxValueSize else { return reject() }

		let header = UInt16(value[0]) | UInt16(value[1]) << 8
		let number = Int(header & ~Fragment.start)
		if header & Fragment.start != 0 {
			guard (1 ... BLETransport.maxMessageSize).contains(number) else { return reject() }
			size = number
			bytes = []
		} else {
			guard !bytes.isEmpty, number == bytes.count else { return reject() }
		}
		guard bytes.count + value.count - Fragment.headerSize <= size else { return reject() }

		bytes += value[Fragment.headerSize...]
		guard bytes.count == size else { return .partial }

		defer { bytes = [] }
		return .message(bytes)
	}

	private mutating func reject() -> Result {
		bytes = []
		return .invalid
	}
}
