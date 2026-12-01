import Foundation
import SwiftData

/// Writing an editor could not save, kept on this device until the user decides (AT-006, A2 2026-11-11).
///
/// **The gap it closes.** A failed save leaves the words only in process memory: the session keeps
/// retrying, but if the app is then terminated, they are gone. A draft is written **only when a save
/// fails** — never on ordinary typing — and deleted by the same session's next successful save.
/// Whatever is still on disk at the next launch is offered back, once, as a new ordinary note or discard.
///
/// **What it deliberately is not.** Not a version history, not a backup, not synced. One small file per
/// failing editor session, in this app's own Application Support folder: file-protected on iPhone,
/// excluded from iCloud and device backups, outside SwiftData so no sync path can see it, and never
/// logged. The recovered note is ordinary; nothing marks where it came from.
struct FailedSaveDraft: Codable, Equatable, Identifiable, Sendable {
    /// This draft — and the id the recovered note is created with, so a recovery interrupted after the
    /// note was written is recognised next launch instead of being offered (and inserted) twice.
    let id: UUID
    let noteID: UUID
    var title: String?
    var body: String
    var projectID: UUID?
    var failedAt: Date

    /// Whether `note` already holds exactly these words — the save went through after all.
    @MainActor func isSaved(in note: Note) -> Bool {
        SavedEditorContent(note) == SavedEditorContent(title: title, body: body)
    }
}

@MainActor
protocol FailedSaveDraftStoring: AnyObject {
    /// Write or replace a draft. Throws if it could not be made durable.
    func keep(_ draft: FailedSaveDraft) throws
    func remove(_ id: UUID)
    /// Drafts left by an **earlier** process. Drafts this process wrote belong to live editor
    /// sessions, which resolve them themselves.
    func leftovers() -> [FailedSaveDraft]
}

/// Remembers nothing: in-memory libraries (tests, screenshots) and anywhere a draft must not be written.
@MainActor
final class NoFailedSaveDrafts: FailedSaveDraftStoring {
    func keep(_ draft: FailedSaveDraft) throws {}
    func remove(_ id: UUID) {}
    func leftovers() -> [FailedSaveDraft] { [] }
}

@MainActor
final class FileFailedSaveDrafts: FailedSaveDraftStoring {
    let directory: URL
    /// Drafts written by this process, so `leftovers()` never offers a live session's own file.
    private var written: Set<UUID> = []

    init(directory: URL) { self.directory = directory }

    /// One location per app container: `Application Support/Unsaved Writing`.
    static let shared = FileFailedSaveDrafts(directory: defaultDirectory)
    #if DEBUG
    private static var testStoreDrafts: FileFailedSaveDrafts?
    #endif

    static var defaultDirectory: URL {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                 appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Unsaved Writing", isDirectory: true)
    }

    /// Which store an editor over `context` should use. A library that lives only in memory has
    /// nothing to recover after termination, so it writes nothing — except in a DEBUG run that asks
    /// for it in order to test exactly that.
    static func forContext(_ context: ModelContext) -> FailedSaveDraftStoring {
        let inMemory = context.container.configurations.allSatisfy { $0.isStoredInMemoryOnly }
        #if DEBUG
        #if os(macOS)
        // A UI-test library on disk keeps its drafts beside it, never in the owner's folder.
        if let dir = MacTestStore.directory {
            if testStoreDrafts == nil {
                testStoreDrafts = FileFailedSaveDrafts(directory: dir.appendingPathComponent("Unsaved Writing", isDirectory: true))
            }
            return testStoreDrafts!
        }
        #endif
        if ProcessInfo.processInfo.arguments.contains("-failedSaveDraftsForTests") { return shared }
        #endif
        return inMemory ? NoFailedSaveDrafts() : shared
    }

