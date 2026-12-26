/// Collects the bytes of values, one after another.
public struct WireWriter: Sendable {
	public private(set) var bytes: [UInt8] = []

	public init() {}

	public mutating func write<Value: WireCodable>(_ value: Value) throws {
		try value.write(to: &self)
	}

	public mutating func writeBytes(_ data: some Sequence<UInt8>) {
		bytes.append(contentsOf: data)
	}
}
