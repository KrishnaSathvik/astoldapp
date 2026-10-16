import CloudKit
import Foundation
import SwiftData

/// What still has to reach the server, derived from the library and the metadata store — never only
/// remembered (`docs/m5.0-icloud-sync-design.md` §2).
struct PendingChanges: Equatable, Sendable {
    var saves: Set<String> = []
    var deletes: Set<String> = []
    var isEmpty: Bool { saves.isEmpty && deletes.isEmpty }
    var count: Int { saves.count + deletes.count }
}

/// What a send round needs the engine adapter to do next.
struct SyncSendOutcome: Equatable, Sendable {
    /// Records whose pending state may have changed: re-derive them.
    var touched: Set<String> = []
    var needsZone = false
    var zoneDeletedByUser = false
    var errors: [SyncIssue] = []
}

/// Problems the person can understand and act on. Shown, never logged with content.
enum SyncIssue: Equatable, Sendable {
    case quotaExceeded
    case networkUnavailable
    case notAuthenticated
    case newerAppVersionNeeded
    case serviceUnavailable
    /// Changes arrived but could not be written into the library on this device.
    case couldNotSaveLocally
    case other(code: Int)
}

/// The sync brain, independent of `CKSyncEngine` so two devices can be simulated in tests.
///
/// The library stays authoritative and is written only through short-lived contexts whose author is
/// ``author``, so applied server changes are never mistaken for local edits. Merging is
/// ``SyncMerge``; persistence of bases and tombstones is ``SyncMetadataStore``.
@MainActor
final class SyncCoordinator {
    static let author = "sync"

    let container: ModelContainer
    let metadata: SyncMetadataStore
    let assetDirectory: URL
    var now: () -> Date
    /// How long a confirmed soft delete waits on the server before the record is really deleted, so a
    /// device that edited meanwhile has time to be heard (`docs/m5.0-icloud-sync-design.md` §5).
    var hardDeleteGrace: TimeInterval = 24 * 60 * 60

    /// Notes open in an editor. Server changes to them wait until the editor lets go.
    private(set) var heldNoteIDs: Set<UUID> = []
    /// Records written by a newer As Told; kept on the server untouched, surfaced in status.
    private(set) var newerFormatRecords: Set<String> = []

    init(container: ModelContainer, metadata: SyncMetadataStore,
         assetDirectory: URL = FileManager.default.temporaryDirectory, now: @escaping () -> Date = { .now }) {
        self.container = container
        self.metadata = metadata
        self.assetDirectory = assetDirectory
        self.now = now
    }

    private func makeContext() -> ModelContext {
        let context = ModelContext(container)
        context.author = Self.author
        context.autosaveEnabled = false
        return context
    }

    // MARK: - Pending (the diff)

    func pendingChanges() throws -> PendingChanges {
        let context = makeContext()
        let notes = try context.fetch(FetchDescriptor<Note>())
        let projects = try context.fetch(FetchDescriptor<Project>())
        var rows = Dictionary(try metadata.allRows().map { ($0.recordName, $0) }, uniquingKeysWith: { a, _ in a })
        var pending = PendingChanges()
        for note in notes {
            let name = note.id.uuidString
            apply(notePending(note.syncSnapshot, row: rows.removeValue(forKey: name)), name, to: &pending)
        }
        for project in projects {
            let name = project.id.uuidString
            apply(projectPending(project.syncSnapshot, row: rows.removeValue(forKey: name)), name, to: &pending)
        }
        for (name, row) in rows {
            apply(tombstonePending(row), name, to: &pending)
        }
        return pending
    }

    /// The same diff for just these records.
    func pendingChanges(for names: Set<String>) throws -> PendingChanges {
        let context = makeContext()
        var pending = PendingChanges()
        for name in names {
            apply(try pendingChange(name, in: context), name, to: &pending)
        }
        return pending
    }

    enum Change: Equatable { case save, delete }

    private func apply(_ change: Change?, _ name: String, to pending: inout PendingChanges) {
        switch change {
        case .save: pending.saves.insert(name)
        case .delete: pending.deletes.insert(name)
        case nil: break
        }
    }

