import ActivityKit
import Foundation

@MainActor
final class WorkoutLiveActivity {
    // Queue startup cleanup, updates and ending together across suspension points.
    private static let operations = PersistenceQueue()
    private let session = LiveActivitySession()
    private(set) var unavailable = false

    func update(id: UUID, timeline: WorkoutTimeline) {
        let state = TempoActivityAttributes.ContentState(
            endDate: Date().addingTimeInterval(timeline.totalRemainingExact),
            remainingSeconds: timeline.totalRemaining,
            isPaused: timeline.state == .paused, isComplete: timeline.state == .completed)
        let attributes = TempoActivityAttributes(workoutID: id.uuidString,
            routineName: String(timeline.routine.name.prefix(100)), symbol: timeline.routine.selectedIcon.symbol,
            iconAssetName: timeline.routine.selectedIcon.assetName)
        Self.operations.enqueue { [self] in
            unavailable = await session.update(attributes: attributes, state: state)
        }
    }

    func end() { Self.operations.enqueue { [session] in await session.end() } }

    static func removeOrphans(keeping id: UUID?) {
        operations.enqueue { await LiveActivitySession.removeOrphans(keeping: id?.uuidString) }
    }

    func flush() async { await Self.operations.flush() }
}

/// ActivityKit's handle is not Sendable. This private owner never exposes it:
/// every method is exclusively called through WorkoutLiveActivity.operations.
/// These nonisolated async methods perform framework work off the main actor.
/// Retain ended handles so closing the summary can dismiss them immediately,
/// even after Activity.activities stops listing them.
private final class LiveActivitySession: @unchecked Sendable {
    private var activity: Activity<TempoActivityAttributes>?

    func update(attributes: TempoActivityAttributes, state: TempoActivityAttributes.ContentState) async -> Bool {
        let content = ActivityContent(state: state, staleDate: state.isPaused ? nil : state.endDate)
        if activity == nil {
            activity = Activity<TempoActivityAttributes>.activities.first { $0.attributes.workoutID == attributes.workoutID }
        }
        if activity == nil && !state.isComplete {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return true }
            do { activity = try Activity.request(attributes: attributes, content: content, pushType: nil) }
            catch { return true }
        }
        guard let activity else { return false }
        if state.isComplete { await activity.end(content, dismissalPolicy: .after(Date().addingTimeInterval(60))) }
        else { await activity.update(content) }
        return false
    }

    func end() async {
        guard let activity else { return }
        await activity.end(nil, dismissalPolicy: .immediate)
        self.activity = nil
    }

    static func removeOrphans(keeping workoutID: String?) async {
        for activity in Activity<TempoActivityAttributes>.activities where activity.attributes.workoutID != workoutID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
