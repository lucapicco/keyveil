#if DEBUG
import AppKit
import SwiftUI

/// Debug-only: renders the main view to PNG files and exits, without showing windows or
/// touching any system state. Run: KEYVEIL_SNAPSHOT_DIR=<dir> .build/debug/Keyveil
enum DebugSnapshot {
    static func runIfRequested() {
        if let iconset = ProcessInfo.processInfo.environment["KEYVEIL_ICONSET_DIR"] {
            MainActor.assumeIsolated { AppIconArt.writeIconset(to: iconset) }
            exit(0)
        }
        if let frames = ProcessInfo.processInfo.environment["KEYVEIL_MACRO_FRAMES_DIR"] {
            MainActor.assumeIsolated { writeMacroFrames(to: frames) }
            exit(0)
        }
        if ProcessInfo.processInfo.environment["KEYVEIL_WATCHDOG_TEST"] != nil {
            MainActor.assumeIsolated { WatchdogDryRun.run() }
        }
        guard let dir = ProcessInfo.processInfo.environment["KEYVEIL_SNAPSHOT_DIR"] else { return }
        MainActor.assumeIsolated {
            NSAppearance.current = NSAppearance(named: .aqua)
            renderView(AppIconPreviewBoard(), to: "\(dir)/icona.png")
            let session = CleaningSession(defaults: nil)
            // Snapshots show a MacBook with the lid open and no monitor, whatever is plugged in now
            session.hasBuiltInScreen = true
            session.hasExternalScreen = false
            render(session, scheme: .light, to: "\(dir)/main-chiaro.png")
            render(session, scheme: .dark, to: "\(dir)/main-scuro.png")
            session.mode = .keyboardOnly
            render(session, scheme: .light, to: "\(dir)/main-solo-tastiera-chiaro.png")
            session.mode = .screenAndKeyboard
            session.hasExternalScreen = true
            render(session, scheme: .light, to: "\(dir)/main-monitor-esterno-chiaro.png")
            session.hasExternalScreen = false
            session.hasBuiltInScreen = false
            render(session, scheme: .light, to: "\(dir)/main-senza-schermo-chiaro.png")
            NSAppearance.current = NSAppearance(named: .aqua)
            renderView(MacroFilmstrip(), to: "\(dir)/macro-sequenza.png")
            NSAppearance.current = NSAppearance(named: .darkAqua)
            renderView(PickerToneBoard().environment(\.colorScheme, .dark), to: "\(dir)/selettore-scuro.png")
            NSAppearance.current = NSAppearance(named: .aqua)
            renderView(DotFillFilmstrip(), to: "\(dir)/puntini-sequenza.png")
            NSAppearance.current = NSAppearance(named: .darkAqua)
            renderView(OverlayBoard(fullScreen: true).environment(\.colorScheme, .dark), to: "\(dir)/overlay-schermo.png")
            NSAppearance.current = NSAppearance(named: .aqua)
            renderView(OverlayBoard(fullScreen: false).environment(\.colorScheme, .light), to: "\(dir)/overlay-pannello-chiaro.png")
            for scheme in [ColorScheme.light, .dark] {
                NSAppearance.current = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                renderView(BadgeBoard().environment(\.colorScheme, scheme),
                           to: "\(dir)/badge-\(scheme == .dark ? "scuro" : "chiaro").png")
            }
        }
        exit(0)
    }

    /// Frames of the mode panels' "macro" zoom at evenly spaced progress (0…1), for the website:
    /// <dir>/screen-NN.png and <dir>/keys-NN.png, light theme, drawing box size, 2×.
    /// The page plays them back with the same spring as `Theme.Motion.macro`.
    @MainActor
    private static func writeMacroFrames(to dir: String) {
        NSAppearance.current = NSAppearance(named: .aqua)
        let count = 25
        for (name, subject) in [("screen", MacBookMacro.Subject.screenAndKeyboard), ("keys", .keyboard)] {
            for i in 0..<count {
                let p = CGFloat(i) / CGFloat(count - 1)
                let view = MacBookMacro.frame(subject, progress: p)
                    .frame(width: Theme.Size.compactColumnsWidth / 2 - Theme.Size.windowPadding
                                  - Theme.Size.panelGap / 2 - 2 * Theme.Size.panelPadding,
                           height: Theme.Size.columnsDrawingHeight)
                    .background(Theme.Color.drawingWell)
                    .environment(\.colorScheme, .light)
                renderView(view, to: String(format: "%@/%@-%02d.png", dir, name, i))
            }
        }
    }

