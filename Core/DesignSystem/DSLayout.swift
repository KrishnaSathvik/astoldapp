import CoreGraphics

/// Control and structure sizes. Spacing lives in `DSSpacing`, radii in `DSRadius`, the Mac page
/// column in `MacPage`. See PHASE_B1_DESIGN_FOUNDATION.md §4.
enum DSLayout {
    /// Minimum hit area for any iPhone control (Apple HIG; RULES.md §4 Accessibility). A smaller
    /// visible glyph is fine — the frame and `contentShape` carry the 44.
    static let touchTarget: CGFloat = 44
    /// Intended size of the actions in an iPhone sheet header (B5). iOS draws a medium-detent sheet
    /// at about 96 % scale, so a 44-point control there measures about 42; designed at 48 it measures
    /// at least 44 at every detent. The sheet's title and layout are unchanged.
    static let sheetHeaderTarget: CGFloat = 48
    /// Visible size of an iPhone header glyph plate inside its 44-pt target.
    static let headerGlyph: CGFloat = 36
    /// Minimum height of an iPhone primary (filled) button.
    static let primaryButtonHeight: CGFloat = 50
    /// Height of a Mac push-style pill (folder New Note) and of a Mac icon button's hit area.
    static let macControlHeight: CGFloat = 30
    /// The Mac sidebar. **Fixed and protected** (RULES.md §0a, docs/11-unified-mac-ios.md): two
    /// panels, no resizing, no third column.
    static let macSidebarWidth: CGFloat = 270
    /// Hairline thickness for row separators. A border around a surface uses
    /// `DSInteraction.borderWidth` (1).
    static let hairline: CGFloat = 0.5
}
