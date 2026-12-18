import Foundation
import Observation

@MainActor @Observable
final class FeatureRequestComposer {
    var draft = FeatureRequestDraft()
    private(set) var isLoaded = false
    private(set) var isSending = false
    private(set) var isDiscarding = false
    private(set) var isSubmitted = false
    private(set) var cannotLoadDraft = false
    private(set) var message: String?
    private let sender: any FeatureRequestSending
    private let storage: any FeatureRequestDraftPersistence
    private let appVersion: String
    private let resetBeforeLoad: Bool
    private let io = BackgroundIO()
    private let transactions = PersistenceQueue()
    private var loadTask: Task<Void, Never>?

    init(sender: any FeatureRequestSending, storage: any FeatureRequestDraftPersistence, appVersion: String = "1.0", resetBeforeLoad: Bool = false) {
        self.sender = sender
        self.storage = storage
        self.appVersion = appVersion
        self.resetBeforeLoad = resetBeforeLoad
    }

    func load() async {
        if let loadTask { await loadTask.value; return }
        let task = transactions.enqueue { [self] in
            defer { isLoaded = true }
            do {
                draft = try await io.run { [storage, resetBeforeLoad] in
                    if resetBeforeLoad { try storage.clear() }
                    return try storage.load()
                }
            } catch {
                cannotLoadDraft = true
                message = "Your saved request couldn’t be opened. It hasn’t been changed. Try reopening CueFit, or discard it to start again."
            }
        }
        loadTask = task
        await task.value
    }

    var isBusy: Bool { !isLoaded || isSending || isDiscarding }
    var canSend: Bool { !isBusy && !isSubmitted && !cannotLoadDraft && (draft.pending != nil || draft.isValid) }

    func saveDraft() {
        guard !isBusy, !cannotLoadDraft, !isSubmitted, draft.pending == nil else { return }
        let snapshot = draft
        transactions.enqueue { [self] in
            do { try await io.run { [storage] in try storage.save(snapshot) } }
            catch { message = "Your draft couldn’t be saved on this device. Check available storage before leaving this screen." }
        }
    }

    func send() async {
        guard canSend else { return }
        isSending = true
        message = nil
        defer { isSending = false }
        let submission: FeatureRequestSubmission
        let current = draft
        do { submission = try await io.run { [appVersion] in try current.pending ?? current.submission(appVersion: appVersion) } }
        catch { message = error.localizedDescription; return }
        var pending = current
        pending.pending = submission
        let saved = pending
        // Drain earlier autosaves, then durably save the immutable payload before sending.
        let persisted = await transactions.enqueue { [self] in
            do { try await io.run { [storage] in try storage.save(saved) }; draft = saved; return true }
            catch { message = "Your request couldn’t be saved on this device. Nothing was sent. Check available storage and try again."; return false }
        }.value
        guard persisted else { return }
        do {
            try await sender.send(submission)
            await transactions.enqueue { [self] in
                do { try await io.run { [storage] in try storage.clear() } }
                catch { message = "Your request was received, but its saved copy couldn’t be cleared from this device." }
            }.value
            isSubmitted = true
        } catch let error as FeatureRequestError { message = error.localizedDescription }
        catch { message = FeatureRequestError.unconfirmed.localizedDescription }
    }

    func discard() async {
        guard !isBusy else { return }
        isDiscarding = true
        defer { isDiscarding = false }
        await transactions.enqueue { [self] in
            do {
                try await io.run { [storage] in try storage.clear() }
                draft = FeatureRequestDraft()
                isSubmitted = false
                cannotLoadDraft = false
                message = nil
            } catch { message = "The saved request couldn’t be cleared. Please try again." }
        }.value
    }

    func flush() async { await transactions.flush() }
}
