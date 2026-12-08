import CloudKit
import CryptoKit
import Foundation
import Observation
import SwiftData
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Optional iCloud sync for the whole app: the switch, the account it is bound to, the engine, and a
/// status that only says what is true (`docs/m5.0-icloud-sync-design.md` §6–§9).
///
/// Off by default. Until someone turns it on, nothing here touches CloudKit: no container, no account
/// query, no engine. The library never depends on it.
@Observable @MainActor
final class SyncController {
    enum Phase: Equatable {
        /// Notes are stored on this device only.
        case off
        case starting
        /// The engine is running against the bound account.
        case on
        /// No iCloud account is available (signed out, restricted, or none on this device).
        case noAccount
        /// Was syncing; the iCloud account signed out. Everything stays on this device.
        case signedOut
        /// A different iCloud account is signed in than the one this library syncs with.
        case differentAccount
        /// The person removed As Told's data from iCloud (in system settings).
        case iCloudDataRemoved
        /// CloudKit refused to start (e.g. capability missing in this build); text is safe to show.
        case unavailable(String)
    }

    static let containerIdentifier = "iCloud.com.astold.app"
    static let enabledKey = "iCloudSyncEnabled"
    static let lastSyncedKey = "iCloudSyncLastSynced"

    private(set) var phase: Phase = .off
    private(set) var pendingCount = 0
    private(set) var isTransferring = false
    private(set) var lastSynced: Date?
    private(set) var issue: SyncIssue?
    private var localWriteFailed = false
    private var pendingSerialization: Data?
    private var pendingZoneReset = false
    /// Records a newer As Told wrote; they are kept on the server untouched.
    var needsNewerApp: Bool { !(coordinator?.newerFormatRecords.isEmpty ?? true) }

    /// The person's choice, remembered. Distinct from `phase`: they may want sync while it is paused.
    private(set) var isEnabled: Bool

    private let library: ModelContainer
    private let defaults: UserDefaults
    private var metadata: SyncMetadataStore?
    private var coordinator: SyncCoordinator?
    private var engine: CloudSyncEngine?
    private var heldNoteIDs: Set<UUID> = []
    private var debounce: Task<Void, Never>?
    private var saveObserver: NSObjectProtocol?

    /// Never start syncing inside a unit-test host (it runs in the real app's container), nor for a
    /// throwaway in-memory library (screenshot runs), which must never reach a real iCloud account.
    private let isTestHost: Bool

    /// Where sync metadata lives; `nil` is the app's real location. Integration tests pass a temp file.
    private let metadataURL: URL?

    init(library: ModelContainer, defaults: UserDefaults = .standard, isEphemeral: Bool = false,
         metadataURL: URL? = nil, allowInTestHost: Bool = false, localCoordinator: SyncCoordinator? = nil) {
        self.library = library
        self.defaults = defaults
        self.metadataURL = metadataURL
        let inTestHost = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        isTestHost = localCoordinator != nil || isEphemeral || (inTestHost && !allowInTestHost)
        isEnabled = defaults.bool(forKey: Self.enabledKey)
        lastSynced = defaults.object(forKey: Self.lastSyncedKey) as? Date
        if let localCoordinator {
            coordinator = localCoordinator
            metadata = localCoordinator.metadata
            phase = .on
        }
    }

    // MARK: - The switch

    /// Called once at launch. Resumes only if the person turned sync on before.
    func startIfEnabled() async {
        guard isEnabled else { return }
        await start()
    }

    /// The person turned sync on.
    func enable() async {
        setEnabled(true)
        await start()
    }

    /// The person turned sync off. Stops the engine and deletes **nothing**: every note stays here, the
    /// account binding and bases are kept, so turning it back on with the same account just resumes.
    func disable() {
        setEnabled(false)
        stopEngine()
        phase = .off
        issue = nil
    }

    /// The explicit choice after an account change: sync this library with the account now signed in.
    /// Forgets the old account's bases (never a note) and uploads the library to the new account.
    func useCurrentAccount() async {
        do {
            try openMetadata().resetAll()
        } catch {
            phase = .unavailable("Couldn't reset sync on this device.")
            return
        }
        setEnabled(true)
        await start()
    }

    /// After the person removed As Told's iCloud data: upload this device's library again, on request.
    func uploadLibraryAgain() async {
        await useCurrentAccount()
    }

