import XCTest
@testable import SATBluetooth

/// An asynchronous call whose end can be looked at without waiting for it.
@MainActor
final class Call<Value: Sendable> {
	private(set) var result: Result<Value, any Error>?
	private var task: Task<Void, Never>?

	init(_ body: @escaping @MainActor () async throws -> Value) {
		task = Task {
			do { result = .success(try await body()) } catch { result = .failure(error) }
		}
	}

	func cancel() { task?.cancel() }

	/// `nil` while the call goes on, "ok", or the name of the error.
	var end: String? {
		switch result {
		case nil: return nil
		case .success?: return "ok"
		case .failure(let error)?: return errorName(error)
		}
	}

	var value: Value? { try? result?.get() }

	/// Waits for the end.
	func get() async throws -> Value {
		await task?.value
		return try result!.get()
	}
}

/// Without the reason inside.
func errorName(_ error: (any Error)?) -> String {
	guard let error else { return "nil" }
	return error is CancellationError ? "cancelled" : String("\(error)".prefix { $0 != "(" })
}

/// Waits until the value is as expected, however long the scheduler takes, and fails after 5 s.
@MainActor
func expect<Value: Equatable>(_ value: @autoclosure @MainActor () -> Value, _ expected: Value, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) async {
	let deadline = Date(timeIntervalSinceNow: 5)
	while value() != expected, Date() < deadline { try? await Task.sleep(nanoseconds: 200_000) }
	XCTAssertEqual(value(), expected, message, file: file, line: line)
}

/// Gives a wrong event the time to happen, before a test asserts that it has not. What must
/// happen is awaited by `expect`: no pause is long enough for certain.
@MainActor
func pause() async {
	for _ in 0 ..< 3 {
		await yields()
		try? await Task.sleep(nanoseconds: 1_000_000)
	}
}

@MainActor
func yields() async {
	for _ in 0 ..< 10 { await Task.yield() }
}

func bytes(_ hex: String) -> [UInt8] { hex.split(separator: " ").map { UInt8($0, radix: 16)! } }

func attError(_ code: Int) -> NSError { NSError(domain: "CBATTErrorDomain", code: code) }

/// The same numbers for the same seed, so a failure can be repeated.
struct Random: RandomNumberGenerator {
	var state: UInt64
	mutating func next() -> UInt64 {	// SplitMix64
		state &+= 0x9E37_79B9_7F4A_7C15
		var z = state
		z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
		z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
		return z ^ (z >> 31)
	}
}
