import CloudKit
import Foundation
import Testing
#if os(macOS)
@testable import AsToldMac
#else
@testable import Yourly
#endif

private let t0 = Date(timeIntervalSince1970: 1_760_000_000)

private func note(_ body: String, title: String? = nil, updated: TimeInterval = 0, deleted: Date? = nil,
                  project: UUID? = nil, id: UUID = fixedID) -> NoteSnapshot {
    NoteSnapshot(id: id, title: title, body: body, createdAt: t0, updatedAt: t0.addingTimeInterval(updated),
                 deletedAt: deleted, projectID: project, conflictOf: nil)
}

private let fixedID = UUID()

private func base(_ s: NoteSnapshot) -> NoteBase {
    NoteBase(contentHash: s.contentHash, projectID: s.projectID, deletedAt: s.deletedAt)
}

/// The merge table in `docs/m5.0-icloud-sync-design.md` §5, one row per test.
struct SyncMergeTests {
    @Test func serverEditAppliesWhenLocalIsUnchanged() {
        let b = note("draft")
        let result = SyncMerge.resolve(local: b, server: note("draft, finished", updated: 10), base: base(b))
        guard case .apply(let merged) = result else { Issue.record("expected apply"); return }
        #expect(merged.body == "draft, finished")
    }

    @Test func localEditIsKeptWhenServerIsUnchanged() {
        let b = note("draft")
        let result = SyncMerge.resolve(local: note("mine", updated: 5), server: b, base: base(b))
        guard case .apply(let merged) = result else { Issue.record("expected apply"); return }
        #expect(merged.body == "mine")
    }

    @Test func bothEditedDifferentlyKeepsBothVersions() {
        let b = note("draft")
        let copyID = UUID()
        let result = SyncMerge.resolve(local: note("mine", updated: 5), server: note("theirs", updated: 6),
                                       base: base(b), newCopyID: copyID, now: t0.addingTimeInterval(100))
        guard case .conflict(let original, let copy) = result else { Issue.record("expected conflict"); return }
        #expect(original.body == "theirs")
        #expect(original.id == fixedID)
        #expect(copy.body == "mine")
        #expect(copy.id == copyID)
        #expect(copy.conflictOf == fixedID)
        #expect(copy.deletedAt == nil)
    }

    @Test func aClearedConflictMarkerReplacesTheOneStillOnTheOtherSide() {
        let copyID = UUID()
        var marked = note("mine", id: copyID)
        marked.conflictOf = fixedID
        var cleared = marked
        cleared.conflictOf = nil
        let remembered = NoteBase(contentHash: marked.contentHash, projectID: nil, deletedAt: nil,
                                  conflictOf: fixedID)
        let result = SyncMerge.resolve(local: marked, server: cleared, base: remembered)
        guard case .apply(let merged) = result else { Issue.record("expected apply"); return }
        #expect(merged.body == "mine")
        #expect(merged.conflictOf == nil)
    }

    @Test func bothEditedToTheSameWordsIsNotAConflict() {
        let b = note("draft")
        let result = SyncMerge.resolve(local: note("same", updated: 5), server: note("same", updated: 6), base: base(b))
        guard case .apply(let merged) = result else { Issue.record("expected apply"); return }
        #expect(merged.body == "same")
    }

    @Test func noBaseWithDifferentWordsIsAConflictNotAnOverwrite() {
        let result = SyncMerge.resolve(local: note("this device"), server: note("other device"), base: nil)
        guard case .conflict = result else { Issue.record("expected conflict"); return }
    }

    @Test func noBaseWithEqualWordsAdoptsSilently() {
        let result = SyncMerge.resolve(local: note("same"), server: note("same", updated: 3), base: nil)
        guard case .apply = result else { Issue.record("expected apply"); return }
    }

    @Test func aRemoteEditUndoesALocalSoftDelete() {
        let b = note("draft")
        let result = SyncMerge.resolve(local: note("draft", updated: 2, deleted: t0), server: note("edited", updated: 3),
                                       base: base(b))
        guard case .apply(let merged) = result else { Issue.record("expected apply"); return }
        #expect(merged.body == "edited")
        #expect(merged.deletedAt == nil)
    }

    @Test func aLocalEditUndoesARemoteSoftDelete() {
        let b = note("draft")
        let result = SyncMerge.resolve(local: note("edited", updated: 3), server: note("draft", updated: 2, deleted: t0),
                                       base: base(b))
        guard case .apply(let merged) = result else { Issue.record("expected apply"); return }
        #expect(merged.body == "edited")
        #expect(merged.deletedAt == nil)
    }

    @Test func aRemoteSoftDeleteAppliesWhenNothingWasEditedHere() {
        let b = note("draft")
        let result = SyncMerge.resolve(local: b, server: note("draft", updated: 2, deleted: t0), base: base(b))
        guard case .apply(let merged) = result else { Issue.record("expected apply"); return }
        #expect(merged.deletedAt == t0)
    }

    @Test func aLocallyPurgedNoteStaysDeletedUnlessTheServerWordsChanged() {
        let b = note("draft")
        #expect(SyncMerge.resolve(local: nil, server: b, base: base(b)) == .stayDeleted)
        guard case .apply(let back) = SyncMerge.resolve(local: nil, server: note("edited elsewhere"), base: base(b)) else {
            Issue.record("an edit must bring the note back"); return
        }
        #expect(back.body == "edited elsewhere")
    }

