import SwiftUI

// Technical line drawing of an open MacBook Pro (proportions from reference photos): thin
// lines on the box background. Switched-off parts fill with a fine orange dot texture that
// grows in a diagonal wave. `MacBookMacro` animates it in the mode panels.

// MARK: - Scaling

/// Look of the "off" dots. Overridable for comparisons; the default comes from the theme.
struct DotStyle {
    var color: Color = Theme.Color.dotFill
    var sizeFactor: CGFloat = 1
}

private struct DotStyleKey: EnvironmentKey {
    static let defaultValue = DotStyle()
}

extension EnvironmentValues {
    var dotStyle: DotStyle {
        get { self[DotStyleKey.self] }
        set { self[DotStyleKey.self] = newValue }
    }
}

private struct DrawingWellColorKey: EnvironmentKey {
    static let defaultValue = Theme.Color.drawingWell
}

extension EnvironmentValues {
    /// Tone of the box behind the MacBook in the mode panels (the Mac's surfaces take it too).
    var drawingWellColor: Color {
        get { self[DrawingWellColorKey.self] }
        set { self[DrawingWellColorKey.self] = newValue }
    }
}

struct DeviceDrawingStyle {
    /// Compensates line widths and dot size when a drawing is scaled down,
    /// so strokes and dots keep the same visual size at any scale (set by `ScaledDevice`).
    var lineScale: CGFloat = 1
}

private struct DeviceDrawingStyleKey: EnvironmentKey {
    static let defaultValue = DeviceDrawingStyle()
}

extension EnvironmentValues {
    var deviceDrawingStyle: DeviceDrawingStyle {
        get { self[DeviceDrawingStyleKey.self] }
        set { self[DeviceDrawingStyleKey.self] = newValue }
    }
}

/// Shows a device drawing at a smaller scale while keeping its lines at full weight.
struct ScaledDevice<Content: View>: View {
    let scale: CGFloat
    let naturalSize: CGSize
    @ViewBuilder let content: Content

    var body: some View {
        content
            .transformEnvironment(\.deviceDrawingStyle) { $0.lineScale = 1 / scale }
            .scaleEffect(scale)
            .frame(width: naturalSize.width * scale, height: naturalSize.height * scale)
    }
}

// MARK: - Dot fill

/// Fine orange dot grid. Each dot grows from zero when the diagonal wave (top-left →
/// bottom-right) reaches it; `progress` 0…1 is animatable.
struct DotFill: View, Animatable {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    @Environment(\.deviceDrawingStyle) private var style
    @Environment(\.dotStyle) private var dotStyle
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let scale = style.lineScale
        let progress = self.progress
        let dotColor = dotStyle.color
        let sizeFactor = dotStyle.sizeFactor * (colorScheme == .dark ? Theme.Pattern.darkDotScale : 1)
        return Canvas { context, size in
            guard progress > 0, size.width > 0, size.height > 0 else { return }
            // Halftone like the icon's sphere: dots grow from small (top-left) to big (bottom-right).
            let baseStep = Theme.Pattern.dotSpacing, baseDot = Theme.Pattern.dotSize
            let step = baseStep * scale
            let maxDot = baseDot * scale * sizeFactor
            let growth = Theme.Pattern.dotGrowth
            let jitter = Theme.Pattern.dotJitter
            let columns = Int(size.width / step) + 1
            let rows = Int(size.height / step) + 1
            var dots = Path()

            for row in 0..<rows {
                for column in 0..<columns {
                    let x = (CGFloat(column) + 0.5) * step
                    let y = (CGFloat(row) + 0.5) * step
                    // Position along the diagonal (0 = top-left, 1 = bottom-right), plus jitter.
                    let along = Double((x / size.width + y / size.height) / 2)
                    let start = (along * (1 - jitter) + Self.noise(row, column) * jitter) * (1 - growth)
                    let t = min(max((progress - start) / growth, 0), 1)
                    guard t > 0 else { continue }
                    let eased = 1 - pow(1 - t, 3) // ease-out cubic
                    let sizeFactor = CGFloat(Theme.Pattern.dotMinFactor + (1 - Theme.Pattern.dotMinFactor) * along)
                    let d = maxDot * CGFloat(eased) * sizeFactor
                    dots.addEllipse(in: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d))
                }
            }
            context.fill(dots, with: .color(dotColor))
        }
    }

    /// Deterministic pseudo-random value in 0…1 for a grid cell.
    private static func noise(_ row: Int, _ column: Int) -> Double {
        let h = (row &* 73_856_093) ^ (column &* 19_349_663)
        return Double(abs(h) % 1000) / 1000
    }
}

