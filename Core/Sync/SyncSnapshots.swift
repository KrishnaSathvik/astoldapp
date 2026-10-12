import CryptoKit
import Foundation

/// Plain values for what a record holds, so merging and diffing never touch live models or CloudKit
/// types (`docs/m5.0-icloud-sync-design.md`).
struct NoteSnapshot: Codable, Equatable, Sendable {
    var id: UUID
    var title: String?
    var body: String
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
    var projectID: UUID?
    var conflictOf: UUID?

    /// Identifies the words: the title and the body, nothing else. Two notes with equal hashes say
    /// the same thing, whatever their placement or timestamps.
    var contentHash: String { SyncHash.content(title: title, body: body) }

    /// Never uploaded when nothing in it was ever written (`Note.isEmptyDraft`).
    var isEmptyDraft: Bool { Note.isEmptyDraft(title: title, body: body) }
}

struct ProjectSnapshot: Codable, Equatable, Sendable {
    var id: UUID
    var name: String
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
}

enum SyncHash {
    static func content(title: String?, body: String) -> String {
        var hasher = SHA256()
        hasher.update(data: Data((title ?? "").utf8))
        hasher.update(data: Data([0]))   // so "ab" + "" and "a" + "b" never collide
        hasher.update(data: Data(body.utf8))
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

extension Note {
    var syncSnapshot: NoteSnapshot {
        NoteSnapshot(id: id, title: title, body: body, createdAt: createdAt, updatedAt: updatedAt,
                     deletedAt: deletedAt, projectID: projectID, conflictOf: conflictOf)
    }

    /// Writes a snapshot onto this note. `id` is identity and never changes.
    func apply(_ s: NoteSnapshot) {
        title = s.title
        body = s.body
        createdAt = s.createdAt
        updatedAt = s.updatedAt
        deletedAt = s.deletedAt
        projectID = s.projectID
        conflictOf = s.conflictOf
    }

    convenience init(_ s: NoteSnapshot) {
        self.init(id: s.id, title: s.title, body: s.body, createdAt: s.createdAt, updatedAt: s.updatedAt,
                  deletedAt: s.deletedAt, projectID: s.projectID)
        conflictOf = s.conflictOf
    }
}

extension Project {
    var syncSnapshot: ProjectSnapshot {
        ProjectSnapshot(id: id, name: name, createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt)
    }

    func apply(_ s: ProjectSnapshot) {
        name = s.name
        createdAt = s.createdAt
        updatedAt = s.updatedAt
        deletedAt = s.deletedAt
    }

    convenience init(_ s: ProjectSnapshot) {
        self.init(id: s.id, name: s.name, createdAt: s.createdAt, updatedAt: s.updatedAt, deletedAt: s.deletedAt)
    }
}
