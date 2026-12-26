import SATProtocol

/// Diagnostic points of the settings storage, `SettingsErrorSource` in
/// Golosock_lib/common/settings/settings_service.h.
public enum SettingsErrors {
	/// At least one setting was not loaded at the start.
	public static let load = ObjectAddress(.settings, 1)
	/// Saving. A successful write of a setting does not wait for it.
	public static let store = ObjectAddress(.settings, 2)
	/// The storage does not work: settings are lost after a restart.
	public static let flashInitialization = ObjectAddress(.settings, 3)
}
