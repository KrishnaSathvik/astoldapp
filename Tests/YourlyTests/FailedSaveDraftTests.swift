import Testing
import Foundation
import SwiftData
#if os(iOS)
@testable import Yourly
#else
@testable import AsToldMac
#endif

// AT-006 / A2 — writing a save could not land survives the app being terminated, and comes back only
// as the user decides. Synthetic notes in an in-memory library; drafts in a private temp directory.

private struct Injected: Error {}

@MainActor
private func library() throws -> ModelContext {
    ModelContext(try NoteStoreContainer.make(inMemory: true))
}

@MainActor
private func draftsDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("a2-drafts-\(UUID().uuidString)", isDirectory: true)
}

/// A session whose writes fail while `failing` is true, over a real in-memory store.
@MainActor
private final class Harness {
    let context: ModelContext
    let drafts: FileFailedSaveDrafts
    var failing = true
    init(context: ModelContext, drafts: FileFailedSaveDrafts) { self.context = context; self.drafts = drafts }

    func session(for note: Note) -> EditorSaveSession {
        let store = SwiftDataNoteStore(context: context)
        return EditorSaveSession(note: note, write: { note in
            if self.failing { throw Injected() }
            try store.save(note)
        }, removeEmpty: { try store.discardIfEmpty($0) }, drafts: drafts)
    }
}

@MainActor
private func savedNote(_ context: ModelContext, title: String? = "Trip", body: String = "Pack the tent",
                       projectID: UUID? = nil) throws -> Note {
    let note = Note(title: title, body: body, projectID: projectID)
    context.insert(note)
    try context.save()
    return note
}

/// What a fresh process sees in the same directory.
@MainActor
private func nextLaunch(_ directory: URL) -> FileFailedSaveDrafts { FileFailedSaveDrafts(directory: directory) }

@MainActor
struct FailedSaveDraftTests {

    @Test func aFailedSaveKeepsTheWordsOnDiskAndASuccessRemovesThem() throws {
        let context = try library(); let dir = draftsDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let harness = Harness(context: context, drafts: FileFailedSaveDrafts(directory: dir))
        let note = try savedNote(context)
        let session = harness.session(for: note)

        #expect(session.save(title: "Trip", body: "Pack the tent and the stove") == .failed)
        let kept = nextLaunch(dir).leftovers()
        #expect(kept.count == 1)
        #expect(kept.first?.body == "Pack the tent and the stove")
        #expect(kept.first?.noteID == note.id)

        harness.failing = false
        #expect(session.retry() == .saved)
        #expect(nextLaunch(dir).leftovers().isEmpty, "a saved note left a recovery draft behind")
    }

    @Test func everyFurtherFailureKeepsTheLatestWordsInOneDraft() throws {
        let context = try library(); let dir = draftsDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let harness = Harness(context: context, drafts: FileFailedSaveDrafts(directory: dir))
        let session = harness.session(for: try savedNote(context))

        _ = session.save(title: "Trip", body: "one")
        _ = session.save(title: "Trip", body: "one two")
        _ = session.save(title: "Trip", body: "one two three")

        let kept = nextLaunch(dir).leftovers()
        #expect(kept.map(\.body) == ["one two three"])
    }

    @Test func thisProcessNeverOffersItsOwnLiveDraft() throws {
        let context = try library(); let dir = draftsDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let drafts = FileFailedSaveDrafts(directory: dir)
        let session = Harness(context: context, drafts: drafts).session(for: try savedNote(context))
        _ = session.save(title: "Trip", body: "still typing")

        #expect(drafts.leftovers().isEmpty, "a live editor's own draft was offered as a leftover")
        #expect(nextLaunch(dir).leftovers().count == 1)
    }