    func keep(_ draft: FailedSaveDraft) throws {
        try prepareDirectory()
        let data = try JSONEncoder().encode(draft)
        #if os(iOS)
        // Readable only while the device is unlocked, but still writable to a file already open — a
        // failure while the app is going to the background must still be able to land.
        try data.write(to: url(for: draft.id), options: [.atomic, .completeFileProtectionUnlessOpen])
        #else
        try data.write(to: url(for: draft.id), options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url(for: draft.id).path)
        #endif
        written.insert(draft.id)
    }

    func remove(_ id: UUID) {
        try? FileManager.default.removeItem(at: url(for: id))
        written.remove(id)
    }

    /// Unreadable files (for example while the device is locked) are skipped, never deleted.
    func leftovers() -> [FailedSaveDraft] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == "json" }
            .compactMap { try? Data(contentsOf: $0) }
            .compactMap { try? JSONDecoder().decode(FailedSaveDraft.self, from: $0) }
            .filter { !written.contains($0.id) }
            .sorted { $0.failedAt < $1.failedAt }
    }

    /// Removes every draft. Test resets only.
    func removeAll() {
        try? FileManager.default.removeItem(at: directory)
        written.removeAll()
    }

    private func url(for id: UUID) -> URL { directory.appendingPathComponent("\(id.uuidString).json") }

    private func prepareDirectory() throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: directory.path) {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
        }
        // Not in iCloud, not in a device or Time Machine backup: this is temporary writing, and the
        // note it becomes is what backs up and syncs.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var dir = directory
        try? dir.setResourceValues(values)
    }
}

/// What to do at launch with drafts an earlier process left (AT-006).
@MainActor
enum FailedSaveRecovery {
    /// Drafts still worth offering. Ones already resolved — the words reached the note after all, or
    /// a recovery already created its note — are removed on the way past. Nothing else is deleted.
    static func pending(in store: FailedSaveDraftStoring, context: ModelContext) -> [FailedSaveDraft] {
        store.leftovers().filter { draft in
            if note(draft.id, in: context) != nil {
                store.remove(draft.id)                       // recovered already; offering again would duplicate
                return false
            }
            if let original = note(draft.noteID, in: context), original.deletedAt == nil, draft.isSaved(in: original) {
                store.remove(draft.id)                       // the save landed after all
                return false
            }
            return true
        }
    }

    /// **Recover as New Note.** The note the draft came from is never overwritten: it keeps its last
    /// saved words, and the recovered ones arrive beside it, exactly as typed. The draft is removed only
    /// once the new note is saved; if that fails, it stays for the next attempt.
    @discardableResult
    static func recover(_ draft: FailedSaveDraft, in store: FailedSaveDraftStoring,
                        context: ModelContext, now: Date = .now) -> Note? {
        if let already = note(draft.id, in: context) { store.remove(draft.id); return already }
        let folder = draft.projectID.flatMap { id in
            (try? context.fetch(FetchDescriptor<Project>(predicate: #Predicate { $0.id == id })))?.first
        }
        let note = Note(id: draft.id, title: draft.title, body: draft.body,
                        createdAt: now, updatedAt: now, projectID: folder?.id)
        context.insert(note)
        do {
            try context.save()
        } catch {
            context.delete(note)
            return nil
        }
        store.remove(draft.id)
        return note
    }

    static func discard(_ draft: FailedSaveDraft, in store: FailedSaveDraftStoring) {
        store.remove(draft.id)
    }

    /// What the offer calls the writing: its title, or the start of its first line.
    static func label(for draft: FailedSaveDraft) -> String {
        let title = normalizedTitle(draft.title)
        let firstLine = MarkupDocument(draft.body).visibleText()
            .split(whereSeparator: \.isNewline).first.map(String.init)?
            .trimmingCharacters(in: .whitespaces)
        let text = title ?? firstLine ?? ""
        return text.count > 40 ? String(text.prefix(40)) + "…" : text
    }

    private static func note(_ id: UUID, in context: ModelContext) -> Note? {
        (try? context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })))?.first
    }
}
