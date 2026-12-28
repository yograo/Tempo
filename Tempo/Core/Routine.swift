import Foundation

enum StepKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case exercise, rest
    var id: String { rawValue }
    var title: String { self == .exercise ? "Exercise" : "Rest" }
    var symbol: String { self == .exercise ? "figure.strengthtraining.functional" : "wind" }
}

struct RoutineStep: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var kind: StepKind
    var name: String
    var seconds: Int
    // Optional so routines saved before icon selection remain readable.
    var icon: ExerciseIcon?

    var selectedIcon: ExerciseIcon {
        get { icon ?? .strength }
        set { icon = newValue }
    }
    var symbol: String { kind == .rest ? "wind" : selectedIcon.symbol }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? kind.title : trimmed
    }

    var isValid: Bool { (1...3599).contains(seconds) && (kind == .rest || !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
}

struct Routine: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var steps: [RoutineStep]
    var icon: ExerciseIcon?
    var challengeWorkout: ChallengeWorkout? = nil
    // Set when copied from the published catalog, so it can be recognized later.
    // Optional so routines saved before the catalog existed remain readable.
    var catalogID: String? = nil
    var catalogRevision: Int? = nil

    var selectedIcon: ExerciseIcon {
        get { icon ?? .intervals }
        set { icon = newValue }
    }

    var totalSeconds: Int { steps.reduce(0) { $0 + $1.seconds } }
    var exerciseCount: Int { steps.filter { $0.kind == .exercise }.count }
    var restSeconds: Int { steps.filter { $0.kind == .rest }.reduce(0) { $0 + $1.seconds } }
    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && exerciseCount > 0 && steps.allSatisfy(\.isValid)
    }

    static var starter: Routine {
        Routine(name: "Everyday energy", steps: [
            .init(kind: .exercise, name: "Jumping jacks", seconds: 45, icon: .jumpingJacks),
            .init(kind: .rest, name: "Catch your breath", seconds: 15),
            .init(kind: .exercise, name: "Squats", seconds: 45, icon: .squat),
            .init(kind: .rest, name: "Catch your breath", seconds: 15),
            .init(kind: .exercise, name: "Mountain climbers", seconds: 30, icon: .mountainClimbers),
            .init(kind: .rest, name: "Catch your breath", seconds: 15),
            .init(kind: .exercise, name: "Plank", seconds: 45, icon: .plank)
        ])
    }
}

enum DurationText {
    /// Persisted values and accumulated history must never trap during Double → Int conversion.
    static func wholeSeconds(_ seconds: Double, rounding: FloatingPointRoundingRule = .toNearestOrAwayFromZero) -> Int {
        guard seconds > 0 else { return 0 }
        let rounded = seconds.rounded(rounding)
        return rounded >= Double(Int.max) ? Int.max : Int(rounded)
    }

    static func clock(_ seconds: Int) -> String {
        let value = max(0, seconds)
        return String(format: "%02d:%02d", value / 60, value % 60)
    }

    static func short(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds)s" }
        let remainder = seconds % 60
        return remainder == 0 ? "\(seconds / 60) min" : "\(seconds / 60)m \(remainder)s"
    }
}
