import SwiftUI

/// Shared interaction tokens for selection, hover, focus, and borders.
/// Platform chrome applies these; content surfaces stay quiet.
enum DSInteraction {
    /// Recommended hairline for panels and inset wells.
    static let borderWidth: CGFloat = 1

    /// Focus ring width for keyboard-focused controls on Mac.
    static let focusRingWidth: CGFloat = 2

    static var border: some ShapeStyle { Color.ds.border }
    static var selection: some ShapeStyle { Color.ds.selection }
    static var separator: some ShapeStyle { Color.ds.separator }

    /// Soft panel stroke used on Mac sidebar and settings wells.
    static func panelStroke(cornerRadius: CGFloat = DSRadius.medium) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(Color.ds.border, lineWidth: borderWidth)
    }
}

/// Shared empty-state copy and layout for Projects (persistence arrives in M3).
///
/// Compact by default on both platforms — a one-line cue, not a large placeholder card.
struct ProjectsEmptyState: View {
    var compact: Bool = true

    var body: some View {
        Text(compact
             ? "No projects yet"
             : "No projects yet. They arrive in a later update.")
            .font(.ds.caption)
            .foregroundStyle(Color.ds.textTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel("No projects yet")
            .accessibilityHint("Projects arrive in a later update.")
    }
}

/// Section label used by both Mac sidebar and iPhone library.
struct LibrarySectionHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.ds.caption.weight(.semibold))
            .foregroundStyle(Color.ds.textTertiary)
            .textCase(.uppercase)
            .tracking(0.6)
    }
}