    /// The next launch opens the same note and saves it. That must not delete the earlier process's
    /// unsaved words, which that save never contained.
    @Test func aLaterSessionNeverRemovesAnEarlierProcessesDraft() throws {
        let context = try library(); let dir = draftsDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let note = try savedNote(context)
        _ = Harness(context: context, drafts: FileFailedSaveDrafts(directory: dir)).session(for: note)
            .save(title: "Trip", body: "the words that never saved")

        let relaunched = Harness(context: context, drafts: nextLaunch(dir))
        relaunched.failing = false
        #expect(relaunched.session(for: note).save(title: "Trip", body: "something else") == .saved)

        #expect(nextLaunch(dir).leftovers().map(\.body) == ["the words that never saved"])
    }

    @Test func emptyingTheNoteIsNotSomethingToBringBack() throws {
        let context = try library(); let dir = draftsDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let harness = Harness(context: context, drafts: FileFailedSaveDrafts(directory: dir))
        let note = try savedNote(context)
        let session = harness.session(for: note)
        _ = session.save(title: "Trip", body: "words")
        _ = session.save(title: nil, body: "")
        #expect(nextLaunch(dir).leftovers().isEmpty)
    }
}

@MainActor
struct FailedSaveRecoveryTests {

    private func leaveDraft(_ context: ModelContext, _ dir: URL, for note: Note, body: String) {
        _ = Harness(context: context, drafts: FileFailedSaveDrafts(directory: dir)).session(for: note)
            .save(title: note.title, body: body)
    }

    @Test func recoveringMakesANewNoteAndLeavesTheSavedOneExactlyAsItWas() throws {
        let context = try library(); let dir = draftsDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let folder = Project(name: "Plans"); context.insert(folder)
        let note = try savedNote(context, body: "Pack the tent", projectID: folder.id)
        leaveDraft(context, dir, for: note, body: "Pack the tent\nand the stove")
        context.rollback()             // the failed write's in-memory change dies with the process

        let store = nextLaunch(dir)
        let pending = FailedSaveRecovery.pending(in: store, context: context)
        let draft = try #require(pending.first)
        let recovered = try #require(FailedSaveRecovery.recover(draft, in: store, context: context))

        #expect(recovered.id != note.id)
        #expect(recovered.body == "Pack the tent\nand the stove", "the recovered words were changed")
        #expect(recovered.title == "Trip")
        #expect(recovered.projectID == folder.id)
        #expect(note.body == "Pack the tent", "recovery overwrote the last saved note")
        #expect(nextLaunch(dir).leftovers().isEmpty)
    }

    @Test func aRecoveryInterruptedAfterItsNoteWasSavedIsNeverOfferedTwice() throws {
        let context = try library(); let dir = draftsDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let note = try savedNote(context)
        leaveDraft(context, dir, for: note, body: "unsaved")
        context.rollback()
        let draft = try #require(nextLaunch(dir).leftovers().first)
        // The process dies after the new note is saved and before the draft is removed.
        context.insert(Note(id: draft.id, title: draft.title, body: draft.body))
        try context.save()

        #expect(FailedSaveRecovery.pending(in: nextLaunch(dir), context: context).isEmpty)
        let copies = try context.fetch(FetchDescriptor<Note>()).filter { $0.body == "unsaved" }
        #expect(copies.count == 1)
    }

    @Test func aDraftWhoseWordsReachedTheNoteAfterAllIsDroppedQuietly() throws {
        let context = try library(); let dir = draftsDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let note = try savedNote(context)
        leaveDraft(context, dir, for: note, body: "landed")
        note.body = "landed"
        try context.save()

        #expect(FailedSaveRecovery.pending(in: nextLaunch(dir), context: context).isEmpty)
        #expect(nextLaunch(dir).leftovers().isEmpty)
    }

    @Test func wordsForANoteThatNoLongerExistsStillComeBack() throws {
        let context = try library(); let dir = draftsDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let note = Note(title: nil, body: "")           // a brand-new note whose first save failed
        context.insert(note)
        leaveDraft(context, dir, for: note, body: "first thought")
        context.rollback()

        let store = nextLaunch(dir)
        let draft = try #require(FailedSaveRecovery.pending(in: store, context: context).first)
        let recovered = try #require(FailedSaveRecovery.recover(draft, in: store, context: context))
        #expect(recovered.body == "first thought")
        #expect(recovered.projectID == nil)
    }

