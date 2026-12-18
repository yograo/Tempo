import SwiftUI

@MainActor @Observable
final class WorkoutStore {
    private(set) var archive = WorkoutArchive()
    private(set) var controller: WorkoutController?
    private(set) var errorMessage: String?
    let alerts = WorkoutAlerts()
    private let file: WorkoutHistoryFileStore
    private var loadFailed = false
    private(set) var isLoaded = false
    private let io = BackgroundIO()
    private let transactions = PersistenceQueue()
    private var loadTask: Task<Void, Never>?
    private let activitySync: ChallengeActivitySync
    private var activityInForeground = false
    private var reportingSuppressed = false

    init() {
        let manager = FileManager.default
        let base = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let args = ProcessInfo.processInfo.arguments
        #if DEBUG
        let testing = args.contains("-ui-testing")
        #else
        let testing = false
        #endif
        #if DEBUG
        activitySync = ChallengeActivitySync(sender: testing ? PreviewChallengeActivitySender() : ChallengeActivityClient())
        #else
        activitySync = ChallengeActivitySync(sender: ChallengeActivityClient())
        #endif
        file = WorkoutHistoryFileStore(url: base.appendingPathComponent(testing ? "TempoUITests/history.json" : "Tempo/history.json"))
    }

    func load() async {
        if let loadTask { await loadTask.value; return }
        let task = transactions.enqueue { [self] in
            await loadArchive()
        }
        loadTask = task
        await task.value
    }

    private func loadArchive() async {
        defer { isLoaded = true }
        let args = ProcessInfo.processInfo.arguments
        #if DEBUG
        let testing = args.contains("-ui-testing")
        #else
        let testing = false
        #endif
        do {
            archive = try await io.run { [file] in
                let manager = FileManager.default
                if testing && !args.contains("-preserve-routines") {
                    try? manager.removeItem(at: file.url)
                    UserDefaults.standard.removeObject(forKey: "spokenCuesEnabled")
                }
                #if DEBUG
                if testing && args.contains("-corrupt-history-fixture") && !args.contains("-preserve-routines") {
                    try manager.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try Data("{invalid history".utf8).write(to: file.url, options: .atomic)
                }
                #endif
                return try file.load()
            }
        } catch {
            loadFailed = true
            errorMessage = "Your workout history couldn’t be opened. The saved file has been preserved. Close and reopen CueFit to try again."
        }
        #if DEBUG
        if testing && args.contains("-app-store-fixture") && !args.contains("-preserve-routines") && !loadFailed {
            archive = ReleasePreviewFixtures.archive()
            await persist()
        }
        if testing && args.contains("-challenge-progress-fixture") && !args.contains("-preserve-routines") && !loadFailed {
            let joinedAt = Calendar.current.date(byAdding: .day, value: -19, to: Date())!
            var enrollment = ChallengeEnrollment(challenge: ChallengeCatalogStore.fixture.challenges[0], now: joinedAt)
            for day in [1, 10] {
                let start = max(joinedAt, enrollment.date(for: day).addingTimeInterval(3600))
                let seconds = Double(enrollment.challenge.daySeconds[day - 1])
                enrollment.record(WorkoutRecord(id: UUID(), routineID: enrollment.id, routineName: enrollment.challenge.name,
                    icon: .strength, startedAt: start, endedAt: start.addingTimeInterval(seconds + 6), activeSeconds: seconds,
                    skippedSteps: 0, outcome: .finished, challengeWorkout: .init(enrollmentID: enrollment.id, day: day)))
            }
            archive.challenges = [enrollment]
            await persist()
        }
        #endif
        WorkoutLiveActivity.removeOrphans(keeping: archive.active?.id)
        if let active = archive.active {
            controller = WorkoutController(saved: active, store: self)
        } else {
            alerts.clear()
        }
    }

    func start(_ routine: Routine) {
        guard isLoaded, controller == nil, routine.isValid else { return }
        if let context = routine.challengeWorkout {
            guard let enrollment = archive.challenges?.first(where: { $0.id == context.enrollmentID }),
                  let current = enrollment.routine(at: Date()), current.challengeWorkout == context,
                  current.totalSeconds == routine.totalSeconds else { return }
        }
        controller = WorkoutController(routine: routine, store: self)
    }

    var historyUnavailable: Bool { loadFailed }

    var challenges: [ChallengeEnrollment] { archive.challenges ?? [] }
    var reminderPreference: ChallengeReminderPreference { archive.challengeReminder ?? ChallengeReminderPreference() }
    var inactivityReminderEnabled: Bool { archive.inactivityReminder?.enabled ?? false }
    var challengeReportingEnabled: Bool { archive.sharesChallengeActivity }

    @discardableResult
    func setChallengeReporting(enabled: Bool) async -> Bool {
        guard isLoaded, !loadFailed else { return false }
        if !enabled {
            // Stop in-flight work immediately, including while waiting for disk.
            reportingSuppressed = true
            activitySync.stop()
        }
        return await transactions.enqueue { [self] in
            var updated = archive
            updated.setChallengeReporting(enabled)
            guard await persist(updated) else { return false }
            reportingSuppressed = !enabled
            if enabled { syncChallengeActivity() }
            return true
        }.value
    }

    private var inactivityDelay: TimeInterval {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-ui-testing") && args.contains("-inactivity-reminder-fast") { return 20 }
        #endif
        return InactivityReminderPreference.delay
    }

