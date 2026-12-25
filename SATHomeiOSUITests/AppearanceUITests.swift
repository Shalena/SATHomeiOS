import XCTest
import XCUIAutomation

final class AppearanceUITests: XCTestCase {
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
        XCTAssertTrue(app.staticTexts["Налаштування"].waitForExistence(timeout: 5), app.debugDescription)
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
        app.satBackButton().tap()
        app.buttons["Про застосунок"].tap()
        // Info cards read title and value as one element.
        XCTAssertTrue(app.satElement(labelStartingWith: "Назва застосунку").waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.satElement(labelStartingWith: "Назва застосунку").label.contains("SAT Home"))
        XCTAssertTrue(app.satElement(labelStartingWith: "Версія").exists)
        XCTAssertTrue(app.satElement(labelStartingWith: "Номер збірки").exists)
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
            app.satBackButton().tap()
            app.satBackButton().tap()
            XCTAssertTrue(app.descendants(matching: .any)["satBrandLogo"].exists)
            XCTAssertFalse(app.buttons["Про SAT Home"].exists)
            let add = app.buttons["Додати пристрій"]
            XCTAssertTrue(add.isHittable)
            capture(app, name: "I19-HOME-AX5-\(mode)")
            add.tap()
            XCTAssertTrue(app.staticTexts["Пристрої поруч"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["Повторити пошук"].isEnabled)
            capture(app, name: "I19-ADD-AX5-\(mode)")
            app.satBackButton().tap()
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
