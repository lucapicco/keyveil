import SwiftUI

/// Halftone sphere: a minimal sphere drawn only with orange dots — bigger dots in the shadow,
/// smaller toward the light at top-left. `fill` (0…1, animatable) shows how many dots are
/// present: they appear/disappear in a diagonal wave, as in the device drawings.
struct CleaningIcon: View, Animatable {
    var size: CGFloat = Theme.Size.headerIcon
    var fill: Double = 1
    /// Dot colour: the accent in the app; white on the orange app-icon variant.
    var color: Color = Theme.Color.accent
    /// Distance between dots on the 40×40 grid. Larger = fewer, bigger dots (small app-icon sizes).
    var gridStep: CGFloat = 2.3
    /// Size of the dots in full light, relative to the shadow ones. Higher keeps the round
    /// outline readable when there are few dots.
    var lightDot: Double = 0.3

    var animatableData: Double {
        get { fill }
        set { fill = newValue }
    }

    var body: some View {
        let fill = self.fill
        let color = self.color
        let gridStep = self.gridStep
        let lightDot = self.lightDot
        return Canvas { context, size in
            guard fill > 0 else { return }
            let s = size.width / Theme.Size.headerIcon // 40×40 design grid
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = 14.2 * s
            let step = gridStep * s
            let maxDot = 1.9 / 2.3 * gridStep * s
            let growth = Theme.Pattern.dotGrowth
            let jitter = Theme.Pattern.dotJitter
            // Light from the top-left, slightly in front.
            let light = (x: -0.5, y: -0.6, z: 0.62)

            var dots = Path()
            // Grid centred on the sphere, so its edge is symmetric.
            let count = Int(radius / step) + 1
            for row in -count...count {
                for column in -count...count {
                    let x = center.x + CGFloat(column) * step
                    let y = center.y + CGFloat(row) * step
                    let nx = Double((x - center.x) / radius)
                    let ny = Double((y - center.y) / radius)
                    let r2 = nx * nx + ny * ny
                    guard r2 <= 1 else { continue }
                    let nz = (1 - r2).squareRoot()
                    let lambert = max(0, nx * light.x + ny * light.y + nz * light.z)
                    let shade = lightDot + (1 - lightDot) * (1 - lambert) // shadow → bigger dots

                    // Diagonal wave (top-left first), with a little per-dot jitter.
                    let along = ((nx + 1) / 2 + (ny + 1) / 2) / 2
                    let start = (along * (1 - jitter) + Self.noise(row, column) * jitter) * (1 - growth)
                    let t = min(max((fill - start) / growth, 0), 1)
                    guard t > 0 else { continue }
                    let eased = 1 - pow(1 - t, 3)

                    let d = maxDot * CGFloat(shade * eased)
                    dots.addEllipse(in: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d))
                }
            }
            context.fill(dots, with: .color(color))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private static func noise(_ row: Int, _ column: Int) -> Double {
        let h = (row &* 73_856_093) ^ (column &* 19_349_663)
        return Double(abs(h) % 1000) / 1000
    }
}