    private func pendingChange(_ name: String, in context: ModelContext) throws -> Change? {
        guard let id = UUID(uuidString: name) else { return nil }
        let row = try metadata.row(name)
        if let note = try fetchNote(id, in: context) { return notePending(note.syncSnapshot, row: row) }
        if let project = try fetchProject(id, in: context) { return projectPending(project.syncSnapshot, row: row) }
        return row.flatMap(tombstonePending)
    }

    private func notePending(_ s: NoteSnapshot, row: SyncRecordState?) -> Change? {
        guard let row else {
            // Never on the server: an empty draft or a note deleted before it was ever sent stays local.
            return (s.isEmptyDraft || s.deletedAt != nil) ? nil : .save
        }
        // A server change is waiting for the editor to let go; sending now would only conflict.
        if hasDeferred(row) { return nil }
        guard let base = row.noteBase else { return .save }
        let differs = s.contentHash != base.contentHash || s.projectID != base.projectID
            || s.deletedAt != base.deletedAt || s.conflictOf != base.conflictOf
        return differs ? .save : nil
    }

    private func projectPending(_ s: ProjectSnapshot, row: SyncRecordState?) -> Change? {
        guard let row else { return s.deletedAt == nil ? .save : nil }
        guard let base = row.projectBase else { return .save }
        return (s.name != base.name || s.deletedAt != base.deletedAt) ? .save : nil
    }

    /// The local record is gone but the server still has it: phase one sends the soft delete (a
    /// conflict-checked save); phase two, after the grace period, deletes the record.
    private func tombstonePending(_ row: SyncRecordState) -> Change? {
        guard let deletedAt = row.baseDeletedAt else { return .save }
        return now().timeIntervalSince(deletedAt) >= hardDeleteGrace ? .delete : nil
    }

    private func hasDeferred(_ row: SyncRecordState) -> Bool {
        row.deferredSnapshot != nil || row.deferredDeletion
    }

    // MARK: - Building records to send

    /// The record to send for a pending save, or `nil` if it no longer needs sending.
    func recordToSave(_ name: String) throws -> CKRecord? {
        guard let id = UUID(uuidString: name) else { return nil }
        let context = makeContext()
        guard try pendingChange(name, in: context) == .save else { return nil }
        let row = try metadata.row(name)
        if let note = try fetchNote(id, in: context) {
            let record = SyncRecordCoding.baseRecord(type: SyncRecordCoding.noteType, id: id, systemFields: row?.systemFields)
            try SyncRecordCoding.write(note.syncSnapshot, into: record, assetDirectory: assetDirectory)
            return record
        }
        if let project = try fetchProject(id, in: context) {
            let record = SyncRecordCoding.baseRecord(type: SyncRecordCoding.projectType, id: id, systemFields: row?.systemFields)
            SyncRecordCoding.write(project.syncSnapshot, into: record)
            return record
        }
        if let row {
            return SyncRecordCoding.tombstone(type: row.kind, id: id, systemFields: row.systemFields, deletedAt: now())
        }
        return nil
    }

    // MARK: - Applying what the server sent

    func applyFetched(records: [CKRecord], deletions: [(id: CKRecord.ID, type: String)]) throws {
        let context = makeContext()
        for record in records {
            try applyServerRecord(record, in: context)
        }
        for deletion in deletions {
            try applyRemoteDeletion(deletion.id.recordName, type: deletion.type, in: context)
        }
        try detachNotesFromDeletedProjects(in: context)
        try commit(context)
    }

    /// A note must never point at a project that is gone, or it would vanish from the library: members
    /// of a deleted project become standalone, as `ProjectStore.deleteProjectRetainingNotes` does. Run
    /// after a whole batch, because a note and its project's deletion can arrive in either order. The
    /// detachment is an ordinary local change, so it syncs.
    private func detachNotesFromDeletedProjects(in context: ModelContext) throws {
        let deleted = Set(try context.fetch(FetchDescriptor<Project>(predicate: #Predicate { $0.deletedAt != nil })).map(\.id))
        guard !deleted.isEmpty else { return }
        let members = try context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.projectID != nil }))
        for note in members where deleted.contains(note.projectID!) {
            note.projectID = nil
            note.updatedAt = now()
        }
    }

