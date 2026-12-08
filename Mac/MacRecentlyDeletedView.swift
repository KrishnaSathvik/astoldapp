import SwiftData
import SwiftUI

/// Recently Deleted, opened from the foot of the Mac sidebar (`RecentlyDeleted`).
///
/// A page like a folder: its notes at reading width, each with how long it has left, Restore beside
/// it and Delete Now in its menu. Delete Now and Delete All always ask first.
struct MacRecentlyDeletedView: View {
    @Environment(\.modelContext) private var context
    @Environment(SyncController.self) private var sync: SyncController?

    @Query(filter: #Predicate<Note> { $0.deletedAt != nil })
    private var deleted: [Note]

    @State private var restoration = NoteDeletion()
    @State private var removal = RecentlyDeletedRemoval()
    @State private var confirmingDelete: [Note] = []

    private var notes: [Note] { RecentlyDeleted.notes(deleted) }

    var body: some View {
        let notes = notes
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                MacPageHeader(title: "Recently Deleted", subtitle: RecentlyDeleted.explanation) {
                    if !notes.isEmpty {
                        Button("Delete All…", role: .destructive) { confirmingDelete = notes }
                            .accessibilityIdentifier("mac-recently-deleted-delete-all")
                    }
                }
                .padding(.bottom, MacPage.headerSpacing)

                if restoration.hasFailure {
                    SaveFailureBanner(message: restoration.failureMessage) { restoration.retry(in: context) }
                        .padding(.bottom, DSSpacing.s3)
                }
                if removal.hasFailure {
                    SaveFailureBanner(message: removal.failureMessage) { removal.retry(in: context, sync: sync) }
                        .padding(.bottom, DSSpacing.s3)
                }

                if notes.isEmpty {
                    Text("No recently deleted notes")
                        .font(.body)
                        .foregroundStyle(Color.ds.textSecondary)
                        .accessibilityIdentifier("mac-recently-deleted-empty")
                } else {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(notes, id: \.id) { note in
                            row(note)
                        }
                    }
                    .padding(.horizontal, -DSSpacing.s3)
                }
            }
            .padding(.horizontal, MacPage.horizontalPadding)
            .padding(.top, MacPage.topPadding)
            .padding(.bottom, DSSpacing.s10)
            .frame(maxWidth: MacPage.maxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Color.ds.canvas)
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
        .accessibilityIdentifier("mac-recently-deleted")
    }

    private func row(_ note: Note) -> some View {
        HStack(alignment: .center, spacing: DSSpacing.s4) {
            VStack(alignment: .leading, spacing: 2) {
                MacNoteListRow(note: note, showsDate: false)
                Text(RecentlyDeleted.remainingLabel(for: note))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.ds.textSecondary)
                    .padding(.horizontal, DSSpacing.s3)
                    .padding(.bottom, DSSpacing.s2)
            }
            Button("Restore") { restoration.restore(note, in: context) }
                .accessibilityLabel("Restore \(MacNoteSummary(note).title)")
                .accessibilityIdentifier("mac-recently-deleted-restore-\(note.id.uuidString)")
            Menu {
                Button("Delete Now…", role: .destructive) { confirmingDelete = [note] }
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("More for \(MacNoteSummary(note).title)")
        }
        .padding(.trailing, DSSpacing.s3)
        .contextMenu {
            Button("Restore") { restoration.restore(note, in: context) }
            Button("Delete Now…", role: .destructive) { confirmingDelete = [note] }
        }
        .accessibilityIdentifier("mac-recently-deleted-\(note.id.uuidString)")
    }
}
