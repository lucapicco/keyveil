import SwiftUI

// Note: @State is a macro in this SDK and its plugin ships only with Xcode, not the
// Command Line Tools. View state therefore lives in ObservableObjects.
struct ContentView: View {
    @ObservedObject var session: CleaningSession

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Size.sectionGap) {
            header
                .padding(.bottom, Theme.Size.headerExtraGap) // more room between title and devices
            devices
            VStack(spacing: Theme.Size.panelGap) {
                ExitBox(combo: $session.exitCombo)
                startSection
            }
        }
        .padding(.horizontal, Theme.Size.windowPadding)
        .padding(.bottom, Theme.Size.windowPadding)
        .padding(.top, Theme.Size.windowPaddingTop)
        .frame(width: Theme.Size.compactColumnsWidth)
        // Extends under the (hidden) title bar: no strip of a different colour at the top.
        .background(Theme.Color.background.ignoresSafeArea())
        .foregroundStyle(Theme.Color.ink)
    }

    /// Two exclusive modes, same MacBook in both panels. Selecting one zooms into a macro of
    /// what gets switched off (screen + keys, or keys only), which fills with orange dots.
    private var devices: some View {
        HStack(alignment: .top, spacing: Theme.Size.panelGap) {
            ModeOption(title: String(localized: "Schermo e tastiera"), mode: .screenAndKeyboard, selection: $session.mode,
                       isAvailable: session.screensAllowStart) { isSelected in
                MacBookMacro(subject: .screenAndKeyboard, isSelected: isSelected)
            }
            ModeOption(title: String(localized: "Solo tastiera"), mode: .keyboardOnly, selection: $session.mode,
                       isAvailable: session.screensAllowStart) { isSelected in
                MacBookMacro(subject: .keyboard, isSelected: isSelected)
            }
        }
        .fixedSize(horizontal: false, vertical: true) // equal-height panels
    }

    // MARK: Header: question + sphere on the right

    private var header: some View {
        // Question on the left; the sphere stands apart on the right, on the panels' edge.
        HStack(alignment: .center) {
            Text("Cosa vuoi pulire oggi?")
                .font(Theme.Font.question)
                .foregroundStyle(Theme.Color.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            CleaningIcon(size: Theme.Size.headerSphere)
        }
    }


    // MARK: Primary action

    /// One primary action. Without the Accessibility permission (first launch) it asks for it;
    /// once granted it starts the session.
    private var startSection: some View {
        VStack(spacing: Theme.Spacing.s) {
            if session.hasPermission {
                Button("Avvia pulizia") { session.start() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(!session.canStart)
            } else {
                Button("Consenti accesso") { explainPermissionThenRequest() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .accessibilityHint("Apre Impostazioni di Sistema")
            }

            // Always present, one line: the layout never jumps when the message changes.
            Text(startHint)
                .font(Theme.Font.label)
                .foregroundStyle(session.errorMessage != nil ? Theme.Color.warning : Theme.Color.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .contentTransition(.opacity)
                .animation(Theme.Motion.toggle, value: startHint)
        }
        .frame(maxWidth: .infinity)
    }

    /// Recent macOS versions follow the switch with strong, generic warnings («it can see
    /// everything you type»…). Saying so first, and what Keyveil really does, keeps people from
    /// giving up halfway. A native sheet: the standard way to confirm before an action on the Mac.
    private func explainPermissionThenRequest() {
        let alert = NSAlert()
        alert.messageText = String(localized: "Gli avvisi di macOS sono generici")
        alert.informativeText = String(localized: "Sono uguali per ogni app con questo permesso. Keyveil blocca solo tastiera e trackpad mentre pulisci: non registra i tasti e non si collega a internet. Il codice è pubblico.")
        alert.addButton(withTitle: String(localized: "Continua"))
        alert.addButton(withTitle: String(localized: "Annulla"))
        let proceed = { (response: NSApplication.ModalResponse) in
            if response == .alertFirstButtonReturn { InputBlocker.requestPermission() }
        }
        if let window = NSApp.keyWindow ?? NSApp.windows.first(where: \.isVisible) {
            alert.beginSheetModal(for: window, completionHandler: proceed)
        } else {
            proceed(alert.runModal())
        }
    }

    /// Status line under the CTA: last error, why it's disabled, or what will happen.
    private var startHint: String {
        if let error = session.errorMessage { return error }
        if !session.hasBuiltInScreen { return String(localized: "Keyveil funziona su un MacBook con il coperchio aperto.") }
        if session.hasExternalScreen { return String(localized: "Scollega il monitor esterno per usare Keyveil.") }
        if !session.hasPermission { return String(localized: "Serve una sola volta, per bloccare tastiera e trackpad.") }
        switch session.mode {
        case .screenAndKeyboard: return String(localized: "Lo schermo diventa nero e si bloccano tastiera e trackpad.")
        case .keyboardOnly: return String(localized: "Si bloccano tastiera e trackpad.")
        }
    }
}

// MARK: - Mode panel

/// One of the two exclusive cleaning modes. Selected = these devices go off during the session.
struct ModeOption<Drawing: View>: View {
    let title: String
    let mode: CleaningMode
    @Binding var selection: CleaningMode
    /// False when nothing can be started (no built-in display): the card is dimmed and can't be
    /// chosen; the line under the main button says why.
    var isAvailable = true
    @ViewBuilder let drawing: (Bool) -> Drawing

    /// Selected and usable: a card that can't be used shows its resting state.
    private var isSelected: Bool { selection == mode && isAvailable }
    @Environment(\.drawingWellColor) private var wellColor

    var body: some View {
        Button {
            withAnimation(Theme.Motion.toggle) { selection = mode }
        } label: {
            content
            .padding(Theme.Size.panelPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.panel)
                    .strokeBorder(
                        // The orange dots in the drawing and the round mark already say "selected":
                        // the border only firms up slightly, in the drawing line colour.
                        isSelected ? Theme.Color.deviceLine : Theme.Color.hairline,
                        lineWidth: Theme.Stroke.hairline
                    )
            )
            // Drawings may bleed to the panel edge: keep them inside the rounded frame.
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.panel))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isAvailable)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    /// The drawing sits in its own box (tinted background, no border): zooming stays inside it
    /// instead of running into the card's edges.
    /// Same edges as the title row: one inset (`panelPadding`) for the whole card.
    private var drawingArea: some View {
        drawing(isSelected)
            .frame(maxWidth: .infinity)
            .frame(height: Theme.Size.columnsDrawingHeight)
            .background(wellColor)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.well))
    }

    private var titleText: some View {
        Text(title).font(Theme.Font.compactPanelTitle)
    }

    /// Name and mark on top, drawing below.
    private var content: some View {
        VStack(alignment: .leading, spacing: Theme.Size.panelTitleGap) {
            // Name + round mark; the state is shown by the mark, the border and the dots in
            // the drawing (and read out by VoiceOver as "selected").
            HStack(alignment: .center) {
                titleText
                Spacer()
                SelectionMark(isSelected: isSelected)
            }
            drawingArea
                .opacity(isAvailable ? 1 : Theme.Opacity.unavailable)
        }
    }

}

/// Round selection mark: quiet outline when off; orange disc with a centre dot when on.
/// Round, not square, because the two modes exclude each other.
struct SelectionMark: View {
    let isSelected: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.Color.accent)
                .opacity(isSelected ? 1 : 0)
            Circle()
                .strokeBorder(isSelected ? Theme.Color.accent : Theme.Color.deviceLineInactive, lineWidth: Theme.Stroke.hairline)
            Circle()
                .fill(Theme.Color.onAccent)
                .frame(width: Theme.Size.selectionMark * 0.375, height: Theme.Size.selectionMark * 0.375)
                .scaleEffect(isSelected ? 1 : 0.3)
                .opacity(isSelected ? 1 : 0)
                .animation(Theme.Motion.checkmark, value: isSelected)
        }
        .frame(width: Theme.Size.selectionMark, height: Theme.Size.selectionMark)
    }
}

// MARK: - Primary button

private struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Font.cta)
            .foregroundStyle(isEnabled ? Theme.Color.onInk : Theme.Color.onDisabled)
            .frame(maxWidth: .infinity)
            .frame(height: Theme.Size.compactCtaHeight)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.button)
                    .fill(isEnabled ? Theme.Color.ink : Theme.Color.disabledFill)
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Rectangle())
    }
}

