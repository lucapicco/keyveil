import Foundation
import ObjectiveC

/// Keyboard backlight level through CoreBrightness' `KeyboardBrightnessClient` (private Apple API).
/// Every call is guarded: if the class or a selector is missing, the operation is skipped.
final class KeyboardBacklight {
    private typealias GetBrightness = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias SetBrightness = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool
    private typealias SetBrightnessCommit = @convention(c) (AnyObject, Selector, Float, Int32, Bool, UInt64) -> Bool

    private static let getSelector = NSSelectorFromString("brightnessForKeyboard:")
    private static let setSelector = NSSelectorFromString("setBrightness:forKeyboard:")
    private static let setCommitSelector = NSSelectorFromString("setBrightness:fadeSpeed:commit:forKeyboard:")

    private let client: NSObject?
    private let keyboardID: UInt64

    /// For tests: a stand-in client, so the logic can run without touching the real keyboard.
    init(client: NSObject, keyboardID: UInt64) {
        self.client = client
        self.keyboardID = keyboardID
    }

    init() {
        _ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
        let client = (NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type)?.init()
        self.client = client

        // Built-in keyboard is usually the first backlight ID; 1 is the common fallback.
        let idsSelector = NSSelectorFromString("copyKeyboardBacklightIDs")
        if let client, client.responds(to: idsSelector),
           let ids = client.perform(idsSelector)?.takeRetainedValue() as? [NSNumber],
           let first = ids.first {
            keyboardID = first.uint64Value
        } else {
            keyboardID = 1
        }
    }

    /// Current level in 0...1, or nil if the API is unavailable.
    func brightness() -> Float? {
        guard let client, client.responds(to: Self.getSelector) else { return nil }
        let fn = unsafeBitCast(client.method(for: Self.getSelector), to: GetBrightness.self)
        return fn(client, Self.getSelector, keyboardID)
    }

    // Keyveil must never save 0 as the user's level: macOS would then keep the keyboard dark after
    // the session, for example when the Mac is reopened. Two rules guarantee it:
    // - darkening is always temporary (`commit: false`; committing is what the brightness slider does);
    // - only a lit level is ever written back. macOS can report 0 while it is holding the light off
    //   itself (idle, screen asleep), and that 0 is not the user's choice.

    /// Below this the keyboard counts as dark.
    private static let lit: Float = 0.01

    /// Current level if the keyboard is lit, nil if it is dark or the API is unavailable.
    func litLevel() -> Float? {
        guard let level = brightness(), level >= Self.lit else { return nil }
        return level
    }

    /// Turns the light off without saving 0 as the user's level. macOS ignores the brightness keys
    /// and automatic brightness from here until `restore(_:)`.
    func darken() {
        guard let client, client.responds(to: Self.setCommitSelector) else { return }
        let fn = unsafeBitCast(client.method(for: Self.setCommitSelector), to: SetBrightnessCommit.self)
        _ = fn(client, Self.setCommitSelector, 0, 0, false, keyboardID)
    }

    /// Puts the user's level back and saves it, which also hands control back to macOS.
    func restore(_ level: Float) {
        guard let client, level >= Self.lit else { return }
        let level = min(1, level)
        if client.responds(to: Self.setCommitSelector) {
            let fn = unsafeBitCast(client.method(for: Self.setCommitSelector), to: SetBrightnessCommit.self)
            _ = fn(client, Self.setCommitSelector, level, 0, true, keyboardID)
        } else if client.responds(to: Self.setSelector) {
            let fn = unsafeBitCast(client.method(for: Self.setSelector), to: SetBrightness.self)
            _ = fn(client, Self.setSelector, level, keyboardID)
        }
    }
}