// MARK: - MacBook (open, seen from the front and above)

/// Open MacBook Pro 14" seen from the front, proportions measured on a reference photo:
/// near-rectangular lid with notch and chin, shallow deck widening towards the viewer
/// (front ≈ 1.33 × back), keyboard to mid-depth between wide speaker grilles, trackpad
/// ≈ 43 % wide down to the front edge, thick front edge with a wide scoop.
/// Drawn with paths (not a 3D transform) so the proportions stay exact.
struct MacBookIllustration: View {
    /// Key widths in units; every row sums to 15. `nil` marks the arrow cluster (3 units).
    static let keyRows: [[CGFloat?]] = [
        [1.5] + Array(repeating: 1, count: 12) + [1.5],          // esc, F1–F12, Touch ID
        Array(repeating: 1, count: 13) + [2],                      // numbers, delete
        [1.5] + Array(repeating: 1, count: 12) + [1.5],            // tab … \
        [1.75] + Array(repeating: 1, count: 11) + [2.25],          // caps … return
        [2.25] + Array(repeating: 1, count: 10) + [2.75],          // shift … shift
        [1, 1, 1.25, 1.25, 5.25, 1.25, 1, nil],                    // fn ctrl opt cmd space cmd opt arrows
    ]

    var screenOff: Bool
    var keyboardOff: Bool
    var view: CGFloat = 0
    /// Colour of the Mac's surfaces: the colour of whatever it sits on, so the drawing reads
    /// as lines and never blends into the area around its box.
    var surface: Color = Theme.Color.background

    static var naturalSize: CGSize { Geometry.size(view: 0) }

    var body: some View {
        let g = Geometry(view: view)
        ZStack {
            // Lid and glass
            PathShape(path: g.lid).fill(surface)
            DotFill(progress: screenOff ? 1 : 0)
                .animation(Theme.Motion.screenFill, value: screenOff)
                .mask(PathShape(path: g.glass))
            Outline(path: g.lid, line: Theme.Stroke.drawing)
            Outline(path: g.glass, line: Theme.Stroke.drawingDetail)

            // Deck, front edge, scoop
            PathShape(path: g.deck).fill(surface)
            PathShape(path: g.frontFace).fill(surface)
            Outline(path: g.deck, line: Theme.Stroke.drawing)
            Outline(path: g.frontFace, line: Theme.Stroke.drawing)
            Outline(path: g.scoop, line: Theme.Stroke.drawingDetail)
            GrilleDots(path: g.grilles)

            // Keys and trackpad: one dot field seen through their shapes
            DotFill(progress: keyboardOff ? 1 : 0)
                .animation(Theme.Motion.keyboardFill, value: keyboardOff)
                .mask(PathShape(path: g.keys))
            Outline(path: g.keys, line: Theme.Stroke.drawingDetail)
        }
        .frame(width: Geometry.size(view: view).width, height: Geometry.size(view: view).height)
        .accessibilityHidden(true)
    }

    private struct PathShape: Shape {
        let path: Path
        func path(in rect: CGRect) -> Path { path }
    }

    private struct Outline: View {
        let path: Path
        let line: CGFloat
        @Environment(\.deviceDrawingStyle) private var style

        var body: some View {
            PathShape(path: path)
                .stroke(Theme.Color.deviceLine, style: StrokeStyle(lineWidth: line * style.lineScale, lineJoin: .round))
        }
    }

    private struct GrilleDots: View {
        let path: Path
        var body: some View { PathShape(path: path).fill(Theme.Color.deviceLineInactive) }
    }

