import Foundation
import SwiftData

/// One capture's in-memory insertion identity, not another save-state system. Durability belongs
/// exclusively to EditorSaveSession. A repeated callback never inserts or creates a note twice.
@MainActor
final class TranscriptDelivery {
    private(set) var note: Note?
    private(set) var session: EditorSaveSession?
    private var received: String?
    private var cancelled = false

    var transcriptionCompleted: Bool { received != nil }
    var inserted: Bool { note != nil }
    var persisted: Bool {
        guard let session else { return false }
        return session.baseline != nil && !session.hasUnsavedChanges && !session.isDiscarded
    }

    /// Cancelling an undelivered attempt rejects late callbacks. Already inserted words remain
    /// ordinary editable content; cancellation must not erase them or their pending save.
    func cancel() { if !inserted { cancelled = true } }

    @discardableResult
    func deliver(_ text: String, to destination: Note? = nil, atUTF16 offset: Int = 0,
                 projectID: UUID? = nil, context: ModelContext, saves: EditorSaveRegistry) -> EditorSaveOutcome {
        guard !cancelled else { return .superseded }
        if let received {
            guard received.utf8.elementsEqual(text.utf8) else { return .superseded }
            return persisted ? .unchanged : (inserted ? .failed : .unchanged)
        }
        received = text
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .unchanged }
        let target: Note
        let createsNote: Bool
        if let destination, destination.modelContext != nil, destination.deletedAt == nil,
           !context.deletedModelsArray.contains(where: { $0.persistentModelID == destination.persistentModelID }) {
            target = destination
            createsNote = false
        } else {
            guard let fresh = QuickVoiceNote.make(from: text) else { return .unchanged }
            fresh.projectID = projectID
            context.insert(fresh)
            target = fresh
            createsNote = true
        }
        note = target
        let session = saves.sessionForDelivery(target, context: context)
        self.session = session
        let outcome: EditorSaveOutcome
        if !createsNote, let active = saves.insertTranscript(text, atUTF16: offset, into: target.id) {
            outcome = active
        } else {
            let body = createsNote ? target.body
                : VoiceStructureParser.apply(text, into: target.body, atUTF16: offset).0
            outcome = session.save(title: target.title, body: body)
        }
        saves.finishDelivery(target.id)
        return outcome
    }

    /// Retry the destination's latest editor buffer, never the captured transcript or an old body.
    /// The app's ordinary Retry banner uses the same registry and acknowledged session.
    @discardableResult
    func retry(using saves: EditorSaveRegistry) -> EditorSaveOutcome {
        guard let note, note.modelContext != nil, note.deletedAt == nil,
              let session, !session.isDiscarded else { return .superseded }
        let outcome = saves.flushBeforeMutation(note.id)
        saves.finishDelivery(note.id)
        return outcome
    }
}
