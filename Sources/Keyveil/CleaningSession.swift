import AppKit
import Combine
import IOKit.pwr_mgt

/// Orchestrates a cleaning session: countdown → selected devices off → exit combo → restore.
/// - Screen: black overlay on the built-in display + brightness 0. Real display sleep is not used:
///   tested 2026-11-24, the internal keyboard/trackpad wakes the display at HID level even while
///   the event tap swallows the events.
/// - Keyboard: all keyboard, mouse and trackpad input swallowed + keyboard backlight 0.
/// All methods are expected to run on the main thread (event tap lives on the main run loop).
enum CleaningMode: String {
    case screenAndKeyboard
    case keyboardOnly
}

final class CleaningSession: ObservableObject {
    enum Phase: Equatable {
        case idle
        case countdown(Int)
        case active
    }

    // MARK: Settings (persisted)

    /// Two exclusive modes. Screen-only was dropped: with the keyboard live, system shortcuts and
    /// gestures still reach the Mac while wiping the screen, with no advantage over blocking it.
    @Published var mode: CleaningMode { didSet { defaults?.set(mode.rawValue, forKey: Keys.mode) } }
    @Published var exitCombo: ExitCombo { didSet { defaults?.set(exitCombo.rawValue, forKey: Keys.combo) } }

    // MARK: State

    @Published private(set) var phase: Phase = .idle
    /// When the countdown started: drives the continuous countdown animation in the overlay.
    @Published private(set) var countdownStartedAt: Date?
    @Published private(set) var exitProgress: Double = 0
    @Published private(set) var errorMessage: String?
    @Published private(set) var hasPermission = InputBlocker.hasPermission
    /// A built-in display is on: a MacBook with the lid open. Keyveil is for cleaning the MacBook's
    /// own screen and keyboard; without it (desktop Mac, lid closed) nothing can be started, and
    /// the black overlay could only land on an external monitor. Updated live when displays
    /// change (lid opened/closed, monitor plugged in).
    @Published var hasBuiltInScreen = DisplayControl.builtInScreen != nil
    /// An external monitor is connected. Cleaning screens and the window could then end up on
    /// the other display and the session would run out of sight: Keyveil doesn't start until it is
    /// unplugged, even with the lid open. Updated live like `hasBuiltInScreen`.
    @Published var hasExternalScreen = DisplayControl.hasExternalDisplay

    /// The only setup Keyveil runs on: a MacBook with the lid open and no external monitor.
    var screensAllowStart: Bool { hasBuiltInScreen && !hasExternalScreen }

    /// What the running session actually turned off (settings may not change mid-session).
    @Published private(set) var screenOff = false
    @Published private(set) var keyboardOff = false

    var canStart: Bool { hasPermission && screensAllowStart && phase == .idle }

    private enum Keys {
        static let mode = "cleaningMode"
        static let combo = "exitCombo"
        static let recovery = "pendingRecovery"
    }

    /// nil = settings are not persisted (used by debug snapshots).
    private let defaults: UserDefaults?
    private let blocker = InputBlocker()
    private let overlay = CleaningOverlay()
    private let keyboardBacklight = KeyboardBacklight()
    private lazy var watchdog = SessionWatchdog(keyboardBacklight: keyboardBacklight, recoveryKey: Keys.recovery)

    private var permissionTimer: Timer?
    private var countdownTimer: Timer?
    private var exitTimer: Timer?
    private var brightnessTimer: Timer?
    private var keyMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var systemObservers: [NSObjectProtocol] = []
    private var guardian: Process?
    private var cursorHidden = false
    private var cursorDecoupled = false
    /// Keyboard-only session: Keyveil's own windows put away so the screen stays usable.
    private var setAsideWindows: [NSWindow] = []

    private var builtInDisplay: CGDirectDisplayID?
    private var savedBrightness: Float?
    private var savedKeyboardBrightness: Float?
    private var displayAssertion: IOPMAssertionID?

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        mode = defaults?.string(forKey: Keys.mode).flatMap(CleaningMode.init(rawValue:)) ?? .screenAndKeyboard
        exitCombo = defaults?.string(forKey: Keys.combo).flatMap(ExitCombo.init(rawValue:)) ?? .command

