import Foundation
import XCTest
@testable import TempoCore

final class RobustnessTests: XCTestCase {
    private func withArchive(_ archive: WorkoutArchive, check: (WorkoutHistoryFileStore) throws -> Void) throws {
        let file = WorkoutHistoryFileStore(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: file.url) }
        try file.save(archive)
        try check(file)
    }
    private func saved() -> SavedWorkout {
        SavedWorkout(id: UUID(), startedAt: Date(), timeline: WorkoutTimeline(routine: .starter), savedAt: Date(), savedClock: 100,
                     soundEnabled: true, speechEnabled: true)
    }
    func testCorruptOversizedPreparationIsRejectedBeforeTimerDisplay() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(saved())) as? [String: Any])
        var timeline = try XCTUnwrap(json["timeline"] as? [String: Any])
        timeline["preparationSeconds"] = Int.max
        timeline["remaining"] = Double(Int.max)
        json["timeline"] = timeline
        let corrupt = try JSONDecoder().decode(SavedWorkout.self, from: JSONSerialization.data(withJSONObject: json))
        try withArchive(WorkoutArchive(active: corrupt)) { file in
            let original = try Data(contentsOf: file.url)
            XCTAssertThrowsError(try file.load())
            XCTAssertEqual(try Data(contentsOf: file.url), original)
        }
    }
    func testExtremeSavedDatesAreRejectedWithoutReplacingHistory() throws {
        let date = Date(timeIntervalSinceReferenceDate: 1e100)
        let record = WorkoutRecord(id: UUID(), routineID: UUID(), routineName: "Corrupt timestamp", icon: .core,
            startedAt: date, endedAt: date, activeSeconds: 10, skippedSteps: 0, outcome: .finished)
        try withArchive(WorkoutArchive(records: [record])) { file in
            let original = try Data(contentsOf: file.url)
            XCTAssertThrowsError(try file.load())
            XCTAssertEqual(try Data(contentsOf: file.url), original)
        }
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(saved())) as? [String: Any])
        json["savedAt"] = 1e100
        let corrupt = try JSONDecoder().decode(SavedWorkout.self, from: JSONSerialization.data(withJSONObject: json))
        try withArchive(WorkoutArchive(active: corrupt)) { file in XCTAssertThrowsError(try file.load()) }
    }
    func testExtremeEnrollmentDateIsRejectedBeforeCalendarArithmetic() throws {
        let plan = ChallengeDefinition(id: "daily", revision: 1, name: "Daily", exerciseName: "Hold", summary: "Daily exercise", icon: "strength",
                                       daySeconds: [10, 20], badgeDays: [1, 2])
        let enrollment = ChallengeEnrollment(challenge: plan, now: Date(timeIntervalSinceReferenceDate: 1e100))
        try withArchive(WorkoutArchive(challenges: [enrollment])) { file in XCTAssertThrowsError(try file.load()) }
    }
    func testDisplayedDurationsSaturateInsteadOfCrashingOnCorruptOrOverflowingValues() {
        XCTAssertEqual(DurationText.wholeSeconds(10.4), 10)
        XCTAssertEqual(DurationText.wholeSeconds(10.5), 11)
        XCTAssertEqual(DurationText.wholeSeconds(10.01, rounding: .up), 11)
        XCTAssertEqual(DurationText.wholeSeconds(-100), 0)
        XCTAssertEqual(DurationText.wholeSeconds(.nan), 0)
        XCTAssertEqual(DurationText.wholeSeconds(.infinity), Int.max)
        XCTAssertEqual(DurationText.wholeSeconds(Double(Int.max)), Int.max)
        // Individually valid large history durations can overflow their weekly sum.
        let values = [Double(Int.max) / 2, Double(Int.max) / 2, 100]
        XCTAssertEqual(DurationText.wholeSeconds(values.reduce(0, +)), Int.max)
        let timeline = WorkoutTimeline(routine: .starter, preparationSeconds: Int.max)
        XCTAssertTrue(timeline.isValidSnapshot)
        XCTAssertEqual(timeline.remainingSeconds, 3599)
    }
    func testCorruptCheckpointIndicesAndDeadlinesAreRejected() throws {
        var timeline = WorkoutTimeline(routine: .starter); _ = timeline.start(now: 100)
        let original = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(timeline)) as? [String: Any])
        for mutation: [String: Any] in [["stepIndex": -1], ["stepIndex": 999], ["remaining": -1],
            ["remaining": 7], ["skippedSteps": -1], ["elapsedSeconds": 1e100], ["deadline": NSNull()]] {
            let json = original.merging(mutation) { _, updated in updated }
            let decoded = try JSONDecoder().decode(WorkoutTimeline.self, from: JSONSerialization.data(withJSONObject: json))
            XCTAssertFalse(decoded.isValidSnapshot)
        }
    }
    func testImpossibleSavedDeadlineAndNegativeClockAreRejected() throws {
        var timeline = WorkoutTimeline(routine: .starter); _ = timeline.start(now: 100)
        let saved = SavedWorkout(id: UUID(), startedAt: Date(), timeline: timeline, savedAt: Date(), savedClock: 100,
                                 soundEnabled: true, speechEnabled: true)
        let original = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as? [String: Any])
        for negativeClock in [false, true] {
            var json = original
            if negativeClock { json["savedClock"] = -1e100 }
            else {
                var timer = try XCTUnwrap(json["timeline"] as? [String: Any]); timer["deadline"] = 1e100; json["timeline"] = timer
            }
            let decoded = try JSONDecoder().decode(SavedWorkout.self, from: JSONSerialization.data(withJSONObject: json))
            try withArchive(WorkoutArchive(active: decoded)) { file in XCTAssertThrowsError(try file.load()) }
        }
    }
    func testMalformedCatalogResponsesNeverBecomeAUsablePlan() async throws {
        let good = ChallengeCatalog(schemaVersion: 1, challenges: [])
        let goodData = try JSONEncoder().encode(good)
        for (body, status, contentType) in [(Data("{".utf8), 200, "application/json"),
            (Data("{\"schemaVersion\":2,\"challenges\":[]}".utf8), 200, "application/json"),
            (Data("{\"schemaVersion\":1,\"challenges\":[{}]}".utf8), 200, "application/json"),
            (Data(repeating: 32, count: 1_048_577), 200, "application/json"),
            (goodData, 200, "text/html"), (goodData, 302, "application/json"), (goodData, 500, "application/json")] {
            let client = ChallengeCatalogClient { request in
                (body, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": contentType])!)
            }
            do { _ = try await client.fetch(); XCTFail("Invalid catalog was accepted") } catch { }
        }
        let empty = ChallengeCatalogClient { request in
            (goodData, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!)
        }
        let catalog = try await empty.fetch()
        XCTAssertEqual(catalog, good) // An intentionally empty catalog is valid.
        let offline = ChallengeCatalogClient { _ in throw URLError(.notConnectedToInternet) }
        do { _ = try await offline.fetch(); XCTFail("Expected network failure") } catch { }
    }
    func testDeterministicTimerStressPreservesBoundsAcrossPauseSkipAndRecovery() throws {
        var seed: UInt64 = 0x54454d504f
        func random(_ bound: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1; return Int((seed >> 32) % UInt64(bound)) }
        for run in 0..<200 {
            let routine = Routine(name: "Stress \(run)", steps: (0..<(1 + random(20))).map { index in
                RoutineStep(kind: index % 2 == 0 ? .exercise : .rest, name: "Interval", seconds: 1 + random(60))
            })
            var timeline = WorkoutTimeline(routine: routine)
            var clock = 100.0
            _ = timeline.start(now: clock)
            for _ in 0..<150 {
                clock += Double(random(100)) / 10
                switch random(5) {
                case 0: _ = timeline.pause(now: clock)
                case 1: timeline.resume(now: clock)
                case 2: _ = timeline.skip(now: clock)
                case 3:
                    timeline = try JSONDecoder().decode(WorkoutTimeline.self, from: JSONEncoder().encode(timeline))
                    let elapsed = Double(random(120))
                    _ = timeline.restore(savedClock: clock, now: clock + elapsed, elapsed: elapsed)
                    clock += elapsed
                default: _ = timeline.tick(now: clock)
                }
                XCTAssertTrue(timeline.isValidSnapshot, "Invalid snapshot after stress run \(run)")
                XCTAssertTrue(timeline.elapsedSeconds.isFinite)
                XCTAssertGreaterThanOrEqual(timeline.remainingSeconds, 0)
                XCTAssertLessThanOrEqual(timeline.totalRemaining, routine.totalSeconds + 6)
                XCTAssertGreaterThanOrEqual(timeline.stepProgress, 0)
                XCTAssertLessThanOrEqual(timeline.stepProgress, 1)
                if timeline.state == .completed { break }
            }
        }
    }
}
