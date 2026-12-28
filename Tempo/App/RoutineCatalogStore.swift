import SwiftUI

@MainActor @Observable
final class RoutineCatalogStore {
    private(set) var catalog: RoutineCatalog?
    private(set) var loading = false
    private(set) var message: String?
    private let file: URL
    private let testing: Bool
    private let io = BackgroundIO()
    private var loadedCache = false

    init() {
        #if DEBUG
        testing = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        #else
        testing = false
        #endif
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        file = base.appendingPathComponent(testing ? "TempoUITests/routine-catalog.json" : "Tempo/routine-catalog.json")
    }

    func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        if !testing, !loadedCache {
            loadedCache = true
            catalog = try? await io.run { [file] in
                let saved = try JSONDecoder().decode(RoutineCatalog.self, from: Data(contentsOf: file))
                guard saved.isValid else { throw CocoaError(.fileReadCorruptFile) }
                return saved
            }
        }
        #if DEBUG
        if testing {
            if ProcessInfo.processInfo.arguments.contains("-routine-catalog-offline") {
                message = "Routines couldn’t be refreshed. Routines you added still work offline."
                return
            }
            catalog = Self.fixture
            return
        }
        #endif
        do {
            let fetched = try await RoutineCatalogClient().fetch()
            catalog = fetched
            message = nil
            do {
                try await io.run { [file] in
                    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try JSONEncoder().encode(fetched).write(to: file, options: .atomic)
                }
            } catch { message = "Routines loaded, but the offline catalog couldn’t be saved. Routines you added are saved separately." }
        } catch {
            message = catalog == nil ? "Routines couldn’t be loaded. Connect to the internet and try again. Your own routines still work offline." :
                "Showing the saved catalog. Pull to refresh when you’re online."
        }
    }

    #if DEBUG
    static var fixture: RoutineCatalog {
        RoutineCatalog(schemaVersion: 1, routines: [
            RoutineDefinition(id: "desk-break", revision: 1, name: "Desk break", summary: "Five quick minutes to get moving between meetings.",
                icon: "intervals", steps: [
                    .init(kind: .exercise, name: "Squats", seconds: 40, icon: "squat"),
                    .init(kind: .rest, name: "Breathe", seconds: 20, icon: nil),
                    .init(kind: .exercise, name: "Plank", seconds: 30, icon: "plank")]),
        ])
    }
    #endif
}
