import XCTest
import XCUIAutomation

/// Simulator-only typography checks. Screenshots retain the real unavailable-BLE state.
final class TypographyUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testUkrainianStandardTypography() throws {
        try verifyScreens(language: "uk", accessibility: false)
    }

    @MainActor
    func testUkrainianAccessibilityTypography() throws {
        try verifyScreens(language: "uk", accessibility: true)
    }

    @MainActor
    func testEnglishStandardTypography() throws {
        try verifyScreens(language: "en", accessibility: false)
    }

    @MainActor
    func testEnglishAccessibilityTypography() throws {
        try verifyScreens(language: "en", accessibility: true)
    }

    @MainActor
    func testRussianStandardTypography() throws {
        try verifyScreens(language: "ru", accessibility: false)
    }

    @MainActor
    func testRussianAccessibilityTypography() throws {
        try verifyScreens(language: "ru", accessibility: true)
    }

    @MainActor
    private func verifyScreens(language: String, accessibility: Bool) throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Typography UI captures use only simulators and do not interrupt physical BLE sessions.")
        #endif
        let app = XCUIApplication()
        let size = accessibility ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        let label = "I17-\(language)-\(accessibility ? "AX3" : "standard")"
        app.launchArguments = [
            "-AppleLanguages", "(\(language))", "-AppleLocale", "\(language)_UA",
            "-UIPreferredContentSizeCategoryName", size
        ]
        app.launch()
        let add = app.buttons["Додати пристрій"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(add.isHittable, app.debugDescription)
        capture(app, named: "\(label)-HOME-top")
        if accessibility {
            // Start above the fixed bottom actions; swiping over an action does
            // not scroll the content on compact screens at accessibility sizes.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
                .press(forDuration: 0.01, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)))
            capture(app, named: "\(label)-HOME-scrolled")
            let paragraph = app.staticTexts["Додайте перший пристрій або\nвідкрийте запрошення від власника."]
            let footer = app.buttons["Відновити доступ"]
            for _ in 0..<8 where paragraph.frame.maxY > footer.frame.minY {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
                    .press(forDuration: 0.01, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)))
            }
            XCTAssertTrue(paragraph.isHittable, app.debugDescription)
            XCTAssertLessThanOrEqual(paragraph.frame.maxY, footer.frame.minY, app.debugDescription)
            capture(app, named: "\(label)-HOME-paragraph-end")
        }
        XCTAssertTrue(add.isHittable, app.debugDescription)
        add.tap()
        let title = app.staticTexts["Пристрої поруч"]
        XCTAssertTrue(title.waitForExistence(timeout: 5), app.debugDescription)
        let retry = app.buttons["Повторити пошук"]
        XCTAssertTrue(retry.exists, app.debugDescription)
        XCTAssertFalse(retry.isEnabled)
        XCTAssertFalse(app.buttons["Пристрій SAT"].exists)
        capture(app, named: "\(label)-ADD-top")
        if accessibility {
            app.swipeUp()
            capture(app, named: "\(label)-ADD-scrolled")
        }
        let back = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.isHittable, app.debugDescription)
        back.tap()
        let console = app.buttons["openDevConsole"]
        XCTAssertTrue(console.waitForExistence(timeout: 5), app.debugDescription)
        for _ in 0..<8 where !console.isHittable { app.swipeDown() }
        XCTAssertTrue(console.isHittable, app.debugDescription)
        console.tap()
        let toggle = app.buttons["devConsoleToggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), app.debugDescription)
        capture(app, named: "\(label)-DEV-top")
        for _ in 0..<8 where !toggle.isHittable || toggle.frame.maxY > app.frame.maxY - 20 { app.swipeUp() }
        XCTAssertTrue(toggle.isHittable, app.debugDescription)
        capture(app, named: "\(label)-DEV-button")
        if language == "uk" && accessibility {
            // Empty-token validation does not enable the listener.
            toggle.tap()
            XCTAssertTrue(app.staticTexts["Введіть токен сеансу (до 256 байтів)."].exists)
            capture(app, named: "\(label)-DEV-validation")
            let journal = app.segmentedControls.buttons["Події сеансу"]
            for _ in 0..<8 where !journal.isHittable { app.swipeDown() }
            XCTAssertTrue(journal.isHittable, app.debugDescription)
            journal.tap()
            XCTAssertTrue(app.staticTexts["Події з’являться після ввімкнення консолі."].waitForExistence(timeout: 5))
            capture(app, named: "\(label)-DEV-journal")
        }
        // Do not enable the listener or modify token/port settings for a visual check.
        app.terminate()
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
