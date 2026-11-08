import CloudKit
import Foundation
import SwiftData
import Testing
#if os(macOS)
@testable import AsToldMac
#else
@testable import Yourly
#endif

// MARK: - A fake private database with change tags

/// Emulates the one CloudKit behaviour the data-safety design depends on: a save based on a stale
/// version is refused with the server's record (`serverRecordChanged`), instead of overwriting.
///
/// `CKRecord` change tags cannot be minted outside CloudKit, so the fake remembers which version each
/// device last saw. A device "carries a tag" exactly when its metadata row holds system fields, which
/// is when the real client would send one.
@MainActor
final class FakeCloud {
    private struct Stored { var record: CKRecord; var version: Int }
    private var records: [String: Stored] = [:]
    private var log: [(seq: Int, name: String, type: String, deleted: Bool)] = []
    private var seq = 0
    private var known: [Int: [String: Int]] = [:]

    var liveRecordNames: Set<String> { Set(records.keys) }

    func record(_ name: String) -> CKRecord? { records[name]?.record }

    func save(_ record: CKRecord, from device: Int, tagged: Bool) -> Result<CKRecord, CKError> {
        let name = record.recordID.recordName
        let seen = tagged ? known[device]?[name] : nil
        if let stored = records[name] {
            guard seen == stored.version else {
                known[device, default: [:]][name] = stored.version
                return .failure(CKError(.serverRecordChanged,
                                        userInfo: [CKRecordChangedErrorServerRecordKey: stored.record.copy() as! CKRecord]))
            }
            let merged = stored.record.copy() as! CKRecord
            for key in record.changedKeys() { merged[key] = record[key] }
            return commit(merged, from: device)
        }
        if tagged, seen != nil { return .failure(CKError(.unknownItem)) }
        let fresh = CKRecord(recordType: record.recordType, recordID: record.recordID)
        for key in record.allKeys() { fresh[key] = record[key] }
        return commit(fresh, from: device)
    }

    private func commit(_ record: CKRecord, from device: Int) -> Result<CKRecord, CKError> {
        let name = record.recordID.recordName
        let version = (records[name]?.version ?? 0) + 1
        records[name] = Stored(record: record, version: version)
        known[device, default: [:]][name] = version
        seq += 1
        log.append((seq, name, record.recordType, false))
        return .success(record.copy() as! CKRecord)
    }

    func delete(_ id: CKRecord.ID, from device: Int) -> CKError? {
        guard let stored = records.removeValue(forKey: id.recordName) else { return CKError(.unknownItem) }
        seq += 1
        log.append((seq, id.recordName, stored.record.recordType, true))
        return nil
    }

    func changes(since cursor: inout Int, for device: Int) -> ([CKRecord], [(id: CKRecord.ID, type: String)]) {
        var latest: [String: (type: String, deleted: Bool)] = [:]
        for entry in log where entry.seq > cursor { latest[entry.name] = (entry.type, entry.deleted) }
        cursor = seq
        var saved: [CKRecord] = []
        var deleted: [(id: CKRecord.ID, type: String)] = []
        for (name, change) in latest {
            if change.deleted || records[name] == nil {
                deleted.append((SyncRecordCoding.recordID(UUID(uuidString: name)!), change.type))
            } else if let stored = records[name] {
                known[device, default: [:]][name] = stored.version
                saved.append(stored.record.copy() as! CKRecord)
            }
        }
        return (saved, deleted)
    }
}

/// One installed app: its own library and metadata files, a real coordinator, and the fake network.
@MainActor
final class FakeDevice {
    let id: Int
    let cloud: FakeCloud
    let container: ModelContainer
    var metadata: SyncMetadataStore
    var coordinator: SyncCoordinator
    var clock: Date
    private var cursor = 0
    private let files: [URL]
    let metadataURL: URL

    /// Persistence and sync use the same controllable clock, including deletion and purge.
    init(_ id: Int, cloud: FakeCloud, clock: Date = Date(timeIntervalSince1970: 1_800_000_000)) throws {
        self.id = id
        self.cloud = cloud
        self.clock = clock
        let dir = FileManager.default.temporaryDirectory
        let library = dir.appendingPathComponent("sync-lib-\(UUID().uuidString).store")
        metadataURL = dir.appendingPathComponent("sync-meta-\(UUID().uuidString).store")
        files = [library, metadataURL]
        container = try NoteStoreContainer.make(inMemory: false, url: library)
        metadata = try SyncMetadataStore(url: metadataURL)
        coordinator = SyncCoordinator(container: container, metadata: metadata)
        coordinator.now = { [unowned self] in self.clock }
    }

    deinit {
        for url in files {
            for suffix in ["", "-shm", "-wal"] {
                try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
            }
        }
    }

    /// A relaunch: new metadata handle and coordinator over the same files; nothing in memory survives.
    func relaunch() throws {
        metadata = try SyncMetadataStore(url: metadataURL)
        coordinator = SyncCoordinator(container: container, metadata: metadata)
        coordinator.now = { [unowned self] in self.clock }
    }

    var context: ModelContext { ModelContext(container) }

    func independentlyReopenedProjects() throws -> [ProjectSnapshot] {
        let reopened = try NoteStoreContainer.make(inMemory: false, url: files[0])
        return try ModelContext(reopened).fetch(FetchDescriptor<Project>()).map(\.syncSnapshot)
    }

    func independentlyReopenedNotes() throws -> [NoteSnapshot] {
        let reopened = try NoteStoreContainer.make(inMemory: false, url: files[0])
        return try ModelContext(reopened).fetch(FetchDescriptor<Note>()).map(\.syncSnapshot)
    }

    // MARK: Local actions, through the app's own stores

    @discardableResult
    func write(_ body: String, title: String? = nil, project: UUID? = nil) throws -> UUID {
        let ctx = context
        let store = SwiftDataNoteStore(context: ctx, now: { self.clock })
        let note = try store.createDraft(projectID: project)
        note.title = title
        note.body = body
        note.createdAt = clock
        try store.save(note)
        return note.id
    }

