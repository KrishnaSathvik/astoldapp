import Foundation
import SwiftData

/// Local-first note. Timeline sorts by `createdAt`, not `updatedAt`. See docs/05-architecture.md §5.
///
/// `projectID` (V2): optional membership in a flat Project. `nil` means standalone Notes.
@Model
final class Note {
    @Attribute(.unique) var id: UUID
    var title: String?
    var body: String
    var createdAt: Date
    var updatedAt: Date
    /// Non-nil only while in the short undo/cleanup state.
    var deletedAt: Date?
    /// Optional project membership. `nil` = standalone note. Scalar UUID for CloudKit-friendly sync later (M5).
    var projectID: UUID?
    /// V3 (M5): set only on a copy iCloud sync made to keep both sides of a conflicting edit — the id of
    /// the note it is another version of. The words themselves are never altered to mark it.
    var conflictOf: UUID?

    init(id: UUID = UUID(),
         title: String? = nil,
         body: String = "",
         createdAt: Date = .now,
         updatedAt: Date = .now,
         deletedAt: Date? = nil,
         projectID: UUID? = nil) {
        self.id = id
        self.title = title
        self.body = body
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
        self.projectID = projectID
    }

    /// A draft with no meaningful title or body — discarded on abandon (RULES.md §1, §4). Structure
    /// markers alone (e.g. an abandoned empty "- ") are not content, so the *visible* text is what counts.
    var isEmptyDraft: Bool { Self.isEmptyDraft(title: title, body: body) }

    /// The one definition of empty, usable on plain values (sync snapshots) as well as on the model.
    static func isEmptyDraft(title: String?, body: String) -> Bool {
        normalizedTitle(title) == nil &&
        MarkupDocument(body).visibleText().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// True when this note has no project membership.
    var isStandalone: Bool { projectID == nil }
}