    func syncNow() async {
        guard retryLocalWrites() else { return }
        guard let engine else { return }
        await engine.syncNow()
    }

    /// Explicit Retry first finishes required local writes; no network is needed for this step.
    @discardableResult
    func retryLocalWrites() -> Bool {
        do {
            let outcomes = try coordinator?.retryPendingWrites() ?? []
            try coordinator?.releaseUnheldDeferredChanges()
            if pendingZoneReset, let metadata {
                let staged = metadata.transaction()
                try staged.removeAllRecords()
                try staged.save()
                metadata.refreshAfterTransaction()
                pendingZoneReset = false
                engine?.recreateZone()
            }
            if let pendingSerialization, let metadata, !isTransferring {
                try metadata.engine.serialization = pendingSerialization
                try metadata.save()
                self.pendingSerialization = nil
            }
            localWriteFailed = false
            issue = nil
            for outcome in outcomes { engineSent(outcome) }
            enqueuePending()
            return !localWriteFailed
        } catch {
            engineCouldNotApply()
            return false
        }
    }

    /// The app came to the foreground, or the device's iCloud account changed: pick sync back up if
    /// the person wants it. A paused account mismatch or a removal from iCloud waits for their choice.
    func resume() async {
        guard isEnabled else { return }
        switch phase {
        case .on: await syncNow()
        case .starting, .differentAccount, .iCloudDataRemoved: return
        case .off, .noAccount, .signedOut, .unavailable: await start()
        }
    }

    private var accountObserver: NSObjectProtocol?

