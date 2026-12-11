#if DEBUG
import AppKit
import SwiftUI

/// Debug-only: draws the app icon (the in-app halftone sphere on a light glass tile) and
/// writes the PNG set that `scripts/make-icon.sh` turns into Resources/AppIcon.icns.
/// Geometry follows the macOS icon grid: 1024 canvas, 824 tile, continuous corners.
struct AppIconArt: View {
    /// Final size in pixels: drives the dot density.
    let side: CGFloat

    private enum Spec {
        static let canvas: CGFloat = 1024
        static let tile: CGFloat = 824
        static let corner: CGFloat = 185
        static let sphere: CGFloat = 640          // CleaningIcon frame; the sphere is ~71 % of it
        static let tileTop: UInt32 = 0xFCFCFA     // app background, lifted toward the light
        static let tileBottom: UInt32 = 0xE4E4E0
    }

    /// Fewer, bigger dots at small sizes, where the full grid blurs into a smudge.
    private var gridStep: CGFloat {
        switch side {
        case ...32: return 4.0
        case ...64: return 3.2
        default: return 2.3
        }
    }

    private var lightDot: Double { side <= 64 ? 0.55 : 0.3 }

    private var k: CGFloat { side / Spec.canvas }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Spec.corner * k, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [rgb(Spec.tileTop), rgb(Spec.tileBottom)],
                                      startPoint: .top, endPoint: .bottom))
            // Soft sheen from the top, as light through glass.
            shape.fill(LinearGradient(colors: [.white.opacity(0.45), .clear],
                                      startPoint: .top, endPoint: .center))
            CleaningIcon(size: Spec.sphere * k, color: Theme.Color.accent, gridStep: gridStep, lightDot: lightDot)
            // Specular rim: bright top-left, fainter bottom-right.
            shape.strokeBorder(
                LinearGradient(stops: [
                    .init(color: .white, location: 0),
                    .init(color: .white.opacity(0), location: 0.45),
                    .init(color: .white.opacity(0.6), location: 1),
                ], startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 8 * k)
            // Inner bevel: a blurred light edge, thicker at the top, gives the glass thickness.
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.8), .white.opacity(0)],
                                              startPoint: .top, endPoint: .bottom),
                               lineWidth: 22 * k)
                .blur(radius: 10 * k)
                .clipShape(shape)
            shape.strokeBorder(Color.black.opacity(0.08), lineWidth: max(1.5 * k, 0.5))
        }
        .frame(width: Spec.tile * k, height: Spec.tile * k)
        .compositingGroup()
        .shadow(color: .black.opacity(0.25), radius: 16 * k, y: 10 * k)
        .frame(width: side, height: side)
    }

    /// Writes the iconset PNGs (names expected by `iconutil`).
    @MainActor
    static func writeIconset(to dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let pixels = points * scale
                let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
                NSAppearance.current = NSAppearance(named: .aqua)
                let renderer = ImageRenderer(content: AppIconArt(side: CGFloat(pixels)))
                renderer.scale = 1
                guard let image = renderer.cgImage else { continue }
                let rep = NSBitmapImageRep(cgImage: image)
                try? rep.representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: "\(dir)/\(name)"))
            }
        }
    }
}

/// Small sizes next to the large one, on light and dark backgrounds, for review.
struct AppIconPreviewBoard: View {
    var body: some View {
        VStack(spacing: 0) {
            row(rgb(0xD9DCE1))
            row(rgb(0x1D1E21))
        }
    }

    private func row(_ background: Color) -> some View {
        HStack(alignment: .bottom, spacing: 24) {
            AppIconArt(side: 256)
            AppIconArt(side: 128)
            // Small pixel sizes enlarged 3× to judge the simplified dots.
            AppIconArt(side: 64).scaleEffect(3).frame(width: 192, height: 192)
            AppIconArt(side: 32).scaleEffect(3).frame(width: 96, height: 96)
            AppIconArt(side: 16).scaleEffect(3).frame(width: 48, height: 48)
        }
        .padding(32)
        .background(background)
    }
}

private func rgb(_ hex: UInt32) -> Color {
    Color(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
          blue: Double(hex & 0xFF) / 255)
}
#endif
