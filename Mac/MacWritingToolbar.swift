import SwiftUI

/// The Mac's writing controls — the same six `BlockStyle` actions as iPhone, and the microphone — as
/// one slim row that belongs to the page rather than floating over it.
///
/// `Aa` opens a small chooser that shows Body, Heading and Subheading in their own type, so the choice
/// is made by looking, not by reading a menu. Lists and checklist stay one click away.
struct MacWritingToolbar: View {
    var current: BlockStyle?
    var inCode: Bool
    var onStyle: (BlockStyle) -> Void
    /// Whether this build can transcribe (`MacTranscriptionConfig`). When it cannot, the microphone is
    /// shown disabled with the reason, never as a control that records a thought it cannot keep.
    var voiceEnabled: Bool = false
    /// No caret in the body: the transcript will be appended to the end of the note.
    var appendsToEnd: Bool = true
    /// A recording is under way; the controls wait for it.
    var isRecording: Bool = false
    var onVoice: () -> Void = {}

    @State private var choosingStyle = false

    static let height: CGFloat = 28
    private static let listShortcuts: [(BlockStyle, String)] = [
        (.bullet, "list.bullet"),
        (.numbered, "list.number"),
        (.checklist, "checklist")
    ]

    var body: some View {
        HStack(spacing: 2) {
            if inCode {
                Text("Code")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.ds.textSecondary)
                    .padding(.horizontal, DSSpacing.s2)
                    .frame(height: Self.height)
                    .accessibilityLabel("Caret is in a code block")
            } else {
                Button { choosingStyle.toggle() } label: {
                    HStack(spacing: 3) {
                        Text("Aa")
                            .font(.system(size: 14, weight: .semibold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .bold))
                            // Relative to the label's ink, so it stays legible on the selected plate.
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 7)
                }
                .buttonStyle(MacToolbarButtonStyle(isOn: choosingStyle || current == .heading || current == .subheading))
                .popover(isPresented: $choosingStyle, arrowEdge: .bottom) {
                    MacTextStyleChooser(current: current) { style in
                        choosingStyle = false
                        if style != current { onStyle(style) }
                    }
                }
                .help("Text Style")
                .accessibilityLabel("Text style")
                .accessibilityValue(current.map(MacTextStyleChooser.label(for:)) ?? "Body")
                .accessibilityAddTraits(current == .heading || current == .subheading ? .isSelected : [])
                .accessibilityIdentifier("mac-style-button")

                ForEach(Self.listShortcuts, id: \.0) { style, symbol in
                    Button { onStyle(style) } label: {
                        Image(systemName: symbol)
                            .font(.system(size: 13, weight: .medium))
                            .frame(width: 28)
                    }
                    .buttonStyle(MacToolbarButtonStyle(isOn: current == style))
                    .help(style.name)
                    .accessibilityLabel(style.name)
                    .accessibilityAddTraits(current == style ? .isSelected : [])
                }
            }

            Rectangle()
                .fill(Color.ds.separator)
                .frame(width: 1, height: 14)
                .padding(.horizontal, DSSpacing.s2)

            // Voice is a writing control, available in code too — dictating into a fence inserts the
            // words literally, exactly as on iPhone.
            Button(action: onVoice) {
                Image(systemName: isRecording ? "waveform" : "mic.fill")
                    .font(.system(size: 13, weight: .medium))
                    // Violet names the function; on the recording plate it takes the plate's ink.
                    .foregroundStyle(!voiceEnabled ? Color.ds.controlDisabled
                                     : (isRecording ? Color.ds.onAccent : MacTint.voice))
                    .frame(width: 28)
            }
            .buttonStyle(MacToolbarButtonStyle(isOn: isRecording))
            .disabled(!voiceEnabled || isRecording)
            .help(voiceEnabled ? "Record into Note (⌥⌘R)" : MacTranscriptionConfig.unavailableHelp)
            .accessibilityLabel("Record")
            .accessibilityHint(appendsToEnd
                ? "Records your voice and adds the words to the end of this note"
                : "Records your voice and adds the words where the cursor is")
            .accessibilityIdentifier("mac-note-voice-button")
        }
        .disabled(isRecording)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Writing tools")
        .accessibilityIdentifier("mac-writing-toolbar")
    }
}

