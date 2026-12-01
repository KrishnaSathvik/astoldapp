import SwiftUI

/// Semantic type roles, shared by iPhone and Mac. System San Francisco only; every role is a text
/// style, so it follows Dynamic Type on iPhone and the platform's own scale on Mac (where `.largeTitle`
/// is 26, `.title3` 15, `.body` 13, `.subheadline` 11). A screen names what its text *is*, not a size.
/// See RULES.md §4 "Design tokens" and PHASE_B1_DESIGN_FOUNDATION.md §3.
///
/// - Serif appears only in `wordmark`. Monospace only in `code` and `timer`.
/// - Hierarchy comes from size and weight — no tracking, no forced uppercase (section labels are
///   sentence case, decided 2026-11-08).
extension Font {
    enum ds {
        // MARK: Page

        /// Page title: Home "Today", Calendar month, Mac page headers. iOS 34 / Mac 26, bold.
        static let pageTitle = Font.system(.largeTitle, weight: .bold)
        /// Compatibility name for `pageTitle`.
        static let homeTitle = pageTitle

        /// A period or day heading inside a page (Yesterday, a calendar day). iOS 20 / Mac 15.
        static let groupTitle = Font.system(.title3, weight: .semibold)

        /// A section label above a group of rows or settings (Folders, Notes, Appearance).
        /// Sentence case, `textPrimary` or `textSecondary` — never an accent. iOS 15 / Mac 11.
        static let sectionLabel = Font.system(.subheadline, weight: .semibold)

        // MARK: Rows

        /// A note or folder row's title — a name the writer chose. iOS 17 / Mac 13.
        static let noteTitle = Font.system(.body, weight: .semibold)
        /// A **titleless** note's excerpt on a Home row — the whole row, since there is no title.
        ///
        /// **Regular at body size** (2026-08-31). Semibold and then medium were both tried, and both
        /// were the same mistake in different amounts: any extra weight on a body line reads as a
        /// heading, and a column of voice transcripts then looks like a list of names nobody wrote.
        /// Size carries the emphasis instead — it is the row's entire content, so it reads at body
        /// size, drawn in `textSecondary` so it stays plainly subordinate to a title somebody chose
        /// without ever looking disabled (RULES.md §1).
        static let noteBody = Font.system(.body)
        /// Body excerpt under a title; supporting text in banners and settings rows. iOS 15 / Mac 11.
        static let preview = Font.system(.subheadline)
        static let supporting = preview

        // MARK: Editor

        /// The note's optional title. **One step above the first heading** (B1, 2026-11-12): iOS
        /// `.title` 28 semibold over a `.title2` 22 heading, so a title never reads as an H1. Mac sets
        /// its title field at 26 bold over a 17-pt heading. Rendering only — stored text is unchanged.
        static let editorTitle = Font.system(.title, weight: .semibold)
        static let editorBody = Font.system(.body)
        /// The date above a note. iOS 12 / Mac 10, semibold.
        static let dateLabel = Font.system(.caption, weight: .semibold)

        // MARK: Metadata & actions

        /// Low-level metadata (counts, timestamps in lists).
        static let caption = Font.system(.caption)
        /// The label of a primary (filled) button.
        static let action = Font.system(.body, weight: .semibold)
        /// A quiet text action (Undo, Retry, Cancel in a strip). Inherits the 44-pt target from
        /// `DSTextButtonStyle`, not from its type size.
        static let textAction = Font.system(.subheadline, weight: .semibold)

        // MARK: Special faces

        /// Code blocks. Monospaced body.
        static let code = Font.system(.body, design: .monospaced)
        /// Recording timers and changing counts: tabular so digits don't shift as they tick.
        static let timer = Font.system(.body).monospacedDigit()
        /// The brand wordmark — the **only** serif in the product (RULES.md §4 "Brand mark").
        static let wordmark = Font.system(.largeTitle, design: .serif)
    }
}

/// A fixed design size that still follows Dynamic Type, but stops at a cap — Cushn's
/// `ScaledTitleFont` idea. For glyphs inside a known frame and for display titles that would otherwise
/// overflow a phone at accessibility sizes. On Mac there is no Dynamic Type, so it renders at `size`.
struct DSScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let maxSize: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design

    init(size: CGFloat, relativeTo style: Font.TextStyle, maxSize: CGFloat,
         weight: Font.Weight, design: Font.Design) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
        self.maxSize = max(size, maxSize)
        self.weight = weight
        self.design = design
    }

    func body(content: Content) -> some View {
        content.font(.system(size: min(size, maxSize), weight: weight, design: design))
    }
}

extension View {
    /// See `DSScaledFont`. `maxSize` is clamped to at least `size`, so the cap never shrinks text.
    func dsScaledFont(size: CGFloat, relativeTo style: Font.TextStyle = .body, maxSize: CGFloat,
                      weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(DSScaledFont(size: size, relativeTo: style, maxSize: maxSize, weight: weight, design: design))
    }
}
