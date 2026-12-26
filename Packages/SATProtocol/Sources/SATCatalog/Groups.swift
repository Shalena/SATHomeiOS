import SATProtocol

/// `Group` of the firmware, Golosock_lib/common/system/group.h. The groups of all products are
/// here: their numbers are common, and two modules cannot declare the same name.
extension SATGroup {
	public static let wifi = SATGroup(rawValue: 1)
	public static let settings = SATGroup(rawValue: 2)
	public static let time = SATGroup(rawValue: 3)
	public static let bluetooth = SATGroup(rawValue: 4)
	/// RGB Light of SATProducts. 240...255 are reserved for tests.
	public static let lightTest = SATGroup(rawValue: 250)
}
