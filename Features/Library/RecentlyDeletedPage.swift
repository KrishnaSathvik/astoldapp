import SwiftData
import SwiftUI

/// Recently Deleted, opened from the foot of the library (`RecentlyDeleted`).
///
/// The same rows as the library, each with how long it has left. A tap asks what to do with the
/// note; a swipe or a long-press does it directly. Delete Now always asks first, because nothing
/// brings a note back after it.
struct RecentlyDeletedPage: View {
    @Environment(\.modelContext) private var context
    @Environment(SyncController.self) private var sync: SyncController?

    @Query(filter: #Predicate<Note> { $0.deletedAt != nil })
    private var deleted: [Note]

    @State private var restoration = NoteDeletion()
    @State private var removal = RecentlyDeletedRemoval()
    /// The note whose tap asked "Restore or Delete Now?".
    @State private var chosen: Note?
    /// Notes waiting on the Delete Now confirmation.
    @State private var confirmingDelete: [Note] = []

    private var notes: [Note] { RecentlyDeleted.notes(deleted) }

    var body: some View {
        let notes = notes
        List {
            Text(RecentlyDeleted.explanation)
                .font(.ds.caption)
                .foregroundStyle(Color.ds.textSecondary)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(LibraryNotesList.rowInsets)

            if notes.isEmpty {
                Text("No recently deleted notes")
                    .font(.ds.noteBody)
                    .foregroundStyle(Color.ds.textSecondary)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(LibraryNotesList.rowInsets)
                    .accessibilityIdentifier("recently-deleted-empty")
            } else {
                ForEach(notes) { note in
                    row(note)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .libraryPage()
        .navigationTitle("Recently Deleted")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !notes.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Delete All", role: .destructive) { confirmingDelete = notes }
                        .buttonStyle(DSTextButtonStyle())
                        .accessibilityIdentifier("recently-deleted-delete-all")
                }
            }
        }
        .safeAreaInset(edge: .top) {
            if restoration.hasFailure {
                SaveFailureBanner(message: restoration.failureMessage) { restoration.retry(in: context) }
            }
            if removal.hasFailure {
                SaveFailureBanner(message: removal.failureMessage) { removal.retry(in: context, sync: sync) }
            }
        }
        .confirmationDialog(
            chosen.map { RecentlyDeletedPage.name(of: $0) } ?? "",
            isPresented: Binding(get: { chosen != nil }, set: { if !$0 { chosen = nil } }),
            titleVisibility: .visible,
            presenting: chosen
        ) { note in
            Button("Restore") { restore(note) }
            Button("Delete Now", role: .destructive) { confirmingDelete = [note] }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(
            confirmingDelete.count > 1 ? "Delete \(confirmingDelete.count) Notes Now?" : "Delete This Note Now?",
            isPresented: Binding(get: { !confirmingDelete.isEmpty },
                                 set: { if !$0 { confirmingDelete = [] } }),
            titleVisibility: .visible
        ) {
            Button(confirmingDelete.count > 1 ? "Delete All Now" : "Delete Now", role: .destructive) {
                removal.deleteNow(confirmingDelete, in: context, sync: sync)
                confirmingDelete = []
            }
            Button("Cancel", role: .cancel) { confirmingDelete = [] }
        } message: {
            Text(RecentlyDeleted.deleteNowWarning)
        }
        .accessibilityIdentifier("recently-deleted")
    }

    private func row(_ note: Note) -> some View {
        Button { chosen = note } label: {
            VStack(alignment: .leading, spacing: 0) {
                NoteRow(note: note)
                    .padding(.bottom, -DSSpacing.s2)
                Text(RecentlyDeleted.remainingLabel(for: note))
                    .font(.ds.caption)
                    .foregroundStyle(Color.ds.textSecondary)
                    .padding(.bottom, DSSpacing.s3)
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(RecentlyDeleted.remainingLabel(for: note))
            .accessibilityHint("Shows Restore and Delete Now")
        }
        .buttonStyle(DSRowPressStyle())
        .listRowBackground(Color.clear)
        .listRowInsets(LibraryNotesList.rowInsets)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { restore(note) } label: {
                Label("Restore", systemImage: "arrow.uturn.backward")
            }
            // Not `accent`: near-white in dark mode, and the swipe label is white.
            .tint(Color.ds.switchOn)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) { confirmingDelete = [note] } label: {
                Label("Delete Now", systemImage: "trash")
            }
        }
        .contextMenu {
            Button("Restore", systemImage: "arrow.uturn.backward") { restore(note) }
            Button("Delete Now", systemImage: "trash", role: .destructive) { confirmingDelete = [note] }
        }
        .accessibilityAction(named: "Restore") { restore(note) }
        .accessibilityAction(named: "Delete Now") { confirmingDelete = [note] }
        .accessibilityIdentifier("recently-deleted-\(note.id.uuidString)")
    }

    private func restore(_ note: Note) {
        restoration.restore(note, in: context)
    }

    /// The dialog's title: the note's own title, else its first visible line.
    static func name(of note: Note) -> String {
        if let title = normalizedTitle(note.title) { return title }
        let first = StructuredTextExport.previewLines(note.body).first { !$0.isEmpty } ?? ""
        return first.isEmpty ? "Deleted note" : first
    }
}
