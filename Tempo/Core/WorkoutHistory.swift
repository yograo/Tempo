import Foundation

struct WorkoutRecord: Codable, Identifiable, Equatable, Sendable {
    enum Outcome: String, Codable, Sendable { case finished, endedEarly }
    let id: UUID
    let routineID: UUID
    let routineName: String
    let icon: ExerciseIcon
    let startedAt: Date
    let endedAt: Date
    let activeSeconds: Double
    let skippedSteps: Int
    let outcome: Outcome
    var challengeWorkout: ChallengeWorkout? = nil
    var durationSeconds: Int { DurationText.wholeSeconds(activeSeconds) }

    var isValid: Bool {
        !routineName.isEmpty && activeSeconds.isFinite && activeSeconds >= 0 && activeSeconds < Double(Int.max) &&
        skippedSteps >= 0 && startedAt.isValidWorkoutDate && endedAt.isValidWorkoutDate && endedAt >= startedAt
    }
}

struct SavedWorkout: Codable, Sendable {
    let id: UUID
    let startedAt: Date
    var timeline: WorkoutTimeline
    let savedAt: Date
    let savedClock: Double
    let soundEnabled: Bool
    let speechEnabled: Bool
    var speechFiles: [String: String]? = nil
}

struct WorkoutArchive: Codable, Sendable {
    var records: [WorkoutRecord] = []
    var active: SavedWorkout?
    var challenges: [ChallengeEnrollment]? = nil
    var challengeReminder: ChallengeReminderPreference? = nil
    var inactivityReminder: InactivityReminderPreference? = nil
    var pendingChallengeEvents: [ChallengeActivityEvent]? = nil
    // Absent in older archives: sharing requires a new, explicit opt-in.
    var challengeReportingEnabled: Bool? = nil

    var sharesChallengeActivity: Bool { challengeReportingEnabled == true }

    mutating func setChallengeReporting(_ enabled: Bool) {
        guard enabled != sharesChallengeActivity || !enabled else { return }
        // A new consent period applies only to future joins. Never backfill or
        // resume older enrollments whose join may have been discarded.
        for index in challenges?.indices ?? 0..<0 { challenges?[index].reportsActivity = false }
        pendingChallengeEvents = []
        challengeReportingEnabled = enabled
    }

    mutating func addChallenge(_ enrollment: ChallengeEnrollment) {
        guard !(challenges ?? []).contains(where: { $0.id == enrollment.id }) else { return }
        var tracked = enrollment
        tracked.reportsActivity = sharesChallengeActivity
        challenges = (challenges ?? []) + [tracked]
        if sharesChallengeActivity { enqueue(ChallengeActivityEvent(enrollment: tracked)) }
    }

    private mutating func enqueue(_ event: ChallengeActivityEvent) {
        guard !(pendingChallengeEvents ?? []).contains(where: { $0.id == event.id }) else { return }
        pendingChallengeEvents = (pendingChallengeEvents ?? []) + [event]
    }

    mutating func finish(_ record: WorkoutRecord) {
        if !records.contains(where: { $0.id == record.id }) { records.append(record) }
        if active?.id == record.id { active = nil }
        if let index = challenges?.firstIndex(where: { $0.id == record.challengeWorkout?.enrollmentID }) {
            let previousDays = Set(challenges?[index].completions.map(\.day) ?? [])
            challenges?[index].record(record)
            if sharesChallengeActivity, let enrollment = challenges?[index], enrollment.reportsActivity == true {
                for completion in enrollment.completions where !previousDays.contains(completion.day) && enrollment.challenge.badgeDays.contains(completion.day) {
                    enqueue(ChallengeActivityEvent(enrollment: enrollment, completion: completion))
                }
            }
        }
    }

    func thisWeek(now: Date = Date(), calendar: Calendar = .current) -> [WorkoutRecord] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return [] }
        return records.filter { week.contains($0.endedAt) && $0.endedAt <= now }
    }
}

struct WorkoutHistoryFileStore: Sendable {
    let url: URL

    func load() throws -> WorkoutArchive {
        guard FileManager.default.fileExists(atPath: url.path) else { return WorkoutArchive() }
        let archive = try JSONDecoder().decode(WorkoutArchive.self, from: Data(contentsOf: url))
        guard archive.records.allSatisfy(\.isValid),
              Set(archive.records.map(\.id)).count == archive.records.count,
              archive.challenges?.allSatisfy(\.isValid) ?? true,
              Set((archive.challenges ?? []).map(\.id)).count == (archive.challenges ?? []).count,
              archive.challengeReminder?.isValid ?? true,
              archive.inactivityReminder?.isValid ?? true,
              archive.pendingChallengeEvents?.allSatisfy(\.isValid) ?? true,
              Set((archive.pendingChallengeEvents ?? []).map(\.id)).count == (archive.pendingChallengeEvents ?? []).count else {
            throw CocoaError(.fileReadCorruptFile)
        }
        if let active = archive.active {
            guard active.timeline.isValidCheckpoint(savedClock: active.savedClock),
                  active.startedAt.isValidWorkoutDate, active.savedAt.isValidWorkoutDate else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }
        return archive
    }

    func save(_ archive: WorkoutArchive) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(archive).write(to: url, options: .atomic)
    }
}

extension Date {
    /// Calendar APIs cannot safely interpret arbitrary finite JSON numbers as dates.
    /// This range comfortably contains real workout dates without discarding valid legacy saves.
    var isValidWorkoutDate: Bool {
        timeIntervalSince1970.isFinite && (Date.distantPast...Date.distantFuture).contains(self)
    }
}
