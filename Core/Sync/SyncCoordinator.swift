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
    private var transactionMetadata: SyncMetadataStore?
    private var state: SyncMetadataStore { transactionMetadata ?? metadata }
    private final class PendingWrite {
        let apply: (ModelContext) throws -> SyncSendOutcome
        var savedLibraryMetadata: SyncMetadataStore?
        var outcome = SyncSendOutcome()
        init(_ apply: @escaping (ModelContext) throws -> SyncSendOutcome) { self.apply = apply }
    }
    private var pendingWrites: [PendingWrite] = []
    private var completedOutcomes: [SyncSendOutcome] = []
    var hasPendingLocalWrites: Bool { !pendingWrites.isEmpty }
    enum PersistenceError: Error { case retryRequired }

    let assetDirectory: URL
    /// Fault injection at the real library-write boundary; production uses the default no-op.
    var beforeLibrarySave: () throws -> Void = {}
    var now: () -> Date
    /// How long a confirmed soft delete waits before the CloudKit record is really deleted. Same
    /// window as local Recently Deleted (`DeletionRetention`).
    var hardDeleteGrace: TimeInterval = DeletionRetention.interval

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
        guard !hasPendingLocalWrites else { throw PersistenceError.retryRequired }
        let context = makeContext()
        let notes = try context.fetch(FetchDescriptor<Note>())
        let projects = try context.fetch(FetchDescriptor<Project>())
        var rows = Dictionary(try state.allRows().map { ($0.recordName, $0) }, uniquingKeysWith: { a, _ in a })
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
        guard !hasPendingLocalWrites else { throw PersistenceError.retryRequired }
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
        let row = try state.row(name)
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
        // Delete Now: the soft delete is confirmed, so there is no grace left to wait out.
        if row.purgeRequested { return .delete }
        return now().timeIntervalSince(deletedAt) >= hardDeleteGrace ? .delete : nil
    }

    private func hasDeferred(_ row: SyncRecordState) -> Bool {
        row.deferredSnapshot != nil || row.deferredDeletion
    }

    // MARK: - Building records to send

    /// The record to send for a pending save, or `nil` if it no longer needs sending.
    func recordToSave(_ name: String) throws -> CKRecord? {
        guard !hasPendingLocalWrites else { throw PersistenceError.retryRequired }
        guard let id = UUID(uuidString: name) else { return nil }
        let context = makeContext()
        guard try pendingChange(name, in: context) == .save else { return nil }
        let row = try state.row(name)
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
        // Own the words even if an engine-provided CKAsset file goes away before Retry.
        let records = retained(records)
        _ = try enqueue { [unowned self] context in
            for record in records { try applyServerRecord(record, in: context) }
            for deletion in deletions {
                try applyRemoteDeletion(deletion.id.recordName, type: deletion.type, in: context)
            }
            try detachNotesFromDeletedProjects(in: context)
            return SyncSendOutcome()
        }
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
                let row = try state.rowOrNew(name, kind: .note)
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
        let row = try state.row(name)
        let existsLocally: Bool
        switch SyncMerge.resolve(local: local?.syncSnapshot, server: server, base: row?.noteBase, now: now()) {
        case .apply(let merged):
            if let local { local.apply(merged) } else { context.insert(Note(merged)) }
            existsLocally = true
        case .stayDeleted:
            existsLocally = local != nil
        case .conflict(let original, let copy):
            if let local { local.apply(original) } else { context.insert(Note(original)) }
            context.insert(Note(copy))
            existsLocally = true
        }
        let confirmed = try state.rowOrNew(name, kind: .note)
        // An edit from another device brought the note back: a Delete Now made before it no longer
        // applies, and a later deletion gets its full 30 days again.
        if existsLocally { confirmed.purgeRequested = false }
        confirmed.baseContentHash = server.contentHash
        confirmed.baseProjectID = server.projectID
        confirmed.baseDeletedAt = server.deletedAt
        confirmed.baseConflictOf = server.conflictOf
        confirmed.systemFields = systemFields
    }

    private func resolveProject(_ server: ProjectSnapshot, systemFields: Data, in context: ModelContext) throws {
        let name = server.id.uuidString
        let local = try fetchProject(server.id, in: context)
        let row = try state.row(name)
        switch SyncMerge.resolve(local: local?.syncSnapshot, server: server, base: row?.projectBase) {
        case .apply(let merged):
            if let local { local.apply(merged) } else { context.insert(Project(merged)) }
        case .stayDeleted:
            break
        }
        let confirmed = try state.rowOrNew(name, kind: .project)
        confirmed.baseName = server.name
        confirmed.baseDeletedAt = server.deletedAt
        confirmed.systemFields = systemFields
    }

    private func applyRemoteDeletion(_ name: String, type: String, in context: ModelContext) throws {
        guard let id = UUID(uuidString: name) else { return }
        let row = try state.row(name)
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
            try state.remove(name)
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
        try state.remove(name)
    }

    // MARK: - Send results

    func handleSent(saved: [CKRecord], deleted: [CKRecord.ID],
                    failedSaves: [(record: CKRecord, error: CKError)],
                    failedDeletes: [(id: CKRecord.ID, error: CKError)]) throws -> SyncSendOutcome {
        let saved = retained(saved)
        let failedSaves = failedSaves.map { failure in
            var info = failure.error.userInfo
            if let server = failure.error.serverRecord {
                info[CKRecordChangedErrorServerRecordKey] = retained([server])[0]
            }
            return (record: failure.record, error: CKError(failure.error.code, userInfo: info))
        }
        return try enqueue { [unowned self] context in
            var outcome = SyncSendOutcome()
            for record in saved {
                let name = record.recordID.recordName
                outcome.touched.insert(name)
                guard let id = UUID(uuidString: name) else { continue }
                let systemFields = SyncRecordCoding.encodeSystemFields(of: record)
                switch record.recordType {
                case SyncRecordCoding.noteType:
                    let row = try state.rowOrNew(name, kind: .note)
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
                    let row = try state.rowOrNew(name, kind: .project)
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
                try state.remove(id.recordName)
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
                    try state.remove(name)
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
                case .unknownItem: try state.remove(failure.id.recordName)
                case .zoneNotFound: outcome.needsZone = true
                case .userDeletedZone: outcome.zoneDeletedByUser = true
                default: outcome.errors.append(Self.issue(for: failure.error))
                }
            }
            return outcome
        }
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
        _ = try enqueue { [unowned self] context in
            // A newly opened editor owns this note again; leave its remote change deferred.
            guard !heldNoteIDs.contains(noteID) else { return SyncSendOutcome() }
            let name = noteID.uuidString
            guard let row = try state.row(name), hasDeferred(row) else { return SyncSendOutcome() }
            if row.deferredDeletion {
                row.deferredDeletion = false
                try applyRemoteDeletion(name, type: SyncRecordCoding.noteType, in: context)
            } else if let data = row.deferredSnapshot, let fields = row.deferredSystemFields {
                let server = try JSONDecoder().decode(NoteSnapshot.self, from: data)
                row.deferredSnapshot = nil
                row.deferredSystemFields = nil
                try resolveNote(server, systemFields: fields, in: context)
            }
            return SyncSendOutcome()
        }
    }

    // MARK: - Delete Now

    /// **Delete Now** from Recently Deleted. Only notes already in Recently Deleted are touched. The
    /// local note goes at once, and a record the server holds is marked so the next send deletes it
    /// rather than waiting out the grace — one write, through the same boundary as every other.
    func removeDeletedNotesNow(_ ids: [UUID]) throws {
        _ = try enqueue { [unowned self] context in
            for id in ids {
                guard let note = try fetchNote(id, in: context), note.deletedAt != nil else { continue }
                context.delete(note)
                if let row = try state.row(id.uuidString) { row.purgeRequested = true }
            }
            return SyncSendOutcome()
        }
    }

    // MARK: - Local persistence boundary

    private func enqueue(_ apply: @escaping (ModelContext) throws -> SyncSendOutcome) throws -> SyncSendOutcome {
        let wasBlocked = hasPendingLocalWrites
        pendingWrites.append(PendingWrite(apply))
        // Later engine callbacks remain ordered and cannot acknowledge past a failed write.
        guard !wasBlocked else { throw PersistenceError.retryRequired }
        return try retryPendingWrites().last ?? SyncSendOutcome()
    }

    /// Library failure re-merges against current disk state. Metadata failure resumes *after* the
    /// successful library write, so Retry cannot manufacture another conflict copy.
    @discardableResult
    func retryPendingWrites() throws -> [SyncSendOutcome] {
        while let write = pendingWrites.first {
            if write.savedLibraryMetadata == nil {
                let staged = metadata.transaction()
                transactionMetadata = staged
                defer { transactionMetadata = nil }
                let context = makeContext()
                write.outcome = try write.apply(context)
                if context.hasChanges { try beforeLibrarySave(); try context.save() }
                write.savedLibraryMetadata = staged
            }
            try write.savedLibraryMetadata!.save()
            metadata.refreshAfterTransaction()
            completedOutcomes.append(write.outcome)
            pendingWrites.removeFirst()
        }
        let outcomes = completedOutcomes
        completedOutcomes = []
        return outcomes
    }

    /// Deferred changes are already durable; a relaunch has no editor holds to release them.
    func releaseUnheldDeferredChanges() throws {
        let ids = try metadata.allRows().filter { hasDeferred($0) }
            .compactMap { UUID(uuidString: $0.recordName) }.filter { !heldNoteIDs.contains($0) }
        for id in ids { try release(noteID: id) }
    }

    private func retained(_ records: [CKRecord]) -> [CKRecord] {
        records.map { record in
            let copy = record.copy() as! CKRecord
            if let note = SyncRecordCoding.noteSnapshot(from: record) {
                copy[SyncRecordCoding.Key.body] = note.body as CKRecordValue
                copy[SyncRecordCoding.Key.bodyAsset] = nil
            }
            return copy
        }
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
