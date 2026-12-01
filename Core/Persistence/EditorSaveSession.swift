import Foundation
import Observation
import SwiftData

/// A value copy of content acknowledged by the store, never the mutable model itself.
struct SavedEditorContent: Equatable {
    let title: String?
    let body: String

    init(title: String?, body: String) { self.title = title; self.body = body }
    @MainActor init(_ note: Note) { self.init(title: note.title, body: note.body) }

    static func == (lhs: Self, rhs: Self) -> Bool {
        let titlesMatch: Bool
        switch (lhs.title, rhs.title) {
        case (nil, nil): titlesMatch = true
        case let (left?, right?): titlesMatch = left.utf8.elementsEqual(right.utf8)
        default: titlesMatch = false
        }
        return titlesMatch && lhs.body.utf8.elementsEqual(rhs.body.utf8)
    }
}

enum EditorSaveOutcome: Equatable {
    case saved, unchanged, discarded, failed, superseded

    var succeeded: Bool { self == .saved || self == .unchanged || self == .discarded }
}

/// One note's synchronous persistence boundary. A failed write retains both the pending Note and
/// the last acknowledged value. Even a reentrant/older completion cannot acknowledge newer edits.
@MainActor @Observable
final class EditorSaveSession {
    let note: Note
    let initialTitle: String?
    private(set) var baseline: SavedEditorContent?
    private(set) var hasSaveFailure = false
    private(set) var isDiscarded = false
    private let write: (Note) throws -> Void
    private let removeEmpty: (Note) throws -> Void
    private var generation = 0
    private var pendingDiscard = false
    /// Where writing this session could not save is kept until it can (AT-006). Its file is this
    /// session's alone: the session deletes it on its next success and never touches any other.
    private let drafts: FailedSaveDraftStoring
    private let draftID = UUID()
    private var hasDraft = false
    private let now: () -> Date
    /// The last content that reached disk **with words in it** (LA-015). Autosave writes the emptying
    /// as it happens, so by the time the writer leaves, the baseline is already empty; this is what
    /// remembers what they were.
    private var lastSavedWords: SavedEditorContent?

    init(note: Note, write: @escaping (Note) throws -> Void,
         removeEmpty: @escaping (Note) throws -> Void,
         drafts: FailedSaveDraftStoring = NoFailedSaveDrafts(),
         now: @escaping () -> Date = Date.init) {
        self.note = note
        self.drafts = drafts
        self.now = now
        initialTitle = note.title
        // A newly inserted or already-mutated model is not evidence of a durable initial value.
        // Check this note, not context.hasChanges: unrelated drafts must not stamp a read note.
        let durable = note.modelContext != nil && !note.hasChanges ? SavedEditorContent(note) : nil
        baseline = durable
        if let durable, !Note.isEmptyDraft(title: durable.title, body: durable.body) { lastSavedWords = durable }
        self.write = write
        self.removeEmpty = removeEmpty
    }

    convenience init(note: Note, context: ModelContext) {
        let store = SwiftDataNoteStore(context: context)
        self.init(note: note, write: store.save, removeEmpty: store.discardIfEmpty,
                  drafts: FileFailedSaveDrafts.forContext(context))
    }

    var hasUnsavedChanges: Bool {
        !isDiscarded && (hasSaveFailure || SavedEditorContent(note) != baseline)
    }

    func isDirty(title: String?, body: String) -> Bool {
        hasSaveFailure || SavedEditorContent(title: title, body: body) != baseline
    }

    @discardableResult
    func save(title: String?, body: String, force: Bool = false) -> EditorSaveOutcome {
        guard !isDiscarded else { return .discarded }
        let candidate = SavedEditorContent(title: title, body: body)
        guard force || hasSaveFailure || candidate != baseline else { return .unchanged }
        pendingDiscard = false
        generation += 1
        let attempt = generation
        note.title = title
        note.body = body
        do {
            try write(note)
            guard generation == attempt else { return .superseded }
            // Capture before writing: a callback may have made newer edits during the write.
            baseline = candidate
            if !Note.isEmptyDraft(title: title, body: body) { lastSavedWords = candidate }
            hasSaveFailure = false
            resolveDraft()
            return .saved
        } catch {
            guard generation == attempt else { return .superseded }
            hasSaveFailure = true
            keepDraft(title: title, body: body)
            return .failed
        }
    }

