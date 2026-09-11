import XCTest

/// UI tests run Tiler with `--ui-testing`, which uses an in-memory configuration (the
/// real settings file is never touched). `--skip-onboarding` and `--open-settings`
/// select the starting surface.
///
/// Window-moving behavior is covered by the TilerKit unit tests; these tests cover the
/// app's surfaces. Requires full Xcode (XCUITest is not part of the Command Line Tools).
final class TilerUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ arguments: [String]) {
        app.launchArguments = ["--ui-testing"] + arguments
        app.launch()
    }

    func testOnboardingFlowAdvancesAndCanBeSkipped() {
        launch([])
        XCTAssertTrue(app.staticTexts["Welcome to Tiler"].waitForExistence(timeout: 5))
        app.buttons["Continue"].click()
        XCTAssertTrue(app.staticTexts["Tiler needs one permission"].waitForExistence(timeout: 2))
        app.buttons["Continue"].click()
        XCTAssertTrue(app.buttons["Open Accessibility Settings"].exists, "Permission screen offers the Settings deep link")
        app.buttons["Set Up Later"].click()
        XCTAssertFalse(app.staticTexts["Welcome to Tiler"].exists)
    }

    func testSettingsNavigationShowsEverySection() {
        launch(["--skip-onboarding", "--open-settings"])
        let sidebar = app.outlines.firstMatch
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5))
        for pane in ["Overview", "Layouts", "Apps", "Profiles", "Displays", "Shortcuts", "Appearance", "Behavior", "Accessibility", "About"] {
            sidebar.staticTexts[pane].click()
            XCTAssertTrue(app.windows.firstMatch.staticTexts[pane].waitForExistence(timeout: 2), "\(pane) page opens")
        }
    }

    func testSettingsSearchFindsLayouts() {
        launch(["--skip-onboarding", "--open-settings"])
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.click()
        search.typeText("Developer")
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS 'Developer'")).firstMatch.waitForExistence(timeout: 2))
    }

    func testCreateLayoutFromPreset() {
        launch(["--skip-onboarding", "--open-settings"])
        app.outlines.firstMatch.staticTexts["Layouts"].click()
        app.buttons["New Layout"].firstMatch.click()
        app.menuItems["From Preset"].hover()
        app.menuItems["Pillar"].click()
        XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 2))
        XCTAssertEqual(app.textFields["Name"].value as? String, "Pillar")
    }

    func testShortcutRecorderShowsRecordingState() {
        launch(["--skip-onboarding", "--open-settings"])
        app.outlines.firstMatch.staticTexts["Shortcuts"].click()
        let recorder = app.buttons["Shortcut for Left Half"]
        XCTAssertTrue(recorder.waitForExistence(timeout: 2))
        recorder.click()
        XCTAssertEqual(recorder.value as? String, "Recording")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(recorder.value as? String, "Control Option Left Arrow")
    }

    func testCreateAppRule() {
        launch(["--skip-onboarding", "--open-settings"])
        app.outlines.firstMatch.staticTexts["Apps"].click()
        XCTAssertTrue(app.staticTexts["No app rules"].waitForExistence(timeout: 2))
        app.buttons["New Rule…"].click()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.buttons["Save"].isEnabled, "A rule needs an app before it can be saved")
        app.buttons["Cancel"].click()
    }

    func testCreateProfile() {
        launch(["--skip-onboarding", "--open-settings"])
        app.outlines.firstMatch.staticTexts["Profiles"].click()
        app.menuButtons["New Profile"].click()
        app.menuItems["Coding"].click()
        XCTAssertTrue(app.staticTexts["Coding Profile"].waitForExistence(timeout: 2))
    }

    func testAppearanceSwitching() {
        launch(["--skip-onboarding", "--open-settings"])
        app.outlines.firstMatch.staticTexts["Appearance"].click()
        let dark = app.radioButtons["Dark"]
        XCTAssertTrue(dark.waitForExistence(timeout: 2))
        dark.click()
        XCTAssertTrue(dark.isSelected)
        app.radioButtons["System"].click()
    }

    func testMenuBarPopoverOpens() {
        launch(["--skip-onboarding"])
        let item = app.statusItems["Tiler"]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.click()
        XCTAssertTrue(app.staticTexts["Tiler"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["Quit Tiler"].exists)
    }
}