    func edit(_ id: UUID, body: String) throws {
        let ctx = context
        let note = try #require(try fetch(id, in: ctx))
        note.body = body
        try SwiftDataNoteStore(context: ctx, now: { self.clock }).save(note)
    }

    func softDelete(_ id: UUID) throws {
        let ctx = context
        try SwiftDataNoteStore(context: ctx, now: { self.clock }).delete(try #require(try fetch(id, in: ctx)))
    }

    func purge() throws {
        let store = SwiftDataNoteStore(context: context, now: { self.clock })
        try store.purgeDeleted()
        try store.purgeEmptyDrafts()
    }

    func createProject(_ name: String) throws -> UUID {
        try SwiftDataProjectStore(context: context).createProject(name: name).id
    }

    func deleteProject(_ id: UUID) throws {
        let ctx = context
        let project = try #require(try ctx.fetch(FetchDescriptor<Project>(predicate: #Predicate { $0.id == id })).first)
        try SwiftDataProjectStore(context: ctx).deleteProjectRetainingNotes(project)
    }

    func move(_ noteID: UUID, to projectID: UUID?) throws {
        let ctx = context
        let note = try #require(try fetch(noteID, in: ctx))
        let project = try projectID.flatMap { pid in
            try ctx.fetch(FetchDescriptor<Project>(predicate: #Predicate { $0.id == pid })).first
        }
        try SwiftDataProjectStore(context: ctx).move(note, to: project)
    }

    func fetch(_ id: UUID, in ctx: ModelContext? = nil) throws -> Note? {
        try (ctx ?? context).fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })).first
    }

    var notes: [NoteSnapshot] {
        get throws { try context.fetch(FetchDescriptor<Note>()).map(\.syncSnapshot) }
    }

    var visibleBodies: Set<String> {
        get throws { Set(try notes.filter { $0.deletedAt == nil }.map(\.body)) }
    }

    var projects: [ProjectSnapshot] {
        get throws { try context.fetch(FetchDescriptor<Project>()).map(\.syncSnapshot) }
    }

    // MARK: Network

    func fetchChanges() throws {
        let (records, deletions) = cloud.changes(since: &cursor, for: id)
        try coordinator.applyFetched(records: records, deletions: deletions)
    }

    /// Sends until nothing is pending (or a bounded number of rounds, so a livelock fails the test).
    func sendChanges(maxRounds: Int = 6) throws {
        for _ in 0..<maxRounds {
            let pending = try coordinator.pendingChanges()
            if pending.isEmpty { return }
            var saved: [CKRecord] = [], deleted: [CKRecord.ID] = []
            var failedSaves: [(record: CKRecord, error: CKError)] = []
            var failedDeletes: [(id: CKRecord.ID, error: CKError)] = []
            for name in pending.saves.sorted() {
                guard let record = try coordinator.recordToSave(name) else { continue }
                let tagged = try metadata.row(name)?.systemFields != nil
                switch cloud.save(record, from: id, tagged: tagged) {
                case .success(let r): saved.append(r)
                case .failure(let e): failedSaves.append((record, e))
                }
            }
            for name in pending.deletes.sorted() {
                let recordID = SyncRecordCoding.recordID(UUID(uuidString: name)!)
                if let e = cloud.delete(recordID, from: id) { failedDeletes.append((recordID, e)) } else { deleted.append(recordID) }
            }
            _ = try coordinator.handleSent(saved: saved, deleted: deleted, failedSaves: failedSaves, failedDeletes: failedDeletes)
        }
        let left = try coordinator.pendingChanges()
        #expect(left.isEmpty, "device \(id) still has \(left.count) pending after \(maxRounds) rounds")
    }

    func sync() throws {
        try fetchChanges()
        try sendChanges()
        try fetchChanges()
    }
}

// MARK: - Scenarios

@MainActor
struct SyncTwoDeviceTests {
    let cloud = FakeCloud()

    @Test func aNoteWrittenOnOneDeviceArrivesIntactOnTheOther() throws {
        let a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let project = try a.createProject("Work")
        let id = try a.write("Body ✓ తెలుగు\n- [ ] item", title: "Plan", project: project)
        try a.sync(); try b.sync()

        let original = try #require(try a.fetch(id)).syncSnapshot
        let arrived = try #require(try b.fetch(id)).syncSnapshot
        #expect(arrived == original)
        #expect(try b.projects.map(\.name) == ["Work"])
        #expect(try b.projects.first?.id == project)
        #expect(try b.notes.count == 1)
    }

    @Test func anEmptyDraftIsNeverUploaded() throws {
        let a = try FakeDevice(1, cloud: cloud)
        let draft = try SwiftDataNoteStore(context: a.context).createDraft()
        try a.context.save()
        _ = draft
        try a.sync()
        #expect(cloud.liveRecordNames.isEmpty)
    }

    @Test func anEditFromOneSideIsTakenWhenTheOtherDidNotEdit() throws {
        let a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("first")
        try a.sync(); try b.sync()
        try b.edit(id, body: "first, then more")
        try b.sync(); try a.sync()
        #expect(try a.fetch(id)?.body == "first, then more")
        #expect(try a.notes.count == 1)
    }

    @Test func simultaneousOfflineEditsKeepBothVersionsOnBothDevices() throws {
        let a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("shared start")
        try a.sync(); try b.sync()

        try a.edit(id, body: "A's version")
        try b.edit(id, body: "B's version")
        try a.sync()
        try b.sync()
        try a.sync()

        for device in [a, b] {
            #expect(try device.visibleBodies == ["A's version", "B's version"])
            let copies = try device.notes.filter { $0.conflictOf == id }
            #expect(copies.count == 1)
        }
        #expect(try a.notes.count == 2)
        #expect(try b.notes.count == 2)
    }

