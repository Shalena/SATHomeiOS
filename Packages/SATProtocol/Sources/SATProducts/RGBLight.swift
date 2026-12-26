import SATCatalog
import SATProtocol

/// RGB Light, a test product: one RGB LED. main/products/rgb_light/light.h of the firmware.
///
/// It has no objects of its own for the time and Wi-Fi: `TimeParameters`, `TimeSettings`,
/// `TimeCommands` and `WifiCommands` of SATCatalog belong to all products.
public enum RGBLight {
	/// `productID` in the advertising: the class 63 of test products, the model 1.
	public static let productID: UInt16 = 0xFC01
}

/// The light. None of the settings changes another.
///
/// To save the present state as the default, read the first three and write them to the last
/// three.
public enum RGBLightSettings {
	// The present state. A write changes the light at once; it is lost after a restart.

	public static let isOn = SettingKey<Bool>(.lightTest, 1)
	/// 0xRRGGBB.
	public static let color = SettingKey<UInt32>(.lightTest, 2)
	/// 0...100 %. With 0 the LED is dark, but `isOn` stays as it was.
	public static let brightness = SettingKey<UInt8>(.lightTest, 3)

	// The state after a restart, kept in the Flash memory. A write does not change the light now.

	public static let startupIsOn = SettingKey<Bool>(.lightTest, 4)
	public static let startupColor = SettingKey<UInt32>(.lightTest, 5)
	public static let startupBrightness = SettingKey<UInt8>(.lightTest, 6)
}

/// Diagnostic points of the light, `LightErrorSource`.
public enum RGBLightErrors {
	/// The driver of the LED has not started: the settings work, but there is no light.
	public static let initialization = ObjectAddress(.lightTest, 1)
	/// The last color has not reached the LED. The next write tries again.
	public static let output = ObjectAddress(.lightTest, 2)
}
