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
        // Secondary ink: a state, not content — it must not read like a note's title (B3).
        Text("No folders yet")
            .font(.ds.noteBody)
            .foregroundStyle(Color.ds.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel("No folders yet")
    }
}

/// The one section label (B2.1): iPhone library, Move and New Folder covers, the iCloud sheet,
/// Settings, and the Mac sidebar. Sentence case in `Font.ds.sectionLabel` (iOS 15 / Mac 11, follows
/// Dynamic Type), neutral `textPrimary`, never an accent, exposed to VoiceOver as a heading.
///
/// It draws only the label. Callers that need an accessory (the library's More menu, the Mac
/// sidebar's “+” buttons) put it beside the header in their own `HStack`, so the label never owns a
/// control and stays a plain heading in the accessibility tree.
struct DSSectionHeader: View {
    enum Spacing {
        /// `sectionTop` above, `sectionLabelBottom` below — a label above a group of rows.
        case list
        /// The Mac sidebar's tighter rhythm (8 above, 2 below) inside a source list.
        case sidebar
        /// No outer padding — the caller's stack already spaces it (Settings).
        case none
    }

    let title: String
    var spacing: Spacing = .list

    init(_ title: String, spacing: Spacing = .list) {
        self.title = title
        self.spacing = spacing
    }

    var body: some View {
        Text(title)
            .font(.ds.sectionLabel)
            .foregroundStyle(Color.ds.textPrimary)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, top)
            .padding(.bottom, bottom)
    }

    private var top: CGFloat {
        switch spacing {
        case .list: DSSpacing.sectionTop
        case .sidebar: DSSpacing.s2
        case .none: 0
        }
    }

    private var bottom: CGFloat {
        switch spacing {
        case .list: DSSpacing.sectionLabelBottom
        case .sidebar: 2
        case .none: 0
        }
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
