import SwiftUI

/// Compact iPhone library footer: Calendar and Settings only.
/// Search lives in the navigation header (M2.1) — not stacked here.
struct LibraryBottomBar: View {
    var onCalendar: () -> Void
    var onSettings: () -> Void

    var body: some View {
        HStack(spacing: DSSpacing.s2) {
            footerButton(title: "Calendar", systemImage: "calendar", action: onCalendar)
            footerButton(title: "Settings", systemImage: "gearshape", action: onSettings)
        }
        .padding(.horizontal, DSSpacing.s5)
        .padding(.top, DSSpacing.s2)
        .padding(.bottom, DSSpacing.s2)
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Color.ds.border.opacity(0.7))
                        .frame(height: DSInteraction.borderWidth)
                }
                .ignoresSafeArea(edges: .bottom)
        }
        .accessibilityElement(children: .contain)
    }

    private func footerButton(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .labelStyle(.titleAndIcon)
                .font(.ds.caption.weight(.medium))
                .foregroundStyle(Color.ds.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, DSSpacing.s2 + 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}
