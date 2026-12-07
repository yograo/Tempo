import SwiftUI
import UserNotifications

struct WorkoutSettingsView: View {
    @AppStorage("spokenCuesEnabled") private var speechEnabled = true
    @Environment(WorkoutStore.self) private var workouts
    @Environment(\.scenePhase) private var scenePhase
    @State private var authorization: UNAuthorizationStatus = .notDetermined
    @State private var requesting = false
    @State private var message: String?
    @State private var savingInactivity = false
    @State private var inactivityMessage: String?

    var body: some View {
        Form {
            Section {
                NavigationLink { FeatureRequestView() } label: {
                    Label("Request a feature", systemImage: "lightbulb")
                }.accessibilityIdentifier("request-feature")
            } header: { Text("Help shape Tempo") } footer: {
                Text("Have an idea? Send it privately to Tempo’s developer, with your email so we can reply.")
            }
            Section {
                Toggle("Spoken cues", isOn: $speechEnabled).accessibilityIdentifier("spoken-cues-setting")
            } header: { Text("Audio") } footer: {
                Text("Hear exercise names, durations, countdowns, and completion. Turn this off for tones only. You can mute all audio during a workout.")
            }
            Section {
                NavigationLink { ChallengeReminderView() } label: { Label("Daily challenge reminder", systemImage: "bell") }
            } header: { Text("Challenges") } footer: {
                Text("Choose a daily reminder time for your joined challenges. Completed days keep their badges; missing a day is okay.")
            }
            Section {
                Toggle("After 3 days away", isOn: Binding(get: { workouts.inactivityReminderEnabled }, set: { enabled in
                    Task { await setInactivityReminder(enabled) }
                }))
                .disabled(savingInactivity || workouts.historyUnavailable)
                .accessibilityIdentifier("inactivity-reminder-toggle")
                if let inactivityMessage { Text(inactivityMessage).font(.footnote).foregroundStyle(.red) }
                if authorization == .denied {
                    Button("Open notification settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } header: { Text("Inactivity reminder") } footer: {
                Text("Get one reminder after three days without opening Tempo. Coming back resets the countdown. Notifications follow your device’s Focus and sound settings.")
            }
            Section {
                Label("Lock Screen countdown", systemImage: "lock.rectangle")
                Text("The overall workout countdown appears as a Live Activity when you start. Tap it to return to Tempo and pause or skip a step.")
                    .font(.footnote).foregroundStyle(TempoTheme.muted)
                Button(authorization == .notDetermined ? "Enable interval alerts" : "Notification settings") {
                    if authorization == .notDetermined {
                        requesting = true
                        Task {
                            do {
                                _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                                await refresh()
                            } catch { message = "Notifications couldn’t be enabled. Try again in Settings." }
                            requesting = false
                        }
                    } else if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .disabled(requesting).accessibilityIdentifier("enable-interval-alerts")
                if authorization == .authorized || authorization == .provisional {
                    Label("Interval alerts enabled", systemImage: "checkmark.circle")
                } else if authorization == .denied {
                    Text("Alerts are off. Your timer still continues when locked.").font(.footnote)
                }
                if let message { Text(message).font(.footnote) }
            } header: { Text("When your screen locks") } footer: {
                Text("Enable alerts before starting a workout to hear spoken intervals on the Lock Screen. Alerts follow Focus, silent mode, and notification sound settings. If speech audio is unavailable, you’ll hear a tone. For long routines, Tempo schedules up to 63 interval alerts plus completion, with fewer interval alerts when challenge reminders need space. Reopen the app to refresh them. Live Activities can run for up to 8 hours.")
            }
            Section {
                Label("Saved on this device", systemImage: "iphone")
                Text("Routines and workout history stay on your device. New challenge joins and earned milestones are reported using a random enrollment ID, without your name or email. Offline activity is sent when you reopen Tempo with a connection. No account is required.")
                    .font(.footnote).foregroundStyle(TempoTheme.muted)
            }
        }
        .listSectionSpacing(16).scrollContentBackground(.hidden).tempoBackground().foregroundStyle(TempoTheme.ink)
        .navigationTitle("Workout settings").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task { await refresh() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await refresh() } } }
    }

    private func refresh() async { authorization = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }

    private func setInactivityReminder(_ enabled: Bool) async {
        guard !savingInactivity else { return }
        savingInactivity = true; inactivityMessage = nil
        defer { savingInactivity = false }
        if enabled {
            do {
                guard try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) else {
                    await refresh()
                    inactivityMessage = "Allow notifications in iOS Settings to receive reminders."
                    return
                }
            } catch { inactivityMessage = "Notifications couldn’t be enabled. Try again."; return }
        }
        guard await workouts.setInactivityReminder(enabled: enabled) else {
            inactivityMessage = workouts.errorMessage ?? "The reminder couldn’t be saved. Try again."
            return
        }
        await workouts.alerts.flush()
        if enabled && workouts.alerts.inactivityUnavailable {
            inactivityMessage = "Your preference was saved, but the reminder couldn’t be scheduled. Try again."
        }
        await refresh()
    }
}
