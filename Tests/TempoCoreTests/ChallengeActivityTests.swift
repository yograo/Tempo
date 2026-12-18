import Foundation
import XCTest
@testable import TempoCore

final class ChallengeActivityTests: XCTestCase {
    private func enrollment(badges: [Int] = [1, 10, 20, 30]) -> ChallengeEnrollment {
        .init(challenge: .init(id: "wall-sit-30", revision: 1, name: "Wall sits", exerciseName: "Wall sit", summary: "Daily practice",
                              icon: "strength", daySeconds: Array(repeating: 10, count: 30), badgeDays: badges),
              now: ISO8601DateFormatter().date(from: "2026-12-06T12:00:00Z")!, timeZone: TimeZone(secondsFromGMT: 0)!)
    }
    private func record(_ entry: ChallengeEnrollment, day: Int, skipped: Int = 0, outcome: WorkoutRecord.Outcome = .finished) -> WorkoutRecord {
        let start = max(entry.joinedAt, entry.date(for: day).addingTimeInterval(3600))
        return .init(id: UUID(), routineID: entry.id, routineName: entry.challenge.name, icon: .strength,
            startedAt: start, endedAt: start.addingTimeInterval(16), activeSeconds: 10, skippedSteps: skipped,
            outcome: outcome, challengeWorkout: .init(enrollmentID: entry.id, day: day))
    }
    func testJoinAndIndependentMilestonesEnqueueOnceAndSurviveRelaunch() throws {
        let entry = enrollment(); var archive = WorkoutArchive(challengeReportingEnabled: true)
        archive.addChallenge(entry); archive.addChallenge(entry)
        for day in [1, 10, 20, 30] {
            let workout = record(entry, day: day)
            archive.finish(workout); archive.finish(workout); archive.finish(record(entry, day: day))
        }
        let file = WorkoutHistoryFileStore(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: file.url) }
        try file.save(archive)
        let loaded = try file.load()
        XCTAssertEqual(loaded.pendingChallengeEvents?.map(\.kind), [.joined, .milestone, .milestone, .milestone, .milestone])
        XCTAssertEqual(loaded.pendingChallengeEvents?.compactMap(\.day), [1, 10, 20, 30])
        XCTAssertEqual(loaded.pendingChallengeEvents, archive.pendingChallengeEvents)
        XCTAssertTrue(loaded.pendingChallengeEvents!.allSatisfy(\.isValid))
        XCTAssertEqual(loaded.challenges?.first?.earnedBadges, [1, 10, 20, 30])
        XCTAssertEqual(loaded.pendingChallengeEvents?.first?.milestoneDays, [1, 10, 20, 30])
        // Acknowledged badges remain idempotent, even after history deletion.
        archive.pendingChallengeEvents = []; archive.records = []
        archive.finish(record(entry, day: 1))
        XCTAssertEqual(archive.pendingChallengeEvents, [])
    }
    func testOnlyConfiguredNewBadgesReportAndInvalidWorkoutsDoNot() {
        let entry = enrollment(badges: [2, 15]); var archive = WorkoutArchive(challengeReportingEnabled: true); archive.addChallenge(entry)
        archive.finish(record(entry, day: 1)); archive.finish(record(entry, day: 2, skipped: 1))
        archive.finish(record(entry, day: 2, outcome: .endedEarly))
        XCTAssertEqual(archive.pendingChallengeEvents?.count, 1)
        archive.finish(record(entry, day: 2)); archive.finish(record(entry, day: 15))
        XCTAssertEqual(archive.pendingChallengeEvents?.compactMap(\.day), [2, 15])
    }
    func testLegacyEnrollmentsNeverBackfillOrReportSubsequentProgress() throws {
        let entry = enrollment(); var archive = WorkoutArchive(challenges: [entry], challengeReportingEnabled: true)
        archive.finish(record(entry, day: 1))
        archive = try JSONDecoder().decode(WorkoutArchive.self, from: JSONEncoder().encode(archive))
        archive.finish(record(entry, day: 10))
        XCTAssertNil(archive.pendingChallengeEvents)
        XCTAssertEqual(archive.challenges?.first?.earnedBadges, [1, 10])
        XCTAssertNil(try JSONDecoder().decode(WorkoutArchive.self, from: Data("{\"records\":[]}".utf8)).pendingChallengeEvents)
    }
    func testRecoveredMilestoneReportsActualFinishRatherThanUploadTimeAndNoPrivateFields() throws {
        let entry = enrollment(); var archive = WorkoutArchive(challengeReportingEnabled: true); archive.addChallenge(entry)
        let workout = record(entry, day: 1); archive.finish(workout)
        let event = try XCTUnwrap(archive.pendingChallengeEvents?.last)
        XCTAssertEqual(event.occurredAt, "2026-12-06T12:00:16.000Z")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(event)) as? [String: Any])
        XCTAssertEqual(Set(json.keys), Set(["enrollmentId", "challengeId", "challengeRevision", "kind", "occurredAt", "day"]))
    }
    func testCorruptOutboxIsPreserved() throws {
        let event = ChallengeActivityEvent(enrollment: enrollment())
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(event)) as? [String: Any])
        json["day"] = 10 // Join cannot have a milestone day.
        let data = try JSONSerialization.data(withJSONObject: ["records": [], "pendingChallengeEvents": [json]])
        let file = WorkoutHistoryFileStore(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: file.url) }
        try data.write(to: file.url)
        XCTAssertThrowsError(try file.load()); XCTAssertEqual(try Data(contentsOf: file.url), data)
    }
    func testSharingDefaultsOffAndLocalProgressStillWorks() throws {
        var archive = try JSONDecoder().decode(WorkoutArchive.self, from: Data("{\"records\":[]}".utf8))
        let entry = enrollment()
        XCTAssertFalse(archive.sharesChallengeActivity)
        archive.addChallenge(entry)
        archive.finish(record(entry, day: 1))
        XCTAssertNil(archive.pendingChallengeEvents)
        XCTAssertEqual(archive.records.count, 1)
        XCTAssertEqual(archive.challenges?.first?.earnedBadges, [1])
        XCTAssertEqual(archive.challenges?.first?.reportsActivity, false)
    }

    func testOptInNeverBackfillsExistingEnrollmentsOrOldQueuedActivity() throws {
        let old = enrollment()
        var archive = WorkoutArchive(challengeReportingEnabled: true)
        archive.addChallenge(old)
        archive.finish(record(old, day: 1))
        // Simulate an archive from before consent was introduced.
        archive.challengeReportingEnabled = nil
        archive.setChallengeReporting(true)
        archive.finish(record(old, day: 10))
        XCTAssertEqual(archive.pendingChallengeEvents, [])
        XCTAssertEqual(archive.challenges?.first?.earnedBadges, [1, 10])
        let new = enrollment()
        archive.addChallenge(new)
        XCTAssertEqual(archive.pendingChallengeEvents?.map(\.enrollmentId), [new.id.uuidString.lowercased()])
        let restored = try JSONDecoder().decode(WorkoutArchive.self, from: JSONEncoder().encode(archive))
        XCTAssertTrue(restored.sharesChallengeActivity)
    }

    func testOptOutClearsQueuePreservesProgressAndDoesNotResumeOldEnrollment() {
        let entry = enrollment()
        var archive = WorkoutArchive(challengeReportingEnabled: true)
        archive.addChallenge(entry)
        archive.finish(record(entry, day: 1))
        let records = archive.records
        archive.setChallengeReporting(false)
        XCTAssertFalse(archive.sharesChallengeActivity)
        XCTAssertEqual(archive.pendingChallengeEvents, [])
        XCTAssertEqual(archive.records, records)
        XCTAssertEqual(archive.challenges?.first?.earnedBadges, [1])
        archive.setChallengeReporting(true)
        archive.finish(record(entry, day: 10))
        XCTAssertEqual(archive.pendingChallengeEvents, [])
        XCTAssertEqual(archive.challenges?.first?.earnedBadges, [1, 10])
    }
    func testClientRequiresMatchingReceiptAndUsesMinimalPost() async throws {
        let event = ChallengeActivityEvent(enrollment: enrollment())
        let client = ChallengeActivityClient { request in
            XCTAssertEqual(request.url, ChallengeActivityClient.endpoint); XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(try JSONDecoder().decode(ChallengeActivityEvent.self, from: request.httpBody!), event)
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            let receipt = try JSONSerialization.data(withJSONObject: ["eventId": event.id, "status": "received"])
            return (receipt, HTTPURLResponse(url: request.url!, statusCode: 202, httpVersion: nil, headerFields: nil)!)
        }
        try await client.send(event)
        for (status, receipt) in [(202, "{}"), (202, "{\"eventId\":\"other\",\"status\":\"received\"}"), (200, "{}"), (409, "{}"), (429, "{}"), (503, "{}")] {
            let bad = ChallengeActivityClient { request in (Data(receipt.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!) }
            do { try await bad.send(event); XCTFail("Unconfirmed delivery must stay queued") } catch { }
        }
    }
    @MainActor func testSyncRetriesIdenticalPayloadAfterUncertainResponseAndAckSaveFailure() async throws {
        let event = ChallengeActivityEvent(enrollment: enrollment()), sender = RecordingActivitySender()
        let sync = ChallengeActivitySync(sender: sender)
        var queue = [event], ackAttempts = 0
        let done = expectation(description: "Durable acknowledgment")
        sync.start(next: { queue.first }, acknowledge: { id in
            XCTAssertEqual(id, event.id); ackAttempts += 1
            if ackAttempts == 1 { throw CocoaError(.fileWriteUnknown) }
            queue.removeFirst(); done.fulfill()
        })
        await fulfillment(of: [done], timeout: 10)
        sync.stop()
        let sends = await sender.events
        XCTAssertEqual(sends, [event, event, event]); XCTAssertTrue(queue.isEmpty)
    }
    @MainActor func testFailedSaveBeforeSendingAndCancellationKeepEventQueuedForRestart() async throws {
        let event = ChallengeActivityEvent(enrollment: enrollment()), sender = RecordingActivitySender(failFirst: false)
        let sync = ChallengeActivitySync(sender: sender)
        let attempted = expectation(description: "Save attempted")
        sync.start(next: { attempted.fulfill(); throw CocoaError(.fileWriteUnknown) }, acknowledge: { _ in XCTFail() })
        await fulfillment(of: [attempted], timeout: 2); sync.stop()
        let sends = await sender.events; XCTAssertTrue(sends.isEmpty)
        var queue = [event]; let done = expectation(description: "Restart")
        sync.start(next: { queue.first }, acknowledge: { _ in queue.removeFirst(); done.fulfill() })
        await fulfillment(of: [done], timeout: 2); sync.stop()
        let restarted = await sender.events; XCTAssertEqual(restarted, [event])
    }
    @MainActor func testCancellationDuringDiskSavePreventsUpload() async {
        let event = ChallengeActivityEvent(enrollment: enrollment())
        let sender = RecordingActivitySender(failFirst: false)
        let sync = ChallengeActivitySync(sender: sender)
        let gate = PersistenceTestGate()
        let saving = expectation(description: "Saving payload")
        let saved = expectation(description: "Payload saved")
        sync.start(next: {
            await gate.wait { saving.fulfill() }
            saved.fulfill()
            return event
        }, acknowledge: { _ in XCTFail("Cancelled upload cannot be acknowledged") })
        await fulfillment(of: [saving], timeout: 2)
        sync.stop()
        await gate.open()
        await fulfillment(of: [saved], timeout: 2)
        await Task.yield()
        let events = await sender.events
        XCTAssertTrue(events.isEmpty)
    }

    @MainActor func testNewEventDuringEmptyReadTriggersAnotherDrain() async {
        let event = ChallengeActivityEvent(enrollment: enrollment())
        let sender = RecordingActivitySender(failFirst: false)
        let sync = ChallengeActivitySync(sender: sender)
        let gate = PersistenceTestGate()
        let reading = expectation(description: "Reading empty queue")
        let done = expectation(description: "New event uploaded")
        var reads = 0
        var pending: ChallengeActivityEvent?
        let next: @MainActor () async throws -> ChallengeActivityEvent? = {
            reads += 1
            if reads == 1 { await gate.wait { reading.fulfill() }; return nil }
            return pending
        }
        let ack: @MainActor (String) async throws -> Void = { _ in pending = nil; done.fulfill() }
        sync.start(next: next, acknowledge: ack)
        await fulfillment(of: [reading], timeout: 2)
        pending = event
        sync.start(next: next, acknowledge: ack)
        await gate.open()
        await fulfillment(of: [done], timeout: 2)
        sync.stop()
        let events = await sender.events
        XCTAssertEqual(events, [event])
    }

    @MainActor func testCancellationDuringUploadDoesNotAcknowledgeEvenIfTransportReturns() async throws {
        let event = ChallengeActivityEvent(enrollment: enrollment())
        let started = expectation(description: "Upload started")
        let sender = SuspendedActivitySender(started: { started.fulfill() })
        let sync = ChallengeActivitySync(sender: sender)
        var acknowledgments = 0
        sync.start(next: { event }, acknowledge: { _ in acknowledgments += 1 })
        await fulfillment(of: [started], timeout: 2); sync.stop()
        await sender.finish()
        await Task.yield(); await Task.yield()
        XCTAssertEqual(acknowledgments, 0)
    }
}
private actor RecordingActivitySender: ChallengeActivitySending {
    var events: [ChallengeActivityEvent] = []
    let failFirst: Bool
    init(failFirst: Bool = true) { self.failFirst = failFirst }
    func send(_ event: ChallengeActivityEvent) async throws {
        events.append(event)
        if failFirst && events.count == 1 { throw ChallengeActivityError.unconfirmed }
    }
}
private actor SuspendedActivitySender: ChallengeActivitySending {
    let started: @Sendable () -> Void
    var continuation: CheckedContinuation<Void, Never>?
    init(started: @escaping @Sendable () -> Void) { self.started = started }
    func send(_ event: ChallengeActivityEvent) async throws {
        await withCheckedContinuation { continuation in self.continuation = continuation; started() }
    }
    func finish() { continuation?.resume(); continuation = nil }
}
