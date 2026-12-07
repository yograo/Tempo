import SwiftUI

/// One renderer for app and Live Activity. Assets are bundled in both targets.
struct ExerciseGlyph: View {
    let symbol: String
    var assetName: String? = nil
    var size: CGFloat = 24

    var body: some View {
        if let assetName, let image = UIImage(named: assetName) {
            // Like the activity symbols, horizontal poses need more width than
            // upright figures at the same point size. Artwork has optical bounds.
            let aspect = image.size.width / max(1, image.size.height)
            Image(uiImage: image).renderingMode(.template).resizable().scaledToFit()
                .frame(width: size * min(1.5, max(1, aspect)), height: size)
        } else {
            Image(systemName: symbol).font(.system(size: size))
                .frame(width: size, height: size)
        }
    }
}
