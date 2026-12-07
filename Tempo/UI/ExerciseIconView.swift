import SwiftUI

struct ExerciseIconView: View {
    let icon: ExerciseIcon
    var size: CGFloat = 24

    var body: some View {
        ExerciseGlyph(symbol: icon.symbol, assetName: icon.assetName, size: size)
    }
}

struct StepIconView: View {
    let step: RoutineStep?
    var fallback = "checkmark"
    var size: CGFloat = 20

    var body: some View {
        ExerciseGlyph(symbol: step?.symbol ?? fallback,
                      assetName: step?.kind == .exercise ? step?.selectedIcon.assetName : nil, size: size)
    }
}
