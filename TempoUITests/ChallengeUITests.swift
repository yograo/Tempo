import XCTest

final class ChallengeUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor private func join(_ app: XCUIApplication) {
        let explore = app.buttons["explore-challenges"]
        XCTAssertTrue(explore.waitForExistence(timeout: 10))
        capture("challenge-library")
        explore.tap()
        XCTAssertTrue(app.buttons["catalog-wall-sit-30"].waitForExistence(timeout: 8))
        capture("challenge-catalog")
        app.buttons["catalog-wall-sit-30"].tap()
        XCTAssertTrue(app.buttons["join-challenge"].waitForExistence(timeout: 5))
        let disclosure = app.staticTexts["challenge-reporting-disclosure"]
        XCTAssertTrue(disclosure.exists)
        if !disclosure.isHittable { app.swipeUp() }
        capture("challenge-preview")
        app.buttons["join-challenge"].tap()
        XCTAssertTrue(app.buttons["dismiss-challenge-reminder"].waitForExistence(timeout: 5))
        capture("challenge-reminder")
        app.buttons["dismiss-challenge-reminder"].tap()
        XCTAssertTrue(app.buttons["start-challenge"].waitForExistence(timeout: 5))
    }

    @MainActor func testJoinFinishBadgeAndOfflineRelaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        join(app)
        capture("challenge-progress-before")
        app.buttons["start-challenge"].tap()
        XCTAssertTrue(app.buttons["finish-workout"].waitForExistence(timeout: 35))
        app.buttons["finish-workout"].tap()
        let earned = app.descendants(matching: .any).matching(identifier: "badge-1-earned").firstMatch
        XCTAssertTrue(earned.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["start-challenge"].exists)
        capture("challenge-day-one-badge")
        app.terminate()
        app.launchArguments = ["-ui-testing", "-preserve-routines", "-challenge-catalog-offline"]
        app.launch()
        let joined = app.buttons["joined-wall-sit-30"]
        XCTAssertTrue(joined.waitForExistence(timeout: 10))
        joined.tap()
        XCTAssertTrue(earned.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["start-challenge"].exists)
        capture("challenge-offline-progress")
    }

    @MainActor func testSkippedWorkoutDoesNotCompleteDayAndCanRetry() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        join(app)
        app.buttons["start-challenge"].tap()
        XCTAssertTrue(app.buttons["skip-step"].waitForExistence(timeout: 15))
        app.buttons["skip-step"].tap()
        XCTAssertTrue(app.buttons["finish-workout"].waitForExistence(timeout: 5))
        app.buttons["finish-workout"].tap()
        XCTAssertTrue(app.buttons["start-challenge"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "badge-1-earned").firstMatch.exists)
    }

    @MainActor func testMissedDaysAndIndependentMilestones() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-challenge-progress-fixture"]
        app.launch()
        let joined = app.buttons["joined-wall-sit-30"]
        XCTAssertTrue(joined.waitForExistence(timeout: 10))
        joined.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "badge-10-earned").firstMatch.waitForExistence(timeout: 5))
        let lastDay = app.descendants(matching: .any).matching(identifier: "challenge-day-30-upcoming").firstMatch
        XCTAssertTrue(lastDay.exists)
        XCTAssertLessThan(lastDay.frame.maxY, app.buttons["start-challenge"].frame.minY)
        capture("challenge-milestones")
        app.swipeUp()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "challenge-day-2-missed").firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "challenge-day-20-today").firstMatch.exists)
        XCTAssertTrue(app.buttons["start-challenge"].exists)
        capture("challenge-missed-days")
    }
}
