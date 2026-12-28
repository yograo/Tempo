import SwiftUI

@MainActor @Observable
final class RoutineStore {
    private(set) var routines: [Routine] = []
    private(set) var isLoaded = false
    var errorMessage: String?
    private let file: RoutineFileStore
    private let io = BackgroundIO()
    private let transactions = PersistenceQueue()
    private var loadTask: Task<Void, Never>?
    private var loadFailed = false
    private let resetForTesting: Bool

    init() {
        let base = URL.applicationSupportDirectory
        let args = ProcessInfo.processInfo.arguments
        #if DEBUG
        let testing = args.contains("-ui-testing")
        #else
        let testing = false
        #endif
        file = RoutineFileStore(url: base.appendingPathComponent(testing ? "TempoUITests/routines.json" : "Tempo/routines.json"))
        resetForTesting = testing && !args.contains("-preserve-routines")
    }

    func load() async {
        if let loadTask { await loadTask.value; return }
        let task = transactions.enqueue { [self] in
            defer { isLoaded = true }
            do {
                routines = try await io.run { [file, resetForTesting] in
                    if resetForTesting { try? FileManager.default.removeItem(at: file.url) }
                    #if DEBUG
                    if resetForTesting && ProcessInfo.processInfo.arguments.contains("-app-store-fixture") {
                        let previews = ReleasePreviewFixtures.routines
                        try file.save(previews)
                        return previews
                    }
                    #endif
                    if let saved = try file.load() { return saved }
                    let initial = [Routine.starter]
                    try file.save(initial)
                    return initial
                }
            } catch {
                loadFailed = true
                errorMessage = "Your routines couldn’t be opened. Your saved file has been kept safe. Close and reopen CueFit to try again."
            }
        }
        loadTask = task
        await task.value
    }

    @discardableResult
    func save(_ routine: Routine) async -> Bool {
        guard isLoaded, routine.isValid else { return false }
        return await transactions.enqueue { [self] in
            var updated = routines
            var clean = routine
            clean.name = clean.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if let index = updated.firstIndex(where: { $0.id == clean.id }) { updated[index] = clean }
            else { updated.append(clean) }
            return await persist(updated)
        }.value
    }

    @discardableResult
    func delete(_ id: UUID) async -> Bool {
        guard isLoaded else { return false }
        return await transactions.enqueue { [self] in
            await persist(routines.filter { $0.id != id })
        }.value
    }

    /// Adds an independent copy of a published routine and returns its local ID, or nil if it couldn't be saved.
    func addFromCatalog(_ definition: RoutineDefinition) async -> UUID? {
        guard definition.isValid else { return nil }
        let routine = definition.makeRoutine()
        return await save(routine) ? routine.id : nil
    }

    func duplicate(_ routine: Routine) async {
        var copy = routine
        copy.id = UUID()
        copy.name += " copy"
        copy.steps = copy.steps.map { step in
            var next = step
            next.id = UUID()
            return next
        }
        await save(copy)
    }

    func flush() async { await transactions.flush() }

    private func persist(_ updated: [Routine]) async -> Bool {
        guard !loadFailed else {
            errorMessage = "Saving is unavailable until your existing routines can be read. Close and reopen CueFit to try again."
            return false
        }
        do {
            try await io.run { [file] in try file.save(updated) }
            routines = updated
            return true
        } catch {
            errorMessage = "Your changes couldn’t be saved. Check the free space on your device and try again."
            return false
        }
    }
}
