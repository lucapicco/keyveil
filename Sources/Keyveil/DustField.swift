import SwiftUI

/// Orange "dust" around a round clear zone at the centre (where the text lives), with a
/// symmetric circular front driven by `progress` (0…1, animatable):
/// - `.vanish`: dust outside the front → disappears from the centre outward to black
///   (countdown: the screen goes dark before switching off);
/// - `.fill`: dust inside the front → spreads from the centre outward to full
///   (reactivation: the screen fills back up as it comes alive).
struct DustField: View, Animatable {
    enum Mode { case vanish, fill }

    var progress: Double
    var mode: Mode
    var minClearRadius: CGFloat
    var spacing: CGFloat
    var dot: CGFloat

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let progress = self.progress, mode = self.mode
        let minClear = self.minClearRadius, step = self.spacing, dotSize = self.dot
        return Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let edge = Theme.Size.dustEdge
            let maxR = hypot(size.width, size.height) / 2 + edge
            let front = minClear + CGFloat(progress) * (maxR - minClear)
            var dots = Path()
            var y = step / 2
            var row = 0
            while y < size.height {
                // Staggered rows: a softer, less mechanical texture.
                var x = step / 2 + (row % 2 == 0 ? 0 : step / 2)
                while x < size.width {
                    let dist = hypot(x - c.x, y - c.y)
                    // Always a soft round clear zone at the centre.
                    let outsideClear = min(max((dist - minClear) / edge, 0), 1)
                    let present: CGFloat
                    switch mode {
                    case .vanish: present = min(max((dist - front) / edge, 0), 1)
                    case .fill: present = min(max((front - dist) / edge, 0), 1)
                    }
                    let d = dotSize * outsideClear * present
                    if d > 0.3 {
                        dots.addEllipse(in: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d))
                    }
                    x += step
                }
                y += step; row += 1
            }
            context.fill(dots, with: .color(Theme.Color.accent))
        }
        .accessibilityHidden(true)
    }
}
