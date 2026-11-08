// Audit probe asserts the observed anomaly, not the desired product contract.
@MainActor struct AuditNoOpProbe {
    @Test func readingThenFinishingChangesTimestamp() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        let original = Date(timeIntervalSince1970: 1_000)
        let note = Note(title: "  Audit title  ", body: "Unchanged synthetic text", createdAt: original, updatedAt: original)
        context.insert(note); try context.save()
        let model = EditorModel(note: note, context: context)
        #expect(!model.hasUnsavedChanges)
        let outcome = model.finish()
        #expect(outcome == .saved)
        #expect(note.updatedAt > original)
        #expect(note.title == "  Audit title  ")
        #expect(note.body == "Unchanged synthetic text")
        print("AUDIT_NOOP observed: clean editor finish returned saved and advanced updatedAt")
    }
}
