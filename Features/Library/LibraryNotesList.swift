import SwiftUI
import SwiftData

/// Unified library body: Projects (empty until M3) + standalone Notes.
///
/// Replaces the Home / All Notes dual-browser for the unified product (`RULES.md` §0a).
/// Note data semantics are unchanged — every live note is a standalone note until Projects exist.
struct LibraryNotesList: View {
    @Query(filter: #Predicate<Note> { $0.deletedAt == nil },
           sort: \Note.updatedAt, order: .reverse)
    private var notes: [Note]

    var onSelect: (Note) -> Void
    var onDelete: (Note) -> Void

    private var visible: [Note] { userVisibleNotes(notes) }

    var body: some View {
        List {
            Section {
                ProjectsEmptyState()
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(
                        top: DSSpacing.s1,
                        leading: DSSpacing.s4,
                        bottom: DSSpacing.s1,
                        trailing: DSSpacing.s4
                    ))
                    .listRowSeparator(.hidden)
            } header: {
                LibrarySectionHeader(title: "Projects")
            }

            Section {
                if visible.isEmpty {
                    Text("No notes yet")
                        .font(.ds.preview)
                        .foregroundStyle(Color.ds.textSecondary)
                        .listRowBackground(Color.ds.surface)
                        .accessibilityIdentifier("library-empty-notes")
                } else {
                    ForEach(visible) { note in
                        Button { onSelect(note) } label: {
                            NoteRow(note: note)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.ds.surface)
                        .listRowInsets(EdgeInsets(
                            top: DSSpacing.s1,
                            leading: DSSpacing.s4,
                            bottom: DSSpacing.s1,
                            trailing: DSSpacing.s4
                        ))
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) { onDelete(note) } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        .accessibilityIdentifier("library-note-\(note.id.uuidString)")
                    }
                }
            } header: {
                LibrarySectionHeader(title: "Notes")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.ds.groupedCanvas)
        .accessibilityIdentifier("library-list")
    }
}
