import CloudKit
import Foundation
import SwiftData
import Testing
@testable import AsToldMac

/// The real thing: two independent libraries on this Mac, each with its own `SyncController` and
/// `CKSyncEngine`, syncing through the signed-in account's **private CloudKit Development** database.
///
/// Opt-in only (`TEST_RUNNER_ASTOLD_CLOUDKIT_TESTS=1 xcodebuild test …`): it needs iCloud and the
/// network. It works in a throwaway zone it deletes afterwards, so it can never read or write the
/// app's real `Library` zone, and its libraries, metadata and defaults are temp files.
@Suite("CloudKit Development — real engine", .serialized,
       .enabled(if: ProcessInfo.processInfo.environment["ASTOLD_CLOUDKIT_TESTS"] == "1"))
@MainActor
struct CloudKitIntegrationTests {
    @MainActor
    final class Device {
        let container: ModelContainer
        let libraryURL: URL
        let metadataURL: URL
        let suite: String
        var controller: SyncController

        init() throws {
            let dir = FileManager.default.temporaryDirectory
            libraryURL = dir.appendingPathComponent("ck-it-lib-\(UUID().uuidString).store")
            metadataURL = dir.appendingPathComponent("ck-it-meta-\(UUID().uuidString).store")
            suite = "ck-it-\(UUID().uuidString)"
            container = try NoteStoreContainer.make(inMemory: false, url: libraryURL)
            controller = Device.makeController(container, metadataURL, suite)
        }

        static func makeController(_ container: ModelContainer, _ metadataURL: URL, _ suite: String) -> SyncController {
            SyncController(library: container, defaults: UserDefaults(suiteName: suite)!,
                           metadataURL: metadataURL, allowInTestHost: true)
        }

        /// A relaunch: a brand-new controller and engine over the same files. The old one is only
        /// stopped — `disable()` would record the person turning sync off.
        func relaunch() {
            controller.stopForRelaunch()
            controller = Device.makeController(container, metadataURL, suite)
        }

        @discardableResult
        func write(_ body: String) throws -> UUID {
            let ctx = ModelContext(container)
            let note = Note(body: body)
            ctx.insert(note)
            try ctx.save()
            return note.id
        }

        func edit(_ id: UUID, _ body: String) throws {
            let ctx = ModelContext(container)
            let note = try #require(try ctx.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })).first)
            note.body = body
            note.updatedAt = .now
            try ctx.save()
        }

        var bodies: [String] {
            get throws {
                try ModelContext(container).fetch(FetchDescriptor<Note>()).filter { $0.deletedAt == nil }.map(\.body).sorted()
            }
        }

        /// Push local work and pull remote work until nothing is pending (bounded).
        func settle(_ timeout: Duration = .seconds(60)) async throws {
            let clock = ContinuousClock(), deadline = clock.now + timeout
            repeat {
                controller.enqueuePending()
                await controller.syncNow()
                controller.enqueuePending()
                if controller.pendingCount == 0, controller.issue == nil { return }
                try await Task.sleep(for: .seconds(1))
            } while clock.now < deadline
            Issue.record("still \(controller.pendingCount) pending, issue: \(String(describing: controller.issue))")
        }

        func cleanUp() {
            controller.disable()
            UserDefaults().removePersistentDomain(forName: suite)
            for url in [libraryURL, metadataURL] {
                for suffix in ["", "-shm", "-wal"] { try? FileManager.default.removeItem(atPath: url.path + suffix) }
            }
        }
    }

    /// Polls `condition`, syncing `device` each time, for up to `timeout`.
    func eventually(_ device: Device, _ timeout: Duration = .seconds(90),
                    _ condition: () throws -> Bool) async throws -> Bool {
        let clock = ContinuousClock(), deadline = clock.now + timeout
        repeat {
            await device.controller.syncNow()
            if try condition() { return true }
            try await Task.sleep(for: .seconds(2))
        } while clock.now < deadline
        return try condition()
    }