    @Test func aFolderDeletedMeanwhileSendsTheRecoveryToNotes() throws {
        let context = try library(); let dir = draftsDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let note = try savedNote(context, projectID: UUID())    // folder no longer exists
        leaveDraft(context, dir, for: note, body: "kept")
        context.rollback()
        let store = nextLaunch(dir)
        let draft = try #require(FailedSaveRecovery.pending(in: store, context: context).first)
        #expect(FailedSaveRecovery.recover(draft, in: store, context: context)?.projectID == nil)
    }

    @Test func discardingRemovesTheWordsAndNothingElse() throws {
        let context = try library(); let dir = draftsDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let note = try savedNote(context)
        leaveDraft(context, dir, for: note, body: "unsaved")
        context.rollback()
        let store = nextLaunch(dir)
        let draft = try #require(FailedSaveRecovery.pending(in: store, context: context).first)

        FailedSaveRecovery.discard(draft, in: store)

        #expect(nextLaunch(dir).leftovers().isEmpty)
        #expect(try context.fetch(FetchDescriptor<Note>()).count == 1)
        #expect(note.body == "Pack the tent")
    }

    @Test func notDecidingKeepsItForTheNextLaunch() throws {
        let context = try library(); let dir = draftsDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let note = try savedNote(context)
        leaveDraft(context, dir, for: note, body: "unsaved")
        context.rollback()
        _ = FailedSaveRecovery.pending(in: nextLaunch(dir), context: context)   // offered, not answered
        #expect(FailedSaveRecovery.pending(in: nextLaunch(dir), context: context).count == 1)
    }

    @Test func theDraftsFolderIsKeptOutOfBackupsAndPrivate() throws {
        let context = try library(); let dir = draftsDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        leaveDraft(context, dir, for: try savedNote(context), body: "unsaved")

        let values = try dir.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true, "unsaved writing would be copied into a device backup")
        let permissions = try FileManager.default.attributesOfItem(atPath: dir.path)[.posixPermissions] as? Int
        #expect(permissions == 0o700)
    }

    @Test func anInMemoryLibraryWritesNoDrafts() throws {
        #expect(FileFailedSaveDrafts.forContext(try library()) is NoFailedSaveDrafts)
    }

    @Test func theOfferNamesTheNoteWithoutChangingIt() {
        let draft = FailedSaveDraft(id: UUID(), noteID: UUID(), title: nil,
                                    body: "Groceries for Sunday\nmilk", projectID: nil, failedAt: .now)
        #expect(FailedSaveRecovery.label(for: draft) == "Groceries for Sunday")
    }
}

// MARK: - A3: quitting commits every editor (LA-004)

@MainActor
struct QuitFlushTests {

    @Test func quittingCommitsOpenEditorsAndRetriesDetachedFailures() throws {
        let context = try library(); let dir = draftsDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let harness = Harness(context: context, drafts: FileFailedSaveDrafts(directory: dir))
        let open = try savedNote(context, body: "open")
        let detached = try savedNote(context, body: "detached")
        let registry = EditorSaveRegistry(makeSession: { note, _ in harness.session(for: note) })

        // An editor still on screen, holding words its debounce has not saved yet.
        let openSession = registry.acquire(open, context: context)
        var buffer = "open, plus words typed just before quitting"
        registry.registerFlush(for: open.id) { openSession.save(title: open.title, body: buffer) }
        // An editor that closed while its save was failing.
        let detachedSession = registry.acquire(detached, context: context)
        _ = detachedSession.save(title: detached.title, body: "detached, never saved")
        registry.release(detached.id) {}

        harness.failing = false
        #expect(registry.flushAllForTermination() == 0)
        #expect(open.body == "open, plus words typed just before quitting")
        #expect(detached.body == "detached, never saved")
        #expect(nextLaunch(dir).leftovers().isEmpty, "a draft outlived the save that resolved it")
        buffer = ""
    }

