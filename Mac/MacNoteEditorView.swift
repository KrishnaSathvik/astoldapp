import SwiftUI
import SwiftData

/// Mac note editor: centered reading column + AppKit structured body (M3.3).
/// Storage semantics stay plain `title` + `body` — same document format as iPhone.
struct MacNoteEditorView: View {
    @Bindable var note: Note
    @Environment(\.modelContext) private var context

    @State private var titleText: String = ""
    @State private var bodyText: String = ""
    @State private var saveTask: Task<Void, Never>?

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
                        .padding(.bottom, DSSpacing.s8)

                    // Body scrolls inside AppKit — do not nest another SwiftUI ScrollView.
                    MacBodyTextView(text: $bodyText, minHeight: 400)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onChange(of: bodyText) { _, _ in scheduleSave() }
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
        .onAppear(perform: loadFromNote)
        .onChange(of: note.id) { _, _ in
            flushSave()
            loadFromNote()
        }
        .onChange(of: note.body) { _, newBody in
            // External seed / store updates can arrive after first appear.
            if bodyText.isEmpty, !newBody.isEmpty { bodyText = newBody }
        }
        .onDisappear {
            flushSave()
            discardIfEmpty()
        }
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

    private func flushSave() {
        saveTask?.cancel()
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
