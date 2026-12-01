import SwiftUI

/// The As Told mark — the same artwork as the app icon, so the brand reads identically on the icon,
/// the Welcome/About/Lock screens, and the marketing site (docs/03-design-system.md §0, RULES.md §4).
///
/// Shown in its original colours: a black tile and cream blades. It is not a template, so Dark Mode
/// does not recolour it.
struct FeatherMark: View {
    /// Height of the mark. The artwork is square.
    var size: CGFloat = 48

    var body: some View {
        Image("FeatherMark")
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

#Preview("Light") {
    FeatherMark(size: 72)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.ds.canvas)
}

#Preview("Dark") {
    FeatherMark(size: 72)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.ds.canvas)
        .preferredColorScheme(.dark)
}