    @Test func keepingAConflictCopyClearsTheMarkerOnBothDevices() throws {
        let a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("shared start")
        try a.sync(); try b.sync()

        try a.edit(id, body: "A's version")
        try b.edit(id, body: "B's version")
        try a.sync()
        try b.sync()
        try a.sync()

        let copyID = try #require(try a.notes.first { $0.conflictOf == id }?.id)
        let ctx = a.context
        let copy = try #require(try a.fetch(copyID, in: ctx))
        copy.conflictOf = nil
        try ctx.save()
        try a.sync(); try b.sync()

        #expect(try a.notes.allSatisfy { $0.conflictOf == nil })
        #expect(try b.notes.allSatisfy { $0.conflictOf == nil })
        #expect(try a.visibleBodies == ["A's version", "B's version"])
        #expect(try b.visibleBodies == ["A's version", "B's version"])
    }

    @Test(arguments: [-1.0, 0.0, 1.0])
    func aDeletionReachesTheOtherDeviceAndSurvivesThePurge(boundaryOffset: TimeInterval) throws {
        let a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("to delete")
        try a.sync(); try b.sync()
        try a.softDelete(id)
        let deletedAt = try #require(try a.fetch(id)?.deletedAt)
        try a.sync(); try b.sync()
        #expect(try b.fetch(id)?.deletedAt == deletedAt)

        // Relaunch does not reset the acknowledged retention date.
        try a.relaunch(); try b.relaunch()
        a.clock = deletedAt.addingTimeInterval(DeletionRetention.interval + boundaryOffset)
        b.clock = a.clock
        try a.purge(); try b.purge()
        if boundaryOffset < 0 {
            #expect(try a.fetch(id)?.deletedAt == deletedAt)
            #expect(try b.fetch(id)?.deletedAt == deletedAt)
            try a.sync(); try b.sync()
            #expect(cloud.record(id.uuidString) != nil)
            #expect(try a.metadata.row(id.uuidString) != nil)
            return
        }
        #expect(try a.fetch(id) == nil)
        #expect(try b.fetch(id) == nil)
        #expect(try a.metadata.row(id.uuidString) != nil)
        try a.sync(); try b.sync()
        #expect(cloud.record(id.uuidString) == nil)
        #expect(try a.metadata.row(id.uuidString) == nil)
        #expect(try b.metadata.row(id.uuidString) == nil)
        #expect(try b.fetch(id) == nil)
    }

    @Test func restoringJustBeforeRetentionExpiresPropagatesAndSurvivesLaterPurge() throws {
        let a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("recoverable words")
        try a.sync(); try b.sync()
        try a.softDelete(id)
        try a.sync(); try b.sync()
        a.clock.addTimeInterval(DeletionRetention.interval - 1)
        b.clock = a.clock
        try a.purge(); try b.purge()
        let ctx = b.context
        let note = try #require(try b.fetch(id, in: ctx))
        try SwiftDataNoteStore(context: ctx, now: { b.clock }).undoDelete(note)
        try b.sync(); try a.sync()
        #expect(try a.fetch(id)?.deletedAt == nil)
        #expect(try a.visibleBodies == ["recoverable words"])
        a.clock.addTimeInterval(2); b.clock = a.clock
        try a.purge(); try b.purge()
        try a.sync(); try b.sync()
        #expect(try a.visibleBodies == ["recoverable words"])
        #expect(try b.visibleBodies == ["recoverable words"])
        #expect(cloud.record(id.uuidString) != nil)
    }

    @Test func aDeletionPurgedBeforeItWasEverSentStillPropagates() throws {
        let a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("offline delete")
        try a.sync(); try b.sync()

        try a.softDelete(id)   // offline: not sent
        a.clock.addTimeInterval(DeletionRetention.interval)
        b.clock = a.clock
        try a.purge()          // the next launch after retention expires purges locally
        #expect(try a.fetch(id) == nil)
        try a.relaunch()
        #expect(try a.coordinator.pendingChanges().saves == [id.uuidString], "the tombstone is pending, from disk")
        try a.sync(); try b.sync()
        // With no acknowledged deletion snapshot, the existing coordinator reconstructs a
        // tombstone at send time. The remote copy is hidden immediately and retained from then.
        #expect(try b.fetch(id)?.deletedAt == a.clock)
        #expect(try b.visibleBodies.isEmpty)
        #expect(cloud.record(id.uuidString) != nil)
        a.clock.addTimeInterval(DeletionRetention.interval)
        b.clock = a.clock
        try b.purge()
        try a.sync(); try b.sync()
        #expect(try b.fetch(id) == nil)
        #expect(cloud.record(id.uuidString) == nil)
    }

    @Test func anEditElsewhereBeatsADeletionHere() throws {
        let a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("original")
        try a.sync(); try b.sync()

        try b.edit(id, body: "kept writing on B")
        try b.sync()
        try a.softDelete(id)
        try a.purge()
        try a.sync()     // A's tombstone meets B's newer edit: the edit wins
        try b.sync()

        #expect(try a.fetch(id)?.body == "kept writing on B")
        #expect(try a.fetch(id)?.deletedAt == nil)
        #expect(try b.fetch(id)?.deletedAt == nil)
        #expect(cloud.record(id.uuidString)?[SyncRecordCoding.Key.deletedAt] == nil)
    }

    @Test func aRemoteRecordDeletionNeverTakesUnsentEditsWithIt() throws {
        let a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("original")
        try a.sync(); try b.sync()

        try b.edit(id, body: "B wrote offline")
        _ = cloud.delete(SyncRecordCoding.recordID(id), from: 99)   // the record vanishes server-side
        try b.sync()
        #expect(try b.fetch(id)?.body == "B wrote offline")
        #expect(cloud.record(id.uuidString) != nil, "re-uploaded as new")
    }

