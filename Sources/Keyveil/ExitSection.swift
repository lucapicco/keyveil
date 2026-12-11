import SwiftUI

// MARK: - Shared pieces

/// Flat keycap in the line style of the drawings: thin outline, no depth. When `isPressed`
/// it fills with the ink colour (white on the dark cleaning screens). One style everywhere.
struct Keycap: View {
    let symbol: String
    var side: String? = nil
    var isPressed = false
    var large = false
    /// Between the two: the keyboard-only badge.
    var medium = false

    private var size: CGFloat { large ? Theme.Size.keycapLarge : (medium ? Theme.Size.keycapMedium : Theme.Size.keycap) }
    private var radius: CGFloat { large ? Theme.Radius.keycapLarge : (medium ? Theme.Radius.keycapMedium : Theme.Radius.keycap) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        VStack(spacing: 0) {
            Text(symbol)
                .font(large ? Theme.Font.keycapLarge : (medium ? Theme.Font.keycapMedium : Theme.Font.keycap))
            if let side {
                Text(side)
                    .font(large ? Theme.Font.keycapLargeSide : (medium ? Theme.Font.keycapMediumSide : Theme.Font.keycapSide))
                    .foregroundStyle(isPressed ? Theme.Color.onInk.opacity(0.6) : Theme.Color.inkSecondary)
            }
        }
        .foregroundStyle(isPressed ? Theme.Color.onInk : Theme.Color.ink)
        .frame(width: size, height: size)
        .background(shape.fill(isPressed ? Theme.Color.ink : Color.clear))
        .overlay(shape.strokeBorder(isPressed ? Theme.Color.ink : Theme.Color.deviceLineInactive,
                                    lineWidth: Theme.Stroke.hairline))
        .animation(Theme.Motion.toggle, value: isPressed)
    }
}

/// "[⌘ sx] + [⌘ dx]"
struct ComboKeycaps: View {
    let combo: ExitCombo
    var isPressed = false
    var large = false
    var medium = false

    var body: some View {
        HStack(spacing: large || medium ? Theme.Spacing.s : Theme.Spacing.xs) {
            Keycap(symbol: combo.symbol, side: String(localized: "sx", comment: "Left key"), isPressed: isPressed, large: large, medium: medium)
            Text("+").font(large ? Theme.Font.overlayTitle : (medium ? Theme.Font.overlaySecondarySmall : Theme.Font.label)).foregroundStyle(Theme.Color.inkSecondary)
            Keycap(symbol: combo.symbol, side: String(localized: "dx", comment: "Right key"), isPressed: isPressed, large: large, medium: medium)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(combo.label)
    }
}

/// Three-option picker drawn in the app's style (⌘ / ⌥ / ⇧): soft orange thumb on the chosen one.
struct ComboPicker: View {
    @Binding var selection: ExitCombo
    private let radius = Theme.Radius.picker
    /// Fill of the chosen option (overridable only for comparisons).
    var thumbColor: Color = Theme.Color.accentSoft
    @Namespace private var thumb

    var body: some View {
        HStack(spacing: 0) {
            ForEach(ExitCombo.allCases) { combo in
                let isOn = combo == selection
                Button {
                    withAnimation(Theme.Motion.toggle) { selection = combo }
                } label: {
                    Text(combo.symbol)
                        .font(Theme.Font.pickerSymbol)
                        .foregroundStyle(isOn ? Theme.Color.ink : Theme.Color.inkSecondary)
                        .frame(width: Theme.Size.pickerSegment, height: Theme.Size.pickerHeight)
                        .background {
                            // The chosen option is an inset rounded thumb that slides between
                            // options, never touching the outer frame.
                            if isOn {
                                RoundedRectangle(cornerRadius: Theme.Radius.concentric(outer: radius, gap: Theme.Size.pickerInset))
                                    .fill(thumbColor)
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(combo.label)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(Theme.Size.pickerInset)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.exitBox)
                .strokeBorder(Theme.Color.hairline, lineWidth: Theme.Stroke.hairline)
        )
    }
}

// MARK: - Exit box

/// Compact one-row box before the CTA: how to bring everything back, the two keys,
/// and the picker to change them. Secondary to the CTA, so it stays low and quiet.
struct ExitBox: View {
    @Binding var combo: ExitCombo

    var body: some View {
        HStack(spacing: Theme.Spacing.l) {
            Text("Tasti per riattivare il Mac")
                .font(Theme.Font.exitBoxTitle)
            Spacer(minLength: Theme.Spacing.s)
            HStack(spacing: Theme.Spacing.xs) {
                Keycap(symbol: combo.symbol, side: String(localized: "sx", comment: "Left key"), medium: true)
                Text("+").font(Theme.Font.overlaySecondarySmall).foregroundStyle(Theme.Color.inkSecondary)
                Keycap(symbol: combo.symbol, side: String(localized: "dx", comment: "Right key"), medium: true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(combo.label)
            ComboPicker(selection: $combo)
        }
        .padding(.horizontal, Theme.Size.exitBoxPaddingH)
        .padding(.vertical, Theme.Size.exitBoxPaddingV)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.exitBox)
                .strokeBorder(Theme.Color.hairline, lineWidth: Theme.Stroke.hairline)
        )
    }
}

