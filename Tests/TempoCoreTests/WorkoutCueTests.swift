import XCTest
@testable import TempoCore

final class WorkoutCueTests: XCTestCase {
    private var routine: Routine {
        Routine(name: "Short workout", steps: [.init(kind: .exercise, name: "Squats", seconds: 5),
            .init(kind: .rest, name: "Breathe", seconds: 2), .init(kind: .exercise, name: "Plank", seconds: 4)])
    }

    func testAlertDeadlinesIncludePreparationAndCompletion() {
        var timeline = WorkoutTimeline(routine: routine)
        _ = timeline.start(now: 100)
        let plan = WorkoutAlertPlan(timeline: timeline)
        XCTAssertEqual(plan.cues.map(\.offset), [6, 11, 13, 17])
        XCTAssertEqual(plan.cues.map(\.text), [
            "Squats. 5 seconds.", "Rest. Breathe. 2 seconds. Up next: Plank.",
            "Plank. 4 seconds.", WorkoutCues.completion
        ])
        XCTAssertEqual(plan.cues.last?.text, WorkoutCues.completion)
        XCTAssertFalse(plan.truncated)
    }

    func testPauseCancelsAlertsAndResumeAndSkipRecomputeOffsets() {
        var timeline = WorkoutTimeline(routine: routine, preparationSeconds: 0)
        _ = timeline.start(now: 0)
        _ = timeline.pause(now: 1.25)
        XCTAssertTrue(WorkoutAlertPlan(timeline: timeline).cues.isEmpty)
        timeline.resume(now: 100)
        XCTAssertEqual(WorkoutAlertPlan(timeline: timeline).cues.map(\.offset), [3.75, 5.75, 9.75])
        _ = timeline.skip(now: 100)
        XCTAssertEqual(WorkoutAlertPlan(timeline: timeline).cues.map(\.offset), [2, 6])
        _ = timeline.tick(now: 106)
        XCTAssertTrue(WorkoutAlertPlan(timeline: timeline).cues.isEmpty)
    }

    func testLongRoutineReservesCompletionWithinSystemLimit() {
        let routine = Routine(name: "Many steps", steps: (0..<100).map { .init(kind: .exercise, name: "Step \($0)", seconds: 10) })
        var timeline = WorkoutTimeline(routine: routine)
        _ = timeline.start(now: 0)
        let plan = WorkoutAlertPlan(timeline: timeline)
        XCTAssertEqual(plan.cues.count, 64)
        XCTAssertTrue(plan.truncated)
        XCTAssertEqual(plan.cues.last?.offset, 1006)
        XCTAssertTrue(plan.cues.last!.isCompletion)
        XCTAssertEqual(WorkoutAlertPlan(timeline: timeline, limit: 1).cues.count, 1)
        XCTAssertTrue(WorkoutAlertPlan(timeline: timeline, limit: 0).cues.isEmpty)
    }

    func testSpokenRestAndDurationAreClearAndNamesAreBounded() {
        XCTAssertEqual(WorkoutCues.step(.init(kind: .rest, name: "Breathe", seconds: 61)), "Rest. Breathe. 1 minute, 1 second.")
        XCTAssertEqual(WorkoutCues.step(.init(kind: .exercise, name: "Squats", seconds: 120)), "Squats. 2 minutes.")
        let cue = WorkoutCues.step(.init(kind: .exercise, name: String(repeating: "a", count: 1000), seconds: 1))
        XCTAssertLessThan(cue.count, 100)
    }

    func testRestPreviewMatchesTheExerciseThatFollowsEachRest() {
        let routine = Routine(name: "Two rests", steps: [
            .init(kind: .exercise, name: "Squats", seconds: 45),
            .init(kind: .rest, name: "", seconds: 30),
            .init(kind: .exercise, name: "Plank", seconds: 60),
            .init(kind: .rest, name: "", seconds: 30),
            .init(kind: .exercise, name: "Lunges", seconds: 45)
        ])
        XCTAssertEqual(WorkoutCues.step(at: 0, in: routine), "Squats. 45 seconds.")
        XCTAssertEqual(WorkoutCues.step(at: 1, in: routine), "Rest. 30 seconds. Up next: Plank.")
        XCTAssertEqual(WorkoutCues.step(at: 3, in: routine), "Rest. 30 seconds. Up next: Lunges.")
        XCTAssertEqual(WorkoutCues.step(at: 4, in: routine), "Lunges. 45 seconds.")
    }

    func testRestPreviewSkipsConsecutiveRestsAndOmitsPreviewAfterLastExercise() {
        let routine = Routine(name: "Rest boundaries", steps: [
            .init(kind: .rest, name: "", seconds: 10),
            .init(kind: .rest, name: "Breathe", seconds: 20),
            .init(kind: .exercise, name: "  Squats  ", seconds: 30),
            .init(kind: .rest, name: "Cool down", seconds: 60),
            .init(kind: .rest, name: "", seconds: 10)
        ])
        XCTAssertEqual(WorkoutCues.step(at: 0, in: routine), "Rest. 10 seconds. Up next: Squats.")
        XCTAssertEqual(WorkoutCues.step(at: 1, in: routine), "Rest. Breathe. 20 seconds. Up next: Squats.")
        XCTAssertEqual(WorkoutCues.step(at: 3, in: routine), "Rest. Cool down. 1 minute.")
        XCTAssertEqual(WorkoutCues.step(at: 4, in: routine), "Rest. 10 seconds.")
    }

    func testRestPreviewBoundsUpcomingExerciseNames() {
        let routine = Routine(name: "Long name", steps: [
            .init(kind: .rest, name: "", seconds: 30),
            .init(kind: .exercise, name: String(repeating: "a", count: 1000), seconds: 45)
        ])
        XCTAssertEqual(WorkoutCues.step(at: 0, in: routine),
                       "Rest. 30 seconds. Up next: \(String(repeating: "a", count: 80)).")
    }

    func testRestPreviewLooksBeyondTheNotificationLimit() {
        let routine = Routine(name: "Long plan", steps:
            (0..<63).map { _ in RoutineStep(kind: .rest, name: "", seconds: 10) } +
            [.init(kind: .exercise, name: "Squats", seconds: 30)])
        var timeline = WorkoutTimeline(routine: routine)
        _ = timeline.start(now: 0)
        let plan = WorkoutAlertPlan(timeline: timeline)
        XCTAssertTrue(plan.truncated)
        XCTAssertEqual(plan.cues.count, 64)
        XCTAssertEqual(plan.cues[62].key, "step-62")
        XCTAssertEqual(plan.cues[62].text, "Rest. 10 seconds. Up next: Squats.")
        XCTAssertTrue(plan.cues.last!.isCompletion)
    }
}
