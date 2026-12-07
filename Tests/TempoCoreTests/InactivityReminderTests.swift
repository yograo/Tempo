import Foundation
import XCTest
@testable import TempoCore

final class InactivityReminderTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testReminderWaitsSeventyTwoHoursAndDoesNotRepeatAfterExpiry() {
        let preference = InactivityReminderPreference(enabled: true, lastActiveAt: now)
        let due = now.addingTimeInterval(72 * 3600)
        XCTAssertEqual(preference.scheduledDate(now: now), due)
        XCTAssertEqual(preference.scheduledDate(now: due.addingTimeInterval(-1)), due)
        XCTAssertNil(preference.scheduledDate(now: due))
        XCTAssertNil(preference.scheduledDate(now: due.addingTimeInterval(7 * 86400)))
    }

    func testReturningResetsDeadlineAndDisablingCancelsIt() {
        var preference = InactivityReminderPreference(enabled: true, lastActiveAt: now)
        let returned = now.addingTimeInterval(60 * 3600)
        preference.recordActivity(at: returned)
        XCTAssertEqual(preference.scheduledDate(now: returned), returned.addingTimeInterval(72 * 3600))
        preference.enabled = false
        preference.recordActivity(at: returned.addingTimeInterval(100))
        XCTAssertEqual(preference.lastActiveAt, returned)
        XCTAssertNil(preference.scheduledDate(now: returned))
    }

    func testPreferencePersistsWithoutChangingOldHistory() throws {
        let legacy = try JSONDecoder().decode(WorkoutArchive.self, from: Data("{\"records\":[]}".utf8))
        XCTAssertNil(legacy.inactivityReminder)
        XCTAssertNil(InactivityReminderPreference().scheduledDate(now: now))
        let file = WorkoutHistoryFileStore(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: file.url) }
        var archive = legacy
        archive.inactivityReminder = .init(enabled: true, lastActiveAt: now)
        try file.save(archive)
        let restored = try file.load()
        XCTAssertEqual(restored.inactivityReminder, archive.inactivityReminder)
        XCTAssertEqual(restored.records, legacy.records)
    }

    func testInvalidReminderStatePreservesTheArchive() throws {
        let file = WorkoutHistoryFileStore(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: file.url) }
        var archive = WorkoutArchive()
        archive.inactivityReminder = .init(enabled: true, lastActiveAt: nil)
        try file.save(archive)
        let original = try Data(contentsOf: file.url)
        XCTAssertThrowsError(try file.load())
        XCTAssertEqual(try Data(contentsOf: file.url), original)
        XCTAssertNil(archive.inactivityReminder?.scheduledDate(now: now))
    }

    func testInactivityAndChallengesLeaveRoomForLongWorkoutCompletion() {
        let routine = Routine(name: "Long workout", steps: (0..<100).map { _ in RoutineStep(kind: .exercise, name: "Move", seconds: 30) })
        var timeline = WorkoutTimeline(routine: routine)
        _ = timeline.start(now: 0)
        let plan = WorkoutAlertPlan(timeline: timeline)
        let budget = WorkoutNotificationBudget(otherCount: 0, challengeCount: 30, hasInactivity: true)
        let cues = plan.cues(capacity: budget.workoutCapacity)
        XCTAssertEqual(budget.inactivityCount, 1)
        XCTAssertEqual(budget.challengeCount, 30)
        XCTAssertEqual(cues.count + budget.challengeCount + budget.inactivityCount, 64)
        XCTAssertEqual(cues.last?.isCompletion, true)
        let full = WorkoutNotificationBudget(otherCount: 63, challengeCount: 30, hasInactivity: true)
        XCTAssertEqual(full.inactivityCount, 0)
        XCTAssertEqual(full.challengeCount, 0)
        XCTAssertEqual(plan.cues(capacity: full.workoutCapacity).map(\.isCompletion), [true])
        let unavailable = WorkoutNotificationBudget(otherCount: 64, challengeCount: 30, hasInactivity: true)
        XCTAssertTrue(plan.cues(capacity: unavailable.workoutCapacity).isEmpty)
    }
}