    /// Keep the words that did not save where a terminated process cannot take them. Replaced on every
    /// further failure, so it always holds the latest text this session tried to save. If even this
    /// write fails, the words survive only in memory — which is all that was true before AT-006.
    private func keepDraft(title: String?, body: String) {
        guard !Note.isEmptyDraft(title: title, body: body) else { resolveDraft(); return }
        let draft = FailedSaveDraft(id: draftID, noteID: note.id, title: title, body: body,
                                    projectID: note.projectID, failedAt: now())
        do { try drafts.keep(draft); hasDraft = true } catch {}
    }

    /// The words are on disk in the note itself now, or were deliberately emptied: nothing to recover.
    private func resolveDraft() {
        guard hasDraft else { return }
        drafts.remove(draftID)
        hasDraft = false
    }

    @discardableResult
    func discardIfEmpty() -> EditorSaveOutcome {
        guard !isDiscarded else { return .discarded }
        guard note.isEmptyDraft else { return .unchanged }
        generation += 1
        let attempt = generation
        pendingDiscard = true
        // The user emptied the note. Earlier words that failed to save are not something to bring back.
        resolveDraft()
        // A note that once held words is not an abandoned draft: emptying it and leaving is deleting
        // it, and a deleted note stays recoverable in Recently Deleted for 30 days (`RULES.md` §1,
        // LA-015). It goes there holding the last words it had, so restoring it restores them.
        if let words = lastSavedWords { return moveToRecentlyDeleted(keeping: words, attempt: attempt) }
        do {
            try removeEmpty(note)
            guard generation == attempt else { return .superseded }
            isDiscarded = true
            hasSaveFailure = false
            pendingDiscard = false
            return .discarded
        } catch {
            guard generation == attempt else { return .superseded }
            hasSaveFailure = true
            return .failed
        }
    }

    private func moveToRecentlyDeleted(keeping words: SavedEditorContent, attempt: Int) -> EditorSaveOutcome {
        let emptied = (title: note.title, body: note.body)
        note.title = words.title
        note.body = words.body
        note.deletedAt = now()
        do {
            try write(note)
            guard generation == attempt else { return .superseded }
            isDiscarded = true
            hasSaveFailure = false
            pendingDiscard = false
            return .discarded
        } catch {
            // Not deleted: the note stays exactly as the writer left it, and Retry tries again.
            note.deletedAt = nil
            note.title = emptied.title
            note.body = emptied.body
            guard generation == attempt else { return .superseded }
            hasSaveFailure = true
            return .failed
        }
    }

    @discardableResult
    func retry() -> EditorSaveOutcome {
        if pendingDiscard, note.isEmptyDraft { return discardIfEmpty() }
        // The latest model is the pending payload, not evidence of durability. Never replay an old
        // failed payload over words added since that attempt.
        return save(title: note.title, body: note.body, force: true)
    }
}

/// App-owned sessions survive leaving an editor or closing one Mac window. Only failed/pending
/// sessions remain after their last editor leaves. A failed session also keeps its words on disk
/// (`FailedSaveDraft`, AT-006); no model or sync policy is added.
@MainActor @Observable
final class EditorSaveRegistry {
    private struct Entry {
        let session: EditorSaveSession
        var editors: Int
        var releaseHold: (() -> Void)?
        var flushEditor: (() -> EditorSaveOutcome)?
        var insertTranscript: ((String, Int) -> EditorSaveOutcome)?
    }
    private var entries: [UUID: Entry] = [:]
    private let makeSession: (Note, ModelContext) -> EditorSaveSession

    init(makeSession: @escaping (Note, ModelContext) -> EditorSaveSession = {
        #if DEBUG
        // UI verification only: never a release build, and never a real library — an in-memory one, or
        // (iPhone has no in-memory launch) one `-resetStore` has just emptied for the test.
        let args = ProcessInfo.processInfo.arguments
        var isTestLibrary = $1.container.configurations.allSatisfy({ $0.isStoredInMemoryOnly })
            || args.contains("-resetStore")
        #if os(macOS)
        if MacTestStore.url != nil { isTestLibrary = true }
        #endif
        if args.contains("-failNextEditorSaveForTests") || args.contains("-failEditorSavesForTests"),
           isTestLibrary {
            let store = SwiftDataNoteStore(context: $1)
            var failNext = true
            let failAlways = ProcessInfo.processInfo.arguments.contains("-failEditorSavesForTests")
            return EditorSaveSession(note: $0, write: { note in
                if failNext || failAlways { failNext = false; throw CocoaError(.fileWriteUnknown) }
                try store.save(note)
            }, removeEmpty: { try store.discardIfEmpty($0) }, drafts: FileFailedSaveDrafts.forContext($1))
        }
        #endif
        return EditorSaveSession(note: $0, context: $1)
    }) { self.makeSession = makeSession }

