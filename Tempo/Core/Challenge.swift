import Foundation

struct ChallengeDefinition: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let revision: Int
    let name: String
    let exerciseName: String
    let summary: String
    let icon: String
    let daySeconds: [Int]
    let badgeDays: [Int]

    var days: Int { daySeconds.count }
    var selectedIcon: ExerciseIcon { ExerciseIcon(rawValue: icon) ?? .strength }
    var isValid: Bool {
        id.range(of: "^[a-z0-9-]{1,80}$", options: .regularExpression) != nil && revision > 0 &&
        [name, exerciseName].allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.unicodeScalars.count <= 120 } &&
        summary.unicodeScalars.count <= 1000 && icon.range(of: "^[a-zA-Z]{1,40}$", options: .regularExpression) != nil &&
        (1...366).contains(days) && daySeconds.allSatisfy { (1...3599).contains($0) } &&
        zip(daySeconds, daySeconds.dropFirst()).allSatisfy { $0 <= $1 } &&
        Set(badgeDays).count == badgeDays.count && badgeDays.allSatisfy { (1...days).contains($0) }
    }
}

struct ChallengeCatalog: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let challenges: [ChallengeDefinition]
    var isValid: Bool {
        schemaVersion == 1 && challenges.count <= 100 && challenges.allSatisfy(\.isValid) &&
        Set(challenges.map(\.id)).count == challenges.count
    }
}

/// Stored in the routine snapshot so termination/recovery cannot credit a different day.
struct ChallengeWorkout: Codable, Equatable, Sendable {
    let enrollmentID: UUID
    let day: Int
}

struct ChallengeCompletion: Codable, Equatable, Sendable {
    let day: Int
    let workoutID: UUID
    let completedAt: Date
}

struct ChallengeEnrollment: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    // Freeze the definition when joining. Remote edits never rewrite an ongoing plan.
    let challenge: ChallengeDefinition
    let joinedAt: Date
    let timeZoneID: String
    var completions: [ChallengeCompletion] = []
    var stoppedAt: Date?
    // Missing in older saves: never backfill activity collected before reporting shipped.
    var reportsActivity: Bool? = nil

    init(challenge: ChallengeDefinition, now: Date = Date(), timeZone: TimeZone = .current) {
        id = UUID(); self.challenge = challenge; joinedAt = now; timeZoneID = timeZone.identifier
    }

    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneID) ?? .gmt
        return calendar
    }

    func day(at date: Date) -> Int {
        (calendar.dateComponents([.day], from: calendar.startOfDay(for: joinedAt), to: calendar.startOfDay(for: date)).day ?? 0) + 1
    }

    func date(for day: Int) -> Date {
        calendar.date(byAdding: .day, value: day - 1, to: calendar.startOfDay(for: joinedAt))!
    }

    func dateLabel(for day: Int) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeZone = calendar.timeZone
        return formatter.string(from: date(for: day))
    }

    func isActive(at now: Date) -> Bool { stoppedAt == nil && (1...challenge.days).contains(day(at: now)) }
    func isComplete(_ day: Int) -> Bool { completions.contains { $0.day == day } }
    var earnedBadges: [Int] { challenge.badgeDays.filter(isComplete).sorted() }

    func routine(at now: Date) -> Routine? {
        let today = day(at: now)
        guard isActive(at: now), !isComplete(today) else { return nil }
        return Routine(id: id, name: "\(challenge.exerciseName) · Day \(today)", steps: [
            RoutineStep(kind: .exercise, name: challenge.exerciseName, seconds: challenge.daySeconds[today - 1], icon: challenge.selectedIcon)
        ], icon: challenge.selectedIcon, challengeWorkout: ChallengeWorkout(enrollmentID: id, day: today))
    }

    /// A full, unskipped workout must start and finish on its scheduled calendar day.
    /// The timer's actual finish deadline is used even when recovered days later.
    mutating func record(_ record: WorkoutRecord) {
        guard let context = record.challengeWorkout, context.enrollmentID == id,
              (1...challenge.days).contains(context.day), !isComplete(context.day),
              record.isValid, record.routineID == id, record.outcome == .finished, record.skippedSteps == 0,
              record.startedAt >= joinedAt, day(at: record.startedAt) == context.day,
              day(at: record.endedAt) == context.day,
              stoppedAt.map({ record.endedAt <= $0 }) ?? true,
              record.activeSeconds + 0.001 >= Double(challenge.daySeconds[context.day - 1]) else { return }
        completions.append(ChallengeCompletion(day: context.day, workoutID: record.id, completedAt: record.endedAt))
    }

    var isValid: Bool {
        challenge.isValid && TimeZone(identifier: timeZoneID) != nil && joinedAt.isValidWorkoutDate &&
        (stoppedAt.map { $0 >= joinedAt && $0.isValidWorkoutDate } ?? true) &&
        Set(completions.map(\.day)).count == completions.count &&
        Set(completions.map(\.workoutID)).count == completions.count &&
        completions.allSatisfy { (1...challenge.days).contains($0.day) && $0.completedAt >= joinedAt &&
            $0.completedAt.isValidWorkoutDate && day(at: $0.completedAt) == $0.day }
    }
}

struct ChallengeReminderPreference: Codable, Equatable, Sendable {
    var enabled = false
    var hour = 18
    var minute = 0
    var isValid: Bool { (0...23).contains(hour) && (0...59).contains(minute) }
}

enum ChallengeReminders {
    /// Aggregate challenges into one reminder per local day; bounded to 30 upcoming days.
    /// No reminder is scheduled beyond the last joined challenge's calendar end.
    static func dates(enrollments: [ChallengeEnrollment], preference: ChallengeReminderPreference,
                      now: Date = Date(), calendar: Calendar = .current) -> [Date] {
        guard preference.enabled, preference.isValid else { return [] }
        return (0..<30).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)),
                  let reminder = calendar.date(bySettingHour: preference.hour, minute: preference.minute, second: 0, of: date),
                  reminder > now,
                  enrollments.contains(where: { $0.isActive(at: reminder) && !$0.isComplete($0.day(at: reminder)) }) else { return nil }
            return reminder
        }
    }
}