    @MainActor
    private static func renderView<V: View>(_ view: V, to path: String) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: path))
    }

    @MainActor
    private static func render(_ session: CleaningSession, scheme: ColorScheme, to path: String) {
        let view = ContentView(session: session)
            .environment(\.colorScheme, scheme)
        let renderer = ImageRenderer(content: view)
        // Dynamic NSColors resolve against the current NSAppearance, not the SwiftUI environment.
        NSAppearance.current = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        renderer.scale = 2
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: path))
    }
}

/// Overlay states side by side (scaled-down full screen, or the keyboard-only panel).
private struct OverlayBoard: View {
    let fullScreen: Bool

    private let states: [(String, OverlayState)] = [
        ("Conto alla rovescia · 3", .countdown(remaining: 3, fill: 0.8)),
        ("Conto alla rovescia · 1", .countdown(remaining: 1, fill: 0.15)),
        ("Pulizia in corso", .active),
        ("Riattivazione · 20 %", .reactivating(progress: 0.2)),
        ("Riattivazione · 60 %", .reactivating(progress: 0.6)),
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            ForEach(states.indices, id: \.self) { i in
                VStack(spacing: 10) {
                    ZStack {
                        if fullScreen {
                            OverlayContent(state: states[i].1, fullScreen: true, combo: .command,
                                           message: String(localized: "Stacca le mani: lo schermo diventa nero e tastiera e trackpad si bloccano."))
                        } else {
                            Color(red: 0.55, green: 0.62, blue: 0.72) // fake desktop
                            Theme.Color.scrim
                            OverlayContent(state: states[i].1, fullScreen: false, combo: .command,
                                           message: String(localized: "Stacca le mani: tastiera e trackpad stanno per bloccarsi."))
                        }
                    }
                    .frame(width: 640, height: 520)
                    Text(states[i].0).font(Theme.Font.label).foregroundStyle(Theme.Color.inkSecondary)
                }
            }
        }
        .padding(24)
        .background(fullScreen ? Color(white: 0.3) : Theme.Color.background)
    }
}

/// Frames of the dot fill at increasing progress, to review the animation without running it.
private struct DotFillFilmstrip: View {
    var body: some View {
        HStack(spacing: 16) {
            ForEach([0.15, 0.35, 0.55, 0.75, 1.0], id: \.self) { p in
                VStack(spacing: 8) {
                    DotFill(progress: p)
                        .frame(width: 160, height: 100)
                        .overlay(Rectangle().strokeBorder(Theme.Color.deviceLine, lineWidth: 0.75))
                    Text("\(Int(p * 100)) %").font(Theme.Font.label).foregroundStyle(Theme.Color.inkSecondary)
                }
            }
        }
        .padding(24)
        .background(Theme.Color.background)
    }
}

/// The selection animation of both panels, frame by frame.
private struct MacroFilmstrip: View {
    private let frames: [CGFloat] = [0, 0.2, 0.4, 0.6, 0.8, 1]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            row("Schermo e tastiera", .screenAndKeyboard)
            row("Solo tastiera", .keyboard)
        }
        .padding(32)
        .background(Theme.Color.background)
    }

    private func row(_ title: String, _ subject: MacBookMacro.Subject) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Theme.Font.labelEmphasis).foregroundStyle(Theme.Color.ink)
            HStack(spacing: 12) {
                ForEach(frames, id: \.self) { p in
                    VStack(spacing: 4) {
                        MacBookMacro.frame(subject, progress: p)
                            .frame(width: 222, height: Theme.Size.columnsDrawingHeight)
                            .overlay(Rectangle().strokeBorder(Theme.Color.hairline))
                        Text("\(Int(p * 100)) %").font(Theme.Font.label).foregroundStyle(Theme.Color.inkSecondary)
                    }
                }
            }
        }
    }
}
/// Keyboard-only badge over a stand-in for what the user is watching.
private struct BadgeBoard: View {
    var body: some View {
        HStack(spacing: 24) {
            ForEach([OverlayState.countdown(remaining: 2, fill: 0.5), .active, .reactivating(progress: 0.4)], id: \.kind) { state in
                ZStack(alignment: .top) {
                    LinearGradient(colors: [Color(red: 0.2, green: 0.3, blue: 0.45), Color(red: 0.1, green: 0.12, blue: 0.2)],
                                   startPoint: .top, endPoint: .bottom)   // fake video
                    LockBadge(state: state, combo: .command).padding(.top, Theme.Size.badgeTopGap)
                }
                .frame(width: 560, height: 200)
            }
        }
        .padding(24)
        .background(Theme.Color.background)
    }
}
/// Dry run of the emergency exit: no session, nothing touched on the system. Phase 1 keeps the
/// main thread responsive for 7 s (the watchdog must stay quiet); phase 2 blocks it for 8 s
/// (the watchdog must fire about 5 s into the block). Run: KEYVEIL_WATCHDOG_TEST=1 .build/debug/Keyveil
enum WatchdogDryRun {
    private static func log(_ text: String) {
        FileHandle.standardError.write((text + "\n").data(using: .utf8)!)
    }

