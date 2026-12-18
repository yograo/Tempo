import UserNotifications

extension NotificationReadiness {
    init(settings: UNNotificationSettings) {
        authorized = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        provisional = settings.authorizationStatus == .provisional
        soundsEnabled = settings.soundSetting == .enabled
        lockScreenEnabled = settings.lockScreenSetting == .enabled
        scheduledSummary = settings.scheduledDeliverySetting == .enabled
    }
}
