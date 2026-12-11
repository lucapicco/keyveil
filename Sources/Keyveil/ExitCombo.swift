import Foundation

/// Predefined exit combinations: the same modifier on both sides of the keyboard.
/// Keys far apart are hard to press together by accident while wiping.
enum ExitCombo: String, CaseIterable, Identifiable {
    case command
    case option
    case shift

    var id: String { rawValue }

    // Device-dependent modifier bits (IOKit NX_DEVICE*KEYMASK).
    var masks: (left: UInt64, right: UInt64) {
        switch self {
        case .command: return (0x08, 0x10)
        case .option: return (0x20, 0x40)
        case .shift: return (0x02, 0x04)
        }
    }

    func isHeld(flags raw: UInt64) -> Bool {
        raw & masks.left != 0 && raw & masks.right != 0
    }

    var symbol: String {
        switch self {
        case .command: return "⌘"
        case .option: return "⌥"
        case .shift: return "⇧"
        }
    }

    /// e.g. "⌘ sinistro + ⌘ destro" (spoken by VoiceOver)
    var label: String { String(localized: "\(symbol) sinistro + \(symbol) destro") }

    var isRecommended: Bool { self == .command }
}
