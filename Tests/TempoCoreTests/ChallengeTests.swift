import Foundation
import XCTest
@testable import TempoCore

final class ChallengeTests: XCTestCase {
    private let zone = TimeZone(identifier: "America/Los_Angeles")!
    private var definition: ChallengeDefinition {
        ChallengeDefinition(id: "wall-sit-30", revision: 1, name: "30 days of wall sits", exerciseName: "Wall sit",
            summary: "A little each day.", icon: "strength", daySeconds: (0..<30).map { $0 >= 20 ? 60 : 10 + 50 * $0 / 20 }, badgeDays: [1, 10, 20, 30])
    }
    private func date(_ value: String) -> Date { ISO8601DateFormatter().date(from: value)! }
    private var joined: Date { date("2026-03-07T18:00:00Z") }
    private func enrollment() -> ChallengeEnrollment { .init(challenge: definition, now: joined, timeZone: zone) }
    private func record(_ enrollment: ChallengeEnrollment, day: Int, outcome: WorkoutRecord.Outcome = .finished,
                        skipped: Int = 0, seconds: Double? = nil) -> WorkoutRecord {
        let start = max(enrollment.joinedAt, enrollment.date(for: day).addingTimeInterval(3600))
        let duration = seconds ?? Double(definition.daySeconds[day - 1])
        return WorkoutRecord(id: UUID(), routineID: enrollment.id, routineName: definition.name, icon: .strength,
            startedAt: start, endedAt: start.addingTimeInterval(duration + 6), activeSeconds: duration,
            skippedSteps: skipped, outcome: outcome, challengeWorkout: .init(enrollmentID: enrollment.id, day: day))
    }

    func testCalendarDaysAcrossDaylightSavingAndEndBoundary() {
        let entry = enrollment()
        XCTAssertEqual(entry.day(at: date("2026-03-08T07:59:59Z")), 1)
        XCTAssertEqual(entry.day(at: date("2026-03-08T08:00:00Z")), 2)
        XCTAssertEqual(entry.date(for: 3).timeIntervalSince(entry.date(for: 2)), 23 * 3600)
        XCTAssertTrue(entry.isActive(at: entry.date(for: 30)))
        XCTAssertFalse(entry.isActive(at: entry.date(for: 31)))
        XCTAssertNil(entry.routine(at: entry.date(for: 31)))
        XCTAssertNil(entry.routine(at: entry.date(for: 0)))
        XCTAssertEqual(entry.routine(at: entry.date(for: 21))?.totalSeconds, 60)
    }

    func testMissedDaysDoNotDelayTargetsOrBlockMilestoneBadges() {
        var entry = enrollment()
        entry.record(record(entry, day: 10))
        XCTAssertEqual(entry.completions.map(\.day), [10])
        XCTAssertEqual(entry.earnedBadges, [10])
        XCTAssertFalse(entry.isComplete(1))
        XCTAssertEqual(entry.routine(at: entry.date(for: 20))?.totalSeconds, 57)
        XCTAssertEqual(entry.routine(at: entry.date(for: 20))?.challengeWorkout?.day, 20)
        XCTAssertNil(entry.routine(at: entry.date(for: 10)))
    }

    func testCompletionIsIdempotentAndRequiresFullUnskippedWorkout() {
        var entry = enrollment()
        entry.record(record(entry, day: 1, outcome: .endedEarly))
        entry.record(record(entry, day: 1, skipped: 1))
        entry.record(record(entry, day: 1, seconds: 9))
        XCTAssertTrue(entry.completions.isEmpty)
        let complete = record(entry, day: 1)
        entry.record(complete)
        entry.record(complete)
        entry.record(record(entry, day: 1))
        XCTAssertEqual(entry.completions.count, 1)
        XCTAssertEqual(entry.earnedBadges, [1])
    }

