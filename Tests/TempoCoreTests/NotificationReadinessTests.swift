import XCTest
@testable import TempoCore

final class NotificationReadinessTests: XCTestCase {
    func testPermissionDenialTakesPriorityOverUnavailableSubsettings() {
        let status = NotificationReadiness(authorized: false, soundsEnabled: false, lockScreenEnabled: false, scheduledSummary: true)
        XCTAssertEqual(status.issues().count, 1)
        XCTAssertTrue(status.issues()[0].contains("Allow CueFit notifications"))
    }

    func testQuietSoundAndSummaryProblemsRemainVisibleTogether() {
        let status = NotificationReadiness(authorized: true, provisional: true, soundsEnabled: false, lockScreenEnabled: false, scheduledSummary: true)
        XCTAssertEqual(status.issues().count, 4)
        XCTAssertTrue(status.issues().contains { $0.contains("Sounds are off") })
        XCTAssertTrue(status.issues().contains { $0.contains("Immediate Delivery") })
        XCTAssertEqual(status.issues(expectsSound: false).count, 3)
    }

    func testAuthorizedImmediateNotificationsHaveNoKnownSettingsIssues() {
        XCTAssertTrue(NotificationReadiness(authorized: true).issues().isEmpty)
    }
}
