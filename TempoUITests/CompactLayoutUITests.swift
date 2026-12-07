import XCTest

final class CompactLayoutUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor private func launch(largeText: Bool = false) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.buttons["create-routine"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    @MainActor func testRoutineAndBothStarterChallengesFitWithoutScrolling() {
        let app = launch()
        let routine = app.buttons["routine-Everyday energy"]
        let create = app.buttons["create-routine"]
        XCTAssertTrue(routine.isHittable)
        XCTAssertLessThan(routine.frame.maxY, create.frame.minY)
        XCTAssertGreaterThanOrEqual(create.frame.height, 44)
        print("Compact routine card height: \(routine.frame.height) points")
        capture("compact-library")
        for name in ["Everyday energy", "Everyday energy copy"] {
            openRoutine(app, named: name)
            app.buttons["Routine options"].tap()
            app.buttons["Duplicate routine"].tap()
            app.navigationBars.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.buttons["routine-\(name) copy"].waitForExistence(timeout: 5))
        }
        for name in ["Everyday energy", "Everyday energy copy", "Everyday energy copy copy"] {
            let card = app.buttons["routine-\(name)"]
            XCTAssertTrue(card.isHittable)
            XCTAssertLessThan(card.frame.maxY, create.frame.minY)
        }
        capture("compact-library-multiple")
        app.buttons["explore-challenges"].tap()
        let wallSit = app.buttons["catalog-wall-sit-30"]
        let plank = app.buttons["catalog-plank-30"]
        XCTAssertTrue(wallSit.waitForExistence(timeout: 5))
        XCTAssertTrue(wallSit.isHittable && plank.isHittable)
        XCTAssertLessThan(plank.frame.maxY, app.frame.maxY)
        capture("compact-catalog")
        wallSit.tap()
        XCTAssertTrue(app.buttons["join-challenge"].waitForExistence(timeout: 5))
        let lastDay = app.descendants(matching: .any).matching(identifier: "challenge-day-30-upcoming").firstMatch
        XCTAssertTrue(lastDay.exists)
        XCTAssertLessThan(lastDay.frame.maxY, app.buttons["join-challenge"].frame.minY)
        capture("compact-challenge-preview")
    }

    @MainActor func testAccessibilityTextKeepsNavigationAndPrimaryActionsReachable() {
        let app = launch(largeText: true)
        capture("compact-large-text-library")
        app.buttons["workout-history"].tap()
        XCTAssertTrue(app.staticTexts["Your progress"].waitForExistence(timeout: 5))
        capture("compact-large-text-history")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let explore = app.buttons["explore-challenges"]
        for _ in 0..<6 where !explore.isHittable { app.swipeUp() }
        XCTAssertTrue(explore.isHittable)
        explore.tap()
        let challenge = app.buttons["catalog-wall-sit-30"]
        XCTAssertTrue(challenge.waitForExistence(timeout: 5))
        for _ in 0..<6 where !challenge.isHittable { app.swipeUp() }
        XCTAssertGreaterThanOrEqual(challenge.frame.minX, 0)
        XCTAssertLessThanOrEqual(challenge.frame.maxX, app.frame.maxX)
        capture("compact-large-text-catalog")
        challenge.tap()
        let join = app.buttons["join-challenge"]
        XCTAssertTrue(join.waitForExistence(timeout: 5))
        XCTAssertTrue(join.isHittable)
        XCTAssertGreaterThanOrEqual(join.frame.height, 44)
        XCTAssertLessThanOrEqual(join.frame.maxX, app.frame.maxX)
        capture("compact-large-text-preview")
    }
}