    private static func seconds(since start: UInt64) -> String {
        String(format: "%.1f s", Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9)
    }

    @MainActor
    static func run() {
        let start = DispatchTime.now().uptimeNanoseconds
        let watchdog = SessionWatchdog(keyboardBacklight: KeyboardBacklight(), recoveryKey: "keyveil-watchdog-test")
        let lock = NSLock()
        var blockStart: UInt64?
        var firings: [String] = []
        watchdog.dryRun = { silent in
            lock.lock(); defer { lock.unlock() }
            let into = blockStart.map { String(format: "%.1f s dopo l'inizio del blocco", Double(DispatchTime.now().uptimeNanoseconds - $0) / 1e9) } ?? "PRIMA del blocco (falso allarme)"
            firings.append(into)
            log("SCATTATO a \(seconds(since: start)) — \(into), silenzio \(String(format: "%.1f", Double(silent) / 1e9)) s")
        }
        watchdog.start()
        log("Fase 1: thread principale libero per 7 s (non deve scattare)")
        RunLoop.main.run(until: Date().addingTimeInterval(7))
        lock.lock(); let falseAlarms = firings.count; lock.unlock()
        log("Fine fase 1 a \(seconds(since: start)): scatti = \(falseAlarms)")

        log("Fase 2: thread principale bloccato per 8 s (deve scattare a circa 5 s)")
        lock.lock(); blockStart = DispatchTime.now().uptimeNanoseconds; lock.unlock()
        Thread.sleep(forTimeInterval: 8)
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        watchdog.stop()
        lock.lock(); let total = firings.count; let first = firings.first(where: { $0.contains("dopo l'inizio") }); lock.unlock()
        let ok = falseAlarms == 0 && first != nil
        log("Risultato: \(ok ? "OK" : "NON OK") — falsi allarmi \(falseAlarms), scatti totali \(total), primo scatto nel blocco: \(first ?? "nessuno")")
        exit(ok ? 0 : 1)
    }
}
/// Chosen-option tone of the key picker in dark mode, next to a selected panel for context.
private struct PickerToneBoard: View {
    private let accent = Color(red: 1, green: 0x5A / 255.0, blue: 0x14 / 255.0)
    private var options: [(String, Color)] {
        [("A · 70 % (prima, come i puntini)", accent.opacity(0.70)),
         ("B · 60 %", accent.opacity(0.60)),
         ("C · 50 % (ora)", accent.opacity(0.50)),
         ("D · Grigio neutro", Color.white.opacity(0.14))]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ModeOption(title: "Schermo e tastiera", mode: .screenAndKeyboard, selection: .constant(.screenAndKeyboard)) { _ in
                MacBookMacro.frame(.screenAndKeyboard, progress: 1)
            }
            .frame(width: 270)
            ForEach(options.indices, id: \.self) { i in
                HStack(spacing: 16) {
                    Text(options[i].0).font(Theme.Font.labelEmphasis).foregroundStyle(Theme.Color.ink)
                        .frame(width: 280, alignment: .leading)
                    ComboKeycaps(combo: .command, medium: true)
                    ComboPicker(selection: .constant(.command), thumbColor: options[i].1)
                }
            }
        }
        .padding(32)
        .background(Theme.Color.background)
    }
}
#endif