        blocker.onExitComboChanged = { [weak self] held in
            self?.exitComboChanged(held: held)
        }

        // The permission is granted in System Settings, outside the app: poll for it.
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            let current = InputBlocker.hasPermission
            if current != self.hasPermission { self.hasPermission = current }
        }

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            let present = DisplayControl.builtInScreen != nil
            if present != self.hasBuiltInScreen { self.hasBuiltInScreen = present }
            let external = DisplayControl.hasExternalDisplay
            if external != self.hasExternalScreen { self.hasExternalScreen = external }
        }

        // The power button (sleep) and Touch ID (lock) can't be blocked: they bypass the event
        // tap. If the Mac sleeps, locks or switches user during a session, end it — otherwise
        // the lock screen would come back dark (brightness 0) with clicks still swallowed.
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            systemObservers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.endForSystemEvent()
            })
        }
        systemObservers.append(DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main
        ) { [weak self] _ in
            self?.endForSystemEvent()
        })

        restoreAfterAbnormalExit()
    }

    /// Sleep, screen lock or user switch during a session: restore everything at once.
    private func endForSystemEvent() {
        guard phase != .idle else { return }
        stop()
    }

    // MARK: Lifecycle

    func start() {
        guard phase == .idle else { return }
        errorMessage = nil
        guard hasPermission else {
            errorMessage = String(localized: "Serve il permesso di Keyveil in Impostazioni di Sistema per riconoscere i tasti di uscita.")
            return
        }
        // MacBook lid closed, desktop Mac or external monitor connected: don't start.
        guard screensAllowStart else { return }
        screenOff = mode == .screenAndKeyboard
        keyboardOff = true
        builtInDisplay = DisplayControl.builtInScreen?.displayID

        // State first, then the window: its first frame already shows the countdown.
        countdownStartedAt = Date()
        phase = .countdown(Theme.Timing.countdownSeconds)

        NSApp.activate(ignoringOtherApps: true)
        // Screen off: the full-screen overlay counts down. Keyboard only: Keyveil steps aside at
        // once and the badge under the menu bar counts down, then stays for the whole session.
        overlay.show(on: DisplayControl.builtInScreen ?? NSScreen.main, fullScreen: screenOff, session: self)
        if !screenOff {
            overlay.showBadge()
            setAside()
        }
        if screenOff {
            NSCursor.hide()
            cursorHidden = true
        }

        // Countdown: Esc cancels. Active with keyboard still on: swallow keys so the overlay doesn't beep.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            switch self.phase {
            case .countdown:
                if event.keyCode == 53 { self.stop(); return nil }
                return event
            case .active:
                return nil
            case .idle:
                return event
            }
        }

        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.tickCountdown()
        }
    }

    private func tickCountdown() {
        guard case let .countdown(remaining) = phase else { return }
        if remaining > 1 {
            phase = .countdown(remaining - 1)
        } else {
            countdownTimer?.invalidate()
            countdownTimer = nil
            activate()
        }
    }

    private func activate() {
        // The tap always runs: it detects the exit combo even when the keyboard stays usable.
        blocker.exitCombo = exitCombo
        blocker.blocksInput = keyboardOff
        guard blocker.start() else {
            stop()
            errorMessage = String(localized: "Impossibile avviare la pulizia. Controlla il permesso di Keyveil in Impostazioni di Sistema e riprova.")
            return
        }
        if screenOff {
            NSApp.presentationOptions = [
                // Force Quit stays available: during a session the event tap swallows ⌘⌥Esc,
                // and if Keyveil hangs (tap disabled by macOS) it becomes the way out.
                .hideDock, .hideMenuBar, .disableAppleMenu,
                .disableProcessSwitching,
                .disableSessionTermination, .disableHideApplication,
            ]
        }
        phase = .active
        watchdog.start()
        // Crash or forced quit: a separate guardian process restores the brightness.
        if defaults != nil { guardian = SessionGuardian.launch() }
        #if DEBUG
        // Test of the emergency exit, started by the user: KEYVEIL_SIMULATE_HANG=1 .build/debug/Keyveil
        if ProcessInfo.processInfo.environment["KEYVEIL_SIMULATE_HANG"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { Thread.sleep(forTimeInterval: 15) }
        }
        #endif

        // Dropping mouse-moved events does not stop the pointer: the window server moves it
        // before any event tap. Decouple the pointer from the trackpad/mouse instead.
        if keyboardOff {
            // The countdown left the screen usable: if another app was clicked meanwhile, take
            // the front back, or the pointer decoupling below would not hold.
            if !screenOff { NSApp.activate(ignoringOtherApps: true) }
            CGAssociateMouseAndMouseCursorPosition(0)
            cursorDecoupled = true
            saveRecovery()
        }

        // Screen on (keyboard only): it must stay usable, e.g. to keep watching a video. Keyveil
        // steps aside (its window put away, only a small badge left) and keeps the display
        // awake, since without any input macOS would dim it after a few minutes.
        // The app itself stays frontmost: the pointer decoupling above only holds for the
        // active app, so hiding the app gave the trackpad back.
        // The window is made invisible and click-through rather than ordered out: with no
        // window on screen, macOS brought another app (even a hidden one) to the front.
        displayAssertion = DisplayControl.preventDisplaySleep()
        dim()
    }

    /// Keyboard only: Keyveil's window made invisible and click-through, not ordered out — with no
    /// window on screen, macOS brought another app (even a hidden one) to the front.
    private func setAside() {
        setAsideWindows = NSApp.windows.filter { $0.isVisible && !overlay.owns($0) }
        setAsideWindows.forEach { window in
            window.alphaValue = 0
            window.ignoresMouseEvents = true
        }
    }

    /// Restores everything. Safe to call in any phase, including app termination.
    func stop() {
        watchdog.stop()
        countdownTimer?.invalidate(); countdownTimer = nil
        exitTimer?.invalidate(); exitTimer = nil
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil

        blocker.stop()
        if cursorDecoupled {
            CGAssociateMouseAndMouseCursorPosition(1)
            cursorDecoupled = false
        }
        restoreBrightness()
        clearRecovery() // everything is back: nothing left to recover
        guardian?.terminate(); guardian = nil
        if let displayAssertion {
            DisplayControl.release(displayAssertion)
            self.displayAssertion = nil
        }

        NSApp.presentationOptions = []
        if cursorHidden {
            NSCursor.unhide()
            cursorHidden = false
        }
        overlay.hide()
        if !setAsideWindows.isEmpty {
            // Back to the Keyveil window the session started from.
            setAsideWindows.forEach { window in
                window.alphaValue = 1
                window.ignoresMouseEvents = false
                window.makeKeyAndOrderFront(nil)
            }
            setAsideWindows = []
            NSApp.activate(ignoringOtherApps: true)
        }
        countdownStartedAt = nil
        exitProgress = 0
        screenOff = false
        keyboardOff = false
        phase = .idle
    }

    // MARK: Exit combo

    private func exitComboChanged(held: Bool) {
        guard phase == .active else { return }
        exitTimer?.invalidate(); exitTimer = nil
        exitProgress = 0

        if held {
            // Bring the lights back while holding: progress ring visible, keys easy to find.
            pauseDimming()
            let step = 0.05
            exitTimer = Timer.scheduledTimer(withTimeInterval: step, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.exitProgress = min(1, self.exitProgress + step / Theme.Timing.exitHoldSeconds)
                if self.exitProgress >= 1 { self.stop() }
            }
        } else {
            dim()
        }
    }

    // MARK: Brightness

    /// Selected lights to 0. Checked periodically, because auto-brightness may raise them, but
    /// written again only if they did: normally each light is set to 0 once per session.
    private func dim() {
        // Before touching anything: remember how to undo it if the app dies mid-session.
        saveRecovery()

        darkenDisplay()
        darkenKeyboard()
        brightnessTimer?.invalidate()
        brightnessTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.darkenDisplay()
            self?.darkenKeyboard()
        }
    }

    /// The display API has no temporary mode (unlike the keyboard's `commit: false`), so the fewer
    /// writes the better: nothing is written while the display is already at 0.
    private func darkenDisplay() {
        guard screenOff, let display = builtInDisplay,
              let level = DisplayControl.brightness(of: display), level > 0.001 else { return }
        if savedBrightness == nil {
            savedBrightness = level
            saveRecovery()
        }
        DisplayControl.setBrightness(0, of: display)
    }

    /// Keyboard already dark: nothing is written, so there is nothing to undo. Lit (at the start, or
    /// later because macOS turned it on): remember the level first, then turn it off.
    private func darkenKeyboard() {
        guard keyboardOff, let level = keyboardBacklight.litLevel() else { return }
        if savedKeyboardBrightness == nil {
            savedKeyboardBrightness = level
            saveRecovery()
        }
        keyboardBacklight.darken()
    }

    private func pauseDimming() {
        brightnessTimer?.invalidate(); brightnessTimer = nil
        if let display = builtInDisplay, let savedBrightness {
            DisplayControl.setBrightness(savedBrightness, of: display)
        }
        if let savedKeyboardBrightness {
            keyboardBacklight.restore(savedKeyboardBrightness)
        }
    }

    private func restoreBrightness() {
        pauseDimming()
        savedBrightness = nil
        savedKeyboardBrightness = nil
    }

    // MARK: Recovery after an abnormal exit

    /// What a session changed on the system, saved while it runs and deleted by `stop()`.
    /// If it is still there at launch, the previous session never ended properly (crash,
    /// forced quit, Mac switched off with the power button): restore the saved values.
    struct Recovery: Codable {
        var displayID: CGDirectDisplayID?
        var screenBrightness: Float?
        var keyboardBrightness: Float?
        var cursorDecoupled: Bool
    }

    private func saveRecovery() {
        guard let defaults else { return }
        let record = Recovery(
            displayID: savedBrightness == nil ? nil : builtInDisplay,
            screenBrightness: savedBrightness,
            keyboardBrightness: savedKeyboardBrightness,
            cursorDecoupled: cursorDecoupled
        )
        if let data = try? JSONEncoder().encode(record) {
            defaults.set(data, forKey: Keys.recovery)
        }
        watchdog.update(.init(display: record.displayID, screenBrightness: record.screenBrightness,
                              keyboardBrightness: record.keyboardBrightness, cursorDecoupled: record.cursorDecoupled))
    }

    private func clearRecovery() {
        defaults?.removeObject(forKey: Keys.recovery)
    }

    private func restoreAfterAbnormalExit() {
        guard let defaults else { return }
        Self.restorePendingRecovery(from: defaults, keyboardBacklight: keyboardBacklight)
    }

    /// Restores what an unfinished session left behind and deletes the record. Used at launch
    /// and by the guardian process (`SessionGuardian`) when Keyveil disappears mid-session.
    /// Returns the record found, or nil if the last session ended properly. With `apply: false`
    /// nothing is touched (dry runs).
    @discardableResult
    static func restorePendingRecovery(from defaults: UserDefaults, keyboardBacklight: KeyboardBacklight?,
                                       apply: Bool = true) -> Recovery? {
        guard let data = defaults.data(forKey: Keys.recovery),
              let record = try? JSONDecoder().decode(Recovery.self, from: data) else { return nil }
        guard apply else { return record }
        if let display = record.displayID, let brightness = record.screenBrightness {
            DisplayControl.setBrightness(brightness, of: display)
        }
        if let brightness = record.keyboardBrightness {
            keyboardBacklight?.restore(brightness)
        }
        if record.cursorDecoupled {
            CGAssociateMouseAndMouseCursorPosition(1)
        }
        defaults.removeObject(forKey: Keys.recovery)
        return record
    }
}
