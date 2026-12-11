import SwiftUI

/// Text with a halo in `haloColor` around the glyphs, so that dots behind it are knocked out
/// and never touch the letters.
struct HaloText: View {
    let text: String
    let font: Font
    var tracking: CGFloat = 0
    var color: Color = Theme.Color.ink
    var haloColor: Color = Theme.Color.background
    var halo: CGFloat = Theme.Size.textHalo

    private static let haloSteps = 16

    var body: some View {
        ZStack {
            ForEach(0..<Self.haloSteps, id: \.self) { i in
                let angle = Double(i) / Double(Self.haloSteps) * 2 * .pi
                label(haloColor).offset(x: cos(angle) * halo, y: sin(angle) * halo)
            }
            label(color)
        }
    }

    private func label(_ color: Color) -> some View {
        Text(text).font(font).tracking(tracking).foregroundStyle(color)
    }
}
