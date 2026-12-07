import UserNotifications

@MainActor
final class WorkoutAlerts {
    private let center = UNUserNotificationCenter.current()
    private var revision = 0
    private var updates: Task<Void, Never>?
    private(set) var unavailable = false
    private(set) var intervalLimit = 63
    private var reminderDates: [Date] = []
    private var currentID = UUID()
    private var currentPlan = WorkoutAlertPlan(timeline: WorkoutTimeline(routine: .starter))
    private var currentDate = Date()
    private var currentSound = false
    private var currentSpeech = false
    private var currentFiles: [String: String] = [:]

    func setReminders(_ dates: [Date]) {
        reminderDates = dates
        replace(id: currentID, plan: currentPlan, date: currentDate, sound: currentSound, speech: currentSpeech, files: currentFiles)
    }

    func replace(id: UUID, plan: WorkoutAlertPlan, date: Date, sound: Bool, speech: Bool, files: [String: String]) {
        currentID = id; currentPlan = plan; currentDate = date
        currentSound = sound; currentSpeech = speech; currentFiles = files
        let reminders = reminderDates
        revision += 1
        let version = revision
        let previous = updates
        updates = Task {
            await previous?.value
            guard version == revision else { return }
            let pending = await center.pendingNotificationRequests()
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix("tempo-") || $0.hasPrefix("challenge-") })
            guard version == revision else { return }
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                unavailable = !plan.cues.isEmpty || !reminders.isEmpty
                return
            }
            unavailable = false
            let otherCount = pending.filter { !$0.identifier.hasPrefix("tempo-") && !$0.identifier.hasPrefix("challenge-") }.count
            // Reserve at least one slot for workout completion. All Tempo notifications
            // use this serial queue, so reminder changes cannot evict workout alerts.
            let futureReminders = Array(reminders.filter { $0 > Date() }.prefix(max(0, 63 - otherCount)))
            for reminder in futureReminders {
                guard version == revision else { return }
                let content = UNMutableNotificationContent()
                content.title = "A little time for you"
                content.body = "Your daily challenge is ready in Tempo. Missing a day is okay — come as you are."
                content.sound = .default
                do {
                    try await center.add(UNNotificationRequest(identifier: "challenge-\(Int(reminder.timeIntervalSince1970))", content: content,
                        trigger: UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder), repeats: false)))
                } catch { unavailable = true }
            }
            let capacity = max(0, 64 - otherCount - futureReminders.count)
            intervalLimit = max(0, capacity - 1)
            for cue in plan.cues(capacity: capacity) {
                guard version == revision else { return }
                let interval = date.addingTimeInterval(cue.offset).timeIntervalSinceNow
                guard interval > 0 else { continue }
                let content = UNMutableNotificationContent()
                content.title = cue.isCompletion ? "Tempo · workout complete" : "Tempo · next interval"
                content.body = cue.text
                content.threadIdentifier = id.uuidString
                if sound {
                    let name = speech ? files[cue.text] : nil
                    content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: name ?? (cue.isCompletion ? "complete.wav" : "transition.wav")))
                }
                do {
                    try await center.add(UNNotificationRequest(identifier: "tempo-\(id)-\(cue.key)", content: content,
                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(0.1, interval), repeats: false)))
                } catch { unavailable = true }
            }
        }
    }

    func clear() {
        replace(id: UUID(), plan: WorkoutAlertPlan(timeline: WorkoutTimeline(routine: .starter)), date: Date(), sound: false, speech: false, files: [:])
        Task {
            let delivered = await center.deliveredNotifications()
            center.removeDeliveredNotifications(withIdentifiers: delivered.map { $0.request.identifier }.filter { $0.hasPrefix("tempo-") })
        }
    }

    func flush() async { await updates?.value }
}
