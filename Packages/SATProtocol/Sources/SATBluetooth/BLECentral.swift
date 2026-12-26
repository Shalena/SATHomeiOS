import Foundation
#if SAT_FAKE_BLUETOOTH
@preconcurrency import FakeCoreBluetooth
#else
@preconcurrency import CoreBluetooth
#endif

/// A SAT device in range, found by ``BLECentral/scan()``.
public struct BLEDevice: Identifiable, Hashable, Sendable {
	/// Given by this phone and known only to it. ``SATAdvertisement/serialNumber`` is the
	/// number of the device itself.
	public let id: UUID
	public let name: String?
	/// Signal strength in dBm, if known.
	public let rssi: Int?
	/// `false` while all connections of the device are in use.
	public let isConnectable: Bool
	/// SAT Data as received. It may come a little later than the device itself.
	public let serviceData: [UInt8]?

	/// `nil` with ``serviceData`` present means a format this library does not know: the first
	/// byte is its version.
	public var advertisement: SATAdvertisement? { serviceData.flatMap { SATAdvertisement(serviceData: $0) } }
}

/// Finds SAT devices and connects to them. One object serves all devices of an application.
///
/// It owns every connection from ``connect(_:timeout:)`` to its end, and lives itself while it
/// has an open one. Creating it asks the user for the permission to use Bluetooth.
@MainActor
public final class BLECentral {
	/// `unknown` for a moment after the start. Scanning and connecting wait for `poweredOn`.
	public var state: CBManagerState { manager.state }
	public var onStateChange: (@MainActor (CBManagerState) -> Void)?

	/// Open connections by ``BLEDevice/id``.
	public private(set) var connections: [UUID: BLETransport] = [:]

	/// Called once at the end of every connection that ``connect(_:timeout:)`` has returned. The
	/// error is `nil` after ``BLETransport/disconnect()``.
	public var onDisconnect: (@MainActor (BLETransport, (any Error)?) -> Void)?

	/// One device from the call of `connect` until the phone has reported the end of the
	/// connection. There is one link for a device, and the next connection starts only after
	/// that report, so late events of the previous one never reach the next.
	private final class Link {
		enum Phase {
			/// Waits for Bluetooth. Nothing is requested from the phone.
			case idle
			case connecting
			/// Connected; the characteristics are not ready.
			case preparing
			case ready
			/// Cancelled; the phone has not reported the end.
			case closing
		}

		let id: UUID
		var phase = Phase.idle
		/// The call of `connect` being served. With `closing` it waits for the end.
		var attempt: Attempt?
		var peripheral: CBPeripheral?
		var transport: BLETransport?

		init(_ id: UUID) { self.id = id }
	}

	private struct Attempt {
		let number: UInt64
		let continuation: CheckedContinuation<BLETransport, any Error>
		let timer: Task<Void, Never>
	}

	let manager: CBCentralManager
	var timing = BLETransport.Timing()
	private let delegate = Delegate()
	private var links: [UUID: Link] = [:]
	private var found: [UUID: (peripheral: CBPeripheral, serviceData: [UInt8]?)] = [:]
	private var scanning: (number: UInt64, output: AsyncStream<BLEDevice>.Continuation)?
	private var nextNumber: UInt64 = 0

	public init() {
		manager = CBCentralManager(delegate: delegate, queue: nil)	// nil is the main queue
		delegate.central = self
	}

	// ---- Scanning ----

	/// SAT devices in range. A device comes again with every advertisement, several times a
	/// second, because its data changes: keep the last value for each `id`.
	///
	/// Scanning ends with the loop that reads the stream, or by ``stopScan()``. A new scan
	/// ends the one before. When Bluetooth is off, scanning goes on after it is turned on.
	public func scan() -> AsyncStream<BLEDevice> {
		stopScan()
		found = [:]

		let number = takeNumber()
		let (stream, output) = AsyncStream<BLEDevice>.makeStream()
		output.onTermination = { [weak self] _ in
			Task { @MainActor in
				if self?.scanning?.number == number { self?.stopScan() }
			}
		}
		scanning = (number, output)
		startScan()
		return stream
	}

	public func stopScan() {
		guard let output = scanning?.output else { return }

		scanning = nil
		if state == .poweredOn { manager.stopScan() }
		output.finish()
	}

