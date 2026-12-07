import Foundation
import XCTest
@testable import TempoCore

final class BackgroundIOTests: XCTestCase {
    @MainActor
    func testBlockedDiskWorkDoesNotBlockMainActor() async throws {
        let started = expectation(description: "Disk operation started")
        let release = DispatchSemaphore(value: 0)
        let io = BackgroundIO()
        let work = Task {
            try await io.run {
                XCTAssertFalse(Thread.isMainThread)
                started.fulfill()
                XCTAssertEqual(release.wait(timeout: .now() + 5), .success)
                return 42
            }
        }
        await fulfillment(of: [started], timeout: 2)
        // This executes on the UI actor while the disk worker is still blocked.
        MainActor.assertIsolated()
        release.signal()
        let result = try await work.value
        XCTAssertEqual(result, 42)
    }

    @MainActor
    func testTransactionsRemainOrderedAcrossAwaitCancellationAndFlush() async {
        let queue = PersistenceQueue()
        let gate = PersistenceTestGate()
        let started = expectation(description: "First transaction suspended")
        var order: [Int] = []
        queue.enqueue {
            order.append(1)
            await gate.wait { started.fulfill() }
            order.append(2)
            // Flush must also include work appended while it was waiting.
            queue.enqueue { order.append(4) }
        }
        let second = queue.enqueue { order.append(3) }
        second.cancel() // A disappearing view must not drop a queued save.
        await fulfillment(of: [started], timeout: 2)
        XCTAssertEqual(order, [1])
        let flush = Task { await queue.flush() }
        await gate.open()
        await flush.value
        XCTAssertEqual(order, [1, 2, 3, 4])
    }

    @MainActor
    func testFailureDoesNotPoisonLaterDiskOperations() async throws {
        let io = BackgroundIO()
        do {
            try await io.run { throw CocoaError(.fileWriteOutOfSpace) }
            XCTFail("Expected the storage error")
        } catch { XCTAssertEqual((error as NSError).code, CocoaError.fileWriteOutOfSpace.rawValue) }
        let result = try await io.run { !Thread.isMainThread }
        XCTAssertTrue(result)
    }

    @MainActor
    func testAutosavesFinishBeforePendingPayloadAndNetworkSend() async throws {
        let started = expectation(description: "Autosave blocked")
        let storage = BlockingDraftStore(started: { started.fulfill() })
        let sender = CheckingDraftSender(storage: storage)
        let composer = FeatureRequestComposer(sender: sender, storage: storage)
        XCTAssertFalse(composer.canSend)
        await composer.load()
        composer.draft = .init(title: "First title", details: "Please add repeat intervals.", email: "reply@example.com")
        composer.saveDraft()
        await fulfillment(of: [started], timeout: 2)
        composer.draft.title = "Latest title"
        composer.saveDraft()
        let sending = Task { await composer.send() }
        await Task.yield()
        let earlyCalls = await sender.calls
        XCTAssertEqual(earlyCalls, 0)
        storage.release.signal()
        await sending.value
        XCTAssertTrue(composer.isSubmitted)
        let calls = await sender.calls
        XCTAssertEqual(calls, 1)
        XCTAssertEqual(storage.operations, ["load", "draft:First title", "draft:Latest title", "pending:Latest title", "load", "clear"])
        XCTAssertNil(storage.saved.pending)
    }

    @MainActor
    func testDiscardWaitsForAutosaveAndCannotBeUndoneByIt() async {
        let started = expectation(description: "Autosave blocked")
        let storage = BlockingDraftStore(started: { started.fulfill() })
        let composer = FeatureRequestComposer(sender: CheckingDraftSender(storage: storage), storage: storage)
        await composer.load()
        composer.draft.title = "Draft to discard"
        composer.saveDraft()
        await fulfillment(of: [started], timeout: 2)
        let discard = Task { await composer.discard() }
        await Task.yield()
        storage.release.signal()
        await discard.value
        await composer.flush()
        XCTAssertTrue(composer.draft.isEmpty)
        XCTAssertTrue(storage.saved.isEmpty)
        XCTAssertEqual(storage.operations, ["load", "draft:Draft to discard", "clear"])
    }
}

actor PersistenceTestGate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var opened = false
    func wait(started: @Sendable () -> Void) async {
        if opened { started(); return }
        await withCheckedContinuation { continuation in self.continuation = continuation; started() }
    }
    func open() { opened = true; continuation?.resume(); continuation = nil }
}

/// Lock protects instrumentation read by the test and the background file worker.
private final class BlockingDraftStore: FeatureRequestDraftPersistence, @unchecked Sendable {
    let release = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var value = FeatureRequestDraft()
    private var log: [String] = []
    private var firstSave = true
    private let started: @Sendable () -> Void
    init(started: @escaping @Sendable () -> Void) { self.started = started }
    var saved: FeatureRequestDraft { lock.withLock { value } }
    var operations: [String] { lock.withLock { log } }
    func load() throws -> FeatureRequestDraft {
        XCTAssertFalse(Thread.isMainThread)
        return lock.withLock { log.append("load"); return value }
    }
    func save(_ draft: FeatureRequestDraft) throws {
        XCTAssertFalse(Thread.isMainThread)
        let block = lock.withLock { let block = firstSave; firstSave = false; return block }
        if block {
            started()
            XCTAssertEqual(release.wait(timeout: .now() + 5), .success)
        }
        lock.withLock { value = draft; log.append("\(draft.pending == nil ? "draft" : "pending"):\(draft.title)") }
    }
    func clear() throws {
        XCTAssertFalse(Thread.isMainThread)
        lock.withLock { value = FeatureRequestDraft(); log.append("clear") }
    }
}

private actor CheckingDraftSender: FeatureRequestSending {
    let storage: BlockingDraftStore
    private(set) var calls = 0
    init(storage: BlockingDraftStore) { self.storage = storage }
    func send(_ submission: FeatureRequestSubmission) async throws {
        calls += 1
        XCTAssertEqual(try storage.load().pending, submission, "Exact payload must be durable before transport")
    }
}