    private func applyServerRecord(_ record: CKRecord, in context: ModelContext) throws {
        let name = record.recordID.recordName
        if SyncRecordCoding.isFromNewerFormat(record) {
            newerFormatRecords.insert(name)
            return
        }
        let systemFields = SyncRecordCoding.encodeSystemFields(of: record)
        switch record.recordType {
        case SyncRecordCoding.noteType:
            guard let server = SyncRecordCoding.noteSnapshot(from: record) else { return }
            if heldNoteIDs.contains(server.id) {
                let row = try metadata.rowOrNew(name, kind: .note)
                row.deferredSnapshot = try JSONEncoder().encode(server)
                row.deferredSystemFields = systemFields
                row.deferredDeletion = false
                return
            }
            try resolveNote(server, systemFields: systemFields, in: context)
        case SyncRecordCoding.projectType:
            guard let server = SyncRecordCoding.projectSnapshot(from: record) else { return }
            try resolveProject(server, systemFields: systemFields, in: context)
        default:
            return
        }
    }

    private func resolveNote(_ server: NoteSnapshot, systemFields: Data, in context: ModelContext) throws {
        let name = server.id.uuidString
        let local = try fetchNote(server.id, in: context)
        let row = try metadata.row(name)
        switch SyncMerge.resolve(local: local?.syncSnapshot, server: server, base: row?.noteBase, now: now()) {
        case .apply(let merged):
            if let local { local.apply(merged) } else { context.insert(Note(merged)) }
        case .stayDeleted:
            break
        case .conflict(let original, let copy):
            if let local { local.apply(original) } else { context.insert(Note(original)) }
            context.insert(Note(copy))
        }
        let confirmed = try metadata.rowOrNew(name, kind: .note)
        confirmed.baseContentHash = server.contentHash
        confirmed.baseProjectID = server.projectID
        confirmed.baseDeletedAt = server.deletedAt
        confirmed.baseConflictOf = server.conflictOf
        confirmed.systemFields = systemFields
    }

    private func resolveProject(_ server: ProjectSnapshot, systemFields: Data, in context: ModelContext) throws {
        let name = server.id.uuidString
        let local = try fetchProject(server.id, in: context)
        let row = try metadata.row(name)
        switch SyncMerge.resolve(local: local?.syncSnapshot, server: server, base: row?.projectBase) {
        case .apply(let merged):
            if let local { local.apply(merged) } else { context.insert(Project(merged)) }
        case .stayDeleted:
            break
        }
        let confirmed = try metadata.rowOrNew(name, kind: .project)
        confirmed.baseName = server.name
        confirmed.baseDeletedAt = server.deletedAt
        confirmed.systemFields = systemFields
    }

