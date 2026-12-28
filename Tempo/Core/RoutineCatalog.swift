import Foundation

/// A routine published by the owner. People copy it into their own library;
/// the published definition is never edited in place on their device.
struct RoutineDefinition: Codable, Equatable, Identifiable, Sendable {
    struct Step: Codable, Equatable, Sendable {
        let kind: StepKind
        let name: String
        let seconds: Int
        let icon: String?

        var isValid: Bool {
            (1...3599).contains(seconds) && name.unicodeScalars.count <= 60 &&
            RoutineDefinition.isSingleLine(name) &&
            (kind == .rest ? icon == nil : !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                icon?.range(of: "^[a-zA-Z]{1,40}$", options: .regularExpression) != nil)
        }
    }

    static let maximumSteps = 60

    /// Mirrors the backend rule (`/[\u0000-\u001f\u007f]/`): only C0 controls and DEL are rejected.
    /// `CharacterSet.controlCharacters` also matches format characters such as the zero-width joiner in emoji sequences.
    static func isSingleLine(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7F }
    }
    let id: String
    let revision: Int
    let name: String
    let summary: String
    let icon: String
    let steps: [Step]

    var selectedIcon: ExerciseIcon { ExerciseIcon(rawValue: icon) ?? .intervals }
    var exerciseCount: Int { steps.filter { $0.kind == .exercise }.count }
    var restCount: Int { steps.count - exerciseCount }
    var totalSeconds: Int { steps.reduce(0) { $0 + $1.seconds } }

    var isValid: Bool {
        id.range(of: "^[a-z0-9-]{1,80}$", options: .regularExpression) != nil && revision > 0 &&
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.unicodeScalars.count <= 80 &&
        Self.isSingleLine(name) && Self.isSingleLine(summary) && summary.unicodeScalars.count <= 500 && icon.range(of: "^[a-zA-Z]{1,40}$", options: .regularExpression) != nil &&
        (1...Self.maximumSteps).contains(steps.count) && steps.allSatisfy(\.isValid) && exerciseCount > 0
    }

    /// A new, independent local routine. Icons this app version doesn't know fall back to defaults.
    func makeRoutine() -> Routine {
        Routine(name: name.trimmingCharacters(in: .whitespacesAndNewlines), steps: steps.map {
            RoutineStep(kind: $0.kind, name: $0.name.trimmingCharacters(in: .whitespacesAndNewlines), seconds: $0.seconds,
                        icon: $0.kind == .exercise ? $0.icon.flatMap(ExerciseIcon.init(rawValue:)) : nil)
        }, icon: selectedIcon, catalogID: id, catalogRevision: revision)
    }
}

struct RoutineCatalog: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let routines: [RoutineDefinition]
    var isValid: Bool {
        schemaVersion == 1 && routines.count <= 100 && routines.allSatisfy(\.isValid) &&
        Set(routines.map(\.id)).count == routines.count
    }
}
