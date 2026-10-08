import SwiftUI

/// Semantic color accessors backed by adaptive Asset Catalog colors.
/// Never scatter Color(hex:) across views. See docs/03-design-system.md §5,
/// docs/11-unified-mac-ios.md (M2 monochrome), and RULES.md §4 / §0a.
extension Color {
    enum ds {
        /// Writing / editor ground.
        static let canvas = Color("Canvas")

        /// Library and grouped list ground (distinct from the writing page).
        static let groupedCanvas = Color("GroupedCanvas")

        /// Sidebar / secondary chrome ground (Mac sidebar, inset panels).
        static let sidebar = Color("Sidebar")

        static let surface = Color("SurfaceElevated")

        /// Hairline separators and subtle borders.
        static let separator = Color("Separator")
        static let border = Color("Border")

        /// Selected row / control fill (light and dark each designed, not inverted).
        static let selection = Color("SelectionFill")

        static let textPrimary = Color("TextPrimary")
        static let textSecondary = Color("TextSecondary")
        static let textTertiary = Color("TextTertiary")

        /// Brand / mark ink — monochrome in the unified product.
        static let accent = Color("Accent")
        static let onAccent = Color("OnAccent")

        /// Link ink. Remains a quiet graphite rather than browser blue.
        static let link = Color("Link")

        static let codeSurface = Color("CodeSurface")
        static let codeKeyword = Color("CodeKeyword")
        static let codeString = Color("CodeString")
        static let codeComment = Color("CodeComment")
        static let codeNumber = Color("CodeNumber")
        static let codeType = Color("CodeType")

        /// Header action glyphs — graphite monochrome (unified M2). Colour no longer distinguishes
        /// controls; position and SF Symbol do. Asset names kept for call-site stability.
        static let iconProfile = Color("IconProfile")
        static let iconCalendar = Color("IconCalendar")
        static let iconCompose = Color("IconCompose")
        static let iconVoice = Color("IconVoice")

        /// Calendar interaction state (selected day, today ring, density dots) — monochrome.
        static let calendarAccent = Color("CalendarAccent")
    }
}
