import Foundation

// The part of CoreBluetooth that BLECentral uses, with the same names and signatures. The
// objects do nothing by themselves except changing `state` as the real ones do: a test reads
// what was requested from `requests` and reports events through the delegates.
//
// It shows how BLECentral reacts to events. It does not prove that a phone reports them so.

public final class CBUUID: NSObject, @unchecked Sendable {
	public let uuidString: String
	public init(string: String) { uuidString = string.uppercased() }
	public override func isEqual(_ object: Any?) -> Bool { (object as? CBUUID)?.uuidString == uuidString }
	public override var hash: Int { uuidString.hashValue }
}

public enum CBManagerState: Int, Sendable { case unknown, resetting, unsupported, unauthorized, poweredOff, poweredOn }
public enum CBPeripheralState: Int, Sendable { case disconnected, connecting, connected, disconnecting }
public enum CBCharacteristicWriteType: Int, Sendable { case withResponse, withoutResponse }

public struct CBCharacteristicProperties: OptionSet, Sendable {
	public let rawValue: UInt
	public init(rawValue: UInt) { self.rawValue = rawValue }
	public static let write = CBCharacteristicProperties(rawValue: 0x08)
	public static let notify = CBCharacteristicProperties(rawValue: 0x10)
	public static let indicate = CBCharacteristicProperties(rawValue: 0x20)
}

public let CBATTErrorDomain = "CBATTErrorDomain"
public let CBErrorDomain = "CBErrorDomain"
public let CBAdvertisementDataLocalNameKey = "kCBAdvDataLocalName"
public let CBAdvertisementDataServiceDataKey = "kCBAdvDataServiceData"
public let CBAdvertisementDataIsConnectable = "kCBAdvDataIsConnectable"
public let CBCentralManagerScanOptionAllowDuplicatesKey = "kCBScanOptionAllowDuplicates"

public final class CBCharacteristic: NSObject {
	public let uuid: CBUUID
	public let properties: CBCharacteristicProperties
	public var isNotifying = false
	public var value: Data?
	public weak var service: CBService?
	public init(_ uuid: CBUUID, _ properties: CBCharacteristicProperties) { self.uuid = uuid; self.properties = properties }
}

public final class CBService: NSObject {
	public let uuid: CBUUID
	public var characteristics: [CBCharacteristic]?
	public init(_ uuid: CBUUID) { self.uuid = uuid }
}

public final class CBPeripheral: NSObject {
	public enum Request: Equatable {
		case discoverServices, discoverCharacteristics, subscribe
		case write([UInt8])
	}

	public let identifier: UUID
	public weak var delegate: (any CBPeripheralDelegate)?
	public var name: String?
	public var state = CBPeripheralState.disconnected
	public var services: [CBService]?

	public var requests: [Request] = []
	public var onRequest: ((Request) -> Void)?
	public var writeLengths = (withResponse: 512, withoutResponse: 20)

	public init(_ identifier: UUID = UUID()) { self.identifier = identifier }

	private func request(_ request: Request) { requests.append(request); onRequest?(request) }

	public func discoverServices(_ ids: [CBUUID]?) { request(.discoverServices) }
	public func discoverCharacteristics(_ ids: [CBUUID]?, for service: CBService) { request(.discoverCharacteristics) }
	public func setNotifyValue(_ enabled: Bool, for characteristic: CBCharacteristic) { request(.subscribe) }
	public func writeValue(_ data: Data, for characteristic: CBCharacteristic, type: CBCharacteristicWriteType) {
		precondition(type == .withResponse)
		request(.write([UInt8](data)))
	}
	public func maximumWriteValueLength(for type: CBCharacteristicWriteType) -> Int {
		type == .withResponse ? writeLengths.withResponse : writeLengths.withoutResponse
	}
}

public final class CBCentralManager: NSObject {
	public enum Request: Equatable {
		case scan, stopScan
		case connect(UUID), cancel(UUID)
	}

	public weak var delegate: (any CBCentralManagerDelegate)?
	public var state = CBManagerState.unknown
	/// The devices this phone knows.
	public var known: [CBPeripheral] = []
	public var requests: [Request] = []
	public var onRequest: ((Request) -> Void)?
	/// Whether cancelling a connection that is still being made ends it at once, without a report.
	public var forgetsPending = false

	public init(delegate: (any CBCentralManagerDelegate)?, queue: DispatchQueue?) { self.delegate = delegate }

	private func request(_ request: Request) {
		precondition(state == .poweredOn, "The real manager ignores \(request) in this state")
		requests.append(request)
		onRequest?(request)
	}

	public func scanForPeripherals(withServices ids: [CBUUID]?, options: [String: Any]?) { request(.scan) }
	public func stopScan() { request(.stopScan) }
	public func retrievePeripherals(withIdentifiers ids: [UUID]) -> [CBPeripheral] { known.filter { ids.contains($0.identifier) } }

	public func connect(_ peripheral: CBPeripheral, options: [String: Any]?) {
		precondition(peripheral.state == .disconnected)
		peripheral.state = .connecting
		request(.connect(peripheral.identifier))
	}
	public func cancelPeripheralConnection(_ peripheral: CBPeripheral) {
		peripheral.state = peripheral.state == .connecting && forgetsPending ? .disconnected : .disconnecting
		request(.cancel(peripheral.identifier))
	}
}

public protocol CBCentralManagerDelegate: AnyObject {
	func centralManagerDidUpdateState(_ central: CBCentralManager)
	func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber)
	func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral)
	func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: (any Error)?)
	func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: (any Error)?)
}

public protocol CBPeripheralDelegate: AnyObject {
	func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?)
	func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?)
	func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: (any Error)?)
	func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService])
	func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: (any Error)?)
	func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: (any Error)?)
}
