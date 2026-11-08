import Foundation
import Observation
import SwiftData

/// Persistence boundary for flat Projects (`RULES.md` §0a). Notes keep optional `projectID` membership.
@MainActor
protocol ProjectStore {
    @discardableResult func createProject(name: String) throws -> Project
    func rename(_ project: Project, to name: String) throws
    /// Detaches every member note (standalone), then removes the project. Notes are never deleted.
    func deleteProjectRetainingNotes(_ project: Project) throws
    func move(_ note: Note, to project: Project?) throws
    func projects() throws -> [Project]
    func notes(in project: Project) throws -> [Note]
    func standaloneNotes() throws -> [Note]
}

@MainActor
final class SwiftDataProjectStore: ProjectStore {
    private let context: ModelContext
    private let beforeSave: () throws -> Void
    init(context: ModelContext, beforeSave: @escaping () throws -> Void = {}) {
        self.context = context
        self.beforeSave = beforeSave
    }
    /// Organization writes use their own context. A failed save cannot publish a renamed/moved/
    /// deleted object, and a successful one cannot flush another editor's pending words.
    private func mutationContext() -> ModelContext {
        let isolated = ModelContext(context.container)
        isolated.autosaveEnabled = false
        return isolated
    }

    private func save(_ isolated: ModelContext) throws {
        if isolated.hasChanges { try beforeSave(); try isolated.save() }
    }

    private func project(_ id: UUID, in context: ModelContext) throws -> Project {
        guard let project = try context.fetch(FetchDescriptor<Project>(predicate: #Predicate { $0.id == id })).first,
              project.deletedAt == nil, !project.isDeleted else { throw ProjectStoreError.projectUnavailable }
        return project
    }

    private func note(_ id: UUID, in context: ModelContext) throws -> Note {
        guard let note = try context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })).first,
              note.deletedAt == nil, !note.isDeleted else { throw ProjectStoreError.noteUnavailable }
        return note
    }

    @discardableResult
    func createProject(name: String) throws -> Project {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ProjectStoreError.emptyName }
        let isolated = mutationContext()
        let created = Project(name: trimmed)
        isolated.insert(created)
        try save(isolated)
        return context.model(for: created.persistentModelID) as! Project
    }

    func rename(_ project: Project, to name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ProjectStoreError.emptyName }
        guard !project.isDeleted, project.deletedAt == nil else { throw ProjectStoreError.projectUnavailable }
        let isolated = mutationContext()
        let stored = try self.project(project.id, in: isolated)
        stored.name = trimmed
        stored.updatedAt = .now
        try save(isolated)
        project.name = stored.name
        project.updatedAt = stored.updatedAt
    }

    func deleteProjectRetainingNotes(_ project: Project) throws {
        guard !project.isDeleted, project.deletedAt == nil else { throw ProjectStoreError.projectUnavailable }
        let isolated = mutationContext()
        let stored = try self.project(project.id, in: isolated)
        let projectID = project.id
        let members = try isolated.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.projectID == projectID }))
        let visibleMembers = try context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.projectID == projectID }))
        let changedAt = Date.now
        for note in members { note.projectID = nil; note.updatedAt = changedAt }
        isolated.delete(stored)
        try save(isolated)
        // Update only organizational fields on already-live models; never roll back their body/title.
        for note in visibleMembers { note.projectID = nil; note.updatedAt = changedAt }
        context.delete(project)
    }

    func move(_ note: Note, to project: Project?) throws {
        guard !note.isDeleted, note.deletedAt == nil else { throw ProjectStoreError.noteUnavailable }
        let isolated = mutationContext()
        let stored = try self.note(note.id, in: isolated)
        let destination = try project.map { try self.project($0.id, in: isolated) }
        if let project, project.isDeleted || project.deletedAt != nil { throw ProjectStoreError.projectUnavailable }
        stored.projectID = destination?.id
        stored.updatedAt = .now
        destination?.updatedAt = stored.updatedAt
        try save(isolated)
        note.projectID = stored.projectID
        note.updatedAt = stored.updatedAt
        if let project { project.updatedAt = stored.updatedAt }
    }

    func projects() throws -> [Project] {
        let all = try context.fetch(
            FetchDescriptor<Project>(
                predicate: #Predicate { $0.deletedAt == nil },
                sortBy: [
                    SortDescriptor(\.name, order: .forward),
                    SortDescriptor(\.createdAt, order: .forward)
                ]
            )
        )
        return all.filter(\.isUserVisible)
    }

    func notes(in project: Project) throws -> [Note] {
        let projectID = project.id
        let descriptor = FetchDescriptor<Note>(
            predicate: #Predicate {
                $0.deletedAt == nil && $0.projectID == projectID
            },
            sortBy: [
                SortDescriptor(\.updatedAt, order: .reverse),
                SortDescriptor(\.id, order: .reverse)
            ]
        )
        return userVisibleNotes(try context.fetch(descriptor))
    }

    func standaloneNotes() throws -> [Note] {
        let descriptor = FetchDescriptor<Note>(
            predicate: #Predicate {
                $0.deletedAt == nil && $0.projectID == nil
            },
            sortBy: [
                SortDescriptor(\.updatedAt, order: .reverse),
                SortDescriptor(\.id, order: .reverse)
            ]
        )
        return userVisibleNotes(try context.fetch(descriptor))
    }
}

