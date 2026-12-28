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

    // Every change is committed, as the brightness slider does. The temporary mode (`commit: false`)
    // was tried in 1.0.2–1.0.4 and dropped: macOS then ignored the brightness slider after a session.
    // So 0 is saved while cleaning; to keep it from outliving the session:
    // - it is written only when the keyboard is lit, normally once per session;
    // - only a lit level is ever put back. macOS can report 0 while it is holding the light off
    //   itself (idle, screen asleep), and that 0 is not the user's choice.

    /// Below this the keyboard counts as dark.
    private static let lit: Float = 0.01

    /// Current level if the keyboard is lit, nil if it is dark or the API is unavailable.
    func litLevel() -> Float? {
        guard let level = brightness(), level >= Self.lit else { return nil }
        return level
    }

    /// Turns the light off. Call `restore(_:)` with the previous level when done.
    func darken() { set(0) }

    /// Puts the user's level back.
    func restore(_ level: Float) {
        guard level >= Self.lit else { return }
        set(min(1, level))
    }

    private func set(_ level: Float) {
        guard let client else { return }
        if client.responds(to: Self.setCommitSelector) {
            let fn = unsafeBitCast(client.method(for: Self.setCommitSelector), to: SetBrightnessCommit.self)
            _ = fn(client, Self.setCommitSelector, level, 0, true, keyboardID)
        } else if client.responds(to: Self.setSelector) {
            let fn = unsafeBitCast(client.method(for: Self.setSelector), to: SetBrightness.self)
            _ = fn(client, Self.setSelector, level, keyboardID)
        }
    }
}
