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

    /// Sets the level. `commit: false` changes the light only: the level the user chose stays
    /// saved, and macOS's automatic keyboard brightness does not take it as a choice to learn
    /// from. The session's repeated zeroing must not be committed: committed every half second
    /// for a whole session, a 0 could stay behind as the user's level (the backlight then
    /// remained off later, after the session — reported 2026-12-28).
    func setBrightness(_ value: Float, commit: Bool = true) {
        guard let client else { return }
        let level = max(0, min(1, value))
        if client.responds(to: Self.setCommitSelector) {
            let fn = unsafeBitCast(client.method(for: Self.setCommitSelector), to: SetBrightnessCommit.self)
            _ = fn(client, Self.setCommitSelector, level, 0, commit, keyboardID)
        } else if client.responds(to: Self.setSelector) {
            let fn = unsafeBitCast(client.method(for: Self.setSelector), to: SetBrightness.self)
            _ = fn(client, Self.setSelector, level, keyboardID)
        }
    }
}