enum ProjectStoreError: Error, Equatable {
    case emptyName
    case projectUnavailable
    case injectedWriteFailure
    case noteUnavailable
}

/// Error-only, in-process intent retention, like NoteDeletion. Each new action replaces an older
/// failed action for that entity. Retry resolves IDs again and never resurrects deleted objects.
@Observable @MainActor
final class FolderMutations {
    private struct Pending {
        let key: String
        let message: String
        let run: (_ retry: Bool) throws -> Bool
    }
    private var pending: [Pending] = []
    var hasFailure: Bool { !pending.isEmpty }
    var failureMessage: String { pending.first?.message ?? "The folder change couldn’t be saved. Try again." }
    private let beforeSave: () throws -> Void
    private var injectedFailures: Set<String> = []

    init(beforeSave: @escaping () throws -> Void = {}) {
        self.beforeSave = beforeSave
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-inMemoryStore") || args.contains("-resetStore"),
           let index = args.firstIndex(of: "-failFolderWrites"), args.indices.contains(index + 1) {
            injectedFailures = Set(args[index + 1].split(separator: ",").map(String.init))
        }
        #endif
    }

    private func store(_ context: ModelContext, operation: String) -> SwiftDataProjectStore {
        SwiftDataProjectStore(context: context, beforeSave: { [unowned self] in
            if injectedFailures.remove(operation) != nil { throw ProjectStoreError.injectedWriteFailure }
            try beforeSave()
        })
    }

    @discardableResult
    private func perform(key: String, message: String, run: @escaping (Bool) throws -> Bool) -> Bool {
        pending.removeAll { $0.key == key }
        do { return try run(false) }
        catch { pending.append(Pending(key: key, message: message, run: run)); return false }
    }

    func retry() {
        for operation in pending {
            do {
                _ = try operation.run(true)
                pending.removeAll { $0.key == operation.key }
            } catch { /* Keep this exact intent, without acknowledging success. */ }
        }
    }

    @discardableResult
    func create(name: String, in context: ModelContext, onSuccess: @escaping (Project) -> Void = { _ in }) -> Bool {
        perform(key: "create", message: "The folder couldn’t be created. Try again.") { [unowned self] _ in
            let project = try store(context, operation: "create").createProject(name: name)
            onSuccess(project)
            return true
        }
    }

    @discardableResult
    func rename(_ project: Project, to name: String, in context: ModelContext) -> Bool {
        let id = project.id, previousName = project.name
        return perform(key: id.uuidString, message: "The folder name couldn’t be saved. Try again.") { [unowned self] retry in
            guard let current = try currentProject(id, in: context),
                  !retry || current.name == previousName else { return false }
            try store(context, operation: "rename").rename(project, to: name)
            return true
        }
    }

    @discardableResult
    func move(_ note: Note, to destination: Project?, in context: ModelContext,
              onSuccess: @escaping () -> Void = {}) -> Bool {
        let id = note.id, previousFolder = note.projectID, destinationID = destination?.id
        return perform(key: id.uuidString, message: "The move couldn’t be saved. Try again.") { [unowned self] retry in
            let fresh = ModelContext(context.container)
            guard let current = try fresh.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })).first,
                  current.deletedAt == nil, !note.isDeleted, note.deletedAt == nil,
                  !retry || current.projectID == previousFolder else { return false }
            if let destinationID, try currentProject(destinationID, in: context) == nil { return false }
            try store(context, operation: "move").move(note, to: destination)
            onSuccess()
            return true
        }
    }

    @discardableResult
    func delete(_ project: Project, in context: ModelContext, onSuccess: @escaping () -> Void = {}) -> Bool {
        let id = project.id, name = project.name, updatedAt = project.updatedAt
        return perform(key: id.uuidString, message: "The folder couldn’t be deleted. Your notes are kept. Try again.") { [unowned self] retry in
            guard let current = try currentProject(id, in: context), !project.isDeleted,
                  !retry || (current.name == name && current.updatedAt == updatedAt) else { return false }
            try store(context, operation: "delete").deleteProjectRetainingNotes(project)
            onSuccess()
            return true
        }
    }

    private func currentProject(_ id: UUID, in context: ModelContext) throws -> Project? {
        let fresh = ModelContext(context.container)
        return try fresh.fetch(FetchDescriptor<Project>(predicate: #Predicate { $0.id == id && $0.deletedAt == nil })).first
    }
}
