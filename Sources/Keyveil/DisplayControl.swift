import AppKit
import CoreGraphics
import IOKit.pwr_mgt

/// Display-level side effects of a cleaning session. Every change made here has a matching restore.
enum DisplayControl {
    // MARK: Built-in display

    static var builtInScreen: NSScreen? {
        NSScreen.screens.first { screen in
            guard let id = screen.displayID else { return false }
            return CGDisplayIsBuiltin(id) != 0
        }
    }

    /// Any display other than the built-in one is connected (also when mirrored or asleep:
    /// the online list counts every physical display, while NSScreen merges mirrored ones).
    static var hasExternalDisplay: Bool {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return false }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return false }
        return ids.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
    }

    // MARK: Brightness (DisplayServices, private Apple framework)

    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let displayServices: UnsafeMutableRawPointer? =
        dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)

    private static let getBrightnessFn: GetBrightness? = {
        guard let symbol = dlsym(displayServices, "DisplayServicesGetBrightness") else { return nil }
        return unsafeBitCast(symbol, to: GetBrightness.self)
    }()

    private static let setBrightnessFn: SetBrightness? = {
        guard let symbol = dlsym(displayServices, "DisplayServicesSetBrightness") else { return nil }
        return unsafeBitCast(symbol, to: SetBrightness.self)
    }()

    /// Brightness in 0...1, or nil if unavailable (API missing or display not supported).
    static func brightness(of display: CGDirectDisplayID) -> Float? {
        guard let getBrightnessFn else { return nil }
        var value: Float = 0
        return getBrightnessFn(display, &value) == 0 ? value : nil
    }

    @discardableResult
    static func setBrightness(_ value: Float, of display: CGDirectDisplayID) -> Bool {
        guard let setBrightnessFn else { return false }
        return setBrightnessFn(display, max(0, min(1, value))) == 0
    }

    // MARK: Keep display awake during the session

    static func preventDisplaySleep() -> IOPMAssertionID? {
        var assertionID: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Keyveil cleaning session" as CFString,
            &assertionID
        )
        return result == kIOReturnSuccess ? assertionID : nil
    }

    static func release(_ assertionID: IOPMAssertionID) {
        IOPMAssertionRelease(assertionID)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