    @discardableResult
    func setInactivityReminder(enabled: Bool, now: Date = Date()) async -> Bool {
        guard isLoaded, !loadFailed else { return false }
        return await transactions.enqueue { [self] in
            var updated = archive
            updated.inactivityReminder = .init(enabled: enabled, lastActiveAt: enabled ? now : nil)
            guard await persist(updated) else { return false }
            refreshInactivityReminder(now: now)
            return true
        }.value
    }

    func recordAppActivity(now: Date = Date()) async {
        guard isLoaded else { return }
        // Replace the pending nudge immediately. Its stable OS request survives
        // termination during the disk save, and the deadline never stays stale
        // just because storage is full. Enabling still requires a durable save.
        let current = InactivityReminderPreference(enabled: inactivityReminderEnabled && !loadFailed, lastActiveAt: now)
        alerts.setInactivityReminder(current.scheduledDate(now: now, delay: inactivityDelay))
        await transactions.enqueue { [self] in
            guard inactivityReminderEnabled, !loadFailed else { return }
            var updated = archive
            updated.inactivityReminder?.recordActivity(at: now)
            guard await persist(updated) else { return }
            refreshInactivityReminder(now: now)
        }.value
    }

    private func refreshInactivityReminder(now: Date) {
        alerts.setInactivityReminder(archive.inactivityReminder?.scheduledDate(now: now, delay: inactivityDelay))
    }

    @discardableResult
    func join(_ challenge: ChallengeDefinition) async -> UUID? {
        guard isLoaded, challenge.isValid, !loadFailed else { return nil }
        return await transactions.enqueue { [self] in
            if let existing = challenges.first(where: { $0.challenge.id == challenge.id && $0.isActive(at: Date()) }) { return existing.id }
            let enrollment = ChallengeEnrollment(challenge: challenge)
            var updated = archive
            updated.addChallenge(enrollment)
            guard await persist(updated) else { return nil }
            refreshChallengeReminders()
            syncChallengeActivity()
            return enrollment.id
        }.value
    }

    func stopChallenge(_ id: UUID) async {
        await transactions.enqueue { [self] in
            guard let index = archive.challenges?.firstIndex(where: { $0.id == id }) else { return }
            var updated = archive
            updated.challenges?[index].stoppedAt = Date()
            await persist(updated)
            refreshChallengeReminders()
        }.value
    }

    @discardableResult
    func setChallengeReminder(_ preference: ChallengeReminderPreference) async -> Bool {
        guard isLoaded, preference.isValid else { return false }
        return await transactions.enqueue { [self] in
            var updated = archive
            updated.challengeReminder = preference
            guard await persist(updated) else { return false }
            refreshChallengeReminders()
            return true
        }.value
    }

    func refreshChallengeReminders() {
        guard isLoaded else { return }
        alerts.setReminders(ChallengeReminders.dates(enrollments: challenges, preference: reminderPreference))
    }

    func close() {
        controller?.stop()
        controller = nil
    }

    func checkpoint(_ workout: SavedWorkout) {
        transactions.enqueue { [self] in
            guard !archive.records.contains(where: { $0.id == workout.id }) else { return }
            archive.active = workout
            await persist()
        }
    }

    func finish(_ record: WorkoutRecord) {
        transactions.enqueue { [self] in
            archive.finish(record)
            await persist()
            refreshChallengeReminders()
            syncChallengeActivity()
        }
    }

    func delete(_ id: UUID) {
        transactions.enqueue { [self] in
            archive.records.removeAll { $0.id == id }
            await persist()
        }
    }

    func retrySave() {
        transactions.enqueue { [self] in
            if await persist() { syncChallengeActivity() }
        }
    }

    func flush() async { await transactions.flush() }

    func setActivityForeground(_ active: Bool) {
        activityInForeground = active
        if active { syncChallengeActivity() } else { activitySync.stop() }
    }

    private func syncChallengeActivity() {
        guard isLoaded, activityInForeground, !loadFailed, archive.sharesChallengeActivity, !reportingSuppressed else { return }
        activitySync.start(next: { [weak self] in
            guard let self else { return nil }
            let result = await self.transactions.enqueue { [self] in
                guard self.archive.sharesChallengeActivity, !self.reportingSuppressed,
                      let event = self.archive.pendingChallengeEvents?.first else { return Result<ChallengeActivityEvent?, Error>.success(nil) }
                // No network call until the workout, progress and exact event reach disk.
                guard await self.persist() else { return .failure(CocoaError(.fileWriteUnknown)) }
                return .success(event)
            }.value
            return try result.get()
        }, acknowledge: { [weak self] id in
            guard let self else { throw CancellationError() }
            let saved = await self.transactions.enqueue { [self] in
                var updated = self.archive
                updated.pendingChallengeEvents?.removeAll { $0.id == id }
                return await self.persist(updated)
            }.value
            guard saved else { throw CocoaError(.fileWriteUnknown) }
        })
    }

    @discardableResult
    private func persist(_ updated: WorkoutArchive? = nil) async -> Bool {
        guard !loadFailed else { return false }
        do {
            let snapshot = updated ?? archive
            try await io.run { [file] in try file.save(snapshot) }
            if updated != nil { archive = snapshot }
            errorMessage = nil
            return true
        } catch {
            errorMessage = "Workout history couldn’t be saved. Free some space, then tap Retry. Keep CueFit open until saving succeeds."
            return false
        }
    }
}

#if DEBUG
private struct PreviewChallengeActivitySender: ChallengeActivitySending {
    func send(_ event: ChallengeActivityEvent) async throws { } // UI tests never upload activity.
}
#endif
