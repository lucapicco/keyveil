import AppKit
import SwiftUI

/// Window shown during a session, above everything else:
/// - full screen pure black when the screen is turned off (black lets the mini-LED zones
///   switch off), always in the app's dark palette;
/// - when only the keyboard is off: during the countdown, a dimmed scrim with a raised panel at
///   the centre; once locked, only a small badge under the menu bar, so the screen stays usable
///   (e.g. to keep watching a video).
final class CleaningOverlay {
    private var window: NSWindow?

    func show(on screen: NSScreen?, fullScreen: Bool, session: CleaningSession) {
        guard window == nil, let screen else { return }

        // Always the whole screen: black when the screen is off, a scrim behind the panel otherwise.
        let frame = screen.frame

        let window = OverlayWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.isOpaque = fullScreen
        window.backgroundColor = fullScreen ? .black : .clear
        window.hasShadow = false
        // Full screen is always dark, so adaptive colours resolve to the dark palette.
        window.appearance = fullScreen ? NSAppearance(named: .darkAqua) : nil
        let hosting = NSHostingView(rootView: OverlayView(session: session, fullScreen: fullScreen))
        // The window decides its size, not the content: otherwise, while the content is still
        // empty (window shown just before the countdown starts), NSHostingView shrinks the
        // window to nothing in the bottom-left corner.
        hosting.sizingOptions = []
        hosting.frame = NSRect(origin: .zero, size: frame.size)
        hosting.autoresizingMask = [.width, .height]
        window.contentView = hosting
        window.setFrame(frame, display: true)
        window.makeKeyAndOrderFront(nil)
        self.window = window
    }

    /// Keyboard-only session, now locked: shrink to the badge under the menu bar. The rest of
    /// the screen is left alone and the pointer passes through.
    func showBadge() {
        guard let window, let screen = window.screen else { return }
        let size = CGSize(width: Theme.Size.badgeWindowWidth, height: Theme.Size.badgeHeight + 2 * Theme.Size.badgeShadowRoom)
        let visible = screen.visibleFrame
        let frame = NSRect(x: visible.midX - size.width / 2,
                           y: visible.maxY - Theme.Size.badgeTopGap - size.height + Theme.Size.badgeShadowRoom,
                           width: size.width, height: size.height)
        window.ignoresMouseEvents = true
        window.setFrame(frame, display: true)
    }

    func owns(_ window: NSWindow) -> Bool { window === self.window }

    func hide() {
        window?.orderOut(nil)
        window = nil
    }
}

private final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

// MARK: - State → content

/// What the overlay shows. Kept separate from the session so it can be previewed.
enum OverlayState: Equatable {
    case countdown(remaining: Int, fill: Double)   // fill 1 → 0 over the countdown
    case active                                    // waiting, exit hint only
    case reactivating(progress: Double)            // exit combo held, fill 0 → 1

    /// Which screen is shown, ignoring progress values: drives the enter/exit transitions.
    var kind: Int {
        switch self {
        case .countdown: return 0
        case .active: return 1
        case .reactivating: return 2
        }
    }
}

private struct OverlayView: View {
    @ObservedObject var session: CleaningSession
    let fullScreen: Bool

