/// Why a connection could not be made, or a message could not be sent.
///
/// ``SATClient`` puts the errors of sending into `SATError.sendFailed` and the end of the
/// connection into `SATError.connectionLost`.
public enum BLEError: Error, Sendable {
	// ---- Connecting ----

	/// Bluetooth is off or not allowed: see ``BLECentral/state``. It also ends every connection.
	case bluetoothUnavailable
	/// This phone does not know the identifier. Find the device by ``BLECentral/scan()`` first.
	case unknownDevice
	/// This device is connected or being connected by another call.
	case alreadyConnected
	/// The device was not ready in time.
	case connectionTimeout
	/// The connection failed or ended before the device was ready.
	case connectionFailed((any Error)?)
	/// The device has no SAT service, or its characteristics are not as expected.
	case incompatibleDevice

	// ---- Sending ----

	/// A message must have 1…1024 bytes.
	case invalidSize(Int)
	/// The previous message is still being sent.
	case sendInProgress
	/// The device could not take the message for 20 s. It has not received it, and the
	/// connection is still good.
	case deviceBusy

	// ---- The end of the connection ----

	/// The device refused a fragment. The connection is closed, as its state is not known.
	case writeFailed(any Error)
	/// The phone did not report the result of writing. The connection is closed.
	case writeTimeout
	/// The connection has ended, with the reason of the phone if there is one.
	case connectionLost((any Error)?)
}
