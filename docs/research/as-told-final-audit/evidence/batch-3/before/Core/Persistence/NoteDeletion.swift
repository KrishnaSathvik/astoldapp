import SwiftUI
import SwiftData

/// Acknowledged soft-deletion and its short Undo window. Failed mutations restore their previous
/// visible deletion state; no context-wide rollback can discard another editor's pending words.
@Observable @MainActor
final class NoteDeletion {
    enum Change { case delete, restore }
    private enum Pending {
        case delete([Note], ([Note]) -> [Note]?)
        case restore([Note])
    }

    private(set) var pendingNotes: [Note] = []
    var pending: Note? { pendingNotes.first }
    private var failed: Pending?
    var hasFailure: Bool { failed != nil }
    var failureMessage: String {
        switch failed {
        case .restore: "The restore couldn’t be saved. Try again."
        default: "The deletion couldn’t be saved. Try again."
        }
    }

    private let window: Duration
    private let persist: (Note, ModelContext, Change) throws -> Void
    private var dismissal: Task<Void, Never>?

    init(window: Duration = .seconds(4),
         persist: @escaping (Note, ModelContext, Change) throws -> Void = { note, context, change in
             let store = SwiftDataNoteStore(context: context)
             switch change {
             case .delete: try store.delete(note)
             case .restore: try store.undoDelete(note)
             }
         }) {
        self.window = window
        self.persist = persist
    }

    @discardableResult
    func delete(_ note: Note, in context: ModelContext,
                prepare: @escaping ([Note]) -> [Note]? = { $0 }) -> Bool {
        delete([note], in: context, prepare: prepare).contains(note.id)
    }

    /// Preparation commits live editor buffers first. Nil blocks deletion and preserves a retry;
    /// an empty array means preparation already handled empty drafts without offering Undo.
    @discardableResult
    func delete(_ notes: [Note], in context: ModelContext,
                prepare: @escaping ([Note]) -> [Note]? = { $0 }) -> [UUID] {
        guard !notes.isEmpty else { return [] }
        guard let prepared = prepare(notes) else {
            failed = .delete(notes, prepare)
            return []
        }
        var saved: [Note] = []
        var unsaved: [Note] = []
        for note in prepared {
            let previous = note.deletedAt
            do {
                try persist(note, context, .delete)
                saved.append(note)
            } catch {
                note.deletedAt = previous
                unsaved.append(note)
            }
        }
        failed = unsaved.isEmpty ? nil : .delete(unsaved, prepare)
        if !saved.isEmpty {
            pendingNotes = saved
            dismissal?.cancel()
            dismissal = Task { [weak self, window] in
                try? await Task.sleep(for: window)
                guard !Task.isCancelled else { return }
                self?.pendingNotes = []
            }
        }
        return saved.map(\.id)
    }

    @discardableResult
    func undo(in context: ModelContext) -> Bool {
        dismissal?.cancel()
        dismissal = nil
        return restore(pendingNotes, in: context)
    }

    @discardableResult
    func restore(_ note: Note, in context: ModelContext) -> Bool {
        restore([note], in: context)
    }

    private func restore(_ notes: [Note], in context: ModelContext) -> Bool {
        var unsaved: [Note] = []
        var restored: Set<UUID> = []
        for note in notes {
            let previous = note.deletedAt
            do {
                try persist(note, context, .restore)
                restored.insert(note.id)
            } catch {
                note.deletedAt = previous
                unsaved.append(note)
            }
        }
        pendingNotes.removeAll { restored.contains($0.id) }
        failed = unsaved.isEmpty ? nil : .restore(unsaved)
        return unsaved.isEmpty
    }

    func retry(in context: ModelContext) {
        switch failed {
        case .delete(let notes, let prepare): delete(notes, in: context, prepare: prepare)
        case .restore(let notes): _ = restore(notes, in: context)
        case nil: break
        }
    }
}
