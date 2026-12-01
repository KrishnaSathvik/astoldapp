import SwiftUI

/// The one feedback strip (B2.3): a short sentence and one text action. Undo after a delete and
/// Retry after a failed save are the same component, so they can't drift apart.
///
/// Flat and neutral: `surfaceSubtle` well, hairline `border`, radius 12, `supporting` text in
/// `textPrimary`, the action in `DSTextButtonStyle` (44-pt target on iPhone). No accent, and no
/// destructive red — neither Undo nor Retry destroys anything. A failure carries a neutral glyph so
/// it doesn't rely on colour. At accessibility sizes the action moves under the sentence instead of
/// squeezing it. See PHASE_B2_COMPONENTS.md §1.
struct DSFeedbackBanner: View {
    enum Kind {
        /// Something happened and can be reversed (Undo).
        case confirmation
        /// Something didn't happen and can be tried again (Retry).
        case failure
    }

    let kind: Kind
    let message: String
    let actionTitle: String
    let actionIdentifier: String
    /// Floats over scrolling content (Undo), so it takes a soft lift; inline strips (Retry) don't.
    var floating = false
    var action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: DSSpacing.s3))
        layout {
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s2) {
                if kind == .failure {
                    Image(systemName: "exclamationmark.circle")
                        .font(.ds.supporting.weight(.semibold))
                        .foregroundStyle(Color.ds.textPrimary)
                        .accessibilityHidden(true)
                }
                Text(message)
                    .font(.ds.supporting)
                    .foregroundStyle(Color.ds.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button(actionTitle, action: action)
                .buttonStyle(DSTextButtonStyle())
                .fixedSize()
                .accessibilityIdentifier(actionIdentifier)
        }
        .padding(.leading, DSSpacing.s4)
        #if os(macOS)
        .padding(.trailing, DSSpacing.s4)
        .padding(.vertical, DSSpacing.s2)
        #else
        // The text action's own 44-pt frame supplies the rest of the trailing and vertical room.
        .padding(.trailing, DSSpacing.s2)
        .padding(.vertical, DSSpacing.s1)
        #endif
        .background(Color.ds.surfaceSubtle, in: RoundedRectangle(cornerRadius: DSRadius.medium, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.medium, style: .continuous)
                .strokeBorder(Color.ds.border, lineWidth: DSLayout.hairline)
        )
        .shadow(color: .black.opacity(floating ? 0.06 : 0), radius: 8, y: 2)
        .padding(.horizontal, DSSpacing.screenH)
        .accessibilityElement(children: .contain)
    }
}

/// Small, temporary "Note deleted   Undo" banner. See docs/03-design-system.md §4.10.
struct UndoBanner: View {
    var message: String = "Note deleted"
    var onUndo: () -> Void

    var body: some View {
        DSFeedbackBanner(kind: .confirmation, message: message, actionTitle: "Undo",
                         actionIdentifier: "undo-banner-action", floating: true, action: onUndo)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
