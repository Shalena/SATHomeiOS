import XCTest
import XCUIAutomation

/// Visible labels the UI tests look up, per app language. The values mirror
/// `Localizable.xcstrings`; Ukrainian keys are the source text.
struct SATUILabels {
    let language: String

    private func pick(_ uk: String, en: String, ru: String) -> String {
        switch language {
        case "en": en
        case "ru": ru
        default: uk
        }
    }

    var settings: String { pick("Налаштування", en: "Settings", ru: "Настройки") }
    var back: String { pick("Назад", en: "Back", ru: "Назад") }
    var addDevice: String { pick("Додати пристрій", en: "Add Device", ru: "Добавить устройство") }
    var nearbyDevices: String { pick("Пристрої поруч", en: "Nearby Devices", ru: "Устройства рядом") }
    var searchAgain: String { pick("Повторити пошук", en: "Search Again", ru: "Повторить поиск") }
    var recoverAccess: String { pick("Відновити доступ", en: "Recover Access", ru: "Восстановить доступ") }
    var emptyHomeHint: String {
        pick("Додайте перший пристрій або\nвідкрийте запрошення від власника.",
             en: "Add your first device or\nopen an invitation from the owner.",
             ru: "Добавьте первое устройство или\nоткройте приглашение от владельца.")
    }
}

extension XCUIApplication {
    /// The back button of the custom `SATNavigationHeader`. Screens deeper in
    /// the stack can keep their own header in the tree, so the visible one is
    /// the hittable match.
    @MainActor
    func satBackButton(_ labels: SATUILabels = SATUILabels(language: "uk")) -> XCUIElement {
        let matches = buttons.matching(NSPredicate(format: "label == %@", labels.back))
        _ = matches.firstMatch.waitForExistence(timeout: 5)
        for index in 0..<matches.count where matches.element(boundBy: index).isHittable {
            return matches.element(boundBy: index)
        }
        return matches.firstMatch
    }

    /// Home → Settings → Dev console (the entry moved from Home into Settings).
    @MainActor
    func satOpenDevConsole(_ labels: SATUILabels = SATUILabels(language: "uk")) {
        let settings = buttons[labels.settings]
        XCTAssertTrue(settings.waitForExistence(timeout: 10), debugDescription)
        settings.tap()
        let entry = buttons["openDevConsole"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), debugDescription)
        entry.tap()
    }

    /// Any element whose accessibility label starts with `prefix`; info cards
    /// combine title and value into one label.
    @MainActor
    func satElement(labelStartingWith prefix: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }
}