    @Test func aChangeToAnOpenNoteWaitsForTheEditorAndThenKeepsBoth() throws {
        let a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("start")
        try a.sync(); try b.sync()

        a.coordinator.hold(noteID: id)
        try b.edit(id, body: "B's edit")
        try b.sync()
        try a.fetchChanges()
        #expect(try a.fetch(id)?.body == "start", "nothing written under the person typing")

        try a.edit(id, body: "A typed meanwhile")
        try a.coordinator.release(noteID: id)
        try a.sync(); try b.sync()
        for device in [a, b] {
            #expect(try device.visibleBodies == ["A typed meanwhile", "B's edit"])
        }
    }

    @Test func firstEnableMergesTwoExistingLibrariesWithoutDuplicates() throws {
        let a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        try a.write("only on A 1"); try a.write("only on A 2")
        try b.write("only on B")
        try a.sync(); try b.sync(); try a.sync()
        let all: Set<String> = ["only on A 1", "only on A 2", "only on B"]
        #expect(try a.visibleBodies == all)
        #expect(try b.visibleBodies == all)
        #expect(try a.notes.count == 3)
        #expect(try b.notes.count == 3)
        #expect(cloud.liveRecordNames.count == 3)
    }

    @Test func pendingWorkIsRebuiltFromDiskAfterARelaunch() throws {
        let a = try FakeDevice(1, cloud: cloud)
        let id = try a.write("written offline")
        try a.relaunch()
        #expect(try a.coordinator.pendingChanges().saves == [id.uuidString])
        try a.sync()
        try a.relaunch()
        #expect(try a.coordinator.pendingChanges().isEmpty)
    }

    @Test func movesAndProjectDeletionsNeverDeleteNotes() throws {
        let a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let work = try a.createProject("Work")
        let id = try a.write("in work", project: work)
        try a.sync(); try b.sync()

        try b.move(id, to: nil)
        try b.sync(); try a.sync()
        #expect(try a.fetch(id)?.projectID == nil)

        try a.move(id, to: work)
        try a.sync(); try b.sync()
        // Meanwhile A moves another note into it, unaware.
        let late = try a.write("moved in late", project: work)
        try b.deleteProject(work)
        try b.sync(); try a.sync(); try b.sync()
        #expect(try a.projects.filter { $0.deletedAt == nil }.isEmpty)
        #expect(try a.fetch(id)?.projectID == nil)
        #expect(try a.fetch(late)?.projectID == nil, "never orphaned inside a deleted project")
        #expect(try b.fetch(late)?.projectID == nil)
        #expect(try b.fetch(late)?.body == "moved in late")
        #expect(try a.fetch(id)?.body == "in work")
        #expect(try b.fetch(id)?.body == "in work")
    }

    @Test func rebindingToANewAccountReuploadsWithoutTouchingNotes() throws {
        let a = try FakeDevice(1, cloud: cloud)
        try a.write("one"); try a.write("two")
        try a.sync()
        let before = try a.notes

        let otherAccount = FakeCloud()
        // Same library, new account: metadata reset is the only change.
        try a.metadata.resetAll()
        let fresh = try FakeDeviceOver(a, cloud: otherAccount)
        try fresh.sync()
        #expect(try a.notes == before)
        #expect(otherAccount.liveRecordNames.count == 2)
    }

    @Test func aRecordFromANewerAppIsLeftAlone() throws {
        let a = try FakeDevice(1, cloud: cloud)
        let record = CKRecord(recordType: SyncRecordCoding.noteType, recordID: SyncRecordCoding.recordID(UUID()))
        record[SyncRecordCoding.Key.body] = "from the future"
        record[SyncRecordCoding.Key.formatVersion] = SyncRecordCoding.formatVersion + 1
        try a.coordinator.applyFetched(records: [record], deletions: [])
        #expect(try a.notes.isEmpty)
        #expect(a.coordinator.newerFormatRecords == [record.recordID.recordName])
    }
}

/// The same library as `device`, talking to a different account's database.
@MainActor
private func FakeDeviceOver(_ device: FakeDevice, cloud: FakeCloud) throws -> FakeDevice {
    let other = try FakeDevice(device.id, cloud: cloud)
    other.useLibrary(of: device)
    return other
}

extension FakeDevice {
    /// Points this device's coordinator at another device's library and metadata (account rebind).
    func useLibrary(of device: FakeDevice) {
        coordinator = SyncCoordinator(container: device.container, metadata: device.metadata)
        metadata = device.metadata
        coordinator.now = { device.clock }
    }
}

/// Sync writes through its own context. A note the UI already holds (in the main context) must show the
/// change, or a list would keep displaying words the store no longer has.
@MainActor
struct SyncMainContextVisibilityTests {
    @Test func aSyncWriteReachesANoteTheMainContextAlreadyHolds() async throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let main = container.mainContext
        let note = Note(body: "before")
        main.insert(note)
        try main.save()
        #expect(note.body == "before")

        let syncContext = ModelContext(container)
        syncContext.author = SyncCoordinator.author
        let id = note.id
        let same = try #require(try syncContext.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })).first)
        same.body = "after"
        try syncContext.save()

        // Give the main context its merge turn.
        try await Task.sleep(for: .milliseconds(200))
        let refetched = try #require(try main.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })).first)
        #expect(refetched.body == "after")
        #expect(note.body == "after")
    }
}

/// The pending diff runs (debounced) after local saves, so it must stay quick on a large library.
@MainActor
struct SyncDiffPerformanceTests {
    @Test func theDiffOverTwoThousandNotesIsQuick() throws {
        let cloud = FakeCloud()
        let device = try FakeDevice(1, cloud: cloud)
        let ctx = device.context
        let paragraph = String(repeating: "A thought kept exactly as it came. ", count: 60)
        for i in 0..<2000 { ctx.insert(Note(title: "Note \(i)", body: paragraph)) }
        try ctx.save()
        try device.sync()
        let clock = ContinuousClock()
        var pending = PendingChanges()
        let elapsed = try clock.measure { pending = try device.coordinator.pendingChanges() }
        #expect(pending.isEmpty)
        #expect(elapsed < .seconds(2), "full diff took \(elapsed)")
        print("SYNC-DIFF-2000: \(elapsed)")
    }
}

