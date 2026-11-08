import CoreGraphics

/// 4-point spacing foundation. See docs/03-design-system.md §7.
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

    /// Default horizontal content margin.
    static let screenH: CGFloat = 20

    /// Centered Mac prose / document column (M2.1). Text stays left-aligned inside.
    static let readingColumn: CGFloat = 800
}
