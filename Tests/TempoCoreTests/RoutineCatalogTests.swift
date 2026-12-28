import Foundation
import XCTest
@testable import TempoCore

final class RoutineCatalogTests: XCTestCase {
    private func definition(id: String = "desk-break", revision: Int = 1, steps: [RoutineDefinition.Step]? = nil) -> RoutineDefinition {
        RoutineDefinition(id: id, revision: revision, name: "Desk break", summary: "Five quick minutes.", icon: "intervals", steps: steps ?? [
            .init(kind: .exercise, name: "Squats", seconds: 40, icon: "squat"),
            .init(kind: .rest, name: "", seconds: 20, icon: nil),
            .init(kind: .exercise, name: "Plank", seconds: 30, icon: "plank")])
    }

    private static func response(_ request: URLRequest, _ status: Int, type: String = "application/json") -> HTTPURLResponse {
        HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": type])!
    }

    func testBackendJSONDecodesAndValidates() throws {
        let json = #"{"schemaVersion":1,"routines":[{"id":"desk-break","revision":2,"name":"Desk break","summary":"","icon":"intervals","steps":[{"kind":"exercise","name":"Squats","seconds":40,"icon":"squat"},{"kind":"rest","name":"Breathe","seconds":20}]}]}"#
        let catalog = try JSONDecoder().decode(RoutineCatalog.self, from: Data(json.utf8))
        XCTAssertTrue(catalog.isValid)
        XCTAssertEqual(catalog.routines[0].totalSeconds, 60)
        XCTAssertEqual(catalog.routines[0].exerciseCount, 1)
        XCTAssertNil(catalog.routines[0].steps[1].icon)
    }

    func testInvalidDefinitionsAreRejected() {
        XCTAssertTrue(definition().isValid)
        let exercise = RoutineDefinition.Step(kind: .exercise, name: "Squats", seconds: 40, icon: "squat")
        let rest = RoutineDefinition.Step(kind: .rest, name: "", seconds: 20, icon: nil)
        XCTAssertFalse(definition(id: "Bad_ID").isValid)
        XCTAssertFalse(definition(revision: 0).isValid)
        XCTAssertFalse(definition(steps: []).isValid)
        XCTAssertFalse(definition(steps: [rest]).isValid, "needs an exercise")
        XCTAssertFalse(definition(steps: Array(repeating: exercise, count: 61)).isValid)
        XCTAssertTrue(definition(steps: Array(repeating: exercise, count: 60)).isValid)
        for seconds in [0, 3600, -5] {
            XCTAssertFalse(definition(steps: [.init(kind: .exercise, name: "A", seconds: seconds, icon: "squat")]).isValid)
        }
        XCTAssertFalse(definition(steps: [.init(kind: .exercise, name: " ", seconds: 10, icon: "squat")]).isValid)
        XCTAssertFalse(definition(steps: [.init(kind: .exercise, name: "A", seconds: 10, icon: nil)]).isValid)
        XCTAssertFalse(definition(steps: [exercise, .init(kind: .rest, name: "", seconds: 5, icon: "squat")]).isValid)
        XCTAssertFalse(definition(steps: [.init(kind: .exercise, name: String(repeating: "a", count: 61), seconds: 10, icon: "squat")]).isValid)
        XCTAssertFalse(RoutineCatalog(schemaVersion: 2, routines: []).isValid)
        XCTAssertFalse(RoutineCatalog(schemaVersion: 1, routines: [definition(), definition()]).isValid, "duplicate IDs")
        XCTAssertTrue(RoutineCatalog(schemaVersion: 1, routines: []).isValid)
    }

    func testAddingCreatesAnIndependentValidRoutineAndKeepsUnknownIconsSafe() throws {
        let published = definition(steps: [.init(kind: .exercise, name: "Future move", seconds: 30, icon: "notInThisApp"),
                                           .init(kind: .rest, name: "", seconds: 10, icon: nil)])
        let first = published.makeRoutine(), second = published.makeRoutine()
        XCTAssertTrue(first.isValid)
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertNotEqual(first.steps[0].id, second.steps[0].id)
        XCTAssertEqual(first.catalogID, "desk-break")
        XCTAssertEqual(first.catalogRevision, 1)
        XCTAssertEqual(first.steps[0].selectedIcon, .strength)
        XCTAssertNil(first.steps[1].icon)
        XCTAssertEqual(first.steps.map(\.seconds), [30, 10])
        XCTAssertEqual(try JSONDecoder().decode(Routine.self, from: JSONEncoder().encode(first)), first)
    }

    func testRoutinesSavedBeforeTheCatalogStillOpen() throws {
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(Routine.starter)) as? [String: Any])
        legacy.removeValue(forKey: "catalogID"); legacy.removeValue(forKey: "catalogRevision")
        let restored = try JSONDecoder().decode(Routine.self, from: JSONSerialization.data(withJSONObject: legacy))
        XCTAssertNil(restored.catalogID)
        XCTAssertEqual(restored.steps.count, Routine.starter.steps.count)
    }

    func testClientAcceptsValidCatalogsAndRejectsErrorsAndInvalidData() async throws {
        let catalog = RoutineCatalog(schemaVersion: 1, routines: [definition()])
        let data = try JSONEncoder().encode(catalog)
        let ok = RoutineCatalogClient { request in
            XCTAssertEqual(request.url, RoutineCatalogClient.endpoint)
            XCTAssertEqual(request.url?.path, "/v1/routines")
            return (data, Self.response(request, 200))
        }
        let fetched = try await ok.fetch()
        XCTAssertEqual(fetched, catalog)
        for status in [404, 429, 503] {
            do { _ = try await RoutineCatalogClient { (data, Self.response($0, status)) }.fetch(); XCTFail("Expected rejection") } catch { }
        }
        do { _ = try await RoutineCatalogClient { (data, Self.response($0, 200, type: "text/html")) }.fetch(); XCTFail("Expected rejection") } catch { }
        let invalid = Data(#"{"schemaVersion":1,"routines":[{"id":"x","revision":1,"name":"A","summary":"","icon":"intervals","steps":[]}]}"#.utf8)
        do { _ = try await RoutineCatalogClient { (invalid, Self.response($0, 200)) }.fetch(); XCTFail("Expected rejection") } catch { }
    }

    func testSingleLineTextRulesMatchTheBackendFixture() throws {
        struct Case: Decodable { let name: String; let text: String; let valid: Bool }
        struct Fixture: Decodable { let cases: [Case] }
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/routine-text.json")
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        XCTAssertGreaterThanOrEqual(fixture.cases.count, 10)
        for item in fixture.cases {
            let value = definition(steps: [.init(kind: .exercise, name: item.text, seconds: 10, icon: "squat"),
                                           .init(kind: .rest, name: item.text, seconds: 5, icon: nil)])
            let named = RoutineDefinition(id: "x", revision: 1, name: item.text, summary: item.text, icon: "intervals", steps: value.steps)
            XCTAssertEqual(named.isValid, item.valid, item.name)
        }
    }

    func testAnEmojiNameDoesNotRejectTheWholeCatalog() throws {
        let runner = definition(id: "runner", steps: [.init(kind: .exercise, name: "Runner \u{1F3C3}\u{200D}\u{2640}\u{FE0F}", seconds: 30, icon: "running")])
        let catalog = RoutineCatalog(schemaVersion: 1, routines: [definition(), runner])
        XCTAssertTrue(catalog.isValid)
    }
}