// Local persistence faults: no CKContainer or network is created by these tests.
private enum InjectedPersistenceError: Error { case write }

@MainActor
struct SyncPersistenceFailureTests {
    @Test func failedReleaseKeepsDeferredServerWordsAndAcknowledgedBase() throws {
        let cloud = FakeCloud()
        let a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("base")
        try a.sync(); try b.sync()
        b.coordinator.hold(noteID: id)
        try a.edit(id, body: "remote"); try a.sync(); try b.fetchChanges()
        try b.edit(id, body: "local")
        let base = try b.metadata.row(id.uuidString)?.baseContentHash
        b.coordinator.beforeLibrarySave = { throw InjectedPersistenceError.write }
        #expect(throws: InjectedPersistenceError.self) { try b.coordinator.release(noteID: id) }
        #expect(try b.metadata.row(id.uuidString)?.deferredSnapshot != nil)
        #expect(try b.metadata.row(id.uuidString)?.baseContentHash == base)
        #expect(try b.visibleBodies == ["local"])
    }

    @Test func failedMetadataAcknowledgementDoesNotHidePendingUpload() throws {
        let device = try FakeDevice(1, cloud: FakeCloud())
        let id = try device.write("unsent")
        let record = try #require(try device.coordinator.recordToSave(id.uuidString))
        device.metadata.beforeSave = { throw InjectedPersistenceError.write }
        #expect(throws: InjectedPersistenceError.self) {
            _ = try device.coordinator.handleSent(saved: [record], deleted: [], failedSaves: [], failedDeletes: [])
        }
        #expect(try device.metadata.row(id.uuidString)?.baseContentHash == nil)
        let reopened = try SyncMetadataStore(url: device.metadataURL)
        #expect(try reopened.row(id.uuidString) == nil)
    }

    @Test func anUnrelatedSuccessfulEventCannotEraseLocalWriteFailure() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let defaults = UserDefaults(suiteName: "batch3-status-\(UUID())")!
        let controller = SyncController(library: container, defaults: defaults, isEphemeral: true)
        controller.engineCouldNotApply()
        controller.engineSent(SyncSendOutcome())
        controller.engineFetched()
        controller.engineTransfer(started: false)
        #expect(controller.issue == .couldNotSaveLocally)
        #expect(controller.lastSynced == nil)
    }
}

@MainActor
struct FolderPersistenceFailureTests {
    @Test(arguments: ["create", "rename", "move", "delete"])
    func failedMutationDoesNotPublishSuccess(operation: String) throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let good = SwiftDataProjectStore(context: context)
        let project = try good.createProject(name: "Learning")
        let note = Note(body: "keep these words")
        note.projectID = project.id
        context.insert(note); try context.save()
        let store = SwiftDataProjectStore(context: context, beforeSave: { throw InjectedPersistenceError.write })
        #expect(throws: InjectedPersistenceError.self) {
            switch operation {
            case "create": _ = try store.createProject(name: "Trips")
            case "rename": try store.rename(project, to: "Study")
            case "move": try store.move(note, to: nil)
            default: try store.deleteProjectRetainingNotes(project)
            }
        }
        #expect(try good.projects().map(\.name) == ["Learning"])
        #expect(note.projectID == project.id)
        #expect(!project.isDeleted)
        #expect(note.body == "keep these words")
    }
}

