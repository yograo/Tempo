import SwiftUI
import UserNotifications

struct ChallengeReminderView: View {
    @Environment(WorkoutStore.self) private var workouts
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var enabled = true
    @State private var time = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date())!
    @State private var message: String?
    @State private var denied = false
    @State private var saving = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("A gentle nudge, each day.").font(.system(.headline, design: .rounded))
                    Text("One daily reminder covers your challenges. Completed days are skipped.")
                        .font(.footnote).foregroundStyle(TempoTheme.muted)
                }
                Toggle("Daily reminder", isOn: $enabled).accessibilityIdentifier("challenge-reminder-toggle")
                if enabled { DatePicker("Remind me at", selection: $time, displayedComponents: .hourAndMinute) }
            } footer: { Text("Reminders use your device’s local time and follow Focus, silent mode, and notification settings. Challenges still work with reminders off.") }
            if denied {
                Section {
                    Text("Notifications are off in iOS Settings.")
                    Button("Open notification settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            }
            if let message { Text(message).foregroundStyle(.red) }
            Button(enabled ? "Save reminder" : "Turn off reminder") { Task { await save() } }
                .disabled(saving).accessibilityIdentifier("save-challenge-reminder")
        }
        .disabled(saving).interactiveDismissDisabled(saving)
        .listSectionSpacing(16).scrollContentBackground(.hidden).tempoBackground().navigationTitle("Daily reminder").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("dismiss-challenge-reminder").disabled(saving) } }
        .task {
            let preference = workouts.reminderPreference
            enabled = workouts.archive.challengeReminder?.enabled ?? true
            time = Calendar.current.date(bySettingHour: preference.hour, minute: preference.minute, second: 0, of: Date())!
            denied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { denied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied } }
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        if enabled {
            do {
                guard try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) else { denied = true; return }
            } catch { message = "Notifications couldn’t be enabled. Try again."; return }
        }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        guard await workouts.setChallengeReminder(.init(enabled: enabled, hour: parts.hour ?? 18, minute: parts.minute ?? 0)) else {
            message = workouts.errorMessage
            return
        }
        await workouts.alerts.flush()
        if enabled && workouts.alerts.unavailable { message = "Your preference was saved, but alerts couldn’t be scheduled. Try again." }
        else { dismiss() }
    }
}