    var body: some View {
        ZStack {
            // Always fills the window, even before the first state (no empty, zero-size content).
            // Locked keyboard-only session: nothing behind the badge, the screen stays visible.
            (fullScreen ? Theme.Color.overlayBackground : (showsBadge ? Color.clear : Theme.Color.scrim))
                .ignoresSafeArea()
            // TimelineView keeps the countdown sphere emptying continuously, not in 1 s steps.
            TimelineView(.animation(paused: !isCountingDown)) { timeline in
                if let state = state(at: timeline.date), showsBadge {
                    LockBadge(state: state, combo: session.exitCombo)
                } else if let state = state(at: timeline.date) {
                    OverlayContent(
                        state: state,
                        fullScreen: fullScreen,
                        combo: session.exitCombo,
                        message: countdownMessage
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The window covers the whole screen: centre on the real screen, not inside the safe
        // area left by the menu bar and the camera notch (which pushed the panel down).
        .ignoresSafeArea()
    }

    /// Keyboard only: the small badge, from the countdown to the end of the session.
    private var showsBadge: Bool { !fullScreen }

    private var isCountingDown: Bool {
        if case .countdown = session.phase { return true }
        return false
    }

    private func state(at date: Date) -> OverlayState? {
        switch session.phase {
        case .countdown(let remaining):
            let total = Double(Theme.Timing.countdownSeconds)
            let elapsed = session.countdownStartedAt.map { date.timeIntervalSince($0) } ?? 0
            return .countdown(remaining: remaining, fill: max(0, 1 - elapsed / total))
        case .active:
            return session.exitProgress > 0 ? .reactivating(progress: session.exitProgress) : .active
        case .idle:
            return nil
        }
    }

    private var countdownMessage: String {
        session.screenOff
            ? String(localized: "Stacca le mani: lo schermo diventa nero e tastiera e trackpad si bloccano.")
            : String(localized: "Stacca le mani: tastiera e trackpad stanno per bloccarsi.")
    }
}

/// Pure view of one overlay state, in the app's language: halftone sphere, orange accent,
/// drawn keycaps, sentence-case copy.
struct OverlayContent: View {
    let state: OverlayState
    let fullScreen: Bool
    let combo: ExitCombo
    var message = ""

    private func secondsLeft(_ progress: Double) -> Int {
        max(1, Int((Double(Theme.Timing.exitHoldSeconds) * (1 - progress)).rounded(.up)))
    }

    /// Behind text, the halo must match what is actually under it.
    private var surface: Color { fullScreen ? Theme.Color.overlayBackground : Theme.Color.background }

    var body: some View {
        ZStack {
            if fullScreen {
                Theme.Color.overlayBackground.ignoresSafeArea()
                dust.ignoresSafeArea()
                body(for: state)
            } else {
                // Raised panel over the scrim; the dust stays inside the panel.
                ZStack {
                    dust
                    body(for: state)
                }
                .frame(width: Theme.Size.hudWidth, height: Theme.Size.hudHeight)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.hud))
                .background(
                    RoundedRectangle(cornerRadius: Theme.Radius.hud)
                        .fill(Theme.Color.background)
                        .shadow(color: Theme.Color.panelShadow, radius: Theme.Size.panelShadowRadius, y: Theme.Size.panelShadowY)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.hud)
                        .strokeBorder(Theme.Color.hairline, lineWidth: Theme.Stroke.hairline)
                )
            }
        }
        .foregroundStyle(Theme.Color.ink)
    }

    private func body(for state: OverlayState) -> some View {
        content
            .multilineTextAlignment(.center)
            .padding(Theme.Spacing.xxl)
            .animation(Theme.Motion.checkmark, value: state.kind)
    }

    /// Dust around a round clear zone, with a symmetric front: during the countdown it vanishes
    /// from the centre to the edges (toward black); while reactivating it fills from the keys
    /// to the edges (back to full).
    @ViewBuilder
    private var dust: some View {
        switch state {
        case .countdown(_, let fill):
            dustField(progress: 1 - fill, mode: .vanish,
                      clearRadius: fullScreen ? Theme.Size.dustClearCountdown : Theme.Size.dustClearSmall)
        case .reactivating(let progress):
            dustField(progress: progress, mode: .fill,
                      clearRadius: fullScreen ? Theme.Size.dustClearHold : Theme.Size.dustClearSmall)
                .animation(.linear(duration: 0.05), value: progress)
        case .active:
            EmptyView()
        }
    }

    private func dustField(progress: Double, mode: DustField.Mode, clearRadius: CGFloat) -> some View {
        DustField(
            progress: progress,
            mode: mode,
            minClearRadius: clearRadius,
            spacing: fullScreen ? Theme.Size.dustSpacing : Theme.Size.dustSpacingSmall,
            dot: fullScreen ? Theme.Size.dustDot : Theme.Size.dustDotSmall
        )
    }

    // Same type scale on both screens: Didot headline (with the countdown) + regular secondary
    // line, both in the ink colour for legibility.
    private var large: Bool { fullScreen }
    private var headline: Font { large ? Theme.Font.overlayHeadline : Theme.Font.overlayHeadlineSmall }
    private var secondary: Font { large ? Theme.Font.overlaySecondary : Theme.Font.overlaySecondarySmall }

    /// Didot headline with the countdown number (same ink colour as the words; orange was tried
    /// and rejected).
    private func countdownHeadline(_ words: String, _ seconds: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: large ? Theme.Size.headlineWordGap : Theme.Size.headlineWordGapSmall) {
            haloed(words, headline)
            haloed("\(seconds)", headline)
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .animation(Theme.Motion.toggle, value: seconds)
        }
    }

