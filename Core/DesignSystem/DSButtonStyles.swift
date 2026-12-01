import SwiftUI

// Foundational button and row styles (Phase B1), adopted in B2. Each action role has exactly one
// implementation; call sites are listed in PHASE_B2_COMPONENTS.md §3.
// Standards: PHASE_B1_DESIGN_FOUNDATION.md §6. Cushn origin: CushnPrimaryButtonStyle,
// CushnTextButton, the HomeView icon-button recipe, RowPressStyle — adapted, not copied.

/// The one filled action on a surface (Welcome's Continue, a sheet's confirm on iPhone).
/// Graphite `accent` fill with `onAccent` label; never a function accent.
struct DSPrimaryButtonStyle: ButtonStyle {
    /// Stretch to the available width (iPhone forms) instead of hugging the label.
    var fillsWidth = false

    func makeBody(configuration: Configuration) -> some View {
        StyledBody(configuration: configuration, fillsWidth: fillsWidth)
    }

    private struct StyledBody: View {
        let configuration: Configuration
        let fillsWidth: Bool
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .font(.ds.action)
                .foregroundStyle(isEnabled ? Color.ds.onAccent : Color.ds.controlDisabled)
                .multilineTextAlignment(.center)
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, DSSpacing.s2)
                .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: minHeight)
                // Disabled is an outline, not a grey fill: `controlDisabled` on `selection` is only
                // 2.8:1, under the 3:1 a disabled control still needs to be seen (B2 measurement).
                .background(isEnabled ? Color.ds.accent : Color.clear,
                            in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay {
                    if !isEnabled {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(Color.ds.border, lineWidth: DSInteraction.borderWidth)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                // A filled button answers with a small scale, not a fade: fading the fill is what makes
                // it look switched off (Welcome, 2026). Reduce Motion keeps a slight dim instead.
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
                .opacity(configuration.isPressed && reduceMotion ? 0.9 : 1)
                .animation(DSMotion.resolved(DSMotion.fast, reduceMotion: reduceMotion),
                           value: configuration.isPressed)
        }

        #if os(macOS)
        private var minHeight: CGFloat { DSLayout.macControlHeight }
        private var horizontalPadding: CGFloat { DSSpacing.s4 }
        private var radius: CGFloat { DSRadius.control }
        #else
        private var minHeight: CGFloat { DSLayout.primaryButtonHeight }
        private var horizontalPadding: CGFloat { DSSpacing.s6 }
        private var radius: CGFloat { DSRadius.medium }
        #endif
    }
}

/// A quiet text action — Undo, Retry, Done, Select All, Delete in a strip; Cancel in a sheet header.
/// Primary ink (or `destructive` for a destructive role), full 44-pt target on iPhone whatever the
/// label's length.
struct DSTextButtonStyle: ButtonStyle {
    enum Weight {
        /// `textAction` (subheadline semibold): an action inside a banner or a selection strip.
        case strip
        /// `body` regular: Cancel in a sheet header, where the system convention is plain body text.
        case header
    }

    var weight: Weight = .strip

    func makeBody(configuration: Configuration) -> some View {
        StyledBody(configuration: configuration, weight: weight)
    }

    private struct StyledBody: View {
        let configuration: Configuration
        let weight: Weight
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(weight == .header ? .ds.editorBody : .ds.textAction)
                .foregroundStyle(ink)
                .opacity(configuration.isPressed ? 0.6 : 1)
                #if os(iOS)
                .frame(minWidth: DSLayout.touchTarget, minHeight: DSLayout.touchTarget)
                #endif
                .contentShape(Rectangle())
        }

        private var ink: Color {
            guard isEnabled else { return Color.ds.controlDisabled }
            return configuration.role == .destructive ? Color.ds.destructive : Color.ds.textPrimary
        }
    }
}

/// A glyph-only control. The glyph is neutral unless `tint` names the control's function accent
/// (Calendar sage, Compose slate, Profile terracotta, Voice violet) — never decoration.
/// iPhone: 44-pt hit area. Mac: 30-pt hit area with a hover plate. Callers keep their own
/// `accessibilityLabel`.
struct DSIconButtonStyle: ButtonStyle {
    var tint: Color = Color.ds.textPrimary

    func makeBody(configuration: Configuration) -> some View {
        StyledBody(configuration: configuration, tint: tint)
    }

    private struct StyledBody: View {
        let configuration: Configuration
        let tint: Color
        @Environment(\.isEnabled) private var isEnabled
        #if os(macOS)
        @State private var hovering = false
        #endif

        var body: some View {
            #if os(macOS)
            configuration.label
                .font(.body.weight(.medium))
                .foregroundStyle(isEnabled ? tint : Color.ds.controlDisabled)
                .frame(minWidth: DSLayout.macControlHeight, minHeight: DSLayout.macControlHeight)
                .background(hovering || configuration.isPressed ? Color.ds.selection : .clear,
                            in: RoundedRectangle(cornerRadius: DSRadius.control, style: .continuous))
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
            #else
            configuration.label
                .font(.title3.weight(.medium))
                .foregroundStyle(isEnabled ? tint : Color.ds.controlDisabled)
                .opacity(configuration.isPressed ? 0.6 : 1)
                .frame(minWidth: DSLayout.touchTarget, minHeight: DSLayout.touchTarget)
                .contentShape(Rectangle())
            #endif
        }
    }
}

/// A tappable note, folder, or settings row. Pressing tints the **background only**; the row's text
/// keeps full contrast. Rows stay flat — no card per row (RULES.md §4 Home).
struct DSRowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .background(configuration.isPressed ? Color.ds.surfaceSubtle : .clear)
    }
}
