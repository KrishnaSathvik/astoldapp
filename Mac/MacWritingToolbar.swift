import SwiftUI

/// Restrained Mac writing controls — same six `BlockStyle` actions as iPhone, no voice (M4).
struct MacWritingToolbar: View {
    var current: BlockStyle?
    var inCode: Bool
    var onStyle: (BlockStyle) -> Void

    private static let listShortcuts: [(BlockStyle, String)] = [
        (.bullet, "list.bullet"),
        (.numbered, "list.number"),
        (.checklist, "checklist")
    ]

    var body: some View {
        HStack(spacing: DSSpacing.s1) {
            if !inCode {
                styleMenu
                ForEach(Self.listShortcuts, id: \.0) { style, symbol in
                    Button { onStyle(style) } label: {
                        icon(symbol, selected: current == style)
                    }
                    .buttonStyle(.plain)
                    .help(style.name)
                    .accessibilityLabel(style.name)
                }
            } else {
                Text("Code")
                    .font(.ds.caption)
                    .foregroundStyle(Color.ds.textTertiary)
                    .padding(.horizontal, DSSpacing.s2)
                    // Same height as the controls, so the note does not jump when the caret enters code.
                    .frame(height: 28)
            }
        }
        .padding(.horizontal, DSSpacing.s2)
        .padding(.vertical, DSSpacing.s1)
        .background(.thinMaterial, in: Capsule())
    }

    private var styleMenu: some View {
        Menu {
            Picker("Style", selection: styleBinding) {
                ForEach([BlockStyle.paragraph, .heading, .subheading]) { style in
                    Text(style.name).tag(Optional(style))
                }
            }
            .pickerStyle(.inline)
        } label: {
            icon("textformat", selected: current == .heading || current == .subheading)
        }
        .help("Style")
        .accessibilityLabel("Style")
    }

    private func icon(_ symbol: String, selected: Bool) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(selected ? Color.ds.accent : Color.ds.textPrimary)
            .frame(width: 32, height: 28)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: DSRadius.small, style: .continuous)
                        .fill(Color.ds.accent.opacity(0.14))
                }
            }
            .contentShape(Rectangle())
    }

    private var styleBinding: Binding<BlockStyle?> {
        Binding(
            get: { current },
            set: { chosen in
                guard let chosen, chosen != current else { return }
                onStyle(chosen)
            }
        )
    }
}