/// A small square-ish control: quiet until hovered; when it is the current style, an `accent` plate
/// with an `onAccent`, semibold glyph — the iPhone toolbar's selected state (B5), so both platforms
/// read the same. The former `selection` plate measured ~1.1:1 against the page.
struct MacToolbarButtonStyle: ButtonStyle {
    var isOn: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        StyledBody(configuration: configuration, isOn: isOn)
    }

    private struct StyledBody: View {
        let configuration: ButtonStyleConfiguration
        let isOn: Bool
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: DSRadius.control, style: .continuous)
            configuration.label
                .foregroundStyle(ink)
                .fontWeight(isOn ? .semibold : nil)
                .frame(minWidth: 28, minHeight: MacWritingToolbar.height)
                .background(fill, in: shape)
                .overlay { if isFocused { shape.strokeBorder(Color.ds.accent, lineWidth: DSInteraction.focusRingWidth) } }
                .contentShape(shape)
                .onHover { hovering = $0 && isEnabled }
        }

        private var ink: Color {
            if isOn { return Color.ds.onAccent }
            return isEnabled ? Color.ds.textPrimary : Color.ds.controlDisabled
        }

        private var fill: Color {
            if isOn { return Color.ds.accent.opacity(configuration.isPressed ? 0.85 : 1) }
            if configuration.isPressed { return Color.ds.selection }
            return hovering ? Color.ds.selection.opacity(0.55) : .clear
        }
    }
}

/// Body, Heading and Subheading, each drawn in the type it applies, with its Format-menu shortcut.
struct MacTextStyleChooser: View {
    var current: BlockStyle?
    var onChoose: (BlockStyle) -> Void

    static let choices: [BlockStyle] = [.paragraph, .heading, .subheading]

    static func label(for style: BlockStyle) -> String {
        switch style {
        case .paragraph: return "Body"
        case .heading: return "Heading"
        case .subheading: return "Subheading"
        default: return style.name
        }
    }

    private static func font(for style: BlockStyle) -> Font {
        switch style {
        case .heading: return Font(MacStructuredTextStyle.headingFont())
        case .subheading: return Font(MacStructuredTextStyle.subheadingFont())
        default: return Font(MacStructuredTextStyle.bodyFont())
        }
    }

    private static func shortcut(for style: BlockStyle) -> String {
        guard let key = MacFormatCommands.shortcuts.first(where: { $0.style == style })?.key else { return "" }
        return "⇧⌘" + String(key.character).uppercased()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Self.choices) { style in
                MacTextStyleRow(
                    title: Self.label(for: style),
                    font: Self.font(for: style),
                    shortcut: Self.shortcut(for: style),
                    isCurrent: (current ?? .paragraph) == style
                ) { onChoose(style) }
            }
        }
        .padding(6)
        .frame(width: 248)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Text style")
        .accessibilityIdentifier("mac-style-chooser")
    }
}

private struct MacTextStyleRow: View {
    let title: String
    let font: Font
    let shortcut: String
    let isCurrent: Bool
    var action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: DSSpacing.s2) {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .opacity(isCurrent ? 1 : 0)
                    .frame(width: 12)
                Text(title)
                    .font(font)
                    .foregroundStyle(Color.ds.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: DSSpacing.s3)
                Text(shortcut)
                    .font(.ds.preview)
                    .foregroundStyle(Color.ds.textSecondary)
            }
            .padding(.horizontal, DSSpacing.s2)
            .padding(.vertical, 7)
            .background(
                hovering ? Color.ds.selection : Color.clear,
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(title)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("mac-style-\(title.lowercased())")
    }
}