@MainActor
struct SyncPersistenceRetryTests {
    @Test(arguments: [false, true])
    func deferredConflictRetriesEachStoreWithoutDuplicateCopies(failMetadata: Bool) throws {
        let cloud = FakeCloud(), a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("base")
        try a.sync(); try b.sync()
        b.coordinator.hold(noteID: id)
        try a.edit(id, body: "remote"); try a.sync(); try b.fetchChanges()
        try b.edit(id, body: "local")
        if failMetadata { b.metadata.beforeSave = { throw InjectedPersistenceError.write } }
        else { b.coordinator.beforeLibrarySave = { throw InjectedPersistenceError.write } }
        #expect(throws: InjectedPersistenceError.self) { try b.coordinator.release(noteID: id) }
        let diskBefore = try b.independentlyReopenedNotes()
        #expect(Set(diskBefore.map(\.body)) == (failMetadata ? ["local", "remote"] : ["local"]))
        #expect(try SyncMetadataStore(url: b.metadataURL).row(id.uuidString)?.deferredSnapshot != nil)
        // A repeated callback queues behind the failed write; no mutable acknowledgement leaks out.
        let remote = try #require(cloud.record(id.uuidString))
        #expect(throws: SyncCoordinator.PersistenceError.self) {
            try b.coordinator.applyFetched(records: [remote], deletions: [])
        }
        #expect(throws: InjectedPersistenceError.self) { try b.coordinator.retryPendingWrites() }
        b.metadata.beforeSave = {}; b.coordinator.beforeLibrarySave = {}
        try b.coordinator.retryPendingWrites()
        #expect(!b.coordinator.hasPendingLocalWrites)
        #expect(try b.metadata.row(id.uuidString)?.deferredSnapshot == nil)
        let reopened = try b.independentlyReopenedNotes()
        #expect(reopened.count == 2)
        #expect(Set(reopened.map(\.body)) == ["local", "remote"])
        try b.sync(); try a.sync(); try b.sync()
        #expect(try a.notes.count == 2)
        #expect(try b.notes.count == 2)
    }

    @Test func libraryRetryMergesNewerLocalEditsInsteadOfReusingFailedModels() throws {
        let cloud = FakeCloud(), a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("base"); try a.sync(); try b.sync()
        try a.edit(id, body: "remote"); try a.sync()
        b.coordinator.beforeLibrarySave = { throw InjectedPersistenceError.write }
        #expect(throws: InjectedPersistenceError.self) { try b.fetchChanges() }
        try b.edit(id, body: "new words after failure")
        b.coordinator.beforeLibrarySave = {}
        try b.coordinator.retryPendingWrites()
        #expect(Set(try b.independentlyReopenedNotes().map(\.body)) == ["remote", "new words after failure"])
    }

    @Test func metadataRetryDoesNotReapplyLibraryOverNewerEdits() throws {
        let cloud = FakeCloud(), a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("base"); try a.sync(); try b.sync()
        try a.edit(id, body: "remote"); try a.sync()
        b.metadata.beforeSave = { throw InjectedPersistenceError.write }
        #expect(throws: InjectedPersistenceError.self) { try b.fetchChanges() }
        try b.edit(id, body: "later local edit")
        b.metadata.beforeSave = {}
        try b.coordinator.retryPendingWrites()
        #expect(try b.visibleBodies == ["later local edit"])
        #expect(try b.coordinator.pendingChanges().saves == [id.uuidString])
        try b.sync(); try a.sync()
        #expect(try a.visibleBodies == ["later local edit"])
    }

    @Test func acknowledgedSendFailureStaysVisibleUntilExplicitSuccessfulRetry() throws {
        let device = try FakeDevice(1, cloud: FakeCloud())
        let id = try device.write("local")
        let record = try #require(try device.coordinator.recordToSave(id.uuidString))
        let defaults = UserDefaults(suiteName: "batch3-status-\(UUID())")!
        let controller = SyncController(library: device.container, defaults: defaults, localCoordinator: device.coordinator)
        device.metadata.beforeSave = { throw InjectedPersistenceError.write }
        do { _ = try device.coordinator.handleSent(saved: [record], deleted: [], failedSaves: [], failedDeletes: []) }
        catch { controller.engineCouldNotApply() }
        controller.engineSent(SyncSendOutcome()); controller.engineFetched(); controller.engineTransfer(started: false)
        #expect(controller.issue == .couldNotSaveLocally)
        #expect(controller.lastSynced == nil)
        #expect(!controller.retryLocalWrites())
        #expect(controller.issue == .couldNotSaveLocally)
        device.metadata.beforeSave = {}
        #expect(controller.retryLocalWrites())
        #expect(controller.issue == nil)
        #expect(try SyncMetadataStore(url: device.metadataURL).row(id.uuidString)?.baseContentHash != nil)
        controller.engineTransfer(started: false)
        #expect(controller.lastSynced != nil)
    }

    @Test(arguments: [false, true])
    func remoteDeletionFailureRetriesWithoutResurrectingOrLosingLaterEdits(failMetadata: Bool) throws {
        let device = try FakeDevice(1, cloud: FakeCloud())
        let id = try device.write("base"); try device.sync()
        let deletion = (id: SyncRecordCoding.recordID(id), type: SyncRecordCoding.noteType)
        if failMetadata { device.metadata.beforeSave = { throw InjectedPersistenceError.write } }
        else { device.coordinator.beforeLibrarySave = { throw InjectedPersistenceError.write } }
        #expect(throws: InjectedPersistenceError.self) {
            try device.coordinator.applyFetched(records: [], deletions: [deletion])
        }
        #expect(try SyncMetadataStore(url: device.metadataURL).row(id.uuidString) != nil)
        if !failMetadata { try device.edit(id, body: "keep my later edit") }
        device.metadata.beforeSave = {}; device.coordinator.beforeLibrarySave = {}
        try device.coordinator.retryPendingWrites()
        let notes = try device.independentlyReopenedNotes()
        #expect(notes.map(\.body) == (failMetadata ? [] : ["keep my later edit"]))
        #expect(try SyncMetadataStore(url: device.metadataURL).row(id.uuidString) == nil)
    }

    @Test func renewedEditorHoldKeepsFailedDeferredReleaseFromWritingUnderEditor() throws {
        let cloud = FakeCloud(), a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("base"); try a.sync(); try b.sync()
        b.coordinator.hold(noteID: id)
        try a.edit(id, body: "remote"); try a.sync(); try b.fetchChanges()
        b.coordinator.beforeLibrarySave = { throw InjectedPersistenceError.write }
        #expect(throws: InjectedPersistenceError.self) { try b.coordinator.release(noteID: id) }
        b.coordinator.hold(noteID: id)
        b.coordinator.beforeLibrarySave = {}
        try b.coordinator.retryPendingWrites()
        #expect(try b.visibleBodies == ["base"])
        #expect(try b.metadata.row(id.uuidString)?.deferredSnapshot != nil)
        try b.coordinator.release(noteID: id)
        #expect(try b.visibleBodies == ["remote"])
    }

    @Test func deferredPartialWriteSurvivesIndependentMetadataReopen() throws {
        let cloud = FakeCloud(), a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("base"); try a.sync(); try b.sync()
        b.coordinator.hold(noteID: id)
        try a.edit(id, body: "remote"); try a.sync(); try b.fetchChanges()
        try b.edit(id, body: "local")
        b.metadata.beforeSave = { throw InjectedPersistenceError.write }
        #expect(throws: InjectedPersistenceError.self) { try b.coordinator.release(noteID: id) }
        try b.relaunch()
        try b.coordinator.releaseUnheldDeferredChanges()
        let notes = try b.independentlyReopenedNotes()
        #expect(notes.count == 2)
        #expect(Set(notes.map(\.body)) == ["local", "remote"])
    }
}

