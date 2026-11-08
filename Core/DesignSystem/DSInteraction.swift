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

/// Shared empty-state copy for folders. The stored model is still a project.
struct ProjectsEmptyState: View {
    var body: some View {
        Text("No folders yet")
            .font(.ds.noteBody)
            .foregroundStyle(Color.ds.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel("No folders yet")
    }
}

/// Section label used by both Mac sidebar and iPhone library.
struct LibrarySectionHeader: View {
    let title: String
    var tint: Color = Color.ds.textPrimary

    var body: some View {
        Text(title)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(tint)
            .textCase(.uppercase)
            .tracking(1.2)
            .padding(.top, DSSpacing.s4)
            .padding(.bottom, DSSpacing.s2)
    }
}

extension View {
    /// The library ground: white in light, black in dark, with a solid bar in that same color.
    func libraryPage() -> some View {
        #if os(iOS)
        background(Color.ds.groupedCanvas.ignoresSafeArea())
            .toolbarBackground(Color.ds.groupedCanvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        #else
        background(Color.ds.groupedCanvas.ignoresSafeArea())
        #endif
    }
}
