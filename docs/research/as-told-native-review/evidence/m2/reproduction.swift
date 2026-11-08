@MainActor
@Suite
struct MacSaveFailureReproductionTests {
    @Test
    func failedWriteMustNotMakeRetryLookClean() throws {
        enum Injected: Error { case write }
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let note = Note(title: "Original", body: "Original body")
        context.insert(note)
        try context.save()
        var attempts = 0
        let save: (Note) throws -> Void = { _ in
            attempts += 1
            if attempts == 1 { throw Injected.write }
            try context.save()
        }
        #expect(throws: Injected.self) {
            try MacNoteEditorPersistence.persist(note, titleText: " Pending ",
                bodyText: "Pending body", context: context, save: save)
        }
        #expect(note.body == "Pending body")
        try MacNoteEditorPersistence.persist(note, titleText: " Pending ",
            bodyText: "Pending body", context: context, save: save)
        #expect(attempts == 2)
        #expect(!context.hasChanges)
    }
}
