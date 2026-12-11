import Foundation

/// Restores the brightness if Keyveil disappears in the middle of a session (crash, Force Quit).
///
/// When a session starts, Keyveil launches a second copy of its own executable in guardian mode:
/// no window, no Dock icon, it only waits for Keyveil to end. If Keyveil ends with the recovery record
/// still saved (the session never finished), the guardian restores screen and keyboard
/// brightness from it and quits. When the session ends normally, Keyveil clears the record and
/// terminates the guardian. Everything else Keyveil changed (overlay, input blocking, presentation
/// options) is removed by macOS when the process ends.
enum SessionGuardian {
    private static let flag = "--guardian"

    /// Keyveil side: start the guardian for this process.
    static func launch() -> Process? {
        guard let executable = Bundle.main.executableURL else { return nil }
        let process = Process()
        process.executableURL = executable
        process.arguments = [flag, String(getpid())]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        return process
    }

    /// Guardian side: called first thing at launch. In guardian mode it never returns.
    /// Arguments: `--guardian <pid>` [`--dry-run`] [`--suite <name>`] (the last two for tests, debug builds only).
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: flag), index + 1 < args.count,
              let pid = pid_t(args[index + 1]) else { return }
        // Test-only switches: a release build always acts on Keyveil's own preferences.
        #if DEBUG
        let dryRun = args.contains("--dry-run")
        let suite = args.firstIndex(of: "--suite").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        #else
        let dryRun = false
        let suite: String? = nil
        #endif

        let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        source.setEventHandler { parentEnded(suite: suite, dryRun: dryRun) }
        source.resume()
        // Already gone before we started watching.
        if kill(pid, 0) != 0 { parentEnded(suite: suite, dryRun: dryRun) }
        dispatchMain()
    }

    private static func parentEnded(suite: String?, dryRun: Bool) {
        // Read what Keyveil last saved, not a cached copy.
        CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
        let defaults = suite.flatMap(UserDefaults.init(suiteName:)) ?? .standard
        let record = CleaningSession.restorePendingRecovery(
            from: defaults, keyboardBacklight: dryRun ? nil : KeyboardBacklight(), apply: !dryRun)
        if dryRun {
            print(record.map { "ripristinerei: schermo \($0.screenBrightness.map { String($0) } ?? "-"), tastiera \($0.keyboardBrightness.map { String($0) } ?? "-")" }
                  ?? "nessuna sessione aperta: niente da ripristinare")
        }
        exit(0)
    }
}
