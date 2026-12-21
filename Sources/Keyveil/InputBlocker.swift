import AppKit
import ApplicationServices
import CoreGraphics

/// Session-level CGEventTap. When `blocksInput` is true it swallows every keyboard, mouse and
/// trackpad event; otherwise it only listens. Either way it reports the exit combo through
/// `onExitComboChanged`.
final class InputBlocker {
    var onExitComboChanged: ((Bool) -> Void)?
    var exitCombo: ExitCombo = .command
    var blocksInput = true

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var exitComboHeld = false

    static var hasPermission: Bool { AXIsProcessTrusted() }

    /// The list in System Settings that holds the permission the event tap needs. Its name keeps
    /// changing (Accessibility up to macOS 26, «Device Control and Data Access» on early macOS 27,
    /// «System & App Protection Override» from 27.3), but this anchor still opens it.
    private static let permissionSettingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")

    static func requestPermission() {
        // Registers the request (Keyveil joins the list switched off, or «Recently Requested» from
        // macOS 27.3) and, the first time only, shows macOS's prompt
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        // macOS doesn't prompt again once Keyveil is in the list (after a refusal, a macOS
        // update or a new version): open the list directly, so the button always does something
        if let url = permissionSettingsURL { NSWorkspace.shared.open(url) }
    }

    var isRunning: Bool { tap != nil }

    /// Returns false if the tap cannot be created (usually: missing Accessibility permission).
    func start() -> Bool {
        guard tap == nil else { return true }

        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let blocker = Unmanaged<InputBlocker>.fromOpaque(userInfo).takeUnretainedValue()
            return blocker.handle(type: type, event: event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask.max, // all event types, incl. system-defined (media keys)
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        self.tap = tap
        self.runLoopSource = source
        exitComboHeld = false
        return true
    }

    func stop() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        CFMachPortInvalidate(tap)
        self.tap = nil
        self.runLoopSource = nil
        exitComboHeld = false
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // The system can disable slow taps: turn it back on or input would leak through.
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        case .flagsChanged:
            let held = exitCombo.isHeld(flags: event.flags.rawValue)
            if held != exitComboHeld {
                exitComboHeld = held
                onExitComboChanged?(held)
            }
        default:
            break
        }
        return blocksInput ? nil : Unmanaged.passUnretained(event)
    }
}
