#if DEBUG
import Foundation

/// Synthetic screenshot data. Call only with -ui-testing and -app-store-fixture.
enum ReleasePreviewFixtures {
    static var routines: [Routine] {
        [.starter,
         Routine(name: "Core reset", steps: [
            .init(kind: .exercise, name: "Plank", seconds: 45, icon: .plank),
            .init(kind: .rest, name: "Rest", seconds: 20),
            .init(kind: .exercise, name: "Mountain climbers", seconds: 30, icon: .mountainClimbers)
         ], icon: .core),
         Routine(name: "Quick energy", steps: [
            .init(kind: .exercise, name: "Squats", seconds: 45, icon: .squat),
            .init(kind: .rest, name: "Rest", seconds: 20),
            .init(kind: .exercise, name: "Jumping jacks", seconds: 45, icon: .jumpingJacks)
         ], icon: .strength)]
    }

    static func archive(now: Date = Date()) -> WorkoutArchive {
        let definition = ChallengeDefinition(id: "wall-sit-30", revision: 1, name: "30 days of wall sits", exerciseName: "Wall sit",
            summary: "Start with 10 seconds. Build a little each day, then hold one minute for the final 10 days. Missing a day is okay.",
            icon: "wallSit", daySeconds: (0..<30).map { $0 >= 20 ? 60 : 10 + 50 * $0 / 20 }, badgeDays: [1, 10, 20, 30])
        let joined = Calendar.current.date(byAdding: .day, value: -19, to: now)!
        var challenge = ChallengeEnrollment(challenge: definition, now: joined)
        for day in (1...19).filter({ $0 != 8 && $0 != 15 }) {
            let start = max(joined, challenge.date(for: day).addingTimeInterval(9 * 3600))
            let seconds = Double(definition.daySeconds[day - 1])
            challenge.record(WorkoutRecord(id: UUID(), routineID: challenge.id, routineName: definition.name, icon: .wallSit,
                startedAt: start, endedAt: start.addingTimeInterval(seconds + 6), activeSeconds: seconds, skippedSteps: 0,
                outcome: .finished, challengeWorkout: .init(enrollmentID: challenge.id, day: day)))
        }
        let records = routines.enumerated().map { index, routine in
            let end = now.addingTimeInterval(-Double(index * 86400 + 3600))
            return WorkoutRecord(id: UUID(), routineID: routine.id, routineName: routine.name, icon: routine.selectedIcon,
                startedAt: end.addingTimeInterval(-Double(routine.totalSeconds + 6)), endedAt: end,
                activeSeconds: Double(routine.totalSeconds), skippedSteps: 0, outcome: .finished)
        }
        return WorkoutArchive(records: records, challenges: [challenge])
    }
}
#endif
