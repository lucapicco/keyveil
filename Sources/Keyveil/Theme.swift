import AppKit
import SwiftUI

/// Single source of truth for visual tokens.
/// Direction: technical spec sheet — flat neutral background, ink line drawings, monospaced
/// data, sentence-case copy, a single orange accent used for graphics only (never for text).
/// Light and dark variants follow the system appearance.
enum Theme {
    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
        static let xxxl: CGFloat = 48
    }

    /// One rule for every corner, after macOS:
    /// - nested shape → concentric: outer radius minus the gap between the edges;
    /// - container → grows with its height (35 %), capped at 28, so low boxes don't become pills;
    /// - standalone control (primary button) → capsule, half its height.
    enum Radius {
        static let containerMax: CGFloat = 28
        static let containerRatio: CGFloat = 0.35
        static let minimum: CGFloat = 2

        static func container(height: CGFloat) -> CGFloat {
            min(containerMax, (height * containerRatio).rounded())
        }
        static func concentric(outer: CGFloat, gap: CGFloat) -> CGFloat {
            max(outer - gap, minimum)
        }
        static func control(height: CGFloat) -> CGFloat { height / 2 }

        static let panel = containerMax                                          // tall cards → 28
        static let well = concentric(outer: panel, gap: Size.panelPadding)       // 28 − 20 = 8
        static let exitBox = container(height: Size.exitBoxHeight)               // 66 × 0.35 ≈ 23
        /// The key picker is a control: capsule (its thumb, 2 pt inside, is a capsule too).
        static let picker = control(height: Size.pickerHeight + 2 * Size.pickerInset) // 34 / 2 = 17
        static let button = control(height: Size.compactCtaHeight)               // 44 / 2 = 22
        static let hud = panel
        static let badge = container(height: Size.badgeHeight)                   // 80 × 0.35 = 28
        static let keycap: CGFloat = 6
        static let keycapLarge: CGFloat = 10
        static let keycapMedium: CGFloat = 8
    }

    enum Stroke {
        static let hairline: CGFloat = 1
        static let selected: CGFloat = 1.5
        static let drawing: CGFloat = 0.75
        static let drawingDetail: CGFloat = 0.5
    }

    enum Pattern {
        /// Orange dot grid that fills switched-off parts.
        /// Visual size on screen (compensated for drawing scale). Halftone: the dot size grows
        /// along the diagonal, from `dotMinFactor` × `dotSize` (top-left) to `dotSize` (bottom-right).
        static let dotSpacing: CGFloat = 3.2
        static let dotSize: CGFloat = 2.6
        static let dotMinFactor: Double = 0.25
        /// Fraction of the fill animation each single dot takes to grow (the rest is the wave).
        static let dotGrowth: Double = 0.35
        /// Random offset added to each dot's start, so the wave looks organic.
        static let dotJitter: Double = 0.15
        /// Dark mode: dots at 85 % of their size, with the softer colour above (less glare).
        static let darkDotScale: CGFloat = 0.85
    }

    enum Size {
        static let selectionMark: CGFloat = 16   // round mark: one mode out of two
        // Cleaning overlay
        // Keyboard-only badge under the menu bar (screen stays usable).
        static let badgeHeight: CGFloat = 80             // larger than first drawn (64 × 400): easier to read at a glance
        static let badgeWidth: CGFloat = 480
        static let badgePaddingH: CGFloat = 20
        static let badgeSphere: CGFloat = 40
        static let badgeTopGap: CGFloat = 12
        static let badgeWindowWidth: CGFloat = 600       // room for the capsule + its shadow
        static let badgeShadowRoom: CGFloat = 28
        static let hudWidth: CGFloat = 420
        static let hudHeight: CGFloat = 340
        static let panelShadowRadius: CGFloat = 40
        static let panelShadowY: CGFloat = 16
        /// Word space before the orange number in the Didot headlines.
        static let headlineWordGap: CGFloat = 14
        static let headlineWordGapSmall: CGFloat = 8
        // Dust (countdown and reactivation): spacing, dot size, soft edge, clear zone at the centre
        static let dustSpacing: CGFloat = 14
        static let dustDot: CGFloat = 3.4
        static let dustSpacingSmall: CGFloat = 9
        static let dustDotSmall: CGFloat = 2.4
        static let dustEdge: CGFloat = 40
        static let dustClearCountdown: CGFloat = 230
        static let dustClearHold: CGFloat = 200
        static let dustClearSmall: CGFloat = 105

        // Header
        static let headerIcon: CGFloat = 40
        static let titleSize: CGFloat = 24
        /// Sphere on the right of the header.
        static let headerSphere: CGFloat = 64
        static let textHalo: CGFloat = 2               // knock-out around haloed text

        // Exit combination
        static let keycap: CGFloat = 26
        static let keycapLarge: CGFloat = 56
        static let keycapMedium: CGFloat = 34         // exit box in the window and keyboard-only badge
        static let pickerSegment: CGFloat = 38
        static let pickerHeight: CGFloat = 30           // + 2 × inset = 34, as tall as the keycaps beside it
        static let pickerInset: CGFloat = 2

        // Compact layouts
        static let compactColumnsWidth: CGFloat = 620
        // Window layout: compact module, but with room to breathe.
        static let windowPadding: CGFloat = 32
        /// Top margin, under the hidden title bar: smaller than the others, so the title sits
        /// close to the window buttons instead of being pushed down.
        static let windowPaddingTop: CGFloat = 16
        static let sectionGap: CGFloat = 28
        static let headerExtraGap: CGFloat = 8    // header → devices: 28 + 8 = 36
        static let panelGap: CGFloat = 16
        static let panelPadding: CGFloat = 20   // one inset for title, mark and drawing box
        static let panelTitleGap: CGFloat = 20     // panel name → drawing area
        static let exitBoxPaddingH: CGFloat = 20   // = panelPadding: texts line up across boxes
        static let exitBoxPaddingV: CGFloat = 16
        /// One row (keycap height) plus the vertical padding.
        static var exitBoxHeight: CGFloat { keycapMedium + 2 * exitBoxPaddingV }
        static let compactCtaHeight: CGFloat = 44
        static let columnsDrawingHeight: CGFloat = 132   // drawing area in the mode panels
        /// MacBook height inside the area: smaller than the area, so the drawing has air around it.
        static let macBookDrawingHeight: CGFloat = 100
        /// Background left around the subject when a mode panel zooms in.
        static let macroMargin: CGFloat = 12
    }

    enum Color {
        // Adaptive: follows the system light/dark appearance.
        static let background = adaptive(light: 0xF2F2F0, dark: 0x161616)
        static let ink = adaptive(light: 0x111111, dark: 0xEDEDEA)
        static let inkSecondary = adaptive(light: 0x6B6B6B, dark: 0x9A9A96)   // ~5:1 / ~6.5:1 on background
        static let hairline = adaptive(light: 0xD0D0CC, dark: 0x343432)
        /// Box behind the MacBook drawings in the mode panels: a step off the window background.
        static let drawingWell = adaptive(light: 0xE8E8E5, dark: 0x1F1F1E)
        static let accent = adaptive(light: 0xFF4F00, dark: 0xFF5A14)         // graphics only, never text
        /// Softer version of the accent for secondary selections (exit keys picker): the same
        /// orange, only translucent, so the hue matches exactly; ink text stays readable on it.
        /// More opaque in dark mode, where translucency over the dark background drifts to brown.
        /// "Off" dots in the drawings: the accent; in dark mode at 70 %, because full orange on
        /// the dark background glared (dot size is reduced too, see `Pattern.darkDotScale`).
        static let dotFill = SwiftUI.Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return isDark ? NSColor(hex: 0xFF5A14).withAlphaComponent(0.7) : NSColor(hex: 0xFF4F00)
        })
        static let accentSoft = SwiftUI.Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(hex: isDark ? 0xFF5A14 : 0xFF4F00).withAlphaComponent(isDark ? 0.60 : 0.45)   // dark: 60 % — 70 % (as the off dots) drew too much attention in a secondary box, 50 % turned brown
        })
        static let onAccent = SwiftUI.Color.white
        static let onInk = adaptive(light: 0xFFFFFF, dark: 0x111111)          // text on the ink-filled CTA
        static let disabledFill = adaptive(light: 0xC8C8C4, dark: 0x3A3A38)
        static let onDisabled = adaptive(light: 0xFFFFFF, dark: 0x7A7A76)
        static let warning = adaptive(light: 0xBF3800, dark: 0xFF8A50)        // AA as text

        // Drawings — technical line style: thin soft lines on the background; switched-off
        // parts fill with orange dots.
        static let deviceLine = adaptive(light: 0x3C3C3A, dark: 0xBDBDB8)
        static let deviceLineInactive = adaptive(light: 0x9A9A96, dark: 0x6C6C6A)

        // Keyboard-only overlay: dims the screen behind the raised panel.
        static let scrim = SwiftUI.Color.black.opacity(0.45)
        static let panelShadow = SwiftUI.Color.black.opacity(0.35)

        // Cleaning overlay: pure black so the mini-LED zones switch off.
        static let overlayBackground = SwiftUI.Color.black

        private static func adaptive(light: UInt32, dark: UInt32) -> SwiftUI.Color {
            SwiftUI.Color(nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                return NSColor(hex: isDark ? dark : light)
            })
        }
    }

    /// Hierarchy: title → panel title → body/labels → data (monospaced).
    enum Font {
        /// Main question in the header: the real title of the window.
        static let question = SwiftUI.Font.custom("Didot", size: 32) // bundled with macOS
        static let title = SwiftUI.Font.system(size: Size.titleSize, weight: .semibold)
        static let compactPanelTitle = SwiftUI.Font.system(size: 16, weight: .semibold)
        static let exitBoxTitle = SwiftUI.Font.system(size: 15)   // secondary box: same size as the cards' titles, regular weight
        static let keycap = SwiftUI.Font.system(size: 12, weight: .medium)
        static let keycapSide = SwiftUI.Font.system(size: 8, weight: .medium)
        static let keycapLarge = SwiftUI.Font.system(size: 24, weight: .medium)
        static let keycapLargeSide = SwiftUI.Font.system(size: 11, weight: .medium)
        static let keycapMedium = SwiftUI.Font.system(size: 15, weight: .medium)
        static let keycapMediumSide = SwiftUI.Font.system(size: 9, weight: .medium)
        static let label = SwiftUI.Font.system(size: 12)
        static let labelEmphasis = SwiftUI.Font.system(size: 12, weight: .medium)
        static let badgeHeadline = SwiftUI.Font.custom("Didot", size: 24)   // keyboard-only badge
        static let data = SwiftUI.Font.system(size: 12, weight: .regular, design: .monospaced)
        static let dataEmphasis = SwiftUI.Font.system(size: 12, weight: .semibold, design: .monospaced)
        static let pickerSymbol = SwiftUI.Font.system(size: 15, weight: .semibold)   // ⌘ ⌥ ⇧ in the exit-key picker
        static let cta = SwiftUI.Font.system(size: 15, weight: .medium)
        /// Cleaning screens: the same scale on countdown and reactivation.
        /// Didot headline (like the app title) + regular secondary line.
        static let overlayHeadline = SwiftUI.Font.custom("Didot", size: 56)
        static let overlayHeadlineSmall = SwiftUI.Font.custom("Didot", size: 32)
        static let overlaySecondary = SwiftUI.Font.system(size: 20)
        static let overlaySecondarySmall = SwiftUI.Font.system(size: 14)
        static let overlayTitle = SwiftUI.Font.system(size: 17, weight: .medium)
    }

    enum Opacity {
        /// Drawing of a card that can't be chosen right now (no built-in display).
        static let unavailable: Double = 0.35
    }

    enum Motion {
        static let toggle = Animation.easeInOut(duration: 0.22)
        static let checkmark = Animation.spring(response: 0.28, dampingFraction: 0.6)
        /// Screen: dots spread across the glass in a diagonal wave from the top-left.
        static let screenFill = Animation.easeInOut(duration: 0.8)
        /// Keyboard: one continuous dot field crosses keys and trackpad in a diagonal wave.
        static let keyboardFill = Animation.easeInOut(duration: 0.9)
        /// Mode panel selected: the MacBook zooms into a macro. A soft spring (no bounce you can
        /// see, just a settle) reads as a camera move rather than a step-by-step demonstration.
        static let macro = Animation.spring(response: 0.75, dampingFraction: 0.86)
    }

    enum Timing {
        static let countdownSeconds = 3
        static let exitHoldSeconds: Double = 3
    }
}

private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