    func testAllMilestonesAreAwardedIndependently() {
        var entry = enrollment()
        for day in [1, 10, 20, 30] { entry.record(record(entry, day: day)) }
        XCTAssertEqual(entry.earnedBadges, [1, 10, 20, 30])
        XCTAssertEqual(entry.completions.count, 4)
    }

    func testWorkoutCrossingMidnightDoesNotCreditTheWrongDay() {
        var entry = enrollment()
        let midnight = entry.date(for: 2)
        let workout = WorkoutRecord(id: UUID(), routineID: entry.id, routineName: definition.name, icon: .strength,
            startedAt: midnight.addingTimeInterval(-5), endedAt: midnight.addingTimeInterval(11), activeSeconds: 10,
            skippedSteps: 0, outcome: .finished, challengeWorkout: .init(enrollmentID: entry.id, day: 1))
        entry.record(workout)
        XCTAssertTrue(entry.completions.isEmpty)
    }

    func testStopPreservesPriorProgressAndRejectsLaterWorkouts() {
        var entry = enrollment()
        entry.record(record(entry, day: 1))
        entry.stoppedAt = entry.date(for: 2)
        entry.record(record(entry, day: 2))
        XCTAssertEqual(entry.completions.count, 1)
        XCTAssertFalse(entry.isActive(at: entry.date(for: 3)))
        XCTAssertNil(entry.routine(at: entry.date(for: 3)))
    }

    func testArchivePersistsHistoryAndChallengeTogetherAndHistoryDeletionKeepsBadges() throws {
        let entry = enrollment()
        var archive = WorkoutArchive(challenges: [entry])
        let workout = record(entry, day: 1)
        archive.finish(workout)
        archive.finish(workout)
        XCTAssertEqual(archive.records.count, 1)
        XCTAssertEqual(archive.challenges?.first?.earnedBadges, [1])
        archive.records.removeAll()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let file = WorkoutHistoryFileStore(url: url)
        try file.save(archive)
        let restored = try file.load()
        XCTAssertTrue(restored.records.isEmpty)
        XCTAssertEqual(restored.challenges?.first, archive.challenges?.first)
    }

    func testRecoveredWorkoutRetainsOriginalChallengeDayAndCreditsOnce() throws {
        let entry = enrollment()
        var timeline = WorkoutTimeline(routine: entry.routine(at: joined)!)
        _ = timeline.start(now: 100)
        let saved = SavedWorkout(id: UUID(), startedAt: joined, timeline: timeline, savedAt: joined,
            savedClock: 100, soundEnabled: true, speechEnabled: true)
        var restored = try JSONDecoder().decode(SavedWorkout.self, from: JSONEncoder().encode(saved))
        _ = restored.timeline.restore(savedClock: 100, now: 1000, elapsed: 100)
        XCTAssertEqual(restored.timeline.routine.challengeWorkout?.day, 1)
        let actualFinish = joined.addingTimeInterval(16)
        let workout = WorkoutRecord(id: saved.id, routineID: entry.id, routineName: definition.name, icon: .strength,
            startedAt: joined, endedAt: actualFinish, activeSeconds: restored.timeline.elapsedSeconds,
            skippedSteps: 0, outcome: .finished, challengeWorkout: restored.timeline.routine.challengeWorkout)
        var archive = WorkoutArchive(active: restored, challenges: [entry])
        archive.finish(workout)
        archive.finish(workout)
        XCTAssertNil(archive.active)
        XCTAssertEqual(archive.challenges?.first?.earnedBadges, [1])
    }

    func testOldArchivesAndRoutinesStillDecode() throws {
        let archive = try JSONDecoder().decode(WorkoutArchive.self, from: Data("{\"records\":[]}".utf8))
        XCTAssertNil(archive.challenges)
        let data = try JSONEncoder().encode(Routine.starter)
        XCTAssertNil(try JSONDecoder().decode(Routine.self, from: data).challengeWorkout)
    }