    /// All measures in drawing units (reference photo ÷ 5).
    struct Geometry {
        /// Viewpoint: 0 = as in the reference photo, -1 = eye level (screen tall, deck a thin
        /// band), 1 = from above (deck deep, keys large, lid foreshortened).
        let view: CGFloat
        let lidTopWidth: CGFloat
        let lidBottomWidth: CGFloat = 276     // = deck back edge
        let lidHeight: CGFloat
        let deckDepth: CGFloat                // projected
        let frontWidth: CGFloat
        let frontFaceHeight: CGFloat
        var totalHeight: CGFloat { lidHeight + deckDepth + frontFaceHeight }
        var width: CGFloat { max(frontWidth, lidTopWidth) }

        init(view: CGFloat = 0) {
            self.view = view
            // Values measured at -1, 0, 1 and interpolated in between.
            func mix(_ low: CGFloat, _ mid: CGFloat, _ high: CGFloat) -> CGFloat {
                view < 0 ? mid + (low - mid) * -view : mid + (high - mid) * view
            }
            lidTopWidth = mix(272, 278, 312)
            lidHeight = mix(205, 190, 118)
            deckDepth = mix(30, 56, 150)
            frontWidth = mix(385, 367, 318)
            frontFaceHeight = mix(12, 11, 6)
        }

        static func size(view: CGFloat) -> CGSize {
            let g = Geometry(view: view)
            return CGSize(width: g.width, height: g.totalHeight)
        }

        private var cx: CGFloat { width / 2 }

        // Lid: almost a rectangle, rounded top corners; glass with thin bezels and a chin.
        var lid: Path {
            quad(top: 0, bottom: lidHeight, topWidth: lidTopWidth, bottomWidth: lidBottomWidth, topRadius: 8)
        }

        var glass: Path {
            let inset: CGFloat = 3.5, chin: CGFloat = 11 * lidHeight / 190
            let slope = (lidTopWidth - lidBottomWidth) / lidHeight
            let top = inset, bottom = lidHeight - chin
            var path = quad(top: top, bottom: bottom,
                            topWidth: lidTopWidth - slope * top - 2 * inset,
                            bottomWidth: lidTopWidth - slope * bottom - 2 * inset, topRadius: 5)
            // Camera notch cut out of the top of the glass.
            path = path.subtracting(Path(roundedRect: CGRect(x: cx - 16, y: top - 1, width: 32, height: 7),
                                         cornerRadius: 2.5))
            return path
        }

        // Deck: (u, v) on the keyboard surface → drawing point. u 0…1 left→right, v 0…1 back→front.
        func point(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
            let width = lidBottomWidth + (frontWidth - lidBottomWidth) * v
            return CGPoint(x: cx + (u - 0.5) * width, y: lidHeight + deckDepth * v)
        }

        var deck: Path { surfaceQuad(u0: 0, u1: 1, v0: 0, v1: 1) }

        var frontFace: Path {
            let top = lidHeight + deckDepth
            return quad(top: top, bottom: top + frontFaceHeight,
                        topWidth: frontWidth, bottomWidth: frontWidth - 4, bottomRadius: 8)
        }

        var scoop: Path {
            let top = lidHeight + deckDepth
            return Path(roundedRect: CGRect(x: cx - 32, y: top + 0.5, width: 64, height: 4),
                        cornerRadius: 2)
        }

        // Keyboard: between the speaker grilles, from just behind the hinge to mid-depth.
        private static let keyboardU: ClosedRange<CGFloat> = 0.065...0.935
        private static let keyboardV: ClosedRange<CGFloat> = 0.05...0.54
        private static let keyGapU: CGFloat = 0.0045
        private static let rowGapV: CGFloat = 0.02

        var keys: Path {
            var path = keyCaps
            path.addPath(trackpad)
            return path
        }

        var trackpad: Path {
            // Trackpad: ≈ 43 % wide, from below the keys down to the front edge.
            surfaceQuad(u0: 0.285, u1: 0.715, v0: 0.585, v1: 0.975)
        }