@MainActor
struct FolderPersistenceRetryTests {
    @Test(arguments: ["create", "rename", "move", "delete"])
    func failedIntentRetriesToDiskWithoutFlushingUnrelatedWords(operation: String) throws {
        let device = try FakeDevice(1, cloud: FakeCloud())
        let context = device.context
        context.autosaveEnabled = false
        let store = SwiftDataProjectStore(context: context)
        let folder = try store.createProject(name: "Learning")
        let note = Note(body: "member"), unrelated = Note(body: "durable unrelated")
        note.projectID = folder.id
        context.insert(note); context.insert(unrelated); try context.save()
        unrelated.body = "unacknowledged unrelated words"
        var fail = true, completed = false
        let mutation = FolderMutations(beforeSave: { if fail { throw InjectedPersistenceError.write } })
        switch operation {
        case "create": #expect(!mutation.create(name: "Trips", in: context) { _ in completed = true })
        case "rename": #expect(!mutation.rename(folder, to: "Study", in: context))
        case "move": #expect(!mutation.move(note, to: nil, in: context) { completed = true })
        default: #expect(!mutation.delete(folder, in: context) { completed = true })
        }
        #expect(mutation.hasFailure)
        #expect(!completed)
        #expect(folder.name == "Learning")
        #expect(note.projectID == folder.id)
        mutation.retry()
        #expect(mutation.hasFailure)
        fail = false
        mutation.retry()
        #expect(!mutation.hasFailure)
        if operation != "rename" { #expect(completed) }
        let disk = try device.independentlyReopenedNotes()
        #expect(disk.first { $0.id == unrelated.id }?.body == "durable unrelated")
        #expect(unrelated.body == "unacknowledged unrelated words")
        #expect(disk.first { $0.id == note.id }?.body == "member")
        if operation == "move" || operation == "delete" {
            #expect(disk.first { $0.id == note.id }?.projectID == nil)
        }
        let folders = try device.independentlyReopenedProjects()
        switch operation {
        case "create": #expect(Set(folders.map(\.name)) == ["Learning", "Trips"])
        case "rename": #expect(folders.map(\.name) == ["Study"])
        case "delete": #expect(folders.isEmpty)
        default: break
        }
        mutation.retry() // no stale closure or duplicate create
        #expect(try SwiftDataProjectStore(context: ModelContext(context.container)).projects().count == folders.count)
    }

    @Test func newerRenameAndMoveIntentSupersedeAnEarlierFailure() throws {
        let device = try FakeDevice(1, cloud: FakeCloud()), context = device.context
        let store = SwiftDataProjectStore(context: context)
        let a = try store.createProject(name: "A"), b = try store.createProject(name: "B")
        let note = Note(body: "words"); context.insert(note); try context.save()
        var fail = true
        let mutation = FolderMutations(beforeSave: { if fail { throw InjectedPersistenceError.write } })
        #expect(!mutation.rename(a, to: "Old intent", in: context))
        #expect(!mutation.move(note, to: a, in: context))
        fail = false
        #expect(mutation.rename(a, to: "New intent", in: context))
        #expect(mutation.move(note, to: b, in: context))
        mutation.retry()
        #expect(!mutation.hasFailure)
        #expect(a.name == "New intent")
        #expect(try device.independentlyReopenedNotes().first?.projectID == b.id)
    }

    @Test func retryCannotUndoANewerMoveFromAnotherMutationOwner() throws {
        let device = try FakeDevice(1, cloud: FakeCloud()), context = device.context
        let store = SwiftDataProjectStore(context: context)
        let a = try store.createProject(name: "A"), b = try store.createProject(name: "B")
        let note = Note(body: "words"); context.insert(note); try context.save()
        var fail = true, oldSuccess = false
        let first = FolderMutations(beforeSave: { if fail { throw InjectedPersistenceError.write } })
        #expect(!first.move(note, to: a, in: context) { oldSuccess = true })
        let second = FolderMutations()
        #expect(second.move(note, to: b, in: context))
        fail = false; first.retry()
        #expect(!oldSuccess)
        #expect(!first.hasFailure)
        #expect(try device.independentlyReopenedNotes().first?.projectID == b.id)
    }

    @Test(arguments: [false, true])
    func retryDoesNotResurrectADeletedNoteOrDestination(deleteNote: Bool) throws {
        let device = try FakeDevice(1, cloud: FakeCloud()), context = device.context
        let store = SwiftDataProjectStore(context: context)
        let folder = try store.createProject(name: "Destination")
        let note = Note(body: "words"); context.insert(note); try context.save()
        var fail = true, completed = false
        let mutation = FolderMutations(beforeSave: { if fail { throw InjectedPersistenceError.write } })
        #expect(!mutation.move(note, to: folder, in: context) { completed = true })
        if deleteNote { try SwiftDataNoteStore(context: context).delete(note) }
        else { try store.deleteProjectRetainingNotes(folder) }
        fail = false; mutation.retry()
        #expect(!completed)
        #expect(!mutation.hasFailure)
        let disk = try #require(try device.independentlyReopenedNotes().first)
        #expect(disk.projectID == nil)
        #expect((disk.deletedAt != nil) == deleteNote)
    }

    @Test func folderDeletionAndMovePreserveTheActiveEditorsBufferAndLease() throws {
        let device = try FakeDevice(1, cloud: FakeCloud()), context = device.context
        context.autosaveEnabled = false
        let store = SwiftDataProjectStore(context: context)
        let folder = try store.createProject(name: "Learning")
        let note = Note(body: "acknowledged"); note.projectID = folder.id
        context.insert(note); try context.save()
        let registry = EditorSaveRegistry()
        let session = registry.acquire(note, context: context)
        note.body = "new editor words"
        var fail = true
        let mutation = FolderMutations(beforeSave: { if fail { throw InjectedPersistenceError.write } })
        #expect(!mutation.delete(folder, in: context))
        #expect(registry.hasActiveEditor(note.id))
        #expect(session.hasUnsavedChanges)
        fail = false; mutation.retry()
        #expect(registry.hasActiveEditor(note.id))
        #expect(note.body == "new editor words")
        #expect(note.projectID == nil)
        #expect(try device.independentlyReopenedNotes().first?.body == "acknowledged")
        #expect(session.retry().succeeded)
        let disk = try #require(try device.independentlyReopenedNotes().first)
        #expect(disk.body == "new editor words")
        #expect(disk.projectID == nil)
    }
}

@MainActor
struct SyncCursorPersistenceTests {
    @Test func failedFetchCannotPersistAnAdvancedCursorOrClaimSuccess() throws {
        let cloud = FakeCloud(), a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("base"); try a.sync(); try b.sync()
        let old = Data("old cursor".utf8), next = Data("advanced cursor".utf8)
        try b.metadata.engine.serialization = old; try b.metadata.save()
        let controller = SyncController(library: b.container,
                                        defaults: UserDefaults(suiteName: "batch3-cursor-\(UUID())")!,
                                        localCoordinator: b.coordinator)
        try a.edit(id, body: "remote"); try a.sync()
        controller.engineTransfer(started: true)
        controller.engineStateUpdated(data: next)
        #expect(try SyncMetadataStore(url: b.metadataURL).engine.serialization == old)
        b.coordinator.beforeLibrarySave = { throw InjectedPersistenceError.write }
        do { try b.fetchChanges() } catch { controller.engineCouldNotApply() }
        controller.engineTransfer(started: false)
        controller.engineSent(SyncSendOutcome())
        #expect(controller.lastSynced == nil)
        #expect(try SyncMetadataStore(url: b.metadataURL).engine.serialization == old)
        b.coordinator.beforeLibrarySave = {}
        #expect(controller.retryLocalWrites())
        #expect(try b.independentlyReopenedNotes().first?.body == "remote")
        #expect(try SyncMetadataStore(url: b.metadataURL).engine.serialization == next)
    }

