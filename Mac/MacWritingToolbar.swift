import SwiftUI

/// Restrained Mac writing controls — the same six `BlockStyle` actions as iPhone, and the microphone.
struct MacWritingToolbar: View {
    var current: BlockStyle?
    var inCode: Bool
    var onStyle: (BlockStyle) -> Void
    /// Whether this build can transcribe (`MacTranscriptionConfig`). When it cannot, the microphone is
    /// shown disabled with the reason, never as a control that records a thought it cannot keep.
    var voiceEnabled: Bool = false
    /// No caret in the body: the transcript will be appended to the end of the note.
    var appendsToEnd: Bool = true
    var onVoice: () -> Void = {}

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
            Divider().frame(height: 16).padding(.horizontal, DSSpacing.s1)
            // Voice is a writing control, available in code too — dictating into a fence inserts the
            // words literally, exactly as on iPhone.
            Button(action: onVoice) {
                Image(systemName: "mic")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(voiceEnabled ? Color.ds.textPrimary : Color.ds.textTertiary)
                    .frame(width: 32, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!voiceEnabled)
            .help(voiceEnabled ? "Record (⌥⌘R)" : MacTranscriptionConfig.unavailableHelp)
            .accessibilityLabel("Record")
            .accessibilityHint(appendsToEnd
                ? "Records your voice and adds the words to the end of this note"
                : "Records your voice and adds the words where the cursor is")
            .accessibilityIdentifier("mac-note-voice-button")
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
