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
    @State private var notificationIssues: [String] = []
    @State private var savingReporting = false
    @State private var reportingMessage: String?

    var body: some View {
        Form {
            Section {
                NavigationLink { FeatureRequestView() } label: {
                    Label("Request a feature", systemImage: "lightbulb")
                }.accessibilityIdentifier("request-feature")
            } header: { Text("Help shape CueFit") }
            Section {
                Toggle("Spoken cues", isOn: $speechEnabled).accessibilityIdentifier("spoken-cues-setting")
            } header: { Text("Audio") }
            Section {
                NavigationLink { ChallengeReminderView() } label: { Label("Daily challenge reminder", systemImage: "bell") }
            } header: { Text("Challenges") }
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
                Text("One reminder. Opening CueFit resets it.")
            }
            Section {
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
                if authorization == .denied {
                    Text("Alerts are off. Your timer still continues when locked.").font(.footnote)
                }
                if let message { Text(message).font(.footnote) }
                ForEach(notificationIssues, id: \.self) { issue in
                    Label(issue, systemImage: "exclamationmark.triangle").font(.footnote)
                }
            } header: { Text("When your screen locks") } footer: {
                Text("Alert sounds follow Silent Mode and Focus.")
            }
            Section {
                Toggle("Share challenge activity", isOn: Binding(get: { workouts.challengeReportingEnabled }, set: { enabled in
                    Task {
                        guard !savingReporting else { return }
                        savingReporting = true
                        reportingMessage = await workouts.setChallengeReporting(enabled: enabled) ? nil : workouts.errorMessage
                        savingReporting = false
                    }
                })).disabled(savingReporting || workouts.historyUnavailable)
                    .accessibilityIdentifier("challenge-reporting-toggle")
                if let reportingMessage { Text(reportingMessage).font(.footnote).foregroundStyle(.red) }
            } header: { Text("Privacy") } footer: {
                Text("Share new joins and milestones without your name or email. Optional.")
            }
            Section {
                NavigationLink { AppInformationView(document: AppInformation.privacy) } label: {
                    Label("Privacy policy", systemImage: "hand.raised")
                }.accessibilityIdentifier("privacy-policy")
                NavigationLink { AppInformationView(document: AppInformation.support) } label: {
                    Label("Help and support", systemImage: "questionmark.circle")
                }.accessibilityIdentifier("help-support")
            } header: { Text("About CueFit") }
        }
        .listSectionSpacing(16).scrollContentBackground(.hidden).tempoBackground().foregroundStyle(TempoTheme.ink)
        .navigationTitle("Workout settings").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task { await refresh() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await refresh() } } }
    }

    private func refresh() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorization = settings.authorizationStatus
        notificationIssues = authorization == .authorized || authorization == .provisional
            ? NotificationReadiness(settings: settings).issues() : []
    }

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