    @Test func serializationWriteFailureRequiresSuccessfulRetry() throws {
        let device = try FakeDevice(1, cloud: FakeCloud())
        let old = Data("old".utf8), next = Data("next".utf8)
        try device.metadata.engine.serialization = old; try device.metadata.save()
        let controller = SyncController(library: device.container,
                                        defaults: UserDefaults(suiteName: "batch3-cursor-\(UUID())")!,
                                        localCoordinator: device.coordinator)
        device.metadata.beforeSave = { throw InjectedPersistenceError.write }
        controller.engineStateUpdated(data: next)
        controller.engineSent(SyncSendOutcome()); controller.engineTransfer(started: false)
        #expect(controller.issue == .couldNotSaveLocally)
        #expect(controller.lastSynced == nil)
        #expect(try SyncMetadataStore(url: device.metadataURL).engine.serialization == old)
        #expect(!controller.retryLocalWrites())
        device.metadata.beforeSave = {}
        #expect(controller.retryLocalWrites())
        #expect(try SyncMetadataStore(url: device.metadataURL).engine.serialization == next)
    }

    @Test(arguments: [false, true])
    func sendConflictFailureRetriesWithoutDuplicatingPreservedWords(failMetadata: Bool) throws {
        let device = try FakeDevice(1, cloud: FakeCloud())
        let id = try device.write("base"); try device.sync()
        let server = try #require(device.cloud.record(id.uuidString)?.copy() as? CKRecord)
        server[SyncRecordCoding.Key.body] = "server words"
        try device.edit(id, body: "local words")
        let local = try #require(try device.coordinator.recordToSave(id.uuidString))
        let error = CKError(.serverRecordChanged, userInfo: [CKRecordChangedErrorServerRecordKey: server])
        if failMetadata { device.metadata.beforeSave = { throw InjectedPersistenceError.write } }
        else { device.coordinator.beforeLibrarySave = { throw InjectedPersistenceError.write } }
        #expect(throws: InjectedPersistenceError.self) {
            _ = try device.coordinator.handleSent(saved: [], deleted: [], failedSaves: [(local, error)], failedDeletes: [])
        }
        device.metadata.beforeSave = {}; device.coordinator.beforeLibrarySave = {}
        try device.coordinator.retryPendingWrites()
        _ = try device.coordinator.handleSent(saved: [], deleted: [], failedSaves: [(local, error)], failedDeletes: [])
        let disk = try device.independentlyReopenedNotes()
        #expect(disk.count == 2)
        #expect(Set(disk.map(\.body)) == ["server words", "local words"])
    }
}

@MainActor
struct SyncPersistenceEdgeTests {
    @Test func zoneResetFailureKeepsDurableBasesUntilRetry() throws {
        let device = try FakeDevice(1, cloud: FakeCloud())
        let id = try device.write("local words"); try device.sync()
        let controller = SyncController(library: device.container,
                                        defaults: UserDefaults(suiteName: "batch3-reset-\(UUID())")!,
                                        localCoordinator: device.coordinator)
        device.metadata.beforeSave = { throw InjectedPersistenceError.write }
        controller.engineSaw(zoneDeletion: .encryptedDataReset)
        #expect(controller.issue == .couldNotSaveLocally)
        #expect(try SyncMetadataStore(url: device.metadataURL).row(id.uuidString) != nil)
        controller.engineSent(SyncSendOutcome())
        #expect(controller.issue == .couldNotSaveLocally)
        device.metadata.beforeSave = {}
        #expect(controller.retryLocalWrites())
        #expect(try SyncMetadataStore(url: device.metadataURL).row(id.uuidString) == nil)
        #expect(try device.independentlyReopenedNotes().first?.body == "local words")
        #expect(try device.coordinator.pendingChanges().saves == [id.uuidString])
    }

    @Test func failedFetchedAssetOwnsItsWordsUntilRetry() throws {
        let a = try FakeDevice(1, cloud: FakeCloud()), b = try FakeDevice(2, cloud: FakeCloud())
        let words = String(repeating: "synthetic words\n", count: 50_001)
        let id = try a.write(words)
        let record = try #require(try a.coordinator.recordToSave(id.uuidString))
        let assetURL = try #require((record[SyncRecordCoding.Key.bodyAsset] as? CKAsset)?.fileURL)
        b.coordinator.beforeLibrarySave = { throw InjectedPersistenceError.write }
        #expect(throws: InjectedPersistenceError.self) { try b.coordinator.applyFetched(records: [record], deletions: []) }
        try FileManager.default.removeItem(at: assetURL)
        b.coordinator.beforeLibrarySave = {}
        try b.coordinator.retryPendingWrites()
        #expect(try b.independentlyReopenedNotes().first?.body == words)
    }
}
