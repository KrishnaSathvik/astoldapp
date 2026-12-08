import Foundation
import SwiftData

/// One row per record the server has confirmed — the **base** each merge is measured against, and the
/// durable tombstone for a deletion still on its way (`docs/m5.0-icloud-sync-design.md` §2).
///
/// A row is created only from a server response and removed only when the server confirms the record
/// is gone. While a row exists without a local note, that note's deletion is pending, whatever the
/// launch purges did to the local copy.
@Model
final class SyncRecordState {
    @Attribute(.unique) var recordName: String
    var kind: String
    var systemFields: Data?
    var baseContentHash: String?
    var baseProjectID: UUID?
    var baseDeletedAt: Date?
    var baseName: String?
    /// Last confirmed conflict-copy marker. Optional, so an existing metadata file gains it as nil.
    var baseConflictOf: UUID?
    /// A server change that arrived while the note was open in an editor, held until the editor lets go
    /// so it is merged rather than written underneath the person typing.
    var deferredSnapshot: Data?
    var deferredSystemFields: Data?
    var deferredDeletion: Bool = false
    /// The person chose **Delete Now** in Recently Deleted. The server record is deleted on the next
    /// send instead of after the 30-day grace, so other devices drop it from their Recently Deleted
    /// too. Defaulted, so an existing metadata file gains it as `false`.
    var purgeRequested: Bool = false

    init(recordName: String, kind: String) {
        self.recordName = recordName
        self.kind = kind
    }

    var noteBase: NoteBase? {
        baseContentHash.map {
            NoteBase(contentHash: $0, projectID: baseProjectID, deletedAt: baseDeletedAt,
                     conflictOf: baseConflictOf)
        }
    }

    var projectBase: ProjectBase? {
        baseName.map { ProjectBase(name: $0, deletedAt: baseDeletedAt) }
    }
}

/// Engine state and the account this library is bound to. One row.
@Model
final class SyncEngineSnapshot {
    @Attribute(.unique) var key: String
    var serialization: Data?
    /// SHA-256 of the iCloud user record name the library was first synced with.
    var accountHash: String?

    init(key: String = "engine") { self.key = key }
}

enum SyncRecordKind: String, Sendable {
    case note = "Note"
    case project = "Project"
}

/// Owns the sync metadata file. Separate from the note library on purpose: it is not the user's data,
/// it never syncs, and resetting it can never touch a note.
@MainActor
final class SyncMetadataStore {
    var beforeSave: () throws -> Void = {}
    private(set) var context: ModelContext

    init(inMemory: Bool = false, url: URL? = nil) throws {
        let schema = Schema([SyncRecordState.self, SyncEngineSnapshot.self])
        let config: ModelConfiguration
        if let url {
            config = ModelConfiguration("SyncMetadata", schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            config = ModelConfiguration("SyncMetadata", schema: schema, isStoredInMemoryOnly: inMemory,
                                        cloudKitDatabase: .none)
        }
        let container = try ModelContainer(for: schema, configurations: config)
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    private init(container: ModelContainer, beforeSave: @escaping () throws -> Void) {
        context = ModelContext(container)
        context.autosaveEnabled = false
        self.beforeSave = beforeSave
    }

    /// Stage acknowledgement separately: readers only see the last durable metadata.
    func transaction() -> SyncMetadataStore {
        SyncMetadataStore(container: context.container, beforeSave: { [unowned self] in try self.beforeSave() })
    }

    func refreshAfterTransaction() {
        context = ModelContext(context.container)
        context.autosaveEnabled = false
    }

    /// Where the real app keeps it: Application Support, beside the library, never inside it.
    static func defaultURL() throws -> URL {
        let folder = URL.applicationSupportDirectory.appending(path: "Sync", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: "SyncMetadata.store")
    }

    func row(_ recordName: String) throws -> SyncRecordState? {
        var descriptor = FetchDescriptor<SyncRecordState>(predicate: #Predicate { $0.recordName == recordName })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func rowOrNew(_ recordName: String, kind: SyncRecordKind) throws -> SyncRecordState {
        if let existing = try row(recordName) { return existing }
        let row = SyncRecordState(recordName: recordName, kind: kind.rawValue)
        context.insert(row)
        return row
    }

    func allRows() throws -> [SyncRecordState] {
        try context.fetch(FetchDescriptor<SyncRecordState>())
    }

    func remove(_ recordName: String) throws {
        if let row = try row(recordName) { context.delete(row) }
    }

    var engine: SyncEngineSnapshot {
        get throws {
            if let existing = try context.fetch(FetchDescriptor<SyncEngineSnapshot>()).first { return existing }
            let snapshot = SyncEngineSnapshot()
            context.insert(snapshot)
            return snapshot
        }
    }

    /// Forgets every base, tombstone and the engine state: used only when the library is rebound to a
    /// different iCloud account with the owner's explicit consent. Notes are not in this store.
    func resetAll() throws {
        let staged = transaction()
        try staged.removeAllRecords()
        for engine in try staged.context.fetch(FetchDescriptor<SyncEngineSnapshot>()) {
            staged.context.delete(engine)
        }
        try staged.save()
        refreshAfterTransaction()
    }

    /// ModelContext's bulk delete writes immediately; delete tracked rows so the save boundary
    /// (and its failure) still decides when metadata disappears.
    func removeAllRecords() throws {
        for row in try allRows() { context.delete(row) }
    }

    func save() throws {
        if context.hasChanges { try beforeSave(); try context.save() }
    }
}
