import XCTest

/// UI tests run Tiler with `--ui-testing`, which uses an in-memory configuration (the
/// real settings file is never touched). `--skip-onboarding` and `--open-settings`
/// select the starting surface.
///
/// Window-moving behavior is covered by the TilerKit unit tests; these tests cover the
/// app's surfaces. Requires full Xcode (XCUITest is not part of the Command Line Tools).
@MainActor
final class TilerUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ arguments: [String]) {
        app.launchArguments = ["--ui-testing"] + arguments
        app.launch()
    }

    /// The layout editor's name field. SwiftUI labels it through a linked title element,
    /// which XCUITest's name lookup ignores, so it is matched by its value.
    private func layoutNameField(showing name: String) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "value == %@", name)).firstMatch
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

    func testSearchOpensLayoutWhileLayoutsPageIsOpen() {
        launch(["--skip-onboarding", "--open-settings"])
        app.outlines.firstMatch.staticTexts["Layouts"].click()
        XCTAssertTrue(layoutNameField(showing: "Two Columns").waitForExistence(timeout: 5))
        let search = app.searchFields.firstMatch
        search.click()
        search.typeText("Pillar")
        let result = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Pillar'")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 2))
        result.click()
        XCTAssertTrue(layoutNameField(showing: "Pillar").waitForExistence(timeout: 5))
    }

    func testCreateLayoutFromPreset() {
        launch(["--skip-onboarding", "--open-settings"])
        app.outlines.firstMatch.staticTexts["Layouts"].click()
        app.menuButtons["New Layout"].firstMatch.click()
        app.menuItems["From Preset"].hover()
        app.menuItems["Pillar"].click()
        XCTAssertTrue(layoutNameField(showing: "Pillar").waitForExistence(timeout: 5))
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
        // macOS radio buttons report their state as the value, not as `isSelected`.
        XCTAssertEqual(dark.value as? Int, 1)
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
