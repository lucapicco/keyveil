import AppKit
import CoreGraphics

/// Emergency exit for a session whose main thread stops responding.
///
/// If Keyveil hangs mid-session, macOS soon re-enables the input (the event tap times out), but the
/// black overlay and brightness 0 would stay. A heartbeat on the main thread and a check on a
/// background queue catch that: after `timeout` without a beat, the watchdog restores what the
/// session changed (brightness, keyboard backlight, pointer) from values saved in advance, clears
/// the recovery record and ends the process — macOS then removes the overlay, the event tap,
/// the presentation options and the display-awake assertion by itself.
final class SessionWatchdog {
    /// What to put back in an emergency (same data as the recovery record).
    struct Restore {
        var display: CGDirectDisplayID?
        var screenBrightness: Float?
        var keyboardBrightness: Float?
        var cursorDecoupled = false
    }

    private static let timeout: UInt64 = 5_000_000_000          // 5 s
    private static let beatInterval: TimeInterval = 0.5
    private static let checkInterval: DispatchTimeInterval = .seconds(1)

    private let keyboardBacklight: KeyboardBacklight
    private let recoveryKey: String
    private let queue = DispatchQueue(label: "app.keyveil.watchdog")
    private let lock = NSLock()
    private var restore = Restore()
    private var lastBeat: UInt64 = 0
    private var heartbeat: Timer?
    private var checker: DispatchSourceTimer?
    #if DEBUG
    /// Dry run (tests only): called instead of the emergency, with the silence in nanoseconds.
    /// Nothing is restored and the process is not ended.
    var dryRun: ((UInt64) -> Void)?
    #endif

    init(keyboardBacklight: KeyboardBacklight, recoveryKey: String) {
        self.keyboardBacklight = keyboardBacklight
        self.recoveryKey = recoveryKey
    }

    /// Call on the main thread when the session becomes active.
    func start() {
        stop()
        beat()
        let heartbeat = Timer(timeInterval: Self.beatInterval, repeats: true) { [weak self] _ in self?.beat() }
        RunLoop.main.add(heartbeat, forMode: .common)
        self.heartbeat = heartbeat

        let checker = DispatchSource.makeTimerSource(queue: queue)
        checker.schedule(deadline: .now() + Self.checkInterval, repeating: Self.checkInterval)
        checker.setEventHandler { [weak self] in self?.check() }
        checker.resume()
        self.checker = checker
    }

    /// Call on the main thread when the session ends normally.
    func stop() {
        heartbeat?.invalidate(); heartbeat = nil
        checker?.cancel(); checker = nil
    }

    /// Keep the values to restore up to date (whenever the session saves its recovery record).
    func update(_ restore: Restore) {
        lock.lock(); self.restore = restore; lock.unlock()
    }

    // Uptime, which stops while the Mac sleeps: closing the lid doesn't look like a hang.
    private static var now: UInt64 { DispatchTime.now().uptimeNanoseconds }

    private func beat() {
        lock.lock(); lastBeat = Self.now; lock.unlock()
    }

    private func check() {
        lock.lock()
        let silent = Self.now - lastBeat
        let restore = self.restore
        lock.unlock()
        guard silent > Self.timeout else { return }
        #if DEBUG
        if let dryRun { dryRun(silent); return }
        #endif
        emergency(restore)
    }

    private func emergency(_ restore: Restore) {
        if let display = restore.display, let brightness = restore.screenBrightness {
            DisplayControl.setBrightness(brightness, of: display)
        }
        if let brightness = restore.keyboardBrightness {
            keyboardBacklight.setBrightness(brightness)
        }
        if restore.cursorDecoupled {
            CGAssociateMouseAndMouseCursorPosition(1)
        }
        UserDefaults.standard.removeObject(forKey: recoveryKey)
        exit(0)
    }
}