    func acquire(_ note: Note, context: ModelContext, existing: EditorSaveSession? = nil) -> EditorSaveSession {
        if var entry = entries[note.id] {
            entry.editors += 1
            // The reopened editor now owns the sync hold and will release it on a durable exit.
            entry.releaseHold = nil
            entries[note.id] = entry
            return entry.session
        }
        let session = existing ?? makeSession(note, context)
        entries[note.id] = Entry(session: session, editors: 1)
        return session
    }

    func release(_ id: UUID, releaseHold: @escaping () -> Void) {
        guard var entry = entries[id] else { releaseHold(); return }
        entry.editors = max(0, entry.editors - 1)
        if entry.editors > 0 { entries[id] = entry; return }
        entry.flushEditor = nil
        entry.insertTranscript = nil
        if entry.session.hasUnsavedChanges {
            entry.releaseHold = releaseHold
            entries[id] = entry
        } else {
            entries[id] = nil
            releaseHold()
        }
    }

    func registerFlush(for id: UUID, _ flush: @escaping () -> EditorSaveOutcome) {
        guard var entry = entries[id] else { return }
        entry.flushEditor = flush
        entries[id] = entry
    }

    func registerTranscriptInsertion(for id: UUID, _ insert: @escaping (String, Int) -> EditorSaveOutcome) {
        guard var entry = entries[id] else { return }
        entry.insertTranscript = insert
        entries[id] = entry
    }

    func insertTranscript(_ text: String, atUTF16 offset: Int, into id: UUID) -> EditorSaveOutcome? {
        entries[id]?.insertTranscript?(text, offset)
    }

    /// A delivery is not a new editor lease: preserve any existing sync hold and current owner.
    func sessionForDelivery(_ note: Note, context: ModelContext) -> EditorSaveSession {
        if let entry = entries[note.id] { return entry.session }
        let session = makeSession(note, context)
        entries[note.id] = Entry(session: session, editors: 0)
        return session
    }

    func finishDelivery(_ id: UUID) {
        guard let entry = entries[id], entry.editors == 0, !entry.session.hasUnsavedChanges else { return }
        entries[id] = nil
        entry.releaseHold?()
    }

    func hasActiveEditor(_ id: UUID) -> Bool { (entries[id]?.editors ?? 0) > 0 }

    /// Deleting from another screen/window must first commit the actual editor buffer, including
    /// table cells and the Mac title. A failed flush blocks the destructive operation.
    func flushBeforeMutation(_ id: UUID) -> EditorSaveOutcome {
        guard let entry = entries[id] else { return .unchanged }
        if let flush = entry.flushEditor { return flush() }
        return entry.session.hasUnsavedChanges ? entry.session.retry() : .unchanged
    }

    /// The app is quitting (A3, LA-004): commit every open editor's live buffer — its pending debounce
    /// and an open table cell included — and give every detached failed session one more attempt.
    /// Whatever still fails has already left its words in a recovery draft (`FailedSaveDraft`), so
    /// quitting never needs to be held up for it. Returns how many sessions still could not save.
    @discardableResult
    func flushAllForTermination() -> Int {
        var stillFailing = 0
        for id in Array(entries.keys) {
            guard let entry = entries[id] else { continue }
            let outcome: EditorSaveOutcome
            if let flush = entry.flushEditor { outcome = flush() }
            else if entry.session.hasUnsavedChanges { outcome = entry.session.retry() }
            else { continue }
            if !outcome.succeeded && outcome != .superseded { stillFailing += 1 }
        }
        return stillFailing
    }

    var hasSessions: Bool { !entries.isEmpty }

    var hasDetachedFailures: Bool {
        entries.values.contains { $0.editors == 0 && $0.session.hasUnsavedChanges }
    }

    func retryDetached() {
        for id in Array(entries.keys) {
            guard let entry = entries[id], entry.editors == 0 else { continue }
            entry.session.retry()
            guard !entry.session.hasUnsavedChanges else { continue }
            entries[id] = nil
            entry.releaseHold?()
        }
    }
}
