import Foundation

/// What this device last confirmed the server held for a note (`docs/m5.0-icloud-sync-design.md` §2).
struct NoteBase: Equatable, Sendable {
    var contentHash: String
    var projectID: UUID?
    var deletedAt: Date?
    /// The conflict-copy marker last confirmed on the server. Clearing it is a syncable change:
    /// Keep Both has to reach the other device, and the words themselves stay untouched.
    var conflictOf: UUID? = nil
}

struct ProjectBase: Equatable, Sendable {
    var name: String
    var deletedAt: Date?
}

/// Three-way merges against the base. Pure: no models, no CloudKit, no clock except what is passed in.
///
/// The rule the whole table serves: **an edit is never silently dropped.** When the words changed on
/// both sides and differ, both versions are kept. When an edit meets a deletion, the edit wins.
/// Placement (`projectID`) and labels (a project's name) are not writing, so they settle by
/// last-writer-wins on `updatedAt`.
enum SyncMerge {
    enum NoteResolution: Equatable {
        /// Write this onto the local note (creating it if needed).
        case apply(NoteSnapshot)
        /// The local note stays deleted; the server copy offers nothing that must survive.
        case stayDeleted
        /// Both edited the words differently: the server's version keeps the record, and the local
        /// version is kept beside it as a new note.
        case conflict(original: NoteSnapshot, copy: NoteSnapshot)
    }

    static func resolve(local: NoteSnapshot?, server: NoteSnapshot, base: NoteBase?,
                        newCopyID: UUID = UUID(), now: Date = .now) -> NoteResolution {
        let serverContentChanged = base.map { server.contentHash != $0.contentHash } ?? true

        guard let local else {
            // Gone here. If the server only carries what this device already saw, the deletion stands;
            // if someone edited the words since, the edit wins and the note comes back.
            if base != nil, !serverContentChanged { return .stayDeleted }
            return .apply(server)
        }

        let localContentChanged = base.map { local.contentHash != $0.contentHash } ?? true
        let sameWords = local.contentHash == server.contentHash

        if !sameWords && localContentChanged && serverContentChanged {
            var copy = local
            copy.id = newCopyID
            copy.conflictOf = server.id
            copy.deletedAt = nil
            copy.updatedAt = now
            return .conflict(original: server, copy: copy)
        }

        var merged = local
        if !sameWords && !localContentChanged {
            merged.title = server.title
            merged.body = server.body
        }
        let localWins = local.updatedAt >= server.updatedAt
        merged.projectID = threeWay(local: local.projectID, server: server.projectID,
                                    base: base.map(\.projectID), localWins: localWins)
        merged.deletedAt = threeWay(local: local.deletedAt, server: server.deletedAt,
                                    base: base.map(\.deletedAt), localWins: localWins)
        // An edit beats a deletion, whichever side each came from.
        if (serverContentChanged && !sameWords && local.deletedAt != nil && server.deletedAt == nil)
            || (localContentChanged && !sameWords && server.deletedAt != nil && local.deletedAt == nil) {
            merged.deletedAt = nil
        }
        merged.createdAt = min(local.createdAt, server.createdAt)
        merged.updatedAt = max(local.updatedAt, server.updatedAt)
        merged.conflictOf = threeWay(local: local.conflictOf, server: server.conflictOf,
                                     base: base.map(\.conflictOf), localWins: localWins)
        return .apply(merged)
    }

    enum ProjectResolution: Equatable {
        case apply(ProjectSnapshot)
        /// Project deletions win: deleting one never deletes a note (`ProjectStore`), so nothing written
        /// is lost by letting it stand.
        case stayDeleted
    }

    static func resolve(local: ProjectSnapshot?, server: ProjectSnapshot, base: ProjectBase?) -> ProjectResolution {
        guard let local else {
            return base == nil ? .apply(server) : .stayDeleted
        }
        var merged = local
        let localWins = local.updatedAt >= server.updatedAt
        merged.name = threeWay(local: local.name, server: server.name, base: base.map(\.name),
                               localWins: localWins)
        merged.deletedAt = local.deletedAt ?? server.deletedAt
        merged.createdAt = min(local.createdAt, server.createdAt)
        merged.updatedAt = max(local.updatedAt, server.updatedAt)
        return .apply(merged)
    }

    /// Whoever changed the field since the base wins; if both did (or there is no base), the later
    /// `updatedAt` does. `base` is `nil` when there is no base at all, and `.some(nil)` when the base
    /// value itself was empty.
    static func threeWay<T: Equatable>(local: T, server: T, base: T?, localWins: Bool) -> T {
        if local == server { return local }
        if let base {
            if local == base { return server }
            if server == base { return local }
        }
        return localWins ? local : server
    }
}
