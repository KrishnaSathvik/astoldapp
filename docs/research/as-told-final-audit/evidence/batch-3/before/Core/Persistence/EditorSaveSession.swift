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

    init(note: Note, write: @escaping (Note) throws -> Void,
         removeEmpty: @escaping (Note) throws -> Void) {
        self.note = note
        initialTitle = note.title
        // A newly inserted or already-mutated model is not evidence of a durable initial value.
        // Check this note, not context.hasChanges: unrelated drafts must not stamp a read note.
        baseline = note.modelContext != nil && !note.hasChanges ? SavedEditorContent(note) : nil
        self.write = write
        self.removeEmpty = removeEmpty
    }

    convenience init(note: Note, context: ModelContext) {
        let store = SwiftDataNoteStore(context: context)
        self.init(note: note, write: store.save, removeEmpty: store.discardIfEmpty)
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
            hasSaveFailure = false
            return .saved
        } catch {
            guard generation == attempt else { return .superseded }
            hasSaveFailure = true
            return .failed
        }
    }

    @discardableResult
    func discardIfEmpty() -> EditorSaveOutcome {
        guard !isDiscarded else { return .discarded }
        guard note.isEmptyDraft else { return .unchanged }
        generation += 1
        let attempt = generation
        pendingDiscard = true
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

    @discardableResult
    func retry() -> EditorSaveOutcome {
        if pendingDiscard, note.isEmptyDraft { return discardIfEmpty() }
        // The latest model is the pending payload, not evidence of durability. Never replay an old
        // failed payload over words added since that attempt.
        return save(title: note.title, body: note.body, force: true)
    }
}

/// App-owned sessions survive leaving an editor or closing one Mac window. Only failed/pending
/// sessions remain after their last editor leaves. No recovery file, model or sync policy is added.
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
        // UI verification only: never enabled for a disk-backed library or a release build.
        if ProcessInfo.processInfo.arguments.contains("-failNextEditorSaveForTests"),
           $1.container.configurations.allSatisfy({ $0.isStoredInMemoryOnly }) {
            let store = SwiftDataNoteStore(context: $1)
            var failNext = true
            return EditorSaveSession(note: $0, write: { note in
                if failNext { failNext = false; throw CocoaError(.fileWriteUnknown) }
                try store.save(note)
            }, removeEmpty: { try store.discardIfEmpty($0) })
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