    /// Text that stays readable over the dust: halo in the colour of the surface.
    private func haloed(_ text: String, _ font: Font, color: Color = Theme.Color.ink, halo: CGFloat = 3) -> HaloText {
        HaloText(text: text, font: font, color: color, haloColor: surface, halo: halo)
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .countdown(let remaining, _):
            VStack(spacing: Theme.Spacing.m) {
                countdownHeadline(String(localized: "Inizio tra"), remaining)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Inizio tra \(remaining) secondi")
                haloed(message, secondary)
            }

        case .active:
            VStack(spacing: Theme.Spacing.m) {
                if !fullScreen {
                    // The screen stays on: same Didot headline as the other cleaning screens.
                    Text("Tastiera bloccata")
                        .font(headline)
                        .padding(.bottom, Theme.Spacing.xs)
                }
                // Same keycap size as while reactivating: holding the keys only fills them.
                ComboKeycaps(combo: combo, large: fullScreen)
                Text("Tieni premuti per riattivare il Mac")
                    .font(secondary)
            }

        case .reactivating(let progress):
            VStack(spacing: Theme.Spacing.m) {
                ComboKeycaps(combo: combo, isPressed: true, large: fullScreen)
                    .padding(.bottom, Theme.Spacing.s)
                // Same structure as the countdown: the seconds live in the Didot headline.
                countdownHeadline(String(localized: "Attivazione tra"), secondsLeft(progress))
                haloed(String(localized: "Continua a tenere premuto"), secondary)
            }
            .transition(.opacity)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Riattivazione in corso, ancora \(secondsLeft(progress)) secondi")
        }
    }
}

// MARK: - Badge (keyboard locked, screen in use)

/// Small panel under the menu bar while the keyboard is locked and the screen stays usable.
/// Same language as the rest of the app: halftone sphere, Didot headline + quiet secondary
/// line (as on the cleaning screens), drawn keycaps, card surface with a hairline. Fixed width,
/// so the text never spills out while the panel would resize: only the words cross-fade.
struct LockBadge: View {
    let state: OverlayState
    let combo: ExitCombo

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            CleaningIcon(size: Theme.Size.badgeSphere)
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(headline)
                    .font(Theme.Font.badgeHeadline)
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                Text(secondary)
                    .font(Theme.Font.overlaySecondarySmall)
                    .foregroundStyle(Theme.Color.inkSecondary)
                    .contentTransition(.opacity)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            ComboKeycaps(combo: combo, isPressed: isReactivating, medium: true)
        }
        .padding(.horizontal, Theme.Size.badgePaddingH)
        .frame(width: Theme.Size.badgeWidth, height: Theme.Size.badgeHeight)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.badge)
                .fill(Theme.Color.background)
                .shadow(color: Theme.Color.panelShadow.opacity(0.5), radius: 16, y: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.badge)
                .strokeBorder(Theme.Color.hairline, lineWidth: Theme.Stroke.hairline)
        )
        .foregroundStyle(Theme.Color.ink)
        .animation(Theme.Motion.toggle, value: headline)
        .accessibilityElement(children: .combine)
    }

    private var isReactivating: Bool {
        if case .reactivating = state { return true }
        return false
    }

    private var headline: String {
        if case .countdown(let remaining, _) = state {
            return String(localized: "Inizio tra \(remaining)")
        }
        if case .reactivating(let progress) = state {
            let seconds = max(1, Int((Double(Theme.Timing.exitHoldSeconds) * (1 - progress)).rounded(.up)))
            return String(localized: "Attivazione tra \(seconds)")
        }
        return String(localized: "Tastiera bloccata")
    }

    private var secondary: String {
        switch state {
        case .countdown: return String(localized: "Stacca le mani dalla tastiera")
        case .reactivating: return String(localized: "Continua a tenere premuto")
        case .active: return String(localized: "Tieni premuti per riattivare il Mac")
        }
    }
}
