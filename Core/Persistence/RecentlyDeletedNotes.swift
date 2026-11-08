import SwiftData
import SwiftUI

/// Notes soft-deleted inside the retention window, with Restore. Nothing here hard-deletes early.
struct RecentlyDeletedNotes: View {
    @Environment(\.modelContext) private var context
    @State private var restoration = NoteDeletion()

    @Query(filter: #Predicate<Note> { $0.deletedAt != nil })
    private var notes: [Note]

    private var ordered: [Note] {
        notes.sorted { ($0.deletedAt ?? .distantPast) > ($1.deletedAt ?? .distantPast) }
    }

    var body: some View {
        if ordered.isEmpty {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                if restoration.hasFailure {
                    SaveFailureBanner(message: restoration.failureMessage) { restoration.retry(in: context) }
                }
                Text("Recently Deleted")
                    .font(.ds.caption)
                    .foregroundStyle(Color.ds.textSecondary)
                ForEach(ordered, id: \.id) { note in
                    HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s3) {
                        Text(label(note))
                            .font(.ds.preview)
                            .foregroundStyle(Color.ds.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: DSSpacing.s3)
                        Button("Restore") { restore(note) }
                            .buttonStyle(.borderless)
                            .font(.ds.caption)
                            .accessibilityHint("Puts this note back in your library")
                    }
                }
            }
            .padding(.top, DSSpacing.s3)
            .accessibilityIdentifier("recently-deleted")
        }
    }

    private func label(_ note: Note) -> String {
        if let title = note.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            return title
        }
        let line = note.body.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? ""
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Deleted note" : trimmed
    }

    private func restore(_ note: Note) {
        restoration.restore(note, in: context)
    }
}
