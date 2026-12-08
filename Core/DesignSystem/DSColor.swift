import SwiftUI

/// Semantic color roles backed by adaptive Asset Catalog colors (light, dark, and Increase Contrast
/// variants where the role carries text or a boundary). Never scatter `Color(hex:)` across views.
///
/// Direction (locked 2026-11-08): **Monochrome + Purposeful Accents.** Grounds, rows, text, and
/// selection are neutral. The four accents below are the only hues outside code highlighting.
/// Values, contrast measurements, and the accent policy: RULES.md §4 "Design tokens" and
/// docs/research/as-told-design-audit/PHASE_B1_DESIGN_FOUNDATION.md.
extension Color {
    enum ds {
        // MARK: Grounds

        /// Writing / editor ground. #FFFFFF / #000000.
        static let canvas = Color("Canvas")

        /// Library and grouped list ground. Same values as `canvas` today (#FFFFFF / #000000); kept as
        /// a separate role because a page of writing and a grouped list may diverge again.
        static let groupedCanvas = Color("GroupedCanvas")

        /// Elevated surface: grouped period surfaces, cards, popovers. #FFFFFF / #171717.
        static let surface = Color("SurfaceElevated")

        /// A quiet well one step off the ground: banners, inset strips, pressed rows.
        /// #F5F5F5 / #171717. Text on it must be `textPrimary` or `textSecondary`.
        static let surfaceSubtle = Color("SurfaceSubtle")

        /// Selected row / control fill. #EDEDED / #2A2A2A. `textSecondary` still clears 4.5:1 on it.
        static let selection = Color("SelectionFill")

        // (`sidebar` was removed in B1: its asset equalled `groupedCanvas` and nothing read it. The
        // Mac sidebar uses `groupedCanvas`.)

        // MARK: Lines

        /// Hairlines between rows. #E6E6E6 / #303030; Increase Contrast #8A8A8A / #7A7A7A.
        static let separator = Color("Separator")

        /// Outline of a surface or control (wells, cards, inputs). Same values as `separator`; a
        /// separate role so a control outline can strengthen without thickening every row divider.
        static let border = Color("Border")

        // MARK: Text — two readable levels

        /// Content and titles. #000000 / #FFFFFF.
        static let textPrimary = Color("TextPrimary")

        /// **All** readable supporting text: previews, metadata, dates, captions, placeholders that
        /// must be read. #6B6B6B / #A3A3A3 (≥ 4.5:1 on every neutral ground in both themes);
        /// Increase Contrast #3C3C3C / #D0D0D0.
        static let textSecondary = Color("TextSecondary")

        /// **Legacy — do not use for new text.** #A3A3A3 is 2.52:1 on white. Existing call sites are
        /// triaged screen by screen in B3–B6: readable text → `textSecondary`; disabled → `controlDisabled`;
        /// decorative strokes → `separator`/`border`. Increase Contrast lifts it to #5A5A5A / #B0B0B0.
        static let textTertiary = Color("TextTertiary")

        // MARK: States

        /// Disabled glyphs and labels, always paired with `.disabled(true)`. #8E8E8E / #707070
        /// (3.28 / 4.24 on canvas — exempt from text minimums, still ≥ 3:1 from enabled ink);
        /// Increase Contrast #666666 / #8A8A8A.
        static let controlDisabled = Color("ControlDisabled")

        /// Destructive actions (Delete, Remove). #B3261E / #FF6B60, 6.54 / 7.52 on canvas. System
        /// red is below 4.5:1 for text on white, so this replaces it for text and glyphs.
        static let destructive = Color("Destructive")

        // MARK: Ink

        /// Graphite ink for toggles, selected fills, and the primary button. #171717 / #F5F5F5.
        static let accent = Color("Accent")
        /// A switch's track when it is on. #171717 / #7A7A7A.
        ///
        /// Not `accent`: in dark mode `accent` is near-white #F5F5F5, and a switch knob is always white,
        /// so an on switch drew as a solid white pill with no visible knob. Mid-grey keeps the knob at
        /// 4.3:1 against the track and the on track clearly lighter than the system's off track.
        static let switchOn = Color("SwitchOn")
        /// Text and glyphs drawn on an `accent` fill. #FAFAFA / #171717.
        static let onAccent = Color("OnAccent")

        /// Link ink. A muted ink blue, quieter than browser blue but clearly not body text. #2B5C8F / #8DB5E2.
        static let link = Color("Link")

        /// Calendar interaction state (selected day fill, today ring, density dots). Graphite like
        /// `accent` since M2 (`0ba25e0`): selection is ink, not colour.
        static let calendarAccent = Color("CalendarAccent")

        // MARK: Purposeful accents — glyph only

        /// The four function accents. **Policy:** an accent may colour a control's *glyph* when the
        /// colour identifies that control's function (Calendar, Compose/New Note/New Folder,
        /// Profile/Settings, Voice). It may not colour text, note or folder rows, backgrounds,
        /// section labels, or decorative tiles. All four clear 3:1 (non-text) on every ground;
        /// sage and terracotta are below 4.5:1 in Light, which is why they never carry text.
        static let iconCalendar = Color("IconCalendar")     // sage       #4E8A76 / #86BCA9
        static let iconCompose = Color("IconCompose")       // slate      #314D63 / #8AA9BE
        static let iconProfile = Color("IconProfile")       // terracotta #BE6E52 / #D99C84
        static let iconVoice = Color("IconVoice")           // violet     #6B5E93 / #A99BD1

        // MARK: Code — a separate semantic concern

        /// Syntax colours for code blocks only. Not accents, not reusable elsewhere.
        static let codeSurface = Color("CodeSurface")
        static let codeKeyword = Color("CodeKeyword")
        static let codeString = Color("CodeString")
        static let codeComment = Color("CodeComment")
        static let codeNumber = Color("CodeNumber")
        static let codeType = Color("CodeType")
    }
}
