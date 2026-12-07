import XCTest

final class ExerciseIconUITests: XCTestCase {
    @MainActor private func launch(largeText: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        XCTAssertTrue(app.buttons["create-routine"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }

    @MainActor private func enterStepName(_ app: XCUIApplication, _ name: String) {
        let field = app.textFields["step-name"]
        field.tap()
        if let value = field.value as? String, value != field.placeholderValue {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count))
        }
        field.typeText(name + "\n")
    }

    @MainActor private func assertStepIcon(_ app: XCUIApplication, _ title: String) {
        let row = app.buttons["choose-exercise-icon"]
        let matches = NSPredicate(format: "value == %@", title)
        expectation(for: matches, evaluatedWith: row)
        waitForExpectations(timeout: 5)
    }

    @MainActor func testNewExerciseSuggestsIconAndPreservesSavedSelection() {
        let app = launch()
        app.buttons["create-routine"].tap()
        app.textFields["routine-name"].tap()
        app.textFields["routine-name"].typeText("Automatic icons\n")
        app.buttons["add-exercise"].tap()
        enterStepName(app, "Plank")
        assertStepIcon(app, "Plank")
        enterStepName(app, "Wall seating")
        assertStepIcon(app, "Wall sit")
        capture("automatic-wall-sit-icon")
        enterStepName(app, "My custom exercise")
        assertStepIcon(app, "Strength")
        enterStepName(app, "Push-ups")
        assertStepIcon(app, "Push-up")
        app.buttons["save-step"].tap()
        app.buttons["save-routine"].tap()
        XCTAssertTrue(app.buttons["create-routine"].waitForExistence(timeout: 5))
        app.terminate(); app.launchArguments = ["-ui-testing", "-preserve-routines"]; app.launch()
        openRoutine(app, named: "Automatic icons")
        XCTAssertTrue(app.images["Push-up exercise icon"].exists)
        app.buttons["Routine options"].tap()
        app.buttons["Edit routine"].tap()
        app.buttons["Edit Push-ups, 30 seconds"].tap()
        enterStepName(app, "Wall sit")
        assertStepIcon(app, "Push-up")
        capture("automatic-icon-existing-selection")
        app.buttons["save-step"].tap()
        app.buttons["save-routine"].tap()
        XCTAssertTrue(app.buttons["start-routine"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.images["Push-up exercise icon"].exists)
    }

    @MainActor func testManualIconChoiceWinsAndCancelledStepDoesNotLeakChoice() {
        let app = launch()
        app.buttons["create-routine"].tap()
        app.buttons["add-exercise"].tap()
        enterStepName(app, "Plank")
        assertStepIcon(app, "Plank")
        app.buttons["choose-exercise-icon"].tap()
        // Explicitly choosing even the already suggested icon must lock it in.
        findIcon(app, id: "plank", title: "Plank").tap()
        enterStepName(app, "Squats")
        assertStepIcon(app, "Plank")
        app.buttons["choose-exercise-icon"].tap()
        findIcon(app, id: "bicepsCurl", title: "Biceps curl").tap()
        enterStepName(app, "Wall sit")
        assertStepIcon(app, "Biceps curl")
        capture("automatic-icon-manual-override")
        app.buttons["cancel-step"].tap()
        app.buttons["add-exercise"].tap()
        enterStepName(app, "Squats")
        assertStepIcon(app, "Squat")
        app.buttons["cancel-step"].tap()
        app.buttons["add-rest"].tap()
        enterStepName(app, "Plank")
        XCTAssertFalse(app.buttons["choose-exercise-icon"].exists)
    }

    @MainActor func testExerciseArtworkPersistsAndAppearsDuringWorkoutAndHistory() {
        let app = launch()
        app.buttons["create-routine"].tap()
        app.textFields["routine-name"].tap()
        app.textFields["routine-name"].typeText("Strength holds\n")
        app.buttons["choose-routine-icon"].tap()
        XCTAssertTrue(app.buttons["icon-plank"].waitForExistence(timeout: 5))
        capture("exercise-icon-picker")
        app.swipeUp()
        capture("exercise-icon-picker-full-body")
        findIcon(app, id: "wallSit", title: "Wall sit").tap()
        app.buttons["add-exercise"].tap()
        app.buttons["choose-exercise-icon"].tap()
        findIcon(app, id: "plank", title: "Plank").tap()
        app.textFields["step-name"].tap()
        app.textFields["step-name"].typeText("Plank\n")
        app.buttons["save-step"].tap()
        app.buttons["save-routine"].tap()
        XCTAssertTrue(app.buttons["create-routine"].waitForExistence(timeout: 5))
        app.terminate()
        app.launchArguments = ["-ui-testing", "-preserve-routines"]
        app.launch()
        openRoutine(app, named: "Strength holds")
        XCTAssertTrue(app.images["Wall sit routine icon"].exists)
        XCTAssertTrue(app.images["Plank exercise icon"].exists)
        capture("exercise-icon-routine")
        app.buttons["start-routine"].tap()
        XCTAssertTrue(app.staticTexts["current-step"].waitForExistence(timeout: 10))
        app.buttons["pause-resume"].tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home)
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.01))
        top.press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.85)))
        if springboard.buttons["Allow"].waitForExistence(timeout: 2) { springboard.buttons["Allow"].tap() }
        XCTAssertTrue(springboard.staticTexts["Strength holds"].waitForExistence(timeout: 10))
        capture("exercise-icon-live-activity")
        app.activate()
        XCTAssertTrue(app.buttons["pause-resume"].waitForExistence(timeout: 5))
        capture("exercise-icon-workout-portrait")
        XCUIDevice.shared.orientation = .landscapeLeft
        let landscape = NSPredicate { _, _ in app.frame.width > app.frame.height }
        expectation(for: landscape, evaluatedWith: app)
        waitForExpectations(timeout: 5)
        capture("exercise-icon-workout-landscape")
        app.buttons["Close workout"].tap()
        app.buttons["End workout"].tap()
        XCTAssertTrue(app.buttons["start-routine"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["workout-history"].tap()
        XCTAssertTrue(app.staticTexts["Strength holds"].waitForExistence(timeout: 5))
        capture("exercise-icon-history")
    }

    @MainActor func testLargeTextPickerSearchAndNoResults() {
        let app = launch(largeText: true)
        app.buttons["create-routine"].tap()
        app.buttons["choose-routine-icon"].tap()
        XCTAssertTrue(app.buttons["icon-plank"].waitForExistence(timeout: 5))
        capture("exercise-icon-large-text")
        let search = app.searchFields.firstMatch
        search.tap(); search.typeText("NoSuchExercise")
        XCTAssertTrue(app.staticTexts["No matching icons. Try another exercise or activity."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["icon-plank"].exists)
        let wallSit = findIcon(app, id: "wallSit", title: "Wall sit")
        XCTAssertGreaterThanOrEqual(wallSit.frame.height, 44)
        XCTAssertTrue(wallSit.isHittable)
        capture("exercise-icon-large-text-search")
        wallSit.tap()
        XCTAssertTrue(app.buttons["choose-routine-icon"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Wall sit"].exists)
    }

    @MainActor func testCategoryFiltersAndAliasesSelectNewIcons() {
        let app = launch()
        app.buttons["create-routine"].tap()
        app.textFields["routine-name"].tap()
        app.textFields["routine-name"].typeText("Expanded library\n")
        app.buttons["choose-routine-icon"].tap()
        XCTAssertTrue(app.buttons["icon-category"].waitForExistence(timeout: 5))
        app.buttons["icon-category"].tap()
        app.buttons["Mobility & yoga"].tap()
        XCTAssertEqual(app.staticTexts["icon-result-count"].label, "6 icons")
        XCTAssertTrue(app.buttons["icon-downwardDog"].exists)
        XCTAssertFalse(app.buttons["icon-plank"].exists)
        capture("exercise-library-mobility")
        let search = app.searchFields.firstMatch
        search.tap(); search.typeText("abs")
        XCTAssertTrue(app.buttons["clear-icon-filters"].waitForExistence(timeout: 5))
        app.buttons["clear-icon-filters"].tap()
        XCTAssertEqual(app.staticTexts["icon-result-count"].label, "60 icons")
        app.buttons["icon-category"].tap()
        app.buttons["Upper body"].tap()
        let curl = findIcon(app, id: "bicepsCurl", title: "dumbbell")
        XCTAssertEqual(app.staticTexts["icon-result-count"].label, "4 icons")
        capture("exercise-library-dumbbell-search")
        curl.tap()
        app.buttons["add-exercise"].tap()
        app.buttons["choose-exercise-icon"].tap()
        findIcon(app, id: "rowingMachine", title: "rower").tap()
        app.textFields["step-name"].tap(); app.textFields["step-name"].typeText("Rowing\n")
        app.buttons["save-step"].tap(); app.buttons["save-routine"].tap()
        XCTAssertTrue(app.buttons["create-routine"].waitForExistence(timeout: 5))
        app.terminate(); app.launchArguments = ["-ui-testing", "-preserve-routines"]; app.launch()
        openRoutine(app, named: "Expanded library")
        XCTAssertTrue(app.images["Biceps curl routine icon"].exists)
        XCTAssertTrue(app.images["Rowing machine exercise icon"].exists)
        capture("exercise-library-saved-routine")
    }
}
