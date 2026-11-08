import SwiftUI

/// The Mac's colour roles — the same four tints the approved iPhone library uses, so a folder, a note,
/// voice and Settings read the same on both devices. Never new colours: these are the shared
/// `Icon*` tokens (`docs/03-design-system.md`).
enum MacTint {
    /// Folders, Calendar — sage.
    static let folder = Color.ds.iconCalendar
    static let calendar = Color.ds.iconCalendar
    /// Notes and composing — slate.
    static let note = Color.ds.iconCompose
    /// Voice — violet.
    static let voice = Color.ds.iconVoice
    /// Settings (where the iPhone profile used to be) — terracotta.
    static let settings = Color.ds.iconProfile
}

/// The shared tile (`IconTile`, Core/DesignSystem) under its Mac name.
typealias MacIconTile = IconTile

/// A small tinted “+” square, for adding to a sidebar section. Large enough to find, quiet until hovered.
struct MacAddButton: View {
    let symbol: String
    let tint: Color
    let help: String
    let identifier: String
    var action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(hovering ? Color.ds.canvas : tint)
                .frame(width: 24, height: 22)
                .background(
                    hovering ? tint : tint.opacity(0.14),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(DSMotion.fast, value: hovering)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityIdentifier(identifier)
    }
}

/// `‹ Learning` above a note opened from a folder or the calendar: the way back, in the page itself.
struct MacBackLink: View {
    let title: String
    var action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 11, weight: .bold))
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(MacTint.note)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(
                MacTint.note.opacity(hovering ? 0.14 : 0.07),
                in: Capsule()
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .keyboardShortcut("[", modifiers: .command)
        .help("Back to \(title) (⌘[)")
        .accessibilityLabel("Back to \(title)")
        .accessibilityIdentifier("mac-back")
    }
}

/// A filled, tinted pill for the one main action of a workspace (New Note in a folder).
struct MacTintedButtonStyle: ButtonStyle {
    var tint: Color = MacTint.note

    func makeBody(configuration: Configuration) -> some View {
        StyledBody(configuration: configuration, tint: tint)
    }

    private struct StyledBody: View {
        let configuration: ButtonStyleConfiguration
        let tint: Color
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: .semibold))
                // The page colour on the tint: white on slate in light, black on pale slate in dark.
                .foregroundStyle(Color.ds.canvas)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(
                    tint.opacity(configuration.isPressed ? 0.75 : (hovering ? 0.9 : 1)),
                    in: Capsule()
                )
                .contentShape(Capsule())
                .onHover { hovering = $0 }
        }
    }
}

/// A card that starts something: tile, title, one line of what it does. Used where the workspace is empty.
struct MacActionCard: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String
    var shortcut: String? = nil
    var identifier: String
    var action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                HStack {
                    MacIconTile(symbol: symbol, tint: tint, size: 34)
                    Spacer(minLength: 0)
                    if let shortcut {
                        Text(shortcut)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.ds.textTertiary)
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
            .background(Color.ds.surface, in: RoundedRectangle(cornerRadius: DSRadius.medium, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: DSRadius.medium, style: .continuous)
                    .strokeBorder(hovering ? tint.opacity(0.55) : Color.ds.border, lineWidth: 1)
            )
            .shadow(color: .black.opacity(hovering ? 0.06 : 0), radius: 8, y: 2)
            .contentShape(RoundedRectangle(cornerRadius: DSRadius.medium, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(DSMotion.fast, value: hovering)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
        .accessibilityIdentifier(identifier)
    }
}
