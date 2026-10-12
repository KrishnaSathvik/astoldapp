import Foundation
import Testing
import SwiftData
@testable import Yourly

/// Proves V1 → V2 lightweight migration preserves populated notes and introduces Projects safely.
@MainActor
struct NoteMigrationV2Tests {
    @Test func migrationPlanDeclaresV1ThroughV3() {
        #expect(NoteMigrationPlan.schemas.count == 3)
        #expect(NoteSchemaV1.versionIdentifier == Schema.Version(1, 0, 0))
        #expect(NoteSchemaV2.versionIdentifier == Schema.Version(2, 0, 0))
        #expect(NoteSchemaV3.versionIdentifier == Schema.Version(3, 0, 0))
        #expect(NoteMigrationPlan.stages.count == 2)
    }

    @Test func onDiskV1StoreMigratesWithoutLosingNotes() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("astold-m31-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }

        let idA = UUID()
        let idB = UUID()
        let createdA = Date(timeIntervalSince1970: 1_700_000_100)
        let createdB = Date(timeIntervalSince1970: 1_700_000_200)
        let updatedA = Date(timeIntervalSince1970: 1_700_000_150)
        let bodyA = """
        # Alaska
        - [ ] pack
        ```sql
        select 1;
        ```
        """
        let titleA = "Alaska trip idea"
        let bodyB = "Standalone thought with Telugu నమస్కారం and Hindi नमस्ते"

        // Plant a realistic V1 library (no Projects).
        do {
            let v1 = try NoteStoreContainer.makeV1Fixture(url: url)
            let context = ModelContext(v1)
            context.insert(NoteSchemaV1.Note(
                id: idA,
                title: titleA,
                body: bodyA,
                createdAt: createdA,
                updatedAt: updatedA,
                deletedAt: nil
            ))
            context.insert(NoteSchemaV1.Note(
                id: idB,
                title: nil,
                body: bodyB,
                createdAt: createdB,
                updatedAt: createdB,
                deletedAt: nil
            ))
            try context.save()
        }

        // Re-open through the production migration plan.
        let migrated = try NoteStoreContainer.make(inMemory: false, url: url)
        let context = ModelContext(migrated)
        let notes = try context.fetch(FetchDescriptor<Note>(
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        ))

        #expect(notes.count == 2)

        let a = notes.first { $0.id == idA }
        let b = notes.first { $0.id == idB }
        #expect(a != nil)
        #expect(b != nil)
        #expect(a?.title == titleA)
        #expect(a?.body == bodyA)
        #expect(a?.createdAt == createdA)
        #expect(a?.updatedAt == updatedA)
        #expect(a?.projectID == nil)
        #expect(b?.title == nil)
        #expect(b?.body == bodyB)
        #expect(b?.createdAt == createdB)
        #expect(b?.projectID == nil)

        // No duplicate identities.
        #expect(Set(notes.map(\.id)).count == 2)

        // Projects entity exists and starts empty; creating one after migration works.
        let projectStore = SwiftDataProjectStore(context: context)
        #expect(try projectStore.projects().isEmpty)
        let learning = try projectStore.createProject(name: "Learning")
        try projectStore.move(a!, to: learning)
        #expect(a?.projectID == learning.id)
        #expect(try projectStore.standaloneNotes().map(\.id) == [idB])

        // Second launch against the same store does not re-duplicate or wipe.
        let relaunched = try NoteStoreContainer.make(inMemory: false, url: url)
        let again = ModelContext(relaunched)
        let relaunchedNotes = try again.fetch(FetchDescriptor<Note>())
        #expect(relaunchedNotes.count == 2)
        #expect(relaunchedNotes.first { $0.id == idA }?.projectID == learning.id)
        #expect(try again.fetch(FetchDescriptor<Project>()).count == 1)
    }

    @Test func failedMigrationDoesNotWipeStore() throws {
        // Recovery contract: if the container cannot open, callers must surface the error —
        // NoteStoreContainer.make does not delete the store URL on failure.
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("astold-m31-missing-\(UUID().uuidString).store")
        // Point at a path that is not a valid store directory parent we can corrupt:
        // create a file where a directory is required.
        try Data([0x00, 0x01]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        var failed = false
        do {
            _ = try NoteStoreContainer.make(inMemory: false, url: url)
        } catch {
            failed = true
        }
        #expect(failed)
        #expect(FileManager.default.fileExists(atPath: url.path))
        // Original bytes still present — no wipe/replace on failure.
        let bytes = try Data(contentsOf: url)
        #expect(bytes == Data([0x00, 0x01]))
    }
}
