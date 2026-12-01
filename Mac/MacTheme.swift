import AppKit
import SwiftUI

/// The Mac's function accents — the same four glyph colours iPhone uses, so New Note, voice, Calendar
/// and Settings read the same on both devices (`docs/03-design-system.md`).
///
/// **Accent policy (RULES.md §4, applied to the Mac in B6):** these colour a control's *glyph* only.
/// Never text, never a row background, a plate or a tile. Sidebar folder and note glyphs use sage
/// and slate so the library reads in both appearances; other row decoration stays `MacRowGlyph`.
enum MacTint {
    static let calendar = Color.ds.iconCalendar
    /// Creating things — New Note, New Folder — slate, as on iPhone (B2).
    static let compose = Color.ds.iconCompose
    /// Voice — violet.
    static let voice = Color.ds.iconVoice
    /// Settings (where the iPhone profile used to be) — terracotta.
    static let settings = Color.ds.iconProfile
    /// Sidebar folders — sage, the same family as Calendar, lighter in Dark.
    static let folder = Color.ds.iconCalendar
    /// Sidebar notes — slate, the same family as New Note, lighter in Dark.
    static let note = Color.ds.iconCompose
}

/// The neutral glyph ink for library rows (folders, notes) and page decoration (B6): readable
/// secondary ink, so the row's name stays the strongest thing on it.
enum MacRowGlyph {
    static let ink = Color.ds.textSecondary
}

/// The shared tile (`IconTile`, Core/DesignSystem) under its Mac name.
typealias MacIconTile = IconTile

/// A small “+” control for a sidebar section header. The glyph carries its function accent; the
/// plate is neutral and appears only on hover, press or keyboard focus (B6: no accent backgrounds).
struct MacAddButton: View {
    let symbol: String
    let tint: Color
    let help: String
    let identifier: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .frame(width: 26, height: 24)
        }
        .buttonStyle(MacPlateButtonStyle(tint: tint))
        .help(help)
        .accessibilityLabel(help)
        .accessibilityIdentifier(identifier)
    }
}

/// The Mac's quiet glyph control: function-accent (or neutral) glyph, a neutral `selection` plate on
/// hover, a stronger one while pressed, a focus ring while it has keyboard focus, and
/// `controlDisabled` ink when disabled. Hover is not animated under Reduce Motion.
struct MacPlateButtonStyle: ButtonStyle {
    var tint: Color = Color.ds.textPrimary

    func makeBody(configuration: Configuration) -> some View {
        StyledBody(configuration: configuration, tint: tint)
    }

    private struct StyledBody: View {
        let configuration: Configuration
        let tint: Color
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: DSRadius.control, style: .continuous)
            configuration.label
                .foregroundStyle(isEnabled ? tint : Color.ds.controlDisabled)
                .background(fill, in: shape)
                .overlay { if isFocused { shape.strokeBorder(Color.ds.accent, lineWidth: DSInteraction.focusRingWidth) } }
                .contentShape(shape)
                .onHover { hovering = $0 && isEnabled }
                .dsAnimation(DSMotion.fast, value: hovering)
        }

        private var fill: Color {
            guard isEnabled else { return .clear }
            if configuration.isPressed { return Color.ds.selection }
            return hovering ? Color.ds.selection.opacity(0.7) : .clear
        }
    }
}

/// `‹ Learning` above a note opened from a folder or the calendar: the way back, in the page itself.
/// Neutral ink (B6): it is navigation, not one of the four functions, so it carries no accent.
struct MacBackLink: View {
    let title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: "chevron.left")
                    .font(.caption.weight(.bold))
                Text(title)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
            }
            .padding(.horizontal, DSSpacing.s2)
            .frame(height: 24)
        }
        .buttonStyle(MacPlateButtonStyle(tint: Color.ds.textSecondary))
        .keyboardShortcut("[", modifiers: .command)
        .help("Back to \(title) (⌘[)")
        .accessibilityLabel("Back to \(title)")
        .accessibilityIdentifier("mac-back")
    }
}

/// A card that starts something: its function glyph, title, one line of what it does. Used where the
/// workspace is empty. The glyph keeps its function accent; the card, its border and its hover are
/// neutral (B6).
struct MacActionCard: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String
    var shortcut: String? = nil
    var identifier: String
    var action: () -> Void

    @State private var hovering = false
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DSRadius.medium, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                HStack {
                    Image(systemName: symbol)
                        .font(.title2.weight(.medium))
                        .foregroundStyle(tint)
                        .frame(height: 28)
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    if let shortcut {
                        Text(shortcut)
                            .font(.ds.preview)
                            .foregroundStyle(Color.ds.textSecondary)
                    }
                }
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.ds.textPrimary)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.ds.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            .padding(DSSpacing.s4)
            .frame(maxWidth: .infinity, minHeight: 136, maxHeight: 136, alignment: .topLeading)
            .background(hovering ? Color.ds.surfaceSubtle : Color.ds.surface, in: shape)
            .overlay(shape.strokeBorder(hovering ? Color.ds.textSecondary.opacity(0.5) : Color.ds.border,
                                        lineWidth: DSInteraction.borderWidth))
            .overlay { if isFocused { shape.strokeBorder(Color.ds.accent, lineWidth: DSInteraction.focusRingWidth) } }
            .contentShape(shape)
        }
        .buttonStyle(MacCardPressStyle())
        .onHover { hovering = $0 }
        .dsAnimation(DSMotion.fast, value: hovering)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
        .accessibilityIdentifier(identifier)
    }
}

/// A selected library row. Light mode is the black accent; dark mode uses the same token, which flips
/// to a light plate so the row stays readable.
struct MacSelectionPlate: View {
    var isSelected: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(isSelected ? Color.ds.accent : Color.clear)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
    }
}

/// The sidebar and search lists draw a selected row in the system accent (blue). This turns that
/// highlight off so `MacSelectionPlate` can paint the brand ink instead.
struct MacSourceListChrome: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        view.isHidden = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async {
            var host: NSView? = view
            for _ in 0..<8 {
                guard let current = host else { return }
                if let table = current.firstDescendant(of: NSTableView.self) {
                    if table.selectionHighlightStyle != .none {
                        table.selectionHighlightStyle = .none
                    }
                    return
                }
                host = current.superview
            }
        }
    }
}

private extension NSView {
    func firstDescendant<T: NSView>(of type: T.Type) -> T? {
        if let match = self as? T { return match }
        for subview in subviews {
            if let match = subview.firstDescendant(of: type) { return match }
        }
        return nil
    }
}

/// A card answers a press with a slight scale (a dim under Reduce Motion), never by fading its text.
private struct MacCardPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.9 : 1)
    }
}
