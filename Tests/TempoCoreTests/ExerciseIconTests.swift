import Foundation
import XCTest
@testable import TempoCore

final class ExerciseIconTests: XCTestCase {
    func testSuggestionsRecognizeEveryIconTitle() {
        for icon in ExerciseIcon.allCases {
            XCTAssertEqual(ExerciseIcon.suggested(forExerciseName: icon.title), icon, icon.title)
        }
    }

    func testSuggestionsRecognizeNamesAliasesAndCommonPlurals() {
        let examples: [(String, ExerciseIcon)] = [
            ("  PLANKS  ", .plank), ("Push-ups", .pushUp), ("pushups", .pushUp),
            ("Wall seating", .wallSit), ("Wall sits", .wallSit), ("Side plank", .sidePlank),
            ("Squats", .squat), ("Bulgarian split squats", .splitSquat), ("Lunges", .lunge),
            ("Crunches", .crunch), ("Bicycle crunches", .bicycleCrunch),
            ("Shoulder presses", .shoulderPress), ("Bicep curls", .bicepsCurl),
            ("Calf raises", .calfRaise), ("Mountain climber", .mountainClimbers),
            ("Child's pose", .childPose), ("Chin-ups", .pullUp), ("Rower", .rowingMachine),
            ("Down dog", .downwardDog), ("Dumbbell biceps curls", .bicepsCurl)
        ]
        for (name, icon) in examples {
            XCTAssertEqual(ExerciseIcon.suggested(forExerciseName: name), icon, name)
        }
    }

    func testSuggestionsDoNotGuessFromPartialNamesEquipmentOrMuscles() {
        for name in ["", "   ", "pl", "wall", "s", "abs", "dumbbell", "arms", "quads",
                     "cardio", "running in place", "Plank and squat", "My custom exercise"] {
            XCTAssertNil(ExerciseIcon.suggested(forExerciseName: name), name)
        }
    }

    func testLibrarySearchSupportsAliasesPunctuationAndWhitespace() {
        XCTAssertEqual(ExerciseIcon.allCases.count, 60)
        XCTAssertEqual(ExerciseIcon.allCases.filter { $0.assetName != nil }.count, 48)
        XCTAssertTrue(ExerciseIcon.pullUp.matches("  pull-up  "))
        XCTAssertTrue(ExerciseIcon.pushUp.matches("PUSH UPS"))
        XCTAssertTrue(ExerciseIcon.childPose.matches("child's pose"))
        XCTAssertTrue(ExerciseIcon.bicepsCurl.matches("dumbbell"))
        XCTAssertTrue(ExerciseIcon.bicycleCrunch.matches("abs"))
        XCTAssertTrue(ExerciseIcon.downwardDog.matches("down dog"))
        XCTAssertTrue(ExerciseIcon.rowingMachine.matches("rower"))
        XCTAssertTrue(ExerciseIcon.squat.matches("  "))
        XCTAssertFalse(ExerciseIcon.wallSit.matches("dumbbell"))
        XCTAssertFalse(ExerciseIcon.pullUp.matches("NoSuchExercise"))
        XCTAssertTrue(ExerciseIcon.Group.allCases.allSatisfy { group in ExerciseIcon.allCases.contains { $0.group == group } })
    }
    func testExerciseIconsPersistInHistoryAndChallengeWorkouts() throws {
        for icon in ExerciseIcon.allCases where icon.assetName != nil {
            let record = WorkoutRecord(id: UUID(), routineID: UUID(), routineName: icon.title, icon: icon,
                startedAt: Date(), endedAt: Date(), activeSeconds: 10, skippedSteps: 0, outcome: .finished)
            let restored = try JSONDecoder().decode(WorkoutRecord.self, from: JSONEncoder().encode(record))
            XCTAssertEqual(restored.icon, icon)
            let definition = ChallengeDefinition(id: "test", revision: 1, name: "Daily exercise", exerciseName: icon.title,
                summary: "A little each day.", icon: icon.rawValue, daySeconds: [10, 20], badgeDays: [1, 2])
            let plan = try JSONDecoder().decode(ChallengeDefinition.self, from: JSONEncoder().encode(definition))
            XCTAssertTrue(plan.isValid)
            XCTAssertEqual(plan.selectedIcon, icon)
        }
    }
}
