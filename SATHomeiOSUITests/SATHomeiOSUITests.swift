import XCTest
import XCUIAutomation

final class SATHomeiOSUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testHomeToDiscoveryAndBackWithoutSimulatedDevices() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("This smoke test checks the simulator's unavailable Bluetooth state.")
        #endif

        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(uk)", "-AppleLocale", "uk_UA"]
        app.launch()

        let addDevice = app.buttons["Додати пристрій"]
        XCTAssertTrue(addDevice.waitForExistence(timeout: 10))
        XCTAssertTrue(addDevice.isHittable)
        XCTAssertTrue(app.staticTexts["У вас ще немає домів"].exists)
        capture(app, named: "SC-001 Home")

        addDevice.tap()

        XCTAssertTrue(app.staticTexts["Додати пристрій"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Пристрої поруч"].exists)
        let simulatorExplanation = app.staticTexts[
            "Для пошуку фізичного пристрою запустіть застосунок на iPhone."
        ]
        XCTAssertTrue(simulatorExplanation.waitForExistence(timeout: 10))

        let repeatSearch = app.buttons["Повторити пошук"]
        XCTAssertTrue(repeatSearch.exists)
        XCTAssertFalse(repeatSearch.isEnabled)
        XCTAssertFalse(app.buttons["Пристрій SAT"].exists)
        capture(app, named: "SC-001 Discovery Unavailable")

        let back = app.satBackButton()
        XCTAssertTrue(back.isHittable, app.debugDescription)
        back.tap()

        XCTAssertTrue(app.staticTexts["У вас ще немає домів"].waitForExistence(timeout: 5))
        XCTAssertTrue(addDevice.isHittable)
        XCTAssertTrue(app.staticTexts["У вас ще немає домів"].exists)
        capture(app, named: "SC-001 Returned Home")
    }

    @MainActor
    func testDevConsoleNavigationValidationAndExplicitShutdown() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(uk)", "-AppleLocale", "uk_UA"]
        app.launch()
        app.satOpenDevConsole()
        let toggle = app.buttons["devConsoleToggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.tap()
        XCTAssertTrue(app.staticTexts["Введіть токен сеансу (до 256 байтів)."].exists)
        capture(app, named: "DEV Console token validation")
        let token = app.secureTextFields["devConsoleToken"]
        token.tap()
        token.typeText("short")
        XCTAssertNotEqual(token.value as? String, "Введіть токен", app.debugDescription)
        app.buttons["Готово"].firstMatch.tap()
        app.swipeUp()
        toggle.tap()
        XCTAssertFalse(app.textFields["devConsolePort"].isEnabled, app.debugDescription)
        app.satBackButton().tap()
        XCTAssertTrue(app.buttons["openDevConsole"].isHittable, app.debugDescription)
        app.buttons["openDevConsole"].tap()
        XCTAssertTrue(app.buttons["Вимкнути DEV Console"].waitForExistence(timeout: 5))
        app.swipeUp()
        capture(app, named: "DEV Console enabled")
        app.buttons["devConsoleToggle"].tap()
        XCTAssertTrue(app.textFields["devConsolePort"].isEnabled)
        let status = app.descendants(matching: .any)["devConsoleStatus"]
        XCTAssertTrue(status.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(status.label.contains("Консоль вимкнена"), app.debugDescription)
    }

    @MainActor
    private func capture(_ app: XCUIApplication, named name: String) {
        XCTContext.runActivity(named: name) { activity in
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = name
            screenshot.lifetime = .keepAlways
            activity.add(screenshot)

            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "\(name) hierarchy"
            hierarchy.lifetime = .keepAlways
            activity.add(hierarchy)
        }
    }
}
