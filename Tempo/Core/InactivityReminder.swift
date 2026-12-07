import Foundation

struct InactivityReminderPreference: Codable, Equatable, Sendable {
    static let delay: TimeInterval = 3 * 24 * 60 * 60
    var enabled = false
    var lastActiveAt: Date?

    var isValid: Bool {
        (lastActiveAt?.isValidWorkoutDate ?? true) && (!enabled || lastActiveAt != nil)
    }

    mutating func recordActivity(at date: Date) {
        guard enabled, date.isValidWorkoutDate else { return }
        lastActiveAt = date
    }

    /// One notification per absence; an expired deadline is never repeated.
    func scheduledDate(now: Date, delay: TimeInterval = Self.delay) -> Date? {
        guard enabled, isValid, let lastActiveAt, delay.isFinite, delay > 0 else { return nil }
        let date = lastActiveAt.addingTimeInterval(delay)
        return date.isValidWorkoutDate && date > now ? date : nil
    }
}

/// All reminders share iOS's pending-notification limit with the workout timer.
/// Keep room for workout completion before allocating optional reminders.
struct WorkoutNotificationBudget {
    let inactivityCount: Int
    let challengeCount: Int
    let workoutCapacity: Int

    init(otherCount: Int, challengeCount: Int, hasInactivity: Bool) {
        let available = max(0, 64 - max(0, otherCount))
        inactivityCount = hasInactivity && available > 1 ? 1 : 0
        self.challengeCount = min(max(0, challengeCount), max(0, available - 1 - inactivityCount))
        workoutCapacity = available - inactivityCount - self.challengeCount
    }
}
