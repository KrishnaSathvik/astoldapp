import SwiftUI
import SwiftData

/// Mac note editor: centered reading column + AppKit structured body (M3.3 / M3.5).
/// Storage semantics stay plain `title` + `body` — same document format as iPhone.
///
/// One editor per note: the workspace gives it `.id(note.id)`, so switching notes tears this view down
/// (flushing *its own* note) and builds a fresh one, rather than one view's text being saved into the
/// next note's record.
struct MacNoteEditorView: View {
    @Bindable var note: Note
    @Environment(\.modelContext) private var context

    @State private var titleText: String = ""
    @State private var bodyText: String = ""
    @State private var saveTask: Task<Void, Never>?
    @State private var editorActions = MacBodyEditorActions()
    @State private var styleTick = 0
    @State private var readingTable: MacReadingTable?

    var body: some View {
        GeometryReader { geo in
            let horizontalGutter = DSSpacing.s8 * 2
            let columnWidth = min(DSSpacing.readingColumn, max(320, geo.size.width - horizontalGutter))

            HStack(spacing: 0) {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 0) {
                    TextField("Title", text: $titleText, axis: .vertical)
                        .font(.ds.editorTitle)
                        .foregroundStyle(Color.ds.textPrimary)
                        .textFieldStyle(.plain)
                        .padding(.bottom, DSSpacing.s3)
                        .onChange(of: titleText) { _, _ in scheduleSave() }

                    Text(note.updatedAt.formatted(date: .abbreviated, time: .omitted))
                        .font(.ds.dateLabel)
                        .foregroundStyle(Color.ds.textTertiary)
                        .padding(.bottom, DSSpacing.s6)

                    MacWritingToolbar(
                        current: {
                            _ = styleTick
                            return editorActions.current()
                        }(),
                        inCode: {
                            _ = styleTick
                            return editorActions.inCode()
                        }(),
                        onStyle: { style in
                            editorActions.apply(style)
                            styleTick &+= 1
                        }
                    )
                    .padding(.bottom, DSSpacing.s4)

                    MacBodyTextView(
                        text: $bodyText,
                        minHeight: 400,
                        actions: editorActions
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onChange(of: bodyText) { _, _ in
                        scheduleSave()
                        styleTick &+= 1
                    }
                }
                .padding(.horizontal, DSSpacing.s6)
                .padding(.top, DSSpacing.s10)
                .padding(.bottom, DSSpacing.s8)
                .frame(width: columnWidth, alignment: .leading)
                Spacer(minLength: 0)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(Color.ds.canvas)
        .navigationTitle(displayTitle)
        #if os(macOS)
        .navigationSubtitle(note.updatedAt.formatted(date: .abbreviated, time: .omitted))
        #endif
        .onAppear {
            loadFromNote()
            editorActions.onSelectionChange = { styleTick &+= 1 }
            editorActions.onOpenTable = { readingTable = MacReadingTable(table: $0) }
        }
        .onChange(of: note.body) { _, newBody in
            if bodyText.isEmpty, !newBody.isEmpty { bodyText = newBody }
        }
        .onDisappear {
            flushSave()
            discardIfEmpty()
        }
        .sheet(item: $readingTable) { item in
            MacTableReaderView(table: item.table) { readingTable = nil }
        }
        .focusedSceneValue(\.macEditorActions, editorActions)
        .accessibilityIdentifier("mac-note-editor")
    }

    private var displayTitle: String {
        let trimmed = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled" : trimmed
    }

    private func loadFromNote() {
        titleText = note.title ?? ""
        bodyText = note.body
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            persist()
        }
    }

    /// Commits an open table cell first, so leaving the note never drops the cell being typed in.
    private func flushSave() {
        saveTask?.cancel()
        if let committed = editorActions.commitPendingEdits() { bodyText = committed }
        persist()
    }

    private func persist() {
        let trimmedTitle = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        note.title = trimmedTitle.isEmpty ? nil : trimmedTitle
        note.body = bodyText
        let store = SwiftDataNoteStore(context: context)
        try? store.save(note)
    }

    private func discardIfEmpty() {
        let store = SwiftDataNoteStore(context: context)
        try? store.discardIfEmpty(note)
    }
}
