import XCTest

final class HomeScreenTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testInvalidMeetingDisablesLaunchAndResetAsksFirst() {
        let app = XCUIApplication()
        app.launch()
        let launch = app.buttons["Launch Zoom"]
        let reset = app.buttons["Reset & Launch…"]
        XCTAssertTrue(launch.waitForExistence(timeout: 10))
        XCTAssertTrue(launch.isEnabled)
        attachScreenshot(of: app, named: "home")

        let meeting = app.textFields["meeting"]
        meeting.tap()
        meeting.typeText("not a meeting\n")
        XCTAssertTrue(app.staticTexts["That isn't a Zoom link or meeting ID."].waitForExistence(timeout: 5))
        XCTAssertFalse(launch.isEnabled)
        XCTAssertFalse(reset.isEnabled)
        attachScreenshot(of: app, named: "invalid-meeting")

        app.terminate()
        app.launch()
        XCTAssertTrue(reset.waitForExistence(timeout: 10))
        reset.tap()
        let alert = app.alerts["Wipe Zoom's data in this app?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "reset-confirmation")
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(launch.exists)
        XCTAssertFalse(app.buttons["Close Zoom"].exists)
    }
}

/// Opens the real Zoom web client, so it needs the network and breaks when Zoom changes its page.
/// Runs only with `TEST_RUNNER_LIVE_ZOOM=1`. It stops at Zoom's join form and never joins.
final class LiveZoomTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE_ZOOM"] == "1", "Set TEST_RUNNER_LIVE_ZOOM=1")
    }

    @MainActor
    func testTestMeetingReachesTheJoinFormWithTheNameFilled() {
        let app = XCUIApplication()
        app.launch()
        let name = app.textFields["name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText("Test Guest\n")
        let meeting = app.textFields["meeting"]
        meeting.tap()
        meeting.typeText("https://zoom.us/test\n")
        app.buttons["Launch Zoom"].tap()

        // Zoom's public test page: its own Join button creates a meeting and follows a /j/ link.
        let join = app.webViews.links.matching(NSPredicate(format: "label ==[c] 'join'"))
        XCTAssertTrue(join.firstMatch.waitForExistence(timeout: 30))
        attachScreenshot(of: app, named: "live-test-page")
        join.element(boundBy: join.count - 1).tap()

        let filled = app.webViews.textFields.matching(NSPredicate(format: "value == 'Test Guest'")).firstMatch
        let reached = filled.waitForExistence(timeout: 45)
        attachScreenshot(of: app, named: "live-join-form")
        XCTAssertTrue(reached, "The join form did not appear with the saved name")

        app.buttons["Close Zoom"].tap()
        app.alerts["Close Zoom?"].buttons["Close Zoom"].tap()
        XCTAssertTrue(app.buttons["Launch Zoom"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testDesktopLayoutLoadsAndResetStartsClean() {
        let app = XCUIApplication()
        app.launch()
        let desktop = app.switches.firstMatch
        XCTAssertTrue(desktop.waitForExistence(timeout: 10))
        desktop.switches.firstMatch.tap()
        app.buttons["Launch Zoom"].tap()
        XCTAssertTrue(app.webViews.buttons.firstMatch.waitForExistence(timeout: 45))
        attachScreenshot(of: app, named: "live-desktop-layout")
        app.buttons["Close Zoom"].tap()

        // Zoom has now stored cookies and caches; the reset must clear them and still launch.
        app.buttons["Reset & Launch…"].tap()
        app.alerts.buttons["Reset & Launch"].tap()
        let opened = app.webViews.buttons.firstMatch.waitForExistence(timeout: 45)
        attachScreenshot(of: app, named: "live-after-reset")
        XCTAssertTrue(opened)
    }
}

extension XCTestCase {
    @MainActor
    func attachScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