    /// Listens for the device's iCloud account changing while the app runs.
    func observeAccountChanges() {
        guard accountObserver == nil, !isTestHost else { return }
        accountObserver = NotificationCenter.default.addObserver(forName: .CKAccountChanged, object: nil,
                                                                 queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                Task { await self.resume() }
            }
        }
    }

    // MARK: - Editors

    /// A note is open in an editor. Incoming changes to it wait until it is released.
    func hold(noteID: UUID) {
        heldNoteIDs.insert(noteID)
        coordinator?.hold(noteID: noteID)
    }

    /// The editor closed, after its final save.
    func release(noteID: UUID) {
        heldNoteIDs.remove(noteID)
        guard let coordinator else { return }
        do { try coordinator.release(noteID: noteID) } catch { engineCouldNotApply() }
        enqueuePending()
    }

    // MARK: - Recently Deleted

    /// **Delete Now**: removes notes that are already in Recently Deleted, on this device and — when
    /// this library has ever synced — from iCloud on the next send, so other devices drop them too.
    ///
    /// Sync off still has its metadata on disk if it was ever on, and the flag is kept there for when
    /// sync resumes. A library that never synced has no metadata, and the notes are simply deleted.
    func removeDeletedNotesNow(_ ids: [UUID]) throws {
        if let coordinator {
            try coordinator.removeDeletedNotesNow(ids)
            enqueuePending()
            return
        }
        // A test host or a throwaway library must never open the real sync metadata.
        let url = try metadataURL ?? SyncMetadataStore.defaultURL()
        if !isTestHost || metadataURL != nil,
           FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
            try SyncCoordinator(container: library, metadata: try openMetadata())
                .removeDeletedNotesNow(ids)
            refreshPendingCount()
            return
        }
        try Self.removeDeletedNotesLocally(ids, in: ModelContext(library))
    }

    /// The same deletion with no sync at all (no controller, or a library that never synced).
    static func removeDeletedNotesLocally(_ ids: [UUID], in context: ModelContext) throws {
        let wanted = Set(ids)
        let deleted = try context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.deletedAt != nil }))
        for note in deleted where wanted.contains(note.id) { context.delete(note) }
        if context.hasChanges { try context.save() }
    }

    // MARK: - Lifecycle

    /// Whether this build carries the iCloud entitlement (`ICLOUD_SYNC`, project.yml). Without it,
    /// touching `CKContainer` would crash, so sync stays off and says why.
    static var isBuiltWithICloud: Bool {
        #if ICLOUD_SYNC
        true
        #else
        false
        #endif
    }

    private func start() async {
        guard !isTestHost else { return }
        guard Self.isBuiltWithICloud else {
            phase = .unavailable("iCloud sync isn't set up in this build yet.")
            return
        }
        phase = .starting
        let container = CKContainer(identifier: Self.containerIdentifier)
        let status: CKAccountStatus
        do {
            status = try await container.accountStatus()
        } catch {
            phase = .unavailable("iCloud isn't reachable right now.")
            return
        }
        guard status == .available else {
            phase = .noAccount
            return
        }
        let account: String
        do {
            account = Self.accountHash(try await container.userRecordID().recordName)
        } catch {
            phase = .unavailable("iCloud isn't reachable right now.")
            return
        }
        do {
            let metadata = try openMetadata()
            let engineRow = try metadata.engine
            if let bound = engineRow.accountHash, bound != account {
                phase = .differentAccount
                refreshPendingCount()
                return
            }
            engineRow.accountHash = account
            try metadata.save()
            let coordinator = SyncCoordinator(container: library, metadata: metadata,
                                              assetDirectory: try Self.assetDirectory())
            for id in heldNoteIDs { coordinator.hold(noteID: id) }
            self.coordinator = coordinator
            let serialization = engineRow.serialization.flatMap {
                try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0)
            }
            engine = CloudSyncEngine(controller: self, coordinator: coordinator,
                                     database: container.privateCloudDatabase, serialization: serialization)
            observeLocalSaves()
            Self.registerForSilentPushes()
            phase = .on
            guard retryLocalWrites() else { return }
            enqueuePending()
            await engine?.syncNow()
        } catch {
            phase = .unavailable("Couldn't open sync data on this device.")
        }
    }

    /// Tests only: what a quit does to the engine, without recording a choice.
    func stopForRelaunch() { stopEngine() }

    private func stopEngine() {
        engine?.stop()
        engine = nil
        coordinator = nil
        // A failed apply must be fetched again after restart; never persist its advanced cursor.
        pendingSerialization = nil
        metadata?.refreshAfterTransaction()
        debounce?.cancel()
        if let saveObserver { NotificationCenter.default.removeObserver(saveObserver) }
        saveObserver = nil
        isTransferring = false
    }

    private func setEnabled(_ on: Bool) {
        isEnabled = on
        defaults.set(on, forKey: Self.enabledKey)
    }

    private func openMetadata() throws -> SyncMetadataStore {
        if let metadata { return metadata }
        let store = try SyncMetadataStore(url: metadataURL ?? SyncMetadataStore.defaultURL())
        metadata = store
        return store
    }

    private static func assetDirectory() throws -> URL {
        let dir = URL.cachesDirectory.appending(path: "SyncAssets", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Silent CloudKit pushes tell the engine there is something to fetch. They need no permission
    /// prompt and show nothing.
    private static func registerForSilentPushes() {
        #if os(iOS)
        UIApplication.shared.registerForRemoteNotifications()
        #elseif os(macOS)
        NSApplication.shared.registerForRemoteNotifications()
        #endif
    }

    static func accountHash(_ recordName: String) -> String {
        SHA256.hash(data: Data(recordName.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Local changes → pending

    /// Any save by the app (not by sync itself) re-derives what is pending, a moment later so typing
    /// doesn't recompute on every autosave.
    private func observeLocalSaves() {
        guard saveObserver == nil else { return }
        saveObserver = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil,
                                                              queue: .main) { [weak self] note in
            let author = (note.object as? ModelContext)?.author
            guard author != SyncCoordinator.author else { return }
            MainActor.assumeIsolated { self?.scheduleEnqueue() }
        }
    }

    private func scheduleEnqueue() {
        debounce?.cancel()
        debounce = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.enqueuePending()
        }
    }

    func enqueuePending() {
        guard let coordinator, let engine else { refreshPendingCount(); return }
        do {
            let pending = try coordinator.pendingChanges()
            engine.setPending(pending)
            pendingCount = pending.count
        } catch { engineCouldNotApply() }
    }

    private func refreshPendingCount() {
        guard let metadata = try? openMetadata() else { return }
        let probe = coordinator ?? SyncCoordinator(container: library, metadata: metadata)
        do { pendingCount = try probe.pendingChanges().count }
        catch { engineCouldNotApply() }
    }

    // MARK: - Engine callbacks

    func engineDidChangeAccount(_ change: CKSyncEngine.Event.AccountChange.ChangeType) async {
        switch change {
        case .signIn(let user):
            let account = Self.accountHash(user.recordName)
            if let bound = try? openMetadata().engine.accountHash, bound != account {
                stopEngine()
                phase = .differentAccount
            }
        case .signOut:
            stopEngine()
            phase = .signedOut
        case .switchAccounts:
            // Apple resets the engine's state here. Pending work is derived from disk, so nothing local
            // is lost; it simply must not go to someone else's iCloud without the person saying so.
            stopEngine()
            phase = .differentAccount
        @unknown default:
            stopEngine()
            phase = .unavailable("iCloud account changed.")
        }
        refreshPendingCount()
    }

    func engineSaw(zoneDeletion reason: CKDatabase.DatabaseChange.Deletion.Reason) {
        switch reason {
        case .encryptedDataReset:
            // Apple's guidance: the zone's encrypted data is gone; upload everything again.
            pendingZoneReset = true
            _ = retryLocalWrites()
        default:
            stopEngine()
            phase = .iCloudDataRemoved
        }
    }

    func engineSent(_ outcome: SyncSendOutcome) {
        if outcome.zoneDeletedByUser {
            stopEngine()
            phase = .iCloudDataRemoved
            return
        }
        if outcome.needsZone { engine?.recreateZone() }
        if !localWriteFailed { issue = outcome.errors.first }
        enqueuePending()
    }

    func engineCouldNotApply() {
        localWriteFailed = true
        issue = .couldNotSaveLocally
    }

    func engineFetched() {
        enqueuePending()
    }

    func engineTransfer(started: Bool) {
        isTransferring = started
        if !started {
            persistPendingEngineState()
            refreshPendingCount()
            if pendingCount == 0, issue == nil, !localWriteFailed, coordinator?.hasPendingLocalWrites != true, phase == .on {
                lastSynced = .now
                defaults.set(lastSynced, forKey: Self.lastSyncedKey)
            }
        }
    }

    func engineFailedZoneSave(_ error: CKError) {
        if !localWriteFailed { issue = SyncCoordinator.issue(for: error) }
    }

    func engineStateUpdated(_ serialization: CKSyncEngine.State.Serialization) {
        do { engineStateUpdated(data: try JSONEncoder().encode(serialization)) }
        catch { engineCouldNotApply() }
    }

    /// Also exercised without constructing CKSyncEngine: the bytes are already encoded above.
    func engineStateUpdated(data: Data) {
        pendingSerialization = data
        persistPendingEngineState()
    }

    private func persistPendingEngineState() {
        // Keep the previous durable cursor throughout a transfer, including callbacks delivered
        // before its last apply. A failed local write must be fetched again after a restart.
        guard !isTransferring, !localWriteFailed, coordinator?.hasPendingLocalWrites != true,
              let metadata, let pendingSerialization else { return }
        do {
            try metadata.engine.serialization = pendingSerialization
            try metadata.save()
            self.pendingSerialization = nil
        } catch { engineCouldNotApply() }
    }

}

/// The thin adapter between `CKSyncEngine` and ``SyncCoordinator``. Everything it decides, it asks the
/// coordinator; everything it learns, it tells the controller.
@MainActor
final class CloudSyncEngine: CKSyncEngineDelegate {
    private weak var controller: SyncController?
    private let coordinator: SyncCoordinator
    private var engine: CKSyncEngine!
    private var stopped = false

    init(controller: SyncController, coordinator: SyncCoordinator, database: CKDatabase,
         serialization: CKSyncEngine.State.Serialization?) {
        self.controller = controller
        self.coordinator = coordinator
        let configuration = CKSyncEngine.Configuration(database: database, stateSerialization: serialization,
                                                       delegate: self)
        engine = CKSyncEngine(configuration)
        if serialization == nil { recreateZone() }
    }

    func stop() {
        stopped = true
        Task { [engine] in await engine?.cancelOperations() }
    }

    func recreateZone() {
        engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: SyncRecordCoding.zoneID))])
    }

    func syncNow() async {
        guard !stopped else { return }
        // Scoped to As Told's zone: an explicit sync asks the zone itself rather than waiting for the
        // database-level change feed, which lags (measured ~90 s+ in CloudKit Development).
        let zoneOnly = CKSyncEngine.FetchChangesOptions(scope: .zoneIDs([SyncRecordCoding.zoneID]))
        // Failures here are retried by the engine and reported per record through `handleEvent`.
        try? await engine.fetchChanges(zoneOnly)
        try? await engine.sendChanges()
    }

    /// Makes the engine's pending list exactly the derived one: adds what is new, drops what is stale.
    func setPending(_ pending: PendingChanges) {
        let desired = pending.saves.map { CKSyncEngine.PendingRecordZoneChange.saveRecord(Self.recordID($0)) }
            + pending.deletes.map { CKSyncEngine.PendingRecordZoneChange.deleteRecord(Self.recordID($0)) }
        let current = engine.state.pendingRecordZoneChanges
        let stale = current.filter { !desired.contains($0) }
        if !stale.isEmpty { engine.state.remove(pendingRecordZoneChanges: stale) }
        let fresh = desired.filter { !current.contains($0) }
        if !fresh.isEmpty { engine.state.add(pendingRecordZoneChanges: fresh) }
    }

    private static func recordID(_ name: String) -> CKRecord.ID {
        CKRecord.ID(recordName: name, zoneID: SyncRecordCoding.zoneID)
    }

    // MARK: CKSyncEngineDelegate

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        guard !stopped, let controller else { return }
        switch event {
        case .stateUpdate(let update):
            controller.engineStateUpdated(update.stateSerialization)
        case .accountChange(let change):
            await controller.engineDidChangeAccount(change.changeType)
        case .fetchedDatabaseChanges(let changes):
            for deletion in changes.deletions where deletion.zoneID == SyncRecordCoding.zoneID {
                controller.engineSaw(zoneDeletion: deletion.reason)
            }
        case .fetchedRecordZoneChanges(let changes):
            // Only As Told's own zone. The engine fetches the whole private database, and anything else
            // in it is not this library's to apply.
            let zone = SyncRecordCoding.zoneID
            let records = changes.modifications.map(\.record).filter { $0.recordID.zoneID == zone }
            let deletions = changes.deletions.filter { $0.recordID.zoneID == zone }
                .map { (id: $0.recordID, type: $0.recordType) }
            do {
                try coordinator.applyFetched(records: records, deletions: deletions)
                controller.engineFetched()
            } catch {
                // Never silent, never logged with content: shown as a sync problem in Settings.
                controller.engineCouldNotApply()
            }
        case .sentDatabaseChanges(let sent):
            if let failure = sent.failedZoneSaves.first { controller.engineFailedZoneSave(failure.error) }
        case .sentRecordZoneChanges(let sent):
            do {
                let outcome = try coordinator.handleSent(
                    saved: sent.savedRecords,
                    deleted: sent.deletedRecordIDs,
                    failedSaves: sent.failedRecordSaves.map { (record: $0.record, error: $0.error) },
                    failedDeletes: sent.failedRecordDeletes.map { (id: $0.key, error: $0.value) }
                )
                controller.engineSent(outcome)
            } catch { controller.engineCouldNotApply() }
        case .willFetchChanges, .willSendChanges:
            controller.engineTransfer(started: true)
        case .didFetchChanges, .didSendChanges:
            controller.engineTransfer(started: false)
        default:
            break
        }
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext,
                                   syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        guard !stopped else { return nil }
        let scoped = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        var valid: [CKSyncEngine.PendingRecordZoneChange] = []
        var stale: [CKSyncEngine.PendingRecordZoneChange] = []
        var records: [CKRecord.ID: CKRecord] = [:]
        do {
            let deletesDue = try coordinator.pendingChanges(for: Set(scoped.compactMap {
                if case .deleteRecord(let id) = $0 { id.recordName } else { nil }
            })).deletes
            for change in scoped {
                switch change {
                case .saveRecord(let id):
                    if let record = try coordinator.recordToSave(id.recordName) {
                        records[id] = record
                        valid.append(change)
                    } else {
                        stale.append(change)
                    }
                case .deleteRecord(let id):
                    if deletesDue.contains(id.recordName) { valid.append(change) } else { stale.append(change) }
                @unknown default:
                    break
                }
            }
            if !stale.isEmpty { syncEngine.state.remove(pendingRecordZoneChanges: stale) }
            guard !valid.isEmpty else { return nil }
            let box = RecordBox(records)
            return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: valid) { box.records[$0] }
        } catch {
            controller?.engineCouldNotApply()
            return nil
        }
    }
}

/// Built records handed to the engine's provider closure. Only read after construction.
private final class RecordBox: @unchecked Sendable {
    let records: [CKRecord.ID: CKRecord]
    init(_ records: [CKRecord.ID: CKRecord]) { self.records = records }
}
