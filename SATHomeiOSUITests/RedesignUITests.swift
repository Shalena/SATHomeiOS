import XCTest
import XCUIAutomation

final class RedesignUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testThemeSettingsPersistAndAboutShowsRealBuildInformation() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("I19 verification must not interrupt a physical device session.")
        #endif
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(uk)", "-AppleLocale", "uk_UA"]
        app.launch()
        app.buttons["Налаштування"].tap()
        XCTAssertTrue(app.navigationBars["Налаштування"].waitForExistence(timeout: 5))
        app.buttons["Тема оформлення"].tap()
        for mode in ["dark", "light", "system"] {
            let choice = app.buttons["appearanceMode-\(mode)"]
            XCTAssertTrue(choice.waitForExistence(timeout: 5))
            choice.tap()
            XCTAssertTrue(choice.isSelected)
            capture(app, name: "I19-theme-\(mode)")
        }
        app.buttons["appearanceMode-dark"].tap()
        app.terminate()
        app.launch()
        app.buttons["Налаштування"].tap()
        app.buttons["Тема оформлення"].tap()
        XCTAssertTrue(app.buttons["appearanceMode-dark"].isSelected)
        app.buttons["appearanceMode-system"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Про застосунок"].tap()
        XCTAssertTrue(app.staticTexts["SAT Home"].exists)
        XCTAssertTrue(app.staticTexts["Версія"].exists)
        XCTAssertTrue(app.staticTexts["Збірка"].exists)
        capture(app, name: "I19-about")
    }

    @MainActor
    func testHomeAndDiscoveryInBothThemesAndMaximumDynamicType() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("I19 verification uses simulators only.")
        #endif
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(uk)", "-AppleLocale", "uk_UA",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        for mode in ["light", "dark"] {
            app.buttons["Налаштування"].tap()
            app.buttons["Тема оформлення"].tap()
            app.buttons["appearanceMode-\(mode)"].tap()
            app.navigationBars.buttons.element(boundBy: 0).tap()
            app.navigationBars.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.descendants(matching: .any)["satBrandLogo"].exists)
            XCTAssertFalse(app.buttons["Про SAT Home"].exists)
            let add = app.buttons["Додати пристрій"]
            XCTAssertTrue(add.isHittable)
            capture(app, name: "I19-HOME-AX5-\(mode)")
            add.tap()
            XCTAssertTrue(app.staticTexts["Пристрої поруч"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["Повторити пошук"].isEnabled)
            capture(app, name: "I19-ADD-AX5-\(mode)")
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        app.buttons["Налаштування"].tap()
        app.buttons["Тема оформлення"].tap()
        app.buttons["appearanceMode-system"].tap()
    }

    @MainActor
    private func capture(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
