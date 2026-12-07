import SwiftUI

@MainActor @Observable
final class ChallengeCatalogStore {
    private(set) var catalog: ChallengeCatalog?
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
        file = base.appendingPathComponent(testing ? "TempoUITests/challenges.json" : "Tempo/challenges.json")

    }

    func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        if !testing, !loadedCache {
            loadedCache = true
            catalog = try? await io.run { [file] in
                let saved = try JSONDecoder().decode(ChallengeCatalog.self, from: Data(contentsOf: file))
                guard saved.isValid else { throw CocoaError(.fileReadCorruptFile) }
                return saved
            }
        }
        #if DEBUG
        if testing {
            if ProcessInfo.processInfo.arguments.contains("-challenge-catalog-offline") {
                message = "Challenges couldn’t be refreshed. Your joined challenges still work offline."
                return
            }
            catalog = Self.fixture
            return
        }
        #endif
        do {
            let fetched = try await ChallengeCatalogClient().fetch()
            catalog = fetched
            message = nil
            do {
                try await io.run { [file] in
                    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try JSONEncoder().encode(fetched).write(to: file, options: .atomic)
                }
            } catch { message = "Challenges loaded, but the offline catalog couldn’t be saved. Joined challenges are saved separately." }
        } catch {
            message = catalog == nil ? "Challenges couldn’t be loaded. Connect to the internet and try again. Your joined challenges still work offline." :
                "Showing the saved catalog. Pull to refresh when you’re online."
        }
    }

    #if DEBUG
    static var fixture: ChallengeCatalog {
        ChallengeCatalog(schemaVersion: 1, challenges: ["Wall sit", "Plank"].map { name in
            ChallengeDefinition(id: name == "Plank" ? "plank-30" : "wall-sit-30", revision: 1,
                name: name == "Plank" ? "30 days of planks" : "30 days of wall sits", exerciseName: name,
                summary: "Start with 10 seconds. Build a little each day, then hold one minute for the final 10 days. Missing a day is okay.",
                icon: name == "Plank" ? "plank" : "wallSit",
                daySeconds: (0..<30).map { $0 >= 20 ? 60 : 10 + 50 * $0 / 20 }, badgeDays: [1, 10, 20, 30])
        })
    }
    #endif
}