    func testInvalidChallengeArchiveIsPreserved() throws {
        var entry = enrollment()
        entry.completions = [.init(day: 31, workoutID: UUID(), completedAt: joined)]
        let file = WorkoutHistoryFileStore(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: file.url) }
        try file.save(WorkoutArchive(challenges: [entry]))
        let original = try Data(contentsOf: file.url)
        XCTAssertThrowsError(try file.load())
        XCTAssertEqual(try Data(contentsOf: file.url), original)
    }

    func testReminderAggregationCompletionAndExpiry() {
        var entry = enrollment()
        let preference = ChallengeReminderPreference(enabled: true, hour: 18, minute: 0)
        let dates = ChallengeReminders.dates(enrollments: [entry, entry], preference: preference, now: joined, calendar: entry.calendar)
        XCTAssertEqual(dates.count, 30)
        XCTAssertEqual(Set(dates).count, 30)
        XCTAssertEqual(entry.day(at: dates.last!), 30)
        entry.record(record(entry, day: 1))
        XCTAssertEqual(ChallengeReminders.dates(enrollments: [entry], preference: preference, now: joined, calendar: entry.calendar).count, 29)
        XCTAssertTrue(ChallengeReminders.dates(enrollments: [entry], preference: .init(), now: joined).isEmpty)
        XCTAssertTrue(ChallengeReminders.dates(enrollments: [entry], preference: preference, now: entry.date(for: 31)).isEmpty)
        entry.stoppedAt = joined
        XCTAssertTrue(ChallengeReminders.dates(enrollments: [entry], preference: preference, now: joined).isEmpty)
    }

    func testCatalogValidationAndUnknownIconFallback() throws {
        let valid = ChallengeCatalog(schemaVersion: 1, challenges: [definition])
        XCTAssertTrue(valid.isValid)
        XCTAssertFalse(ChallengeCatalog(schemaVersion: 2, challenges: [definition]).isValid)
        XCTAssertFalse(ChallengeCatalog(schemaVersion: 1, challenges: [definition, definition]).isValid)
        let data = try JSONEncoder().encode(definition)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["icon"] = "newExercise"
        let futureIcon = try JSONDecoder().decode(ChallengeDefinition.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertTrue(futureIcon.isValid)
        XCTAssertEqual(futureIcon.selectedIcon, .strength)
        json["daySeconds"] = [10, 0]
        XCTAssertFalse(try JSONDecoder().decode(ChallengeDefinition.self, from: JSONSerialization.data(withJSONObject: json)).isValid)
    }

    func testNotificationBudgetAlwaysRetainsWorkoutCompletion() {
        let routine = Routine(name: "Long routine", steps: (0..<100).map { _ in
            RoutineStep(kind: .exercise, name: "Move", seconds: 10)
        })
        var timeline = WorkoutTimeline(routine: routine)
        _ = timeline.start(now: 0)
        let plan = WorkoutAlertPlan(timeline: timeline)
        XCTAssertTrue(plan.truncated)
        XCTAssertEqual(plan.cues(capacity: 34).count, 34)
        XCTAssertTrue(plan.cues(capacity: 34).last!.isCompletion)
        XCTAssertEqual(plan.cues(capacity: 1).map(\.isCompletion), [true])
        XCTAssertTrue(plan.cues(capacity: 0).isEmpty)
        XCTAssertEqual(plan.cues(capacity: 64).count, 64)
    }

    func testClientAcceptsNewBackendChallengesAndRejectsErrors() async throws {
        let catalog = ChallengeCatalog(schemaVersion: 1, challenges: [definition])
        let data = try JSONEncoder().encode(catalog)
        let client = ChallengeCatalogClient { request in
            XCTAssertEqual(request.url, ChallengeCatalogClient.endpoint)
            return (data, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!)
        }
        let result = try await client.fetch()
        XCTAssertEqual(result, catalog)
        for status in [404, 429, 503] {
            let bad = ChallengeCatalogClient { request in
                (data, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!)
            }
            do { _ = try await bad.fetch(); XCTFail("Expected rejected response") } catch { }
        }
    }
}
