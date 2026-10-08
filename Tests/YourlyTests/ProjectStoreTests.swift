import Foundation
import Testing
import SwiftData
@testable import Yourly

@MainActor
struct ProjectStoreTests {
    private func makeStores() throws -> (SwiftDataProjectStore, SwiftDataNoteStore, ModelContext) {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        return (SwiftDataProjectStore(context: context), SwiftDataNoteStore(context: context), context)
    }

    @Test func createRenameAndListProjects() throws {
        let (projects, _, _) = try makeStores()
        let learning = try projects.createProject(name: "  Learning  ")
        #expect(learning.name == "Learning")
        #expect(learning.isUserVisible)

        try projects.rename(learning, to: "Study")
        #expect(try projects.projects().map(\.name) == ["Study"])
    }

    @Test func rejectsEmptyProjectName() throws {
        let (projects, _, _) = try makeStores()
        #expect(throws: ProjectStoreError.emptyName) {
            try projects.createProject(name: "   ")
        }
    }

    @Test func noteMembershipMoveAndStandalone() throws {
        let (projects, notes, _) = try makeStores()
        let learning = try projects.createProject(name: "Learning")
        let work = try projects.createProject(name: "Work")

        let a = try notes.createDraft(projectID: learning.id)
        a.title = "In Learning"
        a.body = "alpha"
        try notes.save(a)

        let b = try notes.createDraft()
        b.title = "Standalone"
        b.body = "beta"
        try notes.save(b)

        #expect(try projects.notes(in: learning).map(\.id) == [a.id])
        #expect(try projects.standaloneNotes().map(\.id) == [b.id])

        try projects.move(b, to: work)
        #expect(b.projectID == work.id)
        #expect(try projects.standaloneNotes().isEmpty)
        #expect(try projects.notes(in: work).map(\.id) == [b.id])

        try projects.move(b, to: nil)
        #expect(b.isStandalone)
        #expect(try projects.standaloneNotes().map(\.id) == [b.id])
    }

    @Test func deleteProjectRetainsNotesAsStandalone() throws {
        let (projects, notes, _) = try makeStores()
        let learning = try projects.createProject(name: "Learning")
        let createdAt = Date(timeIntervalSince1970: 1_700_000_000)

        let note = try notes.createDraft(projectID: learning.id)
        note.title = "Keep me"
        note.body = "survives project deletion"
        note.createdAt = createdAt
        try notes.save(note)

        try projects.deleteProjectRetainingNotes(learning)

        #expect(try projects.projects().isEmpty)
        let standalone = try projects.standaloneNotes()
        #expect(standalone.count == 1)
        #expect(standalone[0].id == note.id)
        #expect(standalone[0].title == "Keep me")
        #expect(standalone[0].body == "survives project deletion")
        #expect(standalone[0].createdAt == createdAt)
        #expect(standalone[0].projectID == nil)
    }

    @Test func membershipChangeDoesNotRewriteCreatedAt() throws {
        let (projects, notes, _) = try makeStores()
        let project = try projects.createProject(name: "Work")
        let stamped = Date(timeIntervalSince1970: 1_650_000_000)
        let note = try notes.createDraft()
        note.body = "dated"
        note.createdAt = stamped
        try notes.save(note)

        try projects.move(note, to: project)
        #expect(note.createdAt == stamped)
        try projects.move(note, to: nil)
        #expect(note.createdAt == stamped)
    }
}
