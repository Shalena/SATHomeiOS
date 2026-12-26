// swift-tools-version: 5.9
// 5.9 is Xcode 15: nothing here needs a newer compiler, and newer ones build the package
// in the Swift 5 language mode. See README.md before raising it.
import PackageDescription

// CoreBluetooth cannot be driven by a test, so the tests of BLECentral build it with an
// imitation: always on a PC, and on a Mac by `SAT_FAKE_BLUETOOTH=1 swift test`.
// A build for iOS always has the real one.
#if os(macOS)
let isFake = Context.environment["SAT_FAKE_BLUETOOTH"] == "1"
#else
let isFake = true
#endif
let hosts: [Platform] = [.macOS, .windows, .linux]
let fake: [Target.Dependency] = isFake ? [.target(name: "FakeCoreBluetooth", condition: .when(platforms: hosts))] : []
let fakeSettings: [SwiftSetting] = isFake ? [.define("SAT_FAKE_BLUETOOTH", .when(platforms: hosts))] : []

let package = Package(
	name: "SATProtocol",
	platforms: [.iOS(.v15), .macOS(.v12)],
	products: [
		.library(name: "SATProtocol", targets: ["SATProtocol"]),
		.library(name: "SATCatalog", targets: ["SATCatalog"]),
		.library(name: "SATProducts", targets: ["SATProducts"]),
		.library(name: "SATBluetooth", targets: ["SATBluetooth"]),
		.library(name: "SATProtocolTesting", targets: ["SATProtocolTesting"]),
	],
	targets: [
		.target(name: "SATProtocol"),
		.target(name: "SATCatalog", dependencies: ["SATProtocol"]),
		.target(name: "SATProducts", dependencies: ["SATProtocol", "SATCatalog"]),
		.target(name: "SATBluetooth", dependencies: ["SATProtocol"] + fake, swiftSettings: fakeSettings),
		.target(name: "SATProtocolTesting", dependencies: ["SATProtocol", "SATCatalog", "SATProducts"]),
		.testTarget(name: "SATProtocolTests", dependencies: ["SATProtocol", "SATCatalog", "SATProducts", "SATProtocolTesting"], resources: [.copy("Vectors")]),
		.testTarget(name: "SATBluetoothTests", dependencies: ["SATProtocol", "SATCatalog", "SATBluetooth"] + fake, resources: [.copy("Vectors")], swiftSettings: fakeSettings),
	] + (isFake ? [.target(name: "FakeCoreBluetooth", path: "Tests/FakeCoreBluetooth")] : [])
)
