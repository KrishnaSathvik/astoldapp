import CoreGraphics

/// Corner radii — only where controls, wells, and sheets need shape. Never one per note.
/// Pills (voice capsule, back link) use `Capsule()`, not a radius. See docs/03-design-system.md §8.
enum DSRadius {
    /// Small Mac controls: add buttons, segmented wells, hover plates (replaces literal 6 and 7).
    static let control: CGFloat = 6
    /// Thumbnails, small chips.
    static let small: CGFloat = 8
    /// Banners, wells, cards, the primary button, Home's grouped period surface.
    static let medium: CGFloat = 12
    /// Sheets and large surfaces.
    static let large: CGFloat = 18
    // `xl` (24) was removed in B1: nothing used it.
}