	private func startScan() {
		guard scanning != nil, state == .poweredOn else { return }

		manager.scanForPeripherals(withServices: [SATService.id], options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
	}

	// ---- Connecting ----

	/// Connects to a device and prepares its message channel. Several devices may be connected
	/// at the same time.
	///
	/// If the previous connection with this device is still being closed, the call waits for
	/// that. A cancelled or failed call leaves no connection.
	///
	/// - Parameters:
	///   - id: From ``scan()``, or saved from an earlier start of the application.
	///   - timeout: For the whole call, in seconds.
	public func connect(_ id: UUID, timeout: Double = 20) async throws -> BLETransport {
		let number = takeNumber()
		let transport = try await withTaskCancellationHandler {
			try await withCheckedThrowingContinuation { continuation in
				begin(id, number, timeout, continuation)
			}
		} onCancel: {
			Task { @MainActor in self.end(id, number, CancellationError()) }
		}

		// Both may have happened after the channel was ready and before this task went on.
		if Task.isCancelled { transport.disconnect() }
		try Task.checkCancellation()
		guard transport.isOpen else { throw transport.closeError }

		connections[id] = transport
		return transport
	}

	private func begin(_ id: UUID, _ number: UInt64, _ timeout: Double, _ continuation: CheckedContinuation<BLETransport, any Error>) {
		if Task.isCancelled { continuation.resume(throwing: CancellationError()); return }

		let link = links[id] ?? Link(id)
		guard link.attempt == nil, link.phase == .idle || link.phase == .closing else {
			continuation.resume(throwing: BLEError.alreadyConnected)
			return
		}

		let timer = Task { [weak self] in
			try? await Task.sleep(nanoseconds: UInt64((timeout > 0 ? min(timeout, 1e9) : 0) * 1e9))
			if !Task.isCancelled { self?.end(id, number, BLEError.connectionTimeout) }
		}
		link.attempt = Attempt(number: number, continuation: continuation, timer: timer)
		links[id] = link
		start(link)
	}

	/// Goes on with the attempt if nothing is in its way. Otherwise an event calls this again.
	private func start(_ link: Link) {
		guard link.attempt != nil else { return }

		// The phone does not promise to report the end of a connection that was never made.
		if link.phase == .closing, link.peripheral?.state == .disconnected { link.phase = .idle }
		guard link.phase == .idle, state != .unknown, state != .resetting else { return }
		guard state == .poweredOn else { return fail(link, BLEError.bluetoothUnavailable) }
		guard let peripheral = found[link.id]?.peripheral ?? manager.retrievePeripherals(withIdentifiers: [link.id]).first else {
			return fail(link, BLEError.unknownDevice)
		}

		link.phase = .connecting
		link.peripheral = peripheral
		peripheral.delegate = delegate
		manager.connect(peripheral, options: nil)
	}

	/// The attempt with this number is no longer wanted. A later one is not touched.
	private func end(_ id: UUID, _ number: UInt64, _ error: any Error) {
		if let link = links[id], link.attempt?.number == number { fail(link, error) }
	}

	private func fail(_ link: Link, _ error: any Error) {
		let attempt = link.attempt
		link.attempt = nil
		close(link)
		attempt?.timer.cancel()
		attempt?.continuation.resume(throwing: error)
	}

	/// Asks the phone to end the connection, if there is one.
	private func close(_ link: Link) {
		if let peripheral = link.peripheral, link.phase != .idle, link.phase != .closing {
			link.phase = .closing
			manager.cancelPeripheralConnection(peripheral)
			if peripheral.state == .disconnected { link.phase = .idle }
		}
		if link.phase == .idle, link.attempt == nil { links[link.id] = nil }
	}

	/// The connection does not exist any more.
	private func ended(_ link: Link, _ error: any Error) {
		let wasClosing = link.phase == .closing
		let transport = link.transport
		link.phase = .idle
		link.peripheral = nil
		link.transport = nil
		transport?.close(error)
		if wasClosing, link.attempt != nil { start(link) } else { fail(link, error) }
	}

	private func ready(_ link: Link, _ rx: CBCharacteristic) {
		guard let attempt = link.attempt, let peripheral = link.peripheral else { return }

		let transport = BLETransport(
			deviceID: link.id, timing: timing,
			// Without response: this is the limit of one ATT packet. The other one allows long writes.
			valueSize: { min(peripheral.maximumWriteValueLength(for: .withoutResponse), peripheral.maximumWriteValueLength(for: .withResponse)) },
			write: { peripheral.writeValue(Data($0), for: rx, type: .withResponse) },
			onClose: { transport, error in	// Keeps the central while the connection is open.
				if self.connections[link.id] === transport {
					self.connections[link.id] = nil
					self.onDisconnect?(transport, error)
				}
				self.close(link)
			}
		)
		link.phase = .ready
		link.transport = transport
		link.attempt = nil
		attempt.timer.cancel()
		attempt.continuation.resume(returning: transport)
	}

	private func takeNumber() -> UInt64 {
		defer { nextNumber += 1 }
		return nextNumber
	}

	// ---- Events of the phone ----

	fileprivate func stateChanged() {
		if state == .poweredOn {
			startScan()
			for link in Array(links.values) { start(link) }
		} else {
			// All connections are over, and the phone may not report that one by one.
			found = [:]
			for link in Array(links.values) {
				if link.attempt != nil { link.phase = .closing }	// It may still wait for Bluetooth.
				ended(link, BLEError.bluetoothUnavailable)
			}
		}
		onStateChange?(state)
	}

	fileprivate func discovered(_ peripheral: CBPeripheral, name: String?, serviceData: [UInt8]?, isConnectable: Bool, rssi: Int) {
		guard let output = scanning?.output else { return }

		let id = peripheral.identifier
		let serviceData = serviceData ?? found[id]?.serviceData
		found[id] = (peripheral, serviceData)
		output.yield(BLEDevice(id: id, name: name ?? peripheral.name, rssi: rssi == 127 ? nil : rssi, isConnectable: isConnectable, serviceData: serviceData))
	}

	fileprivate func connected(_ peripheral: CBPeripheral) {
		guard let link = links[peripheral.identifier], link.phase != .closing else {
			return manager.cancelPeripheralConnection(peripheral)	// Cancelled in the meantime
		}
		guard link.phase == .connecting else { return }

		link.phase = .preparing
		peripheral.discoverServices([SATService.id])
	}

	/// The phone reports a failure to connect or the end of a connection.
	fileprivate func disconnected(_ peripheral: CBPeripheral, _ error: (any Error)?) {
		guard let link = links[peripheral.identifier], link.phase != .idle else { return }
		// A late report about the connection before: the present one is still being made.
		if link.phase == .connecting, peripheral.state == .connecting { return }

		ended(link, link.phase == .ready ? BLEError.connectionLost(error) : BLEError.connectionFailed(error))
	}

	fileprivate func discoveredServices(of peripheral: CBPeripheral, _ error: (any Error)?) {
		guard let link = links[peripheral.identifier], link.phase == .preparing else { return }
		if let error { return fail(link, BLEError.connectionFailed(error)) }
		guard let service = peripheral.services?.first(where: { $0.uuid == SATService.id }) else {
			return fail(link, BLEError.incompatibleDevice)
		}

		peripheral.discoverCharacteristics([SATService.rx, SATService.tx], for: service)
	}

	fileprivate func discoveredCharacteristics(of service: CBService, _ peripheral: CBPeripheral, _ error: (any Error)?) {
		guard let link = links[peripheral.identifier], link.phase == .preparing else { return }
		if let error { return fail(link, BLEError.connectionFailed(error)) }
		guard SATService.find(SATService.rx, .write, in: service) != nil, let tx = SATService.find(SATService.tx, .indicate, in: service) else {
			return fail(link, BLEError.incompatibleDevice)
		}

		peripheral.setNotifyValue(true, for: tx)
	}

	fileprivate func changedNotifications(of tx: CBCharacteristic, _ peripheral: CBPeripheral, _ error: (any Error)?) {
		guard tx.uuid == SATService.tx, let link = links[peripheral.identifier] else { return }

		let isReady = error == nil && tx.isNotifying
		if link.phase == .preparing {
			if isReady, let rx = tx.service.flatMap({ SATService.find(SATService.rx, .write, in: $0) }) { ready(link, rx) }
			else { fail(link, BLEError.connectionFailed(error)) }
		} else if link.phase == .ready, !isReady {
			link.transport?.close(BLEError.connectionLost(error))
		}
	}

	/// The characteristics found before must not be used after this, and events about them may
	/// still come. So the connection ends, and the next one finds the new ones.
	fileprivate func modifiedServices(of peripheral: CBPeripheral, _ services: [CBService]) {
		guard let link = links[peripheral.identifier], services.contains(where: { $0.uuid == SATService.id }) else { return }

		if link.phase == .preparing { fail(link, BLEError.connectionFailed(nil)) }
		else { link.transport?.close(BLEError.connectionLost(nil)) }
	}

	fileprivate func wrote(to rx: CBCharacteristic, of peripheral: CBPeripheral, _ error: (any Error)?) {
		guard rx.uuid == SATService.rx, let transport = links[peripheral.identifier]?.transport else { return }

		if let error {
			let reason = error as NSError
			transport.didWrite(reason.domain == CBATTErrorDomain && reason.code == 0x80 ? .busy : .failed(error))
		} else {
			transport.didWrite(.accepted)
		}
	}

	fileprivate func received(_ value: Data?, from tx: CBCharacteristic, of peripheral: CBPeripheral) {
		guard tx.uuid == SATService.tx, let transport = links[peripheral.identifier]?.transport else { return }

		transport.didReceive(value.map([UInt8].init) ?? [])	// No value counts as an invalid fragment.
	}
}

private enum SATService {
	static let id = CBUUID(string: "aeb0b7b8-a70d-4e4e-a309-978294303e12")
	static let rx = CBUUID(string: "aeb0b7b9-a70d-4e4e-a309-978294303e12")
	static let tx = CBUUID(string: "aeb0b7ba-a70d-4e4e-a309-978294303e12")