    @Test func aSaveThatStillFailsAtQuitIsCountedAndKeptAsADraft() throws {
        let context = try library(); let dir = draftsDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let harness = Harness(context: context, drafts: FileFailedSaveDrafts(directory: dir))
        let note = try savedNote(context)
        let registry = EditorSaveRegistry(makeSession: { note, _ in harness.session(for: note) })
        let session = registry.acquire(note, context: context)
        registry.registerFlush(for: note.id) { session.save(title: note.title, body: "words at quit") }

        #expect(registry.flushAllForTermination() == 1)
        #expect(nextLaunch(dir).leftovers().map(\.body) == ["words at quit"])
    }
}

// MARK: - LA-015: emptying a note that had words is deleting it, recoverably

@MainActor
struct EmptiedNoteRecoveryTests {

    @Test func emptyingASavedNoteAndLeavingPutsItInRecentlyDeletedWithItsWords() throws {
        let context = try library()
        let harness = Harness(context: context, drafts: FileFailedSaveDrafts(directory: draftsDirectory()))
        harness.failing = false
        let note = try savedNote(context, title: "Trip", body: "Pack the tent")
        let session = harness.session(for: note)

        // Autosave writes the emptying as it happens, so the disk is already empty before leaving.
        #expect(session.save(title: nil, body: "") == .saved)
        #expect(session.discardIfEmpty() == .discarded)

        let all = try context.fetch(FetchDescriptor<Note>())
        #expect(all.count == 1, "the emptied note was destroyed instead of deleted")
        #expect(note.deletedAt != nil)
        #expect(note.title == "Trip")
        #expect(note.body == "Pack the tent", "Recently Deleted holds an empty note, not the words")

        try SwiftDataNoteStore(context: context).undoDelete(note)
        #expect(note.deletedAt == nil)
        #expect(note.body == "Pack the tent")
    }

    @Test func aNewDraftThatNeverHeldWordsIsStillRemovedOutright() throws {
        let context = try library()
        let harness = Harness(context: context, drafts: FileFailedSaveDrafts(directory: draftsDirectory()))
        harness.failing = false
        let note = Note()
        context.insert(note)
        let session = harness.session(for: note)
        #expect(session.discardIfEmpty() == .discarded)
        #expect(try context.fetch(FetchDescriptor<Note>()).isEmpty)
    }

    @Test func wordsTypedIntoANewNoteThenErasedAreRecoverableToo() throws {
        let context = try library()
        let harness = Harness(context: context, drafts: FileFailedSaveDrafts(directory: draftsDirectory()))
        harness.failing = false
        let note = Note()
        context.insert(note)
        let session = harness.session(for: note)
        #expect(session.save(title: nil, body: "a thought") == .saved)
        #expect(session.save(title: nil, body: "") == .saved)
        #expect(session.discardIfEmpty() == .discarded)
        #expect(note.deletedAt != nil)
        #expect(note.body == "a thought")
    }

    @Test func aDeletionThatCannotBeSavedLeavesTheNoteAsItWasAndRetries() throws {
        let context = try library()
        let harness = Harness(context: context, drafts: FileFailedSaveDrafts(directory: draftsDirectory()))
        harness.failing = false
        let note = try savedNote(context, title: "Trip", body: "Pack the tent")
        let session = harness.session(for: note)
        _ = session.save(title: nil, body: "")

        harness.failing = true
        #expect(session.discardIfEmpty() == .failed)
        #expect(note.deletedAt == nil)
        #expect(note.body == "")

        harness.failing = false
        #expect(session.retry() == .discarded)
        #expect(note.deletedAt != nil)
        #expect(note.body == "Pack the tent")
    }
}
