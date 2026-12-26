/// A structure described by one list of its fields, the counterpart of `WireFields<T>` of the
/// firmware. The list gives both directions, and its order is the order in a message.
///
///	struct Report: WireStructure {
///		var name = WireString()
///		var values: [Int32] = []
///
///		static var wireFields: [WireField<Report>] {
///			[.string(\.name, capacity: 17), .count(of: \.values, as: UInt8.self, capacity: 8), .items(\.values)]
///		}
///	}
///
/// The fields need initial values, because decoding starts from `init()`. The compiler does not
/// notice a field missing in the list: check every published structure against known bytes.
public protocol WireStructure: WireCodable {
	init()
	static var wireFields: [WireField<Self>] { get }
}

extension WireStructure {
	public init(from reader: inout WireReader) throws {
		self.init()
		var counts = WireCounts()
		for field in Self.wireFields {
			try field.read(&self, &reader, &counts)
		}
	}

	public func write(to writer: inout WireWriter) throws {
		var counts = WireCounts()
		for field in Self.wireFields {
			try field.write(self, &writer, &counts)
		}
	}
}

/// The numbers of items announced by `count(of:)` earlier in the same structure.
typealias WireCounts = [AnyKeyPath: Int]

/// One entry of ``WireStructure/wireFields``.
public struct WireField<Root> {
	let read: (inout Root, inout WireReader, inout WireCounts) throws -> Void
	let write: (Root, inout WireWriter, inout WireCounts) throws -> Void

	/// A number, a `Bool`, an enumeration or a nested structure.
	public static func value<Value: WireCodable>(_ path: WritableKeyPath<Root, Value>) -> WireField {
		WireField(
			read: { root, reader, _ in root[keyPath: path] = try reader.read() },
			write: { root, writer, _ in try writer.write(root[keyPath: path]) })
	}

	/// `char[capacity]` of the firmware: at most `capacity - 1` bytes and the zero byte.
	public static func string(_ path: WritableKeyPath<Root, WireString>, capacity: Int) -> WireField {
		WireField(
			read: { root, reader, _ in root[keyPath: path] = try checked(reader.read(), capacity) },
			write: { root, writer, _ in try writer.write(checked(root[keyPath: path], capacity)) })
	}

	/// The same for text that is always UTF-8.
	public static func string(_ path: WritableKeyPath<Root, String>, capacity: Int) -> WireField {
		WireField(
			read: { root, reader, _ in
				guard let text = try checked(reader.read(), capacity).text else { throw WireError.invalidUTF8 }

				root[keyPath: path] = text
			},
			write: { root, writer, _ in try writer.write(checked(WireString(root[keyPath: path]), capacity)) })
	}

	/// An array that always has `count` items. Their number is not in the message.
	public static func array<Item: WireCodable>(_ path: WritableKeyPath<Root, [Item]>, count: Int) -> WireField {
		WireField(
			read: { root, reader, _ in root[keyPath: path] = try readItems(count, from: &reader) },
			write: { root, writer, _ in
				let items = root[keyPath: path]
				guard items.count == count else { throw WireError.wrongCount(items.count, expected: count) }

				for item in items { try writer.write(item) }
			})
	}

	/// The number of items of an array which follows as `items()` later in the list, maybe after
	/// other fields. `capacity` is the size of the array in the firmware.
	public static func count<Item: WireCodable, Count: WireCodable & FixedWidthInteger & UnsignedInteger>(
		of path: WritableKeyPath<Root, [Item]>, as type: Count.Type, capacity: Int
	) -> WireField {
		WireField(
			read: { _, reader, counts in
				let value = try reader.read(Count.self)
				guard let count = Int(exactly: value), count <= capacity else { throw WireError.wrongCount(Int(clamping: value), expected: capacity) }

				counts[path] = count
			},
			write: { root, writer, counts in
				let count = root[keyPath: path].count
				guard count <= capacity, let value = Count(exactly: count) else { throw WireError.wrongCount(count, expected: capacity) }

				counts[path] = count
				try writer.write(value)
			})
	}

	/// The items announced by `count(of:)`.
	public static func items<Item: WireCodable>(_ path: WritableKeyPath<Root, [Item]>) -> WireField {
		WireField(
			read: { root, reader, counts in root[keyPath: path] = try readItems(announced(path, counts), from: &reader) },
			write: { root, writer, counts in
				_ = announced(path, counts)
				for item in root[keyPath: path] { try writer.write(item) }
			})
	}

	private static func checked(_ string: WireString, _ capacity: Int) throws -> WireString {
		let size = string.bytes.count + 1
		guard size <= capacity else { throw WireError.stringTooLong(size: size, capacity: capacity) }

		return string
	}

	private static func readItems<Item: WireCodable>(_ count: Int, from reader: inout WireReader) throws -> [Item] {
		var items: [Item] = []
		for _ in 0 ..< count { items.append(try reader.read()) }
		return items
	}

	private static func announced(_ path: AnyKeyPath, _ counts: WireCounts) -> Int {
		guard let count = counts[path] else { preconditionFailure("\(Root.self).wireFields must list count(of:) before items()") }

		return count
	}
}
