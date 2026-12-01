import CoreGraphics

/// 4-point spacing foundation plus the few semantic aliases screens actually repeat.
/// See docs/03-design-system.md §7 and PHASE_B1_DESIGN_FOUNDATION.md §4.
enum DSSpacing {
    static let s1: CGFloat = 4
    static let s2: CGFloat = 8
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    static let s5: CGFloat = 20
    static let s6: CGFloat = 24
    static let s8: CGFloat = 32
    static let s10: CGFloat = 40
    static let s12: CGFloat = 48
    static let s16: CGFloat = 64

    // MARK: Semantic aliases

    /// Default horizontal content margin on iPhone: Home, lists, editor, Settings.
    static let screenH: CGFloat = s5
    /// Vertical padding inside a note, folder, or settings row.
    static let rowVertical: CGFloat = s3
    /// Title to preview inside a row.
    static let rowInternal: CGFloat = s1
    /// Space above a section label, and between the label and its first row.
    static let sectionTop: CGFloat = s4
    static let sectionLabelBottom: CGFloat = s2

    /// Centered Mac prose / document column (M2.1). Text stays left-aligned inside.
    /// The Mac page column (`MacPage`) is this plus a 40-pt gutter on each side: 880.
    static let readingColumn: CGFloat = 800
}