    private func applyRemoteDeletion(_ name: String, type: String, in context: ModelContext) throws {
        guard let id = UUID(uuidString: name) else { return }
        let row = try metadata.row(name)
        if type == SyncRecordCoding.projectType {
            if let project = try fetchProject(id, in: context) {
                // Deleting a project never deletes a note: members become standalone, as `ProjectStore` does.
                let members = try context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.projectID == id }))
                for note in members {
                    note.projectID = nil
                    note.updatedAt = now()
                }
                context.delete(project)
            }
            try metadata.remove(name)
            return
        }
        if heldNoteIDs.contains(id), let row {
            row.deferredDeletion = true
            row.deferredSnapshot = nil
            return
        }
        if let local = try fetchNote(id, in: context) {
            let s = local.syncSnapshot
            let unchanged = row?.noteBase.map {
                s.contentHash == $0.contentHash && s.projectID == $0.projectID
                    && s.deletedAt == $0.deletedAt && s.conflictOf == $0.conflictOf
            } ?? false
            // Unsent edits survive a deletion: dropping the row makes the note a new upload.
            if unchanged { context.delete(local) }
        }
        try metadata.remove(name)
    }

    // MARK: - Send results

    func handleSent(saved: [CKRecord], deleted: [CKRecord.ID],
                    failedSaves: [(record: CKRecord, error: CKError)],
                    failedDeletes: [(id: CKRecord.ID, error: CKError)]) throws -> SyncSendOutcome {
        let context = makeContext()
        var outcome = SyncSendOutcome()
        for record in saved {
            let name = record.recordID.recordName
            outcome.touched.insert(name)
            guard let id = UUID(uuidString: name) else { continue }
            let systemFields = SyncRecordCoding.encodeSystemFields(of: record)
            switch record.recordType {
            case SyncRecordCoding.noteType:
                let row = try metadata.rowOrNew(name, kind: .note)
                row.systemFields = systemFields
                if try fetchNote(id, in: context) == nil {
                    // A tombstone: only the soft-delete marker was sent; the words' base is unchanged.
                    row.baseDeletedAt = record[SyncRecordCoding.Key.deletedAt] as? Date
                    if row.baseContentHash == nil { row.baseContentHash = "" }
                } else if let sent = SyncRecordCoding.noteSnapshot(from: record) {
                    row.baseContentHash = sent.contentHash
                    row.baseProjectID = sent.projectID
                    row.baseDeletedAt = sent.deletedAt
                    row.baseConflictOf = sent.conflictOf
                }
            case SyncRecordCoding.projectType:
                let row = try metadata.rowOrNew(name, kind: .project)
                row.systemFields = systemFields
                if try fetchProject(id, in: context) == nil {
                    row.baseDeletedAt = record[SyncRecordCoding.Key.deletedAt] as? Date
                    if row.baseName == nil { row.baseName = "" }
                } else if let sent = SyncRecordCoding.projectSnapshot(from: record) {
                    row.baseName = sent.name
                    row.baseDeletedAt = sent.deletedAt
                }
            default:
                break
            }
        }
        for id in deleted {
            outcome.touched.insert(id.recordName)
            try metadata.remove(id.recordName)
        }
        for failure in failedSaves {
            let name = failure.record.recordID.recordName
            outcome.touched.insert(name)
            switch failure.error.code {
            case .serverRecordChanged:
                if let server = failure.error.serverRecord { try applyServerRecord(server, in: context) }
            case .unknownItem:
                // The server no longer has it. A local note with edits is sent again as new; a tombstone
                // has nothing left to delete.
                try metadata.remove(name)
            case .zoneNotFound:
                outcome.needsZone = true
            case .userDeletedZone:
                outcome.zoneDeletedByUser = true
            default:
                outcome.errors.append(Self.issue(for: failure.error))
            }
        }
        for failure in failedDeletes {
            outcome.touched.insert(failure.id.recordName)
            switch failure.error.code {
            case .unknownItem: try metadata.remove(failure.id.recordName)
            case .zoneNotFound: outcome.needsZone = true
            case .userDeletedZone: outcome.zoneDeletedByUser = true
            default: outcome.errors.append(Self.issue(for: failure.error))
            }
        }
        try commit(context)
        return outcome
    }

    static func issue(for error: CKError) -> SyncIssue {
        switch error.code {
        case .quotaExceeded: .quotaExceeded
        case .networkUnavailable, .networkFailure: .networkUnavailable
        case .notAuthenticated: .notAuthenticated
        case .incompatibleVersion: .newerAppVersionNeeded
        case .serviceUnavailable, .requestRateLimited, .zoneBusy: .serviceUnavailable
        default: .other(code: error.code.rawValue)
        }
    }

    // MARK: - Editor holds

    /// The note is open in an editor: server changes to it wait, so nothing is written under the person
    /// typing and then overwritten by their next autosave.
    func hold(noteID: UUID) {
        heldNoteIDs.insert(noteID)
    }

    /// The editor let go (after its final save). Anything that waited is merged now, so an edit made on
    /// another device meanwhile becomes a conflict copy rather than being lost.
    func release(noteID: UUID) throws {
        heldNoteIDs.remove(noteID)
        let name = noteID.uuidString
        guard let row = try metadata.row(name), hasDeferred(row) else { return }
        let context = makeContext()
        if row.deferredDeletion {
            row.deferredDeletion = false
            try applyRemoteDeletion(name, type: SyncRecordCoding.noteType, in: context)
        } else if let data = row.deferredSnapshot, let fields = row.deferredSystemFields {
            let server = try JSONDecoder().decode(NoteSnapshot.self, from: data)
            row.deferredSnapshot = nil
            row.deferredSystemFields = nil
            try resolveNote(server, systemFields: fields, in: context)
        }
        try commit(context)
    }

    // MARK: - Helpers

    private func commit(_ context: ModelContext) throws {
        if context.hasChanges { try context.save() }
        try metadata.save()
    }

    private func fetchNote(_ id: UUID, in context: ModelContext) throws -> Note? {
        var descriptor = FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private func fetchProject(_ id: UUID, in context: ModelContext) throws -> Project? {
        var descriptor = FetchDescriptor<Project>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}
