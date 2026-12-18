import Foundation

/// A value snapshot of iOS notification settings; it cannot detect Silent Mode or Focus.
struct NotificationReadiness: Sendable {
    var authorized: Bool
    var provisional = false
    var soundsEnabled = true
    var lockScreenEnabled = true
    var scheduledSummary = false

    func issues(expectsSound: Bool = true) -> [String] {
        guard authorized else { return ["Allow CueFit notifications in iOS Settings to receive interval alerts and reminders."] }
        var result: [String] = []
        if provisional { result.append("Notifications are delivered quietly. Allow alerts in iOS notification settings.") }
        if expectsSound && !soundsEnabled { result.append("Notification Sounds are off. Turn on Sounds for CueFit to hear cues while locked.") }
        if !lockScreenEnabled { result.append("Lock Screen notifications are off for CueFit.") }
        if scheduledSummary { result.append("Scheduled Summary can delay workout alerts and reminders. Choose Immediate Delivery for CueFit.") }
        return result
    }
}