	static func find(_ id: CBUUID, _ property: CBCharacteristicProperties, in service: CBService) -> CBCharacteristic? {
		service.characteristics?.first { $0.uuid == id && $0.properties.contains(property) }
	}
}

/// Keeps the methods of CoreBluetooth out of the public interface. The manager calls them on
/// the main queue.
@MainActor
private final class Delegate: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
	weak var central: BLECentral?

	nonisolated func centralManagerDidUpdateState(_ manager: CBCentralManager) {
		MainActor.assumeIsolated { central?.stateChanged() }
	}

	nonisolated func centralManager(_ manager: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
		let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String
		let serviceData = (advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data])?[SATService.id].map([UInt8].init)
		let isConnectable = (advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue ?? true
		let rssi = rssi.intValue
		MainActor.assumeIsolated { central?.discovered(peripheral, name: name, serviceData: serviceData, isConnectable: isConnectable, rssi: rssi) }
	}

	nonisolated func centralManager(_ manager: CBCentralManager, didConnect peripheral: CBPeripheral) {
		MainActor.assumeIsolated { central?.connected(peripheral) }
	}

	nonisolated func centralManager(_ manager: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: (any Error)?) {
		MainActor.assumeIsolated { central?.disconnected(peripheral, error) }
	}

	nonisolated func centralManager(_ manager: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: (any Error)?) {
		MainActor.assumeIsolated { central?.disconnected(peripheral, error) }
	}

	nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
		MainActor.assumeIsolated { central?.discoveredServices(of: peripheral, error) }
	}

	nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?) {
		MainActor.assumeIsolated { central?.discoveredCharacteristics(of: service, peripheral, error) }
	}

	nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: (any Error)?) {
		MainActor.assumeIsolated { central?.changedNotifications(of: characteristic, peripheral, error) }
	}

	nonisolated func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
		MainActor.assumeIsolated { central?.modifiedServices(of: peripheral, invalidatedServices) }
	}

	nonisolated func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: (any Error)?) {
		MainActor.assumeIsolated { central?.wrote(to: characteristic, of: peripheral, error) }
	}

	nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: (any Error)?) {
		let value = error == nil ? characteristic.value : nil
		MainActor.assumeIsolated { central?.received(value, from: characteristic, of: peripheral) }
	}
}
