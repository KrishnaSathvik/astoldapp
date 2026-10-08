import Foundation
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
    init(context: ModelContext) { self.context = context }

    @discardableResult
    func createProject(name: String) throws -> Project {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ProjectStoreError.emptyName
        }
        let project = Project(name: trimmed)
        context.insert(project)
        if context.hasChanges { try context.save() }
        return project
    }

    func rename(_ project: Project, to name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ProjectStoreError.emptyName }
        project.name = trimmed
        project.updatedAt = .now
        if context.hasChanges { try context.save() }
    }

    func deleteProjectRetainingNotes(_ project: Project) throws {
        let projectID = project.id
        let members = try context.fetch(
            FetchDescriptor<Note>(predicate: #Predicate { $0.projectID == projectID })
        )
        for note in members {
            note.projectID = nil
            // Membership change is organizational metadata — do not rewrite createdAt.
            note.updatedAt = .now
        }
        context.delete(project)
        if context.hasChanges { try context.save() }
    }

    func move(_ note: Note, to project: Project?) throws {
        if let project {
            guard project.deletedAt == nil else { throw ProjectStoreError.projectUnavailable }
            note.projectID = project.id
            project.updatedAt = .now
        } else {
            note.projectID = nil
        }
        note.updatedAt = .now
        if context.hasChanges { try context.save() }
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
}
