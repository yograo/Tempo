import XCTest

extension XCTestCase {
    @MainActor func findIcon(_ app: XCUIApplication, id: String, title: String) -> XCUIElement {
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        if let value = search.value as? String, value != "Search icons", !value.isEmpty {
            search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count))
        }
        search.typeText(title)
        let icon = app.buttons["icon-\(id)"]
        XCTAssertTrue(icon.waitForExistence(timeout: 5))
        return icon
    }
    /// A lazy card can exist in the accessibility tree while hidden behind the
    /// fixed Create button. Scroll its full frame into view before tapping.
    @MainActor func openRoutine(_ app: XCUIApplication, named name: String, file: StaticString = #filePath, line: UInt = #line) {
        let create = app.buttons["create-routine"]
        XCTAssertTrue(create.waitForExistence(timeout: 5), file: file, line: line)
        let card = app.buttons["routine-\(name)"]
        for _ in 0..<8 {
            if card.exists && card.isHittable && card.frame.maxY < create.frame.minY { break }
            app.swipeUp()
        }
        XCTAssertTrue(card.exists && card.isHittable, "Routine must be visible before opening", file: file, line: line)
        card.tap()
        XCTAssertTrue(app.buttons["start-routine"].waitForExistence(timeout: 5), file: file, line: line)
    }
}