        var keyCaps: Path {
            var path = Path()
            let rows = MacBookIllustration.keyRows
            let rowHeight = (Self.keyboardV.upperBound - Self.keyboardV.lowerBound
                             - Self.rowGapV * CGFloat(rows.count - 1)) / CGFloat(rows.count)
            let width = Self.keyboardU.upperBound - Self.keyboardU.lowerBound
            for (r, row) in rows.enumerated() {
                let v0 = Self.keyboardV.lowerBound + CGFloat(r) * (rowHeight + Self.rowGapV)
                let v1 = v0 + rowHeight
                let slots = row.reduce(0) { $0 + ($1 == nil ? 3 : 1) }
                let unit = (width - Self.keyGapU * CGFloat(slots - 1)) / 15
                var u = Self.keyboardU.lowerBound
                for key in row {
                    if let w = key {
                        path.addPath(surfaceQuad(u0: u, u1: u + unit * w, v0: v0, v1: v1))
                        u += unit * w + Self.keyGapU
                    } else {
                        // Inverted-T arrows: left/right half height, up/down stacked.
                        let k = unit, mid = (v0 + v1) / 2
                        path.addPath(surfaceQuad(u0: u, u1: u + k, v0: mid + 0.002, v1: v1))
                        let u2 = u + k + Self.keyGapU
                        path.addPath(surfaceQuad(u0: u2, u1: u2 + k, v0: v0, v1: mid - 0.002))
                        path.addPath(surfaceQuad(u0: u2, u1: u2 + k, v0: mid + 0.002, v1: v1))
                        let u3 = u2 + k + Self.keyGapU
                        path.addPath(surfaceQuad(u0: u3, u1: u3 + k, v0: mid + 0.002, v1: v1))
                        u = u3 + k + Self.keyGapU
                    }
                }
            }
            return path
        }

        /// Speaker grilles: small dots in a narrow column either side of the keys.
        var grilles: Path {
            var path = Path()
            // Wide grilles either side of the keys, as fine perforation.
            for u in stride(from: 0.018, through: 0.052, by: 0.008) as StrideThrough<CGFloat> {
                for side in [u, 1 - u] {
                    var v: CGFloat = 0.07
                    while v <= 0.53 {
                        let p = point(side, v)
                        path.addEllipse(in: CGRect(x: p.x - 0.4, y: p.y - 0.4, width: 0.8, height: 0.8))
                        v += 0.06
                    }
                }
            }
            return path
        }

        private func surfaceQuad(u0: CGFloat, u1: CGFloat, v0: CGFloat, v1: CGFloat) -> Path {
            var path = Path()
            path.move(to: point(u0, v0))
            path.addLine(to: point(u1, v0))
            path.addLine(to: point(u1, v1))
            path.addLine(to: point(u0, v1))
            path.closeSubpath()
            return path
        }

        /// Horizontally centred trapezoid with optional rounded top or bottom corners.
        private func quad(top: CGFloat, bottom: CGFloat, topWidth: CGFloat, bottomWidth: CGFloat,
                          topRadius: CGFloat = 0, bottomRadius: CGFloat = 0) -> Path {
            let tl = CGPoint(x: cx - topWidth / 2, y: top), tr = CGPoint(x: cx + topWidth / 2, y: top)
            let br = CGPoint(x: cx + bottomWidth / 2, y: bottom), bl = CGPoint(x: cx - bottomWidth / 2, y: bottom)
            var path = Path()
            path.move(to: CGPoint(x: (tl.x + bl.x) / 2, y: (tl.y + bl.y) / 2)) // on the slanted side
            path.addArc(tangent1End: tl, tangent2End: tr, radius: topRadius)
            path.addArc(tangent1End: tr, tangent2End: br, radius: topRadius)
            path.addArc(tangent1End: br, tangent2End: bl, radius: bottomRadius)
            path.addArc(tangent1End: bl, tangent2End: tl, radius: bottomRadius)
            path.closeSubpath()
            return path
        }
    }
}

// MARK: - MacBook macro (selection zoom)

/// The MacBook of a mode panel. When the panel is selected the view moves in to a macro of
/// what gets switched off (a different spot per panel), and those parts fill with the orange
/// dots as the zoom lands; deselecting plays it backwards. With Reduce Motion only the dots
/// appear.
struct MacBookMacro: View {
    /// What the macro frames: where the view moves to (fractions of the drawing, 0…1), how
    /// far it zooms in, which viewpoint it moves to (see `Geometry.view`), and whether the
    /// screen switches off too.
    struct Subject {
        /// Part of the drawing (fractions, 0…1) the camera fits into the box, whole and with a
        /// margin of background around it; nil = the whole Mac at rest size.
        var region: CGRect? = nil
        /// Where the region sits in the box: the Mac's own edges stay inside with background
        /// around them, the crop falls on the opposite sides.
        var anchor: UnitPoint = .center
        /// Background kept between the anchored corner and the box edges (x, y).
        var margin = CGSize(width: Theme.Size.macroMargin, height: Theme.Size.macroMargin)
        var focus: UnitPoint? = nil
        var zoom: CGFloat = 1
        /// Instead of a zoom factor: zoom until the box's bottom edge (above the margin…)
        /// falls at this depth of the deck (0 = hinge, 1 = front), e.g. a gap between key rows.
        var cropAtDeck: CGFloat? = nil
        var view: CGFloat = 0
        let screen: Bool

