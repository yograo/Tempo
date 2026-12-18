import XCTest

final class ReleasePreparationUITests: XCTestCase {
    @MainActor private func launch(largeText: Bool = false, preview: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        if preview { app.launchArguments += ["-app-store-fixture"] }
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.buttons["workout-settings"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    @MainActor private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<16 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }

    @MainActor func testMinimalSettingsAndOfflinePrivacyAndSupport() {
        let app = launch()
        app.buttons["workout-settings"].tap()
        XCTAssertTrue(app.switches["spoken-cues-setting"].waitForExistence(timeout: 5))
        capture("release-settings")
        let privacy = app.buttons["privacy-policy"]
        reveal(privacy, in: app); privacy.tap()
        XCTAssertTrue(app.navigationBars["Privacy policy"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "You can create routines")).firstMatch.exists)
        capture("release-privacy")
        let contact = app.buttons["contact-developer"]
        reveal(contact, in: app); contact.tap()
        XCTAssertTrue(app.textFields["feature-title"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let support = app.buttons["help-support"]
        reveal(support, in: app); support.tap()
        XCTAssertTrue(app.navigationBars["CueFit support"].waitForExistence(timeout: 5))
        capture("release-support")
    }

    @MainActor func testLargeTextPrivacyAndSupportRemainReadable() {
        let app = launch(largeText: true)
        app.buttons["workout-settings"].tap()
        let support = app.buttons["help-support"]
        reveal(support, in: app); support.tap()
        XCTAssertTrue(app.navigationBars["CueFit support"].waitForExistence(timeout: 5))
        capture("release-support-large-text")
        let contact = app.buttons["contact-developer"]
        reveal(contact, in: app); contact.tap()
        XCTAssertTrue(app.textFields["feature-title"].waitForExistence(timeout: 5))
    }

    @MainActor func testAppStoreScreenshots() {
        let app = launch(preview: true)
        // Use real notification authorization so store captures show the normal
        // configured workout UI, and dismiss an unrelated first-boot OS banner.
        app.buttons["workout-settings"].tap()
        let alerts = app.buttons["enable-interval-alerts"]
        reveal(alerts, in: app)
        if alerts.label == "Enable interval alerts" {
            alerts.tap()
            let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
            if allow.waitForExistence(timeout: 3) { allow.tap() }
        }
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let setupBanner = XCUIApplication(bundleIdentifier: "com.apple.springboard").staticTexts["Ready for Apple Intelligence"]
        if setupBanner.exists { setupBanner.swipeUp() }
        XCTAssertTrue(app.buttons["routine-Everyday energy"].waitForExistence(timeout: 5))
        capture("store-01-library")
        openRoutine(app, named: "Everyday energy")
        capture("store-02-routine")
        app.buttons["start-routine"].tap()
        XCTAssertTrue(app.buttons["skip-preparation"].waitForExistence(timeout: 15))
        app.buttons["skip-preparation"].tap()
        XCTAssertTrue(app.staticTexts["current-step"].waitForExistence(timeout: 5))
        capture("store-03-workout")
        app.buttons["Close workout"].tap()
        app.buttons["End workout"].tap()
        XCTAssertTrue(app.buttons["start-routine"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let challenge = app.buttons["joined-wall-sit-30"]
        reveal(challenge, in: app); challenge.tap()
        XCTAssertTrue(app.buttons["start-challenge"].waitForExistence(timeout: 5))
        capture("store-04-challenge")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["workout-history"].waitForExistence(timeout: 10))
        app.buttons["workout-history"].tap()
        XCTAssertTrue(app.staticTexts["Your progress"].waitForExistence(timeout: 5))
        capture("store-05-history")
    }

    @MainActor func testChallengeReportingOptInPersistsAndDefaultsOff() {
        let app = launch()
        app.buttons["workout-settings"].tap()
        let toggle = app.switches["challenge-reporting-toggle"]
        reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "0")
        let control = toggle.switches.firstMatch
        if control.exists { control.tap() } else { toggle.tap() }
        expectation(for: NSPredicate { _, _ in toggle.value as? String == "1" && toggle.isEnabled }, evaluatedWith: toggle)
        waitForExpectations(timeout: 5)
        app.terminate()
        app.launchArguments = ["-ui-testing", "-preserve-routines"]
        app.launch()
        XCTAssertTrue(app.buttons["workout-settings"].waitForExistence(timeout: 10))
        app.buttons["workout-settings"].tap()
        reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "1")
        if control.exists { control.tap() } else { toggle.tap() }
        expectation(for: NSPredicate { _, _ in toggle.value as? String == "0" && toggle.isEnabled }, evaluatedWith: toggle)
        waitForExpectations(timeout: 5)
    }

    // Capture choreography for the public website. These pauses deliberately
    // give each screen viewing time in the recording; readiness uses assertions.
    @MainActor func testWebsitePreviewRecording() async throws {
        let app = launch(preview: true)
        print("TEMPO_PREVIEW_READY")
        try await Task.sleep(for: .seconds(3))
        openRoutine(app, named: "Everyday energy")
        try await Task.sleep(for: .seconds(2))
        app.buttons["start-routine"].tap()
        XCTAssertTrue(app.buttons["skip-preparation"].waitForExistence(timeout: 15))
        app.buttons["skip-preparation"].tap()
        XCTAssertTrue(app.staticTexts["current-step"].waitForExistence(timeout: 5))
        try await Task.sleep(for: .seconds(6))
        app.buttons["pause-resume"].tap()
        XCTAssertEqual(app.buttons["pause-resume"].label, "Resume")
        try await Task.sleep(for: .seconds(1))
        app.buttons["pause-resume"].tap()
        try await Task.sleep(for: .seconds(2))
        app.buttons["Close workout"].tap()
        app.buttons["End workout"].tap()
        XCTAssertTrue(app.buttons["start-routine"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let challenge = app.buttons["joined-wall-sit-30"]
        reveal(challenge, in: app); challenge.tap()
        XCTAssertTrue(app.buttons["start-challenge"].waitForExistence(timeout: 5))
        try await Task.sleep(for: .seconds(3))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        print("TEMPO_PREVIEW_DONE")
        try await Task.sleep(for: .seconds(1))
    }
}