    @Test func placementIsThreeWayThenLastWriterWins() {
        let p1 = UUID(), p2 = UUID(), p3 = UUID()
        let b = note("x", project: p1)
        // Only the server moved it.
        guard case .apply(let a) = SyncMerge.resolve(local: b, server: note("x", updated: 1, project: p2), base: base(b))
        else { Issue.record("apply"); return }
        #expect(a.projectID == p2)
        // Both moved it: the later move wins.
        guard case .apply(let c) = SyncMerge.resolve(local: note("x", updated: 9, project: p3),
                                                     server: note("x", updated: 1, project: p2), base: base(b))
        else { Issue.record("apply"); return }
        #expect(c.projectID == p3)
        // Moved out to standalone here: base had a project, local nil, server unchanged.
        guard case .apply(let d) = SyncMerge.resolve(local: note("x", updated: 2, project: nil),
                                                     server: b, base: base(b))
        else { Issue.record("apply"); return }
        #expect(d.projectID == nil)
    }

    @Test func projectsMergeNamesAndLetDeletionsStand() {
        let id = UUID()
        let p = ProjectSnapshot(id: id, name: "Work", createdAt: t0, updatedAt: t0, deletedAt: nil)
        let renamed = ProjectSnapshot(id: id, name: "Job", createdAt: t0, updatedAt: t0.addingTimeInterval(5), deletedAt: nil)
        #expect(SyncMerge.resolve(local: p, server: renamed, base: ProjectBase(name: "Work", deletedAt: nil)) == .apply(renamed))
        #expect(SyncMerge.resolve(local: nil, server: renamed, base: ProjectBase(name: "Work", deletedAt: nil)) == .stayDeleted)
        #expect(SyncMerge.resolve(local: nil, server: renamed, base: nil) == .apply(renamed))
    }

    @Test func contentHashSeesOnlyTheWords() {
        let a = note("body", title: "T", updated: 1, project: UUID())
        let b = note("body", title: "T", updated: 99, deleted: t0)
        #expect(a.contentHash == b.contentHash)
        #expect(note("ab", title: "").contentHash != note("b", title: "a").contentHash)
    }
}

struct SyncRecordCodingTests {
    @Test func aNoteRoundTripsThroughARecord() throws {
        let s = NoteSnapshot(id: UUID(), title: "Title", body: "Body ✓ తెలుగు", createdAt: t0, updatedAt: t0.addingTimeInterval(4),
                             deletedAt: t0.addingTimeInterval(8), projectID: UUID(), conflictOf: UUID())
        let record = SyncRecordCoding.baseRecord(type: SyncRecordCoding.noteType, id: s.id, systemFields: nil)
        try SyncRecordCoding.write(s, into: record, assetDirectory: FileManager.default.temporaryDirectory)
        #expect(record.recordID.recordName == s.id.uuidString)
        #expect(record.recordID.zoneID == SyncRecordCoding.zoneID)
        #expect(SyncRecordCoding.noteSnapshot(from: record) == s)
    }

    @Test func aVeryLongBodyTravelsAsAnAsset() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("asset-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let body = String(repeating: "a", count: SyncRecordCoding.inlineBodyLimit + 1)
        let s = NoteSnapshot(id: UUID(), title: nil, body: body, createdAt: t0, updatedAt: t0, deletedAt: nil,
                             projectID: nil, conflictOf: nil)
        let record = SyncRecordCoding.baseRecord(type: SyncRecordCoding.noteType, id: s.id, systemFields: nil)
        try SyncRecordCoding.write(s, into: record, assetDirectory: dir)
        #expect(record[SyncRecordCoding.Key.body] == nil)
        #expect(record[SyncRecordCoding.Key.bodyAsset] is CKAsset)
        #expect(SyncRecordCoding.noteSnapshot(from: record)?.body == body)
    }

    @Test func aTombstoneCarriesOnlyTheDeleteMarker() {
        let id = UUID()
        let record = SyncRecordCoding.tombstone(type: SyncRecordCoding.noteType, id: id, systemFields: nil, deletedAt: t0)
        #expect(record.changedKeys() == [SyncRecordCoding.Key.deletedAt])
    }

    @Test func systemFieldsRoundTrip() {
        let record = CKRecord(recordType: SyncRecordCoding.noteType, recordID: SyncRecordCoding.recordID(UUID()))
        let data = SyncRecordCoding.encodeSystemFields(of: record)
        let back = SyncRecordCoding.baseRecord(type: SyncRecordCoding.noteType, id: UUID(), systemFields: data)
        #expect(back.recordID == record.recordID)
    }

    @Test func aNewerFormatIsRecognised() {
        let record = CKRecord(recordType: SyncRecordCoding.noteType, recordID: SyncRecordCoding.recordID(UUID()))
        #expect(!SyncRecordCoding.isFromNewerFormat(record))
        record[SyncRecordCoding.Key.formatVersion] = SyncRecordCoding.formatVersion + 1
        #expect(SyncRecordCoding.isFromNewerFormat(record))
    }
}
