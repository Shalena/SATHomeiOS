import XCTest
import XCUIAutomation

/// Simulator-only branding verification; never interrupts a physical BLE session.
final class LogoUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testHomeLogoStandardAndNavigation() throws {
        try verifyHomeLogo(accessibility: false)
    }

    @MainActor
    func testHomeLogoMaximumDynamicTypeAndNavigation() throws {
        try verifyHomeLogo(accessibility: true)
    }

    @MainActor
    func testAppIconOnHomeScreenAndSearch() throws {
        try requireSimulator()
        let app = configuredApp(accessibility: false)
        app.launch()
        XCTAssertTrue(app.buttons["Додати пристрій"].waitForExistence(timeout: 10))
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        capture(springboard, named: "I18-System-HomeScreen-initial")
        let icon = springboard.icons["SATHomeiOS"].firstMatch
        for _ in 0..<6 where !icon.isHittable { springboard.swipeLeft() }
        capture(springboard, named: "I18-System-AppIcon")
        guard icon.isHittable else {
            throw XCTSkip("Installed app icon was not reachable on SpringBoard pages; review captured hierarchy.")
        }
        XCTAssertTrue(icon.exists)
        // Opening Search changes only simulator UI; no app/user settings are saved.
        springboard.swipeDown()
        let search = springboard.searchFields.firstMatch
        guard search.waitForExistence(timeout: 5) else {
            capture(springboard, named: "I18-System-Search-unavailable")
            throw XCTSkip("SpringBoard Search field is not exposed on this runtime.")
        }
        search.tap()
        search.typeText("SATHomeiOS")
        capture(springboard, named: "I18-System-Search-AppIcon")
        XCUIDevice.shared.press(.home)
        app.terminate()
    }

    @MainActor
    private func verifyHomeLogo(accessibility: Bool) throws {
        try requireSimulator()
        let app = configuredApp(accessibility: accessibility)
        let suffix = accessibility ? "maximum-AX5" : "standard"
        app.launch()
        let logo = app.descendants(matching: .any).matching(identifier: "satBrandLogo")
        XCTAssertTrue(logo.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(logo.count, 1, app.debugDescription)
        XCTAssertEqual(logo.firstMatch.elementType, .image, app.debugDescription)
        XCTAssertEqual(logo.firstMatch.label, "SAT Systems")
        XCTAssertEqual(logo.firstMatch.frame.width, 40, accuracy: 0.5)
        XCTAssertEqual(logo.firstMatch.frame.height, 40, accuracy: 0.5)
        XCTAssertTrue(app.buttons["Налаштування"].isHittable)
        XCTAssertFalse(app.buttons["Про SAT Home"].exists) // I19 moves global Info into Settings/About.
        XCTAssertTrue(app.buttons["openDevConsole"].isHittable)
        XCTAssertEqual(app.buttons["openDevConsole"].label, "Dev console")
        capture(app, named: "I18-\(suffix)-HOME")
        let add = app.buttons["Додати пристрій"]
        XCTAssertTrue(add.isHittable, app.debugDescription)
        add.tap()
        XCTAssertTrue(app.staticTexts["Пристрої поруч"].waitForExistence(timeout: 5))
        capture(app, named: "I18-\(suffix)-ADD")
        let back = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.isHittable)
        back.tap()
        XCTAssertTrue(logo.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(logo.count, 1)
        XCTAssertEqual(logo.firstMatch.frame.width, 40, accuracy: 0.5)
        XCTAssertEqual(logo.firstMatch.frame.height, 40, accuracy: 0.5)
        XCTAssertTrue(add.isHittable)
        capture(app, named: "I18-\(suffix)-HOME-returned")
        app.terminate()
    }

    @MainActor
    private func configuredApp(accessibility: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-AppleLanguages", "(uk)", "-AppleLocale", "uk_UA",
            "-UIPreferredContentSizeCategoryName",
            accessibility ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        ]
        return app
    }

    private func requireSimulator() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Branding screenshots run only in Simulator.")
        #endif
    }

    @MainActor
    private func capture(_ app: XCUIApplication, named name: String) {
        XCTContext.runActivity(named: name) { activity in
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = name
            screenshot.lifetime = .keepAlways
            activity.add(screenshot)
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "\(name)-hierarchy"
            hierarchy.lifetime = .keepAlways
            activity.add(hierarchy)
        }
    }
}
