import XCTest

final class InactivityReminderUITests: XCTestCase {
    @MainActor private func launch() -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-inactivity-reminder-fast"]
        app.launch()
        XCTAssertTrue(app.buttons["workout-settings"].waitForExistence(timeout: 10))
        app.buttons["workout-settings"].tap()
        return app
    }

    @MainActor private func enable(_ app: XCUIApplication) {
        let toggle = app.switches["inactivity-reminder-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if !toggle.isHittable { app.swipeUp() }
        XCTAssertEqual(toggle.value as? String, "0")
        tapSwitch(toggle)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if springboard.buttons["Allow"].waitForExistence(timeout: 3) { springboard.buttons["Allow"].tap() }
        let ready = NSPredicate { _, _ in toggle.value as? String == "1" && toggle.isEnabled }
        expectation(for: ready, evaluatedWith: toggle)
        waitForExpectations(timeout: 10)
    }

    @MainActor private func tapSwitch(_ row: XCUIElement) {
        let control = row.switches.firstMatch
        if control.exists { control.tap() } else { row.tap() }
    }

    @MainActor private func notificationCenter() -> XCUIApplication {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.01))
        top.press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.85)))
        return springboard
    }

    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    @MainActor func testReminderArrivesAfterTerminationAndReturningClearsIt() {
        let app = launch()
        enable(app)
        capture("inactivity-reminder-settings")
        XCUIDevice.shared.press(.home)
        app.terminate()
        let springboard = notificationCenter()
        let reminder = springboard.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Ready for a little movement?")).firstMatch
        XCTAssertTrue(reminder.waitForExistence(timeout: 35))
        capture("inactivity-reminder-delivered")
        app.launchArguments = ["-ui-testing", "-preserve-routines", "-inactivity-reminder-fast"]
        app.launch()
        XCTAssertTrue(app.buttons["workout-settings"].waitForExistence(timeout: 10))
        app.buttons["workout-settings"].tap()
        let toggle = app.switches["inactivity-reminder-toggle"]
        XCTAssertEqual(toggle.value as? String, "1")
        tapSwitch(toggle)
        expectation(for: NSPredicate { _, _ in toggle.value as? String == "0" && toggle.isEnabled }, evaluatedWith: toggle)
        waitForExpectations(timeout: 5)
        XCUIDevice.shared.press(.home)
        app.terminate()
        _ = notificationCenter()
        XCTAssertFalse(reminder.waitForExistence(timeout: 25))
    }
}
