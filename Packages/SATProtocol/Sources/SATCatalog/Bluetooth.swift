import SATProtocol

/// Diagnostic points of Bluetooth, `BluetoothErrorSource` in
/// Golosock_lib/platform/esp32/bluetooth_manager/bluetooth_manager.h and
/// `GattTransportErrorSource` in Golosock_lib/platform/esp32/gatt_transport/gatt_transport.h.
public enum BluetoothErrors {
	public static let initialization = ObjectAddress(.bluetooth, 1)
	/// Synchronization with the Bluetooth controller.
	public static let host = ObjectAddress(.bluetooth, 2)
	public static let advertising = ObjectAddress(.bluetooth, 3)
	/// A request to end a connection.
	public static let disconnect = ObjectAddress(.bluetooth, 4)
	/// The SAT service does not work until a restart of the device.
	public static let transportUnavailable = ObjectAddress(.bluetooth, 5)
}
