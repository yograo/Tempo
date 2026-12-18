import XCTest

final class RobustnessUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    @MainActor private func launch(_ extra: [String] = []) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication(); app.launchArguments = ["-ui-testing"] + extra; app.launch()
        XCTAssertTrue(app.buttons["create-routine"].waitForExistence(timeout: 10))
        return app
    }
    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    @MainActor func testRoutineValidationRejectsBlankNamesZeroTimeAndRestOnly() {
        let app = launch(); app.buttons["create-routine"].tap()
        XCTAssertFalse(app.buttons["save-routine"].isEnabled)
        app.textFields["routine-name"].tap(); app.textFields["routine-name"].typeText("   \n")
        app.buttons["add-rest"].tap()
        XCTAssertTrue(app.buttons["save-step"].waitForExistence(timeout: 5)); app.buttons["save-step"].tap()
        XCTAssertFalse(app.buttons["save-routine"].isEnabled)
        app.buttons["add-exercise"].tap()
        XCTAssertTrue(app.textFields["step-name"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["save-step"].isEnabled)
        app.textFields["step-name"].tap(); app.textFields["step-name"].typeText("Stretch")
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "0 min")
        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "0 sec")
        XCTAssertFalse(app.buttons["save-step"].isEnabled)
        capture("invalid-zero-duration")
        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "1 sec")
        XCTAssertTrue(app.buttons["save-step"].isEnabled); app.buttons["save-step"].tap()
        XCTAssertFalse(app.buttons["save-routine"].isEnabled)
        app.textFields["routine-name"].tap()
        app.textFields["routine-name"].typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "Valid routine\n")
        XCTAssertTrue(app.buttons["save-routine"].isEnabled); app.buttons["save-routine"].tap()
        XCTAssertTrue(app.buttons["routine-Valid routine"].waitForExistence(timeout: 5))
    }
    @MainActor func testDiscardRoutineEditPreservesOriginalAndDuplicateIsIndependent() {
        let app = launch(); openRoutine(app, named: "Everyday energy")
        app.buttons["Routine options"].tap(); app.buttons["Edit routine"].tap()
        XCTAssertTrue(app.textFields["routine-name"].waitForExistence(timeout: 5))
        app.textFields["routine-name"].tap(); app.textFields["routine-name"].typeText(" abandoned\n")
        app.navigationBars.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Discard changes"].waitForExistence(timeout: 3)); app.buttons["Discard changes"].tap()
        XCTAssertTrue(app.staticTexts["Everyday energy"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Everyday energy abandoned"].exists)
        app.buttons["Routine options"].tap(); app.buttons["Duplicate routine"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["routine-Everyday energy copy"].waitForExistence(timeout: 5))
        openRoutine(app, named: "Everyday energy copy")
        app.buttons["Routine options"].tap(); app.buttons["Delete routine"].tap(); app.buttons["Delete routine"].tap()
        XCTAssertTrue(app.buttons["routine-Everyday energy"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["routine-Everyday energy copy"].exists)
    }
    @MainActor func testUnavailableCatalogCanRetryAndRecoversAfterRelaunch() {
        let app = launch(["-challenge-catalog-offline"])
        app.buttons["explore-challenges"].tap()
        XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["catalog-wall-sit-30"].exists)
        app.buttons["Try again"].tap()
        XCTAssertTrue(app.buttons["Try again"].exists)
        capture("offline-challenge-catalog")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        openRoutine(app, named: "Everyday energy")
        XCTAssertTrue(app.buttons["start-routine"].waitForExistence(timeout: 5))
        app.terminate(); app.launchArguments = ["-ui-testing", "-preserve-routines"]; app.launch()
        app.buttons["explore-challenges"].tap()
        XCTAssertTrue(app.buttons["catalog-wall-sit-30"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Try again"].exists)
    }
    @MainActor func testStoppingChallengeKeepsBadgesAndRejoiningStartsFresh() {
        let app = launch(["-challenge-progress-fixture"])
        app.buttons["joined-wall-sit-30"].tap()
        let earned = app.descendants(matching: .any).matching(identifier: "badge-10-earned").firstMatch
        XCTAssertTrue(earned.waitForExistence(timeout: 5))
        let stop = app.buttons["Stop this challenge"]
        let start = app.buttons["start-challenge"]
        for _ in 0..<6 {
            if stop.isHittable && stop.frame.maxY < start.frame.minY { break }
            app.swipeUp()
        }
        XCTAssertTrue(stop.isHittable)
        XCTAssertLessThan(stop.frame.maxY, start.frame.minY)
        stop.tap()
        XCTAssertTrue(app.buttons["Stop challenge"].waitForExistence(timeout: 3))
        app.buttons["Stop challenge"].tap()
        let stopped = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in !app.buttons["start-challenge"].exists }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [stopped], timeout: 3), .completed)
        for _ in 0..<6 where !earned.isHittable { app.swipeDown() }
        XCTAssertTrue(earned.exists); capture("stopped-challenge-keeps-badges")
        app.navigationBars.buttons.element(boundBy: 0).tap(); app.buttons["explore-challenges"].tap()
        app.buttons["catalog-wall-sit-30"].tap()
        XCTAssertTrue(app.buttons["join-challenge"].waitForExistence(timeout: 5)); app.buttons["join-challenge"].tap()
        XCTAssertTrue(app.buttons["dismiss-challenge-reminder"].waitForExistence(timeout: 5)); app.buttons["dismiss-challenge-reminder"].tap()
        XCTAssertTrue(app.buttons["start-challenge"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["start-challenge"].label.contains("1"))
        XCTAssertFalse(earned.exists)
    }
    @MainActor func testUnreadableHistoryShowsRecoveryMessageAndIsNotSilentlyReset() {
        let app = launch(["-corrupt-history-fixture"])
        app.buttons["workout-history"].tap()
        let message = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "saved file has been preserved")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Your first workout starts here"].exists)
        XCTAssertFalse(app.staticTexts["0s"].exists)
        capture("unreadable-history-recovery")
        app.buttons["Retry saving"].tap()
        XCTAssertTrue(message.exists)
        app.terminate(); app.launchArguments = ["-ui-testing", "-preserve-routines"]; app.launch()
        app.buttons["workout-history"].tap()
        XCTAssertTrue(message.waitForExistence(timeout: 5))
    }
    @MainActor func testDiscardUncertainFeatureRequestUnlocksANewDraft() {
        let app = launch(["-feature-request-fail-once"])
        app.buttons["workout-settings"].tap(); app.buttons["request-feature"].tap()
        XCTAssertTrue(app.textFields["feature-title"].waitForExistence(timeout: 5))
        app.textFields["feature-title"].tap(); app.textFields["feature-title"].typeText("More interval options")
        app.toolbars.buttons["Done"].tap()
        let details = app.descendants(matching: .any).matching(identifier: "feature-details").firstMatch
        details.tap(); details.typeText("Please add options for repeating exercise groups."); app.toolbars.buttons["Done"].tap()
        app.textFields["feature-email"].tap(); app.textFields["feature-email"].typeText("sample@example.com"); app.toolbars.buttons["Done"].tap()
        let send = app.buttons["send-feature-request"]
        for _ in 0..<4 where !send.isHittable { app.swipeUp() }
        send.tap(); XCTAssertTrue(app.staticTexts["feature-error"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["feature-title"].isEnabled)
        app.buttons["discard-feature-request"].tap(); app.buttons["Discard request"].tap()
        for _ in 0..<4 where !app.textFields["feature-title"].isHittable { app.swipeDown() }
        XCTAssertTrue(app.textFields["feature-title"].isEnabled)
        XCTAssertEqual(app.textFields["feature-title"].value as? String, "Give your idea a short title")
        XCTAssertFalse(app.buttons["send-feature-request"].isEnabled)
        app.terminate(); app.launchArguments = ["-ui-testing", "-preserve-feature-request"]; app.launch()
        app.buttons["workout-settings"].tap(); app.buttons["request-feature"].tap()
        XCTAssertTrue(app.textFields["feature-title"].isEnabled)
        XCTAssertEqual(app.textFields["feature-title"].value as? String, "Give your idea a short title")
    }
}
