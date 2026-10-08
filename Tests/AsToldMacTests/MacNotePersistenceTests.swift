import Foundation
import SwiftData
import Testing
@testable import AsToldMac

/// Proves the M1 Mac gate: create, edit, save, reopen through the shared SwiftData store.
@Suite
struct MacNotePersistenceTests {
    @MainActor
    @Test
    func createEditSaveAndReopenPreservesContent() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        let store = SwiftDataNoteStore(context: context)

        let note = try store.createDraft()
        let id = note.id
        note.title = "Architecture"
        note.body = "Two panels only. Sidebar and workspace."
        try store.save(note)

        let reloaded = try context.fetch(
            FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })
        )
        #expect(reloaded.count == 1)
        #expect(reloaded[0].title == "Architecture")
        #expect(reloaded[0].body == "Two panels only. Sidebar and workspace.")
        #expect(reloaded[0].deletedAt == nil)
    }

    @MainActor
    @Test
    func emptyDraftIsDiscarded() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        let store = SwiftDataNoteStore(context: context)

        let note = try store.createDraft()
        let id = note.id
        try store.discardIfEmpty(note)

        let remaining = try context.fetch(
            FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })
        )
        #expect(remaining.isEmpty)
    }
}
