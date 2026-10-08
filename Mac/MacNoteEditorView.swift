import SwiftUI
import SwiftData

/// M1 Mac editor: title + body with autosave.
///
/// Structured editing (NSTextView, rich paste, code/tables) is M3. This pane proves the shared
/// SwiftData note loop: create → edit → save → reopen.
struct MacNoteEditorView: View {
    @Bindable var note: Note
    @Environment(\.modelContext) private var context

    @State private var titleText: String = ""
    @State private var bodyText: String = ""
    @State private var saveTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.s6) {
                TextField("Title", text: $titleText, axis: .vertical)
                    .font(.ds.editorTitle)
                    .foregroundStyle(Color.ds.textPrimary)
                    .textFieldStyle(.plain)
                    .onChange(of: titleText) { _, _ in scheduleSave() }

                Text(note.updatedAt.formatted(date: .abbreviated, time: .omitted))
                    .font(.ds.dateLabel)
                    .foregroundStyle(Color.ds.textTertiary)

                TextEditor(text: $bodyText)
                    .font(.ds.editorBody)
                    .foregroundStyle(Color.ds.textPrimary)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 420)
                    .onChange(of: bodyText) { _, _ in scheduleSave() }
            }
            .padding(.horizontal, DSSpacing.s8)
            .padding(.vertical, DSSpacing.s6)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Color.ds.canvas)
        .onAppear(perform: loadFromNote)
        .onChange(of: note.id) { _, _ in
            flushSave()
            loadFromNote()
        }
        .onDisappear {
            flushSave()
            discardIfEmpty()
        }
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