    /// Two engines in one process share one CloudKit device, and an engine's incremental fetches do not
    /// reliably return another same-device engine's writes (measured 2026-10-12). So this proves what
    /// one process can: upload, a fresh device's full download, real change-tag conflicts, persisted
    /// engine state, and that turning sync off deletes nothing. Device-to-device propagation is the
    /// Mac ↔ iPhone checklist (`docs/m5-icloud-checklist.md`).
    @Test func uploadDownloadConflictAndRestoreThroughTheRealPrivateDatabase() async throws {
        SyncRecordCoding.zoneName = "AsToldIntegration-\(UUID().uuidString.prefix(8))"
        let a = try Device(), b = try Device()
        defer {
            a.cleanUp(); b.cleanUp()
        }

        // 1. Opt-in binds to the signed-in account and starts the engine.
        await a.controller.enable()
        #expect(a.controller.phase == .on, "phase: \(a.controller.phase)")
        guard a.controller.phase == .on else { return }

        // 2. A uploads; a fresh library (B) downloads it intact.
        let id = try a.write("Written on A — తెలుగు ✓")
        try await a.settle()
        await b.controller.enable()
        #expect(b.controller.phase == .on)
        #expect(try await eventually(b) { try b.bodies == ["Written on A — తెలుగు ✓"] })

        // 3. B edits and sends. A, which never saw that edit, edits the same note: the server refuses
        //    A's stale save (a real change tag), and A keeps both versions instead of overwriting.
        try b.edit(id, "Edited on B")
        try await b.settle()
        try a.edit(id, "A's version")
        try await a.settle()
        #expect(try a.bodies == ["A's version", "Edited on B"])
        let copies = try ModelContext(a.container).fetch(FetchDescriptor<Note>()).filter { $0.conflictOf == id }
        #expect(copies.count == 1)

        // 4. Engine state persists, and a relaunch restores it from disk without duplicating anything.
        let saved = try SyncMetadataStore(url: a.metadataURL).engine.serialization
        #expect(saved != nil, "CKSyncEngine state was serialized to the metadata store")
        a.relaunch()
        await a.controller.startIfEnabled()
        #expect(a.controller.phase == .on)
        try await a.settle()
        #expect(try a.bodies == ["A's version", "Edited on B"])

        // 5. Turning sync off deletes nothing.
        a.controller.disable()
        #expect(try a.bodies == ["A's version", "Edited on B"])

        _ = try? await CKContainer(identifier: SyncController.containerIdentifier).privateCloudDatabase
            .deleteRecordZone(withID: SyncRecordCoding.zoneID)
        SyncRecordCoding.zoneName = "Library"
    }

    /// Writes every field the current app can send, into a throwaway Development zone, then deletes
    /// that zone. CloudKit adds a Development field only when a save includes it, so a note that never
    /// sets `deletedAt` or a body over the asset limit leaves those fields out of a later Production
    /// deploy. The real `Library` zone is not used.
    @Test func developmentSchemaCoversEveryFieldInAThrowawayZone() async throws {
        let zone = "AsToldSchema-\(UUID().uuidString.prefix(8))"
        SyncRecordCoding.zoneName = zone
        let zoneID = SyncRecordCoding.zoneID
        let database = CKContainer(identifier: SyncController.containerIdentifier).privateCloudDatabase
        let device = try Device()
        defer { device.cleanUp() }
        do {
            await device.controller.enable()
            #expect(device.controller.phase == .on, "phase: \(device.controller.phase)")
            guard device.controller.phase == .on else {
                _ = try? await database.deleteRecordZone(withID: zoneID)
                SyncRecordCoding.zoneName = "Library"
                return
            }

            let projectID = UUID()
            let context = ModelContext(device.container)
            let project = Project(id: projectID, name: "Schema probe")
            let note = Note(title: "Schema probe", body: "short body", projectID: projectID)
            note.conflictOf = UUID()
            context.insert(project)
            context.insert(note)
            try context.save()
            try await device.settle()

            note.body = String(repeating: "a", count: SyncRecordCoding.inlineBodyLimit + 1)
            note.updatedAt = .now
            let deletedAt = Date(timeIntervalSince1970: 1_700_000_000)
            note.deletedAt = deletedAt
            project.deletedAt = deletedAt
            project.updatedAt = deletedAt
            try context.save()
            try await device.settle(.seconds(120))

            let noteRecord = try await database.record(for: SyncRecordCoding.recordID(note.id))
            let projectRecord = try await database.record(for: SyncRecordCoding.recordID(projectID))
            #expect(noteRecord.recordType == SyncRecordCoding.noteType)
            #expect(noteRecord[SyncRecordCoding.Key.title] != nil)
            #expect(noteRecord[SyncRecordCoding.Key.bodyAsset] is CKAsset)
            #expect(noteRecord[SyncRecordCoding.Key.createdAt] != nil)
            #expect(noteRecord[SyncRecordCoding.Key.updatedAt] != nil)
            #expect(noteRecord[SyncRecordCoding.Key.deletedAt] != nil)
            #expect(noteRecord[SyncRecordCoding.Key.projectID] != nil)
            #expect(noteRecord[SyncRecordCoding.Key.conflictOf] != nil)
            #expect(noteRecord[SyncRecordCoding.Key.formatVersion] != nil)
            #expect(projectRecord.recordType == SyncRecordCoding.projectType)
            #expect(projectRecord[SyncRecordCoding.Key.name] != nil)
            #expect(projectRecord[SyncRecordCoding.Key.createdAt] != nil)
            #expect(projectRecord[SyncRecordCoding.Key.updatedAt] != nil)
            #expect(projectRecord[SyncRecordCoding.Key.deletedAt] != nil)
            #expect(projectRecord[SyncRecordCoding.Key.formatVersion] != nil)
            #expect(noteRecord[SyncRecordCoding.Key.body] == nil)
            _ = try? await database.deleteRecordZone(withID: zoneID)
            SyncRecordCoding.zoneName = "Library"
        } catch {
            _ = try? await database.deleteRecordZone(withID: zoneID)
            SyncRecordCoding.zoneName = "Library"
            throw error
        }
    }
}
