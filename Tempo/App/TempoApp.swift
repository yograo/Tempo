import SwiftUI
import UserNotifications

@main
struct TempoApp: App {
    @UIApplicationDelegateAdaptor(TempoAppDelegate.self) private var appDelegate
    @State private var store = RoutineStore()
    @State private var workouts = WorkoutStore()
    @State private var featureRequests = FeatureRequestComposer.configured()
    @State private var challenges = ChallengeCatalogStore()
    @State private var routineCatalog = RoutineCatalogStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ZStack {
                if store.isLoaded && workouts.isLoaded && featureRequests.isLoaded {
                    RoutineLibraryView(store: store)
                } else {
                    ProgressView("Opening CueFit…").frame(maxWidth: .infinity, maxHeight: .infinity).tempoBackground()
                }
            }
                .environment(workouts)
                .environment(featureRequests)
                .environment(challenges)
                .environment(routineCatalog)
                .tint(TempoTheme.ink)
                .preferredColorScheme(.light)
                .task {
                    async let routines: Void = store.load()
                    async let history: Void = workouts.load()
                    async let draft: Void = featureRequests.load()
                    _ = await (routines, history, draft)
                    await workouts.recordAppActivity()
                    workouts.refreshChallengeReminders()
                    workouts.setActivityForeground(scenePhase == .active)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        workouts.refreshChallengeReminders(); workouts.setActivityForeground(true)
                        Task { await workouts.recordAppActivity() }
                    }
                    else if phase == .background {
                        workouts.setActivityForeground(false)
                        featureRequests.saveDraft()
                        let backgroundSave = WorkoutBackgroundSave()
                        Task {
                            await store.flush()
                            await featureRequests.flush()
                            await workouts.flush()
                            await workouts.alerts.flush()
                            backgroundSave.end()
                        }
                    }
                }
                .fullScreenCover(item: Binding(get: { workouts.controller }, set: { if $0 == nil { workouts.close() } })) { controller in
                    WorkoutView(controller: controller)
                }
        }
    }
}

@MainActor
final class TempoAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static var orientationMask: UIInterfaceOrientationMask = .portrait

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // The foreground timer already plays its own cue.
        completionHandler([])
    }

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Self.orientationMask
    }

    static func setWorkoutOrientation(_ active: Bool) {
        orientationMask = active ? .allButUpsideDown : .portrait
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else { return }
        for window in scene.windows {
            var controller = window.rootViewController
            while let current = controller {
                current.setNeedsUpdateOfSupportedInterfaceOrientations()
                controller = current.presentedViewController
            }
        }
        // During a workout, let iOS follow the device instead of forcing landscape.
        // Closing the workout still returns the library to portrait.
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: orientationMask))
    }
}
