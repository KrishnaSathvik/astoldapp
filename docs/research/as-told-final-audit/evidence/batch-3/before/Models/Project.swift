import Foundation
import SwiftData

/// Flat organizational container for notes (`RULES.md` §0a, `docs/11-unified-mac-ios.md` M3).
///
/// A project is not a chat, a workspace, or a nested folder tree. Notes reference a project through
/// an optional `projectID` scalar — CloudKit-friendlier than a required inverse relationship (M5).
/// `id` is intentionally **not** `@Attribute(.unique)` so M5 does not inherit a second unique-constraint
/// conflict; UUID generation still guarantees practical uniqueness locally.
@Model
final class Project {
    var id: UUID
    var name: String
    var createdAt: Date
    var updatedAt: Date
    /// Soft-delete window (mirrors `Note.deletedAt`). Hard removal happens after notes are detached.
    var deletedAt: Date?

    init(id: UUID = UUID(),
         name: String,
         createdAt: Date = .now,
         updatedAt: Date = .now,
         deletedAt: Date? = nil) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    /// Trimmed display name; whitespace-only is not a valid project name.
    var displayName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isUserVisible: Bool {
        deletedAt == nil && !displayName.isEmpty
    }
}