        /// The upper part of the Mac, centred: the whole lid with background above it and five
        /// of the six rows of keys; the crop runs along the gap under the fifth row (zoom chosen
        /// so it lands there). A different portion from the keyboard macro, not a mirror of it.
        static let screenAndKeyboard = Subject(region: CGRect(x: 0, y: 0, width: 1, height: 1),
                                               anchor: .top, cropAtDeck: 0.465, view: 0.35, screen: true)
        /// Bottom-right corner kept inside: keys and the whole trackpad (2× keeps it whole); the
        /// crop runs through the lid (top) and the keyboard (left). Same slight rise of the view
        /// as the screen macro, for consistency.
        static let keyboard = Subject(region: CGRect(x: 0, y: 0, width: 1, height: 1),
                                      anchor: .bottomTrailing, zoom: 2.0, view: 0.35, screen: false)
    }

    let subject: Subject
    let isSelected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        MacroFrame(subject: subject, progress: isSelected ? 1 : 0, zooms: !reduceMotion)
            .animation(Theme.Motion.macro, value: isSelected)
    }

    private struct MacroFrame: View, Animatable {
        let subject: Subject
        var progress: CGFloat
        let zooms: Bool
        @Environment(\.drawingWellColor) private var wellColor

        var animatableData: CGFloat {
            get { progress }
            set { progress = newValue }
        }

        var body: some View {
            GeometryReader { geo in
                // The spring shapes the motion; a hair of overshoot lets the camera settle.
                let e = zooms ? progress : 0
                // The viewpoint moves with the zoom; the Mac keeps the same height meanwhile.
                let view = subject.view * e
                let size = MacBookIllustration.Geometry.size(view: view)
                let base = Theme.Size.macBookDrawingHeight / size.height
                let endScale = Self.endScale(subject, frame: geo.size)
                let scale = base + (endScale - base) * e
                // Where the camera ends; it moves there from the resting position.
                let endSize = MacBookIllustration.Geometry.size(view: subject.view)
                let endCenter = Self.endCenter(subject, frame: geo.size, size: endSize, scale: endScale)
                let start = Self.standing(frame: geo.size, size: size, scale: scale)
                let center = CGPoint(x: size.width * (start.x + (endCenter.x - start.x) * e),
                                     y: size.height * (start.y + (endCenter.y - start.y) * e))
                // Dots start while the camera is still moving, so zoom and switch-off read as one
                // gesture instead of two steps.
                let fill = zooms ? min(1, max(0, (progress - 0.2) / 0.7)) : progress
                // Dots are sized for the final zoom, so they stay fixed to the surface
                // (growing with it) instead of swimming while the view moves.
                let finalScale = zooms ? endScale : base
                ScaledDevice(scale: scale, naturalSize: size) {
                    ZStack {
                        MacBookIllustration(screenOff: false, keyboardOff: false, view: view,
                                            surface: wellColor)
                        OffDots(screen: subject.screen, progress: Double(fill),
                                dotScale: 1 / finalScale, view: view)
                    }
                }
                .offset(x: geo.size.width / 2 - center.x * scale, y: geo.size.height / 2 - center.y * scale)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .clipped()
            }
        }

        /// Resting position: the whole Mac centred in its frame, clear of the edges. Only
        /// zooming lets it run out of the frame.
        static func standing(frame: CGSize, size: CGSize, scale: CGFloat) -> UnitPoint {
            UnitPoint(x: 0.5, y: 0.5)
        }

        /// End of the camera move: standing again, or the focus pushed back so the zoomed
        /// drawing covers the frame (no empty band). Only the end point is clamped and the
        /// camera moves towards it, which keeps the motion smooth.
        /// Zoom at the end: a crop depth, a fixed factor, or (zoom 1) the region fitted into the box.
        static func endScale(_ subject: Subject, frame: CGSize) -> CGFloat {
            let g = MacBookIllustration.Geometry(view: subject.view)
            let size = MacBookIllustration.Geometry.size(view: subject.view)
            if let v = subject.cropAtDeck {
                // Anchored at the top: the box shows from the top margin down to this depth.
                return (frame.height - subject.margin.height) / (g.lidHeight + g.deckDepth * v)
            }
            let base = Theme.Size.macBookDrawingHeight / size.height
            guard let region = subject.region, subject.zoom == 1 else { return base * subject.zoom }
            let margin = Theme.Size.macroMargin
            return min((frame.width - 2 * margin) / (region.width * size.width),
                       (frame.height - 2 * margin) / (region.height * size.height))
        }

        static func endCenter(_ subject: Subject, frame: CGSize, size: CGSize, scale: CGFloat) -> UnitPoint {
            if let region = subject.region {
                // The anchor point of the region lands on the matching point of the box, inset
                // by the margin; the rest of the view follows from there.
                let m = subject.margin
                let a = subject.anchor
                let refX = (region.minX + a.x * region.width) * size.width
                let refY = (region.minY + a.y * region.height) * size.height
                let boxX = m.width + a.x * (frame.width - 2 * m.width)
                let boxY = m.height + a.y * (frame.height - 2 * m.height)
                return UnitPoint(x: (refX + (frame.width / 2 - boxX) / scale) / size.width,
                                 y: (refY + (frame.height / 2 - boxY) / scale) / size.height)
            }
            guard let focus = subject.focus else { return standing(frame: frame, size: size, scale: scale) }
            let offset = MacBookMacro.clampedOffset(
                frame: frame,
                content: CGSize(width: size.width * scale, height: size.height * scale),
                ideal: CGSize(width: frame.width / 2 - focus.x * size.width * scale,
                              height: frame.height / 2 - focus.y * size.height * scale))
            return UnitPoint(x: (frame.width / 2 - offset.width) / scale / size.width,
                             y: (frame.height / 2 - offset.height) / scale / size.height)
        }
    }

    #if DEBUG
    /// One frame of the selection animation, for snapshot filmstrips.
    static func frame(_ subject: Subject, progress: CGFloat) -> some View {
        MacroFrame(subject: subject, progress: progress, zooms: true)
    }
    #endif

    /// Keeps the zoomed drawing covering the frame where it is larger than it: no empty band
    /// appears below the front edge or beside the Mac while zoomed in.
    fileprivate static func clampedOffset(frame: CGSize, content: CGSize, ideal: CGSize) -> CGSize {
        func clamp(_ value: CGFloat, _ frameLength: CGFloat, _ contentLength: CGFloat) -> CGFloat {
            guard contentLength > frameLength else { return value }
            return min(0, max(frameLength - contentLength, value))
        }
        return CGSize(width: clamp(ideal.width, frame.width, content.width),
                      height: clamp(ideal.height, frame.height, content.height))
    }

    /// Switched-off parts filled with the orange dots (diagonal wave); key outlines redrawn on
    /// top so keys stay readable.
    private struct OffDots: View {
        let screen: Bool
        let progress: Double
        let dotScale: CGFloat
        let view: CGFloat
        @Environment(\.deviceDrawingStyle) private var style

        var body: some View {
            let g = MacBookIllustration.Geometry(view: view)
            ZStack {
                Group {
                    if screen {
                        DotFill(progress: progress).mask(PathShape(path: g.glass))
                    }
                    DotFill(progress: progress).mask(PathShape(path: g.keys))
                }
                .environment(\.deviceDrawingStyle, DeviceDrawingStyle(lineScale: dotScale))
                PathShape(path: g.keys)
                    .stroke(Theme.Color.deviceLine, lineWidth: Theme.Stroke.drawingDetail * style.lineScale)
            }
            .frame(width: g.width, height: g.totalHeight)
        }
    }

    private struct PathShape: Shape {
        let path: Path
        func path(in rect: CGRect) -> Path { path }
    }
}
