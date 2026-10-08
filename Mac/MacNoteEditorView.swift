import SwiftUI
import SwiftData

/// M2.1 Mac editor chrome: centered reading column, generous spacing, autosave.
/// Structured NSTextView editing arrives in M3 — storage semantics stay plain `title` + `body`.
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

            ScrollView {
                // ScrollView content is leading-hugging by default; force full width so the
                // reading column can center inside the workspace.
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

                        TextEditor(text: $bodyText)
                            .font(.ds.editorBody)
                            .foregroundStyle(Color.ds.textPrimary)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: max(520, geo.size.height - 220))
                            .onChange(of: bodyText) { _, _ in scheduleSave() }
                    }
                    .padding(.horizontal, DSSpacing.s6)
                    .padding(.top, DSSpacing.s10)
                    .padding(.bottom, DSSpacing.s16)
                    .frame(width: columnWidth, alignment: .leading)
                    Spacer(minLength: 0)
                }
                .frame(minWidth: geo.size.width)
            }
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
