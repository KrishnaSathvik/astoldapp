import SwiftData
import SwiftUI

/// One folder's notes. Creating a folder lands here, and Back returns to every folder and the
/// standalone notes.
struct FolderNotesPage: View {
    let folderID: UUID
    @Binding var startWithNote: Bool
    var onSelect: (Note) -> Void
    var onDelete: (Note) -> Void
    var onNewNote: () -> Void

    @Query(filter: #Predicate<Note> { $0.deletedAt == nil },
           sort: \Note.updatedAt, order: .reverse)
    private var notes: [Note]

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil })
    private var projects: [Project]

    private var folderName: String {
        projects.first { $0.id == folderID }?.displayName ?? "Folder"
    }

    private var members: [Note] {
        userVisibleNotes(notes).filter { $0.projectID == folderID }
    }

    var body: some View {
        List {
            if members.isEmpty {
                Text("No notes in this folder")
                    .font(.ds.noteBody)
                    .foregroundStyle(Color.ds.textSecondary)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(members) { note in
                    Button { onSelect(note) } label: {
                        NoteRow(note: note)
                    }
                    .buttonStyle(DSRowPressStyle())
                    .listRowBackground(Color.clear)
                    .listRowInsets(LibraryNotesList.rowInsets)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) { onDelete(note) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                    .accessibilityIdentifier("folder-note-\(note.id.uuidString)")
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .libraryPage()
        .navigationTitle(folderName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onNewNote) {
                    Image(systemName: "square.and.pencil")
                        .foregroundStyle(Color.ds.iconCompose)
                }
                .accessibilityLabel("New note")
            }
        }
        .onAppear {
            guard startWithNote else { return }
            startWithNote = false
            onNewNote()
        }
        .accessibilityIdentifier("folder-notes")
    }
}
