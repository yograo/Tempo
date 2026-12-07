import ActivityKit
import Foundation

struct TempoActivityAttributes: ActivityAttributes, Sendable {
    struct ContentState: Codable, Hashable, Sendable {
        var endDate: Date
        var remainingSeconds: Int
        var isPaused: Bool
        var isComplete: Bool
    }
    var workoutID: String
    var routineName: String
    var symbol: String
    // Optional so Live Activities created by the previous build still decode.
    var iconAssetName: String? = nil
}
