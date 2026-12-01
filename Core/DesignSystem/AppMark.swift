import SwiftUI

/// Brand mark = the app-icon tile + serif wordmark logotype.
/// The serif is a brand logotype only, NOT a UI text font. See RULES.md §4, docs/03-design-system.md §0.
struct AppMark: View {
    var showsWordmark = true
    var markSize: CGFloat = 64

    var body: some View {
        VStack(spacing: DSSpacing.s4) {
            FeatherMark(size: markSize)
            if showsWordmark {
                Text("As Told")
                    .font(.ds.wordmark)
                    .foregroundStyle(Color.ds.textPrimary)
            }
        }
    }
}

#Preview { AppMark().frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.ds.canvas) }
