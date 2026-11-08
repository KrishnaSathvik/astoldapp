import CloudKit
import Foundation

/// How a note or project is written into the private database (`docs/m5.0-icloud-sync-design.md` §4).
///
/// `recordName` is always the local UUID, so the same note is the same record on every device and can
/// never be duplicated by syncing. Project membership is a plain string, not a `CKReference`, so
/// nothing on the server can cascade into deleting a note.
enum SyncRecordCoding {
    /// "Library" in the app. Only the CloudKit integration tests change it, to a throwaway zone of their
    /// own, before any engine starts — so they can never read or write a real library.
    nonisolated(unsafe) static var zoneName = "Library"
    static var zoneID: CKRecordZone.ID { CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName) }
    static let noteType = "Note"
    static let projectType = "Project"
    /// Raised only when a record changes shape in a way an older build would misread.
    static let formatVersion: Int64 = 1
    /// Bodies longer than this travel as an asset, keeping the record under CloudKit's 1 MB limit.
    static let inlineBodyLimit = 700_000

    enum Key {
        static let title = "title", body = "body", bodyAsset = "bodyAsset"
        static let createdAt = "createdAt", updatedAt = "updatedAt", deletedAt = "deletedAt"
        static let projectID = "projectID", conflictOf = "conflictOf", name = "name"
        static let formatVersion = "formatVersion"
    }

    static func recordID(_ id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
    }

    /// A record to save: the last known server copy's system fields (its change tag) when there is one,
    /// so CloudKit can refuse a save based on a stale version instead of overwriting.
    static func baseRecord(type: String, id: UUID, systemFields: Data?) -> CKRecord {
        if let systemFields, let record = decodeSystemFields(systemFields), record.recordType == type {
            return record
        }
        return CKRecord(recordType: type, recordID: recordID(id))
    }

    // MARK: Note

    static func write(_ s: NoteSnapshot, into record: CKRecord, assetDirectory: URL) throws {
        record[Key.title] = s.title
        if s.body.utf8.count > inlineBodyLimit {
            let url = assetDirectory.appending(path: "body-\(s.id.uuidString)-\(UUID().uuidString).txt")
            try Data(s.body.utf8).write(to: url, options: [.atomic, .completeFileProtection])
            record[Key.bodyAsset] = CKAsset(fileURL: url)
            record[Key.body] = nil
        } else {
            record[Key.body] = s.body
            record[Key.bodyAsset] = nil
        }
        record[Key.createdAt] = s.createdAt
        record[Key.updatedAt] = s.updatedAt
        record[Key.deletedAt] = s.deletedAt
        record[Key.projectID] = s.projectID?.uuidString
        record[Key.conflictOf] = s.conflictOf?.uuidString
        record[Key.formatVersion] = formatVersion
    }

    /// Only the soft-delete marker, on top of the server copy's system fields: phase one of a deletion.
    /// CloudKit sends changed keys only, so the words on the server are left exactly as they are, and a
    /// stale change tag makes the save fail rather than hide someone else's newer edit.
    static func tombstone(type: String, id: UUID, systemFields: Data?, deletedAt: Date) -> CKRecord {
        let record = baseRecord(type: type, id: id, systemFields: systemFields)
        record[Key.deletedAt] = deletedAt
        return record
    }

    static func noteSnapshot(from record: CKRecord) -> NoteSnapshot? {
        guard record.recordType == noteType, let id = UUID(uuidString: record.recordID.recordName) else { return nil }
        let body: String
        if let inline = record[Key.body] as? String {
            body = inline
        } else if let asset = record[Key.bodyAsset] as? CKAsset, let url = asset.fileURL,
                  let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) {
            body = text
        } else {
            body = ""
        }
        return NoteSnapshot(
            id: id,
            title: record[Key.title] as? String,
            body: body,
            createdAt: record[Key.createdAt] as? Date ?? .distantPast,
            updatedAt: record[Key.updatedAt] as? Date ?? .distantPast,
            deletedAt: record[Key.deletedAt] as? Date,
            projectID: (record[Key.projectID] as? String).flatMap(UUID.init(uuidString:)),
            conflictOf: (record[Key.conflictOf] as? String).flatMap(UUID.init(uuidString:))
        )
    }

    // MARK: Project

    static func write(_ s: ProjectSnapshot, into record: CKRecord) {
        record[Key.name] = s.name
        record[Key.createdAt] = s.createdAt
        record[Key.updatedAt] = s.updatedAt
        record[Key.deletedAt] = s.deletedAt
        record[Key.formatVersion] = formatVersion
    }

    static func projectSnapshot(from record: CKRecord) -> ProjectSnapshot? {
        guard record.recordType == projectType, let id = UUID(uuidString: record.recordID.recordName) else { return nil }
        return ProjectSnapshot(
            id: id,
            name: record[Key.name] as? String ?? "",
            createdAt: record[Key.createdAt] as? Date ?? .distantPast,
            updatedAt: record[Key.updatedAt] as? Date ?? .distantPast,
            deletedAt: record[Key.deletedAt] as? Date
        )
    }

    /// A record this build is too old to read correctly. It is kept, not applied.
    static func isFromNewerFormat(_ record: CKRecord) -> Bool {
        (record[Key.formatVersion] as? Int64 ?? 1) > formatVersion
    }

    // MARK: System fields

    static func encodeSystemFields(of record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    static func decodeSystemFields(_ data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }
}
