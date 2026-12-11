import Foundation
import ObjectiveC

/// Keyboard backlight level through CoreBrightness' `KeyboardBrightnessClient` (private Apple API).
/// Every call is guarded: if the class or a selector is missing, the operation is skipped.
final class KeyboardBacklight {
    private typealias GetBrightness = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias SetBrightness = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool

    private static let getSelector = NSSelectorFromString("brightnessForKeyboard:")
    private static let setSelector = NSSelectorFromString("setBrightness:forKeyboard:")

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

    func setBrightness(_ value: Float) {
        guard let client, client.responds(to: Self.setSelector) else { return }
        let fn = unsafeBitCast(client.method(for: Self.setSelector), to: SetBrightness.self)
        _ = fn(client, Self.setSelector, max(0, min(1, value)), keyboardID)
    }
}
