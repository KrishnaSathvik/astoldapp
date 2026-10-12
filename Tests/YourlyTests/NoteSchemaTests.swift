import Testing
import SwiftData
@testable import Yourly

@MainActor
struct NoteSchemaTests {
    @Test func versionedContainerBuildsAndPersists() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        let store = SwiftDataNoteStore(context: context)

        let note = try store.createDraft()
        note.body = "versioned"
        try store.save(note)

        #expect(try store.recent(limit: 10, before: nil).first?.body == "versioned")
        #expect(try store.recent(limit: 10, before: nil).first?.projectID == nil)
    }

    @Test func migrationPlanDeclaresV1ThroughV3() {
        #expect(NoteMigrationPlan.schemas.count == 3)
        #expect(NoteSchemaV1.versionIdentifier == Schema.Version(1, 0, 0))
        #expect(NoteSchemaV2.versionIdentifier == Schema.Version(2, 0, 0))
        #expect(NoteSchemaV3.versionIdentifier == Schema.Version(3, 0, 0))
        #expect(NoteMigrationPlan.stages.count == 2)
    }

    @Test func draftCanBeCreatedInsideAProject() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        let projects = SwiftDataProjectStore(context: context)
        let notes = SwiftDataNoteStore(context: context)
        let project = try projects.createProject(name: "Learning")
        let draft = try notes.createDraft(projectID: project.id)
        draft.body = "inside"
        try notes.save(draft)
        #expect(try projects.notes(in: project).map(\.id) == [draft.id])
    }
}
