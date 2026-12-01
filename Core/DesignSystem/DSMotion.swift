import SwiftUI

/// Motion tokens. Prefer these over hardcoded timing. See docs/03-design-system.md §12.
///
/// Every animation goes through Reduce Motion: with it on, state changes still happen, they just
/// don't move. Use `dsAnimation(_:value:)` on views, or `DSMotion.resolved(_:reduceMotion:)` with
/// `withAnimation` where the caller reads `@Environment(\.accessibilityReduceMotion)` itself.
enum DSMotion {
    /// Hover, press, small state changes.
    static let fast = Animation.easeInOut(duration: 0.16)
    /// Banners appearing, panels and sections changing.
    static let standard = Animation.easeInOut(duration: 0.25)
    // `spring` was removed in B1: nothing used it.

    /// `animation`, or nil when Reduce Motion is on.
    static func resolved(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}

private struct DSReduceMotionAnimation<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: Value

    func body(content: Content) -> some View {
        content.animation(DSMotion.resolved(animation, reduceMotion: reduceMotion), value: value)
    }
}

extension View {
    /// `.animation(_:value:)` that honours Reduce Motion.
    func dsAnimation<Value: Equatable>(_ animation: Animation = DSMotion.standard, value: Value) -> some View {
        modifier(DSReduceMotionAnimation(animation: animation, value: value))
    }
}
