import Foundation
import Testing
import SwiftData
#if os(macOS)
@testable import AsToldMac
#else
@testable import Yourly
#endif

/// V2 → V3 (M5) adds only `Note.conflictOf`. Every existing note, project and membership must come
/// through untouched: ids, words, timestamps, soft deletes.
@MainActor
struct NoteMigrationV3Tests {
    @Test func onDiskV2LibraryMigratesWithEverythingIntact() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("astold-m5-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }

        let projectID = UUID(), inProject = UUID(), standalone = UUID(), trashed = UUID()
        let created = Date(timeIntervalSince1970: 1_760_000_000)
        let updated = Date(timeIntervalSince1970: 1_760_000_500)
        let deleted = Date(timeIntervalSince1970: 1_760_000_900)
        let body = "# Plan\n- [ ] one\nతెలుగు और हिन्दी"

        do {
            let v2 = try NoteStoreContainer.makeV2Fixture(url: url)
            let context = ModelContext(v2)
            context.insert(NoteSchemaV2.Project(id: projectID, name: "Work", createdAt: created, updatedAt: updated))
            context.insert(NoteSchemaV2.Note(id: inProject, title: "Inside", body: body, createdAt: created,
                                             updatedAt: updated, projectID: projectID))
            context.insert(NoteSchemaV2.Note(id: standalone, title: nil, body: "loose", createdAt: created,
                                             updatedAt: created))
            context.insert(NoteSchemaV2.Note(id: trashed, title: "gone", body: "x", createdAt: created,
                                             updatedAt: created, deletedAt: deleted))
            try context.save()
        }

        let migrated = try NoteStoreContainer.make(inMemory: false, url: url)
        let context = ModelContext(migrated)
        let notes = try context.fetch(FetchDescriptor<Note>())
        let byID = Dictionary(uniqueKeysWithValues: notes.map { ($0.id, $0) })
        #expect(notes.count == 3)
        #expect(byID[inProject]?.title == "Inside")
        #expect(byID[inProject]?.body == body)
        #expect(byID[inProject]?.projectID == projectID)
        #expect(byID[inProject]?.createdAt == created)
        #expect(byID[inProject]?.updatedAt == updated)
        #expect(byID[standalone]?.projectID == nil)
        #expect(byID[trashed]?.deletedAt == deleted)
        #expect(notes.allSatisfy { $0.conflictOf == nil })
        let projects = try context.fetch(FetchDescriptor<Project>())
        #expect(projects.map(\.id) == [projectID])
        #expect(projects.first?.name == "Work")
    }
}
