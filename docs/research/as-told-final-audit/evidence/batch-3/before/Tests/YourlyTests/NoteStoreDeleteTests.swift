import Testing
import Foundation
import SwiftData
@testable import Yourly

@MainActor
struct NoteStoreDeleteTests {
    private func makeStore() throws -> (SwiftDataNoteStore, ModelContext) {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Note.self, configurations: config)
        let context = ModelContext(container)
        return (SwiftDataNoteStore(context: context), context)
    }

    private func allNotes(_ context: ModelContext) throws -> [Note] {
        try context.fetch(FetchDescriptor<Note>())
    }

    @Test func undoDeleteRestoresExactly() throws {
        let (store, _) = try makeStore()
        let n = try store.createDraft()
        n.title = "Keeper"; n.body = "body text"
        try store.save(n)
        let created = n.createdAt

        try store.delete(n)
        #expect(try store.recent(limit: 40, before: nil).isEmpty)

        try store.undoDelete(n)
        let restored = try store.recent(limit: 40, before: nil)
        #expect(restored.count == 1)
        #expect(restored.first?.title == "Keeper")
        #expect(restored.first?.body == "body text")
        #expect(restored.first?.createdAt == created)
        #expect(restored.first?.deletedAt == nil)
    }

    @Test func purgeRemovesSoftDeletedKeepsLive() throws {
        let (store, context) = try makeStore()
        let live = try store.createDraft(); live.body = "live"; try store.save(live)
        let gone = try store.createDraft(); gone.body = "gone"; try store.save(gone)
        try store.delete(gone)
        gone.deletedAt = Date().addingTimeInterval(-(DeletionRetention.interval + 60))
        try context.save()

        try store.purgeDeleted()

        let remaining = try allNotes(context)
        #expect(remaining.count == 1)
        #expect(remaining.first?.body == "live")
    }

    @Test func aRecentDeletionSurvivesTheLaunchPurge() throws {
        let (store, context) = try makeStore()
        let gone = try store.createDraft(); gone.body = "still here"; try store.save(gone)
        try store.delete(gone)

        try store.purgeDeleted()

        #expect(try allNotes(context).count == 1)
        #expect(try allNotes(context).first?.deletedAt != nil)
    }

    @Test func purgeWithNothingDeletedIsNoop() throws {
        let (store, context) = try makeStore()
        let n = try store.createDraft(); n.body = "x"; try store.save(n)
        try store.purgeDeleted()
        #expect(try allNotes(context).count == 1)
    }
}

@MainActor
struct NoteDeletionFailureTests {
    private enum Failure: Error { case injected }

    @Test func failedDeleteAndRestoreRetryAcrossDiskReopen() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("notes.store")
        let id = UUID()
        try autoreleasepool {
            let container = try ModelContainer(for: Note.self, configurations:
                ModelConfiguration(url: url, cloudKitDatabase: .none))
            let context = ModelContext(container); context.autosaveEnabled = false
            let note = Note(); note.id = id; note.title = "  తెలుగు हिन्दी 🪶  "; note.body = "Exact words"
            context.insert(note); try context.save()
            var fail = true
            let deletion = NoteDeletion { note, context, change in
                switch change {
                case .delete: note.deletedAt = Date(timeIntervalSince1970: 1_700_000_000)
                case .restore: note.deletedAt = nil
                }
                if fail { throw Failure.injected }
                try context.save()
            }
            #expect(!deletion.delete(note, in: context))
            #expect(note.deletedAt == nil)
            #expect(deletion.pending == nil)
            #expect(deletion.hasFailure)
            fail = false; deletion.retry(in: context)
            #expect(note.deletedAt != nil)
            #expect(deletion.pending?.id == id)
            let deletedAt = note.deletedAt
            fail = true
            #expect(!deletion.undo(in: context))
            #expect(note.deletedAt == deletedAt)
            #expect(deletion.pending?.id == id)
            #expect(deletion.hasFailure)
            fail = false; deletion.retry(in: context)
            #expect(!deletion.hasFailure)
            #expect(deletion.pending == nil)
        }
        let reopened = try ModelContainer(for: Note.self, configurations:
            ModelConfiguration(url: url, cloudKitDatabase: .none))
        let note = try #require(ModelContext(reopened).fetch(FetchDescriptor<Note>()).first)
        #expect(note.id == id)
        #expect(note.deletedAt == nil)
        #expect(note.title == "  తెలుగు हिन्दी 🪶  ")
        #expect(note.body == "Exact words")
    }

    @Test func partialBatchAcknowledgesOnlySavedNotesAndPreparationCanBlock() throws {
        let container = try ModelContainer(for: Note.self, configurations:
            ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = ModelContext(container); context.autosaveEnabled = false
        let first = Note(); first.body = "One"
        let second = Note(); second.body = "Two"
        context.insert(first); context.insert(second); try context.save()
        var blocked = true
        var fail = true
        var writes = 0
        let deletion = NoteDeletion { note, context, _ in
            writes += 1
            note.deletedAt = Date(timeIntervalSince1970: 1_700_000_000)
            if note.id == second.id && fail { throw Failure.injected }
            try context.save()
        }
        #expect(deletion.delete([first, second], in: context, prepare: { blocked ? nil : $0 }).isEmpty)
        #expect(writes == 0)
        blocked = false; deletion.retry(in: context)
        #expect(deletion.pendingNotes.map(\.id) == [first.id])
        #expect(second.deletedAt == nil)
        #expect(deletion.hasFailure)
        fail = false; deletion.retry(in: context)
        #expect(writes == 3)
        #expect(second.deletedAt != nil)
        #expect(!deletion.hasFailure)
    }
}
