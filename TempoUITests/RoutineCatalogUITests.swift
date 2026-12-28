import XCTest

final class RoutineCatalogUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor func testBrowseAddAndFindRoutineInLibrary() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        let browse = app.buttons["browse-routines"]
        XCTAssertTrue(browse.waitForExistence(timeout: 10))
        browse.tap()
        let card = app.buttons["routine-catalog-desk-break"]
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        capture("routine-catalog")
        card.tap()
        let add = app.buttons["add-catalog-routine"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["routine-already-added"].exists)
        capture("routine-catalog-detail")
        add.tap()
        let open = app.buttons["open-added-routine"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        capture("routine-catalog-added")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["routine-Desk break"].waitForExistence(timeout: 5), "The copy is in the library")
        XCTAssertTrue(app.buttons["routine-Everyday energy"].exists, "Existing routines are unchanged")
        // A second visit says it is already in the library; adding is explicit and never replaces it.
        app.buttons["browse-routines"].tap()
        app.buttons["routine-catalog-desk-break"].tap()
        XCTAssertTrue(app.staticTexts["routine-already-added"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["add-catalog-routine"].exists)
    }

    @MainActor func testOfflineCatalogShowsMessageAndLibraryStillWorks() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-routine-catalog-offline"]
        app.launch()
        app.buttons["browse-routines"].tap()
        XCTAssertTrue(app.staticTexts["Routines couldn’t be refreshed. Routines you added still work offline."].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["routine-catalog-desk-break"].exists)
        capture("routine-catalog-offline")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["routine-Everyday energy"].waitForExistence(timeout: 5))
    }
}
