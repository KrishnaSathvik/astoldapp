import Foundation
import SwiftData

/// Where an in-note transcript lands, decided **when recording starts** (`docs/04-voice-transcription.md`
/// §8): the caret if the body was being edited, otherwise the end of the note.
///
/// A UTF-16 offset into the body's source text, the same coordinate `VoiceStructureParser` and the
/// iPhone editor use.
struct MacVoiceAnchor: Equatable {
    let noteID: UUID
    let offset: Int

    /// - Parameters:
    ///   - caret: the body's caret when the microphone was clicked, or `nil` when the body was not
    ///     being edited (reading, or focus in the title) — which means *append*.
    ///   - body: the body source as it stood at that moment.
    static func capture(noteID: UUID, caret: Int?, body: String) -> MacVoiceAnchor {
        let length = (body as NSString).length
        guard let caret else { return MacVoiceAnchor(noteID: noteID, offset: length) }
        return MacVoiceAnchor(noteID: noteID, offset: min(max(caret, 0), length))
    }
}

/// The live body editors, by note — so a transcript is delivered to whichever editor is showing its
/// note *when it arrives*, not to the one that was showing it when recording began.
///
/// That distinction is the M3.5 note-switch lesson applied to voice. A capture outlives its editor:
/// switching notes mid-recording finishes and transcribes (`RULES.md` §2), and the user may come back to
/// the note before the transcript does. Holding on to the original editor would write into a view that
/// no longer exists while the reopened one, unaware, saved over the result. Looking the editor up at
/// delivery time means there is never more than one writer for a note's body.
@MainActor
final class MacEditorRegistry {
    static let shared = MacEditorRegistry()

    private struct WeakActions { weak var actions: MacBodyEditorActions? }
    private var editors: [UUID: WeakActions] = [:]

    func register(_ actions: MacBodyEditorActions, for noteID: UUID) {
        editors[noteID] = WeakActions(actions: actions)
    }

    /// Only the editor that registered may unregister — a torn-down view must not remove the
    /// registration of the fresh one that replaced it.
    func unregister(_ actions: MacBodyEditorActions, for noteID: UUID) {
        if editors[noteID]?.actions === actions { editors[noteID] = nil }
    }

    func editor(for noteID: UUID) -> MacBodyEditorActions? {
        editors[noteID]?.actions
    }
}

/// Puts a transcript into its note. The one place an in-note capture's words become note text.
@MainActor
enum MacVoiceDelivery {

    /// Insert `transcript` at `anchor`, preserving the words verbatim and applying only the shipped,
    /// conservative structure commands (`VoiceStructureParser`, `RULES.md` §2).
    ///
    /// - When an editor is showing the note, the insertion goes through **its** text view as one
    ///   ordinary undoable edit (`docs/10-voice-v2.md` §15), and the editor's own autosave persists it.
    /// - When none is — the user switched notes while it was transcribing — it is applied to the stored
    ///   note directly and saved at once.
    ///
    /// Either way nothing outside the inserted text changes, and the result is saved.
    @discardableResult
    static func deliver(_ transcript: String,
                        at anchor: MacVoiceAnchor,
                        note: Note,
                        context: ModelContext,
                        registry: MacEditorRegistry = .shared) -> Bool {
        guard note.id == anchor.noteID, note.deletedAt == nil else { return false }
        if let editor = registry.editor(for: anchor.noteID),
           editor.insertTranscript(transcript, atUTF16: anchor.offset) {
            return true
        }
        let (body, _) = VoiceStructureParser.apply(transcript, into: note.body, atUTF16: anchor.offset)
        guard body != note.body else { return false }
        note.body = body
        try? SwiftDataNoteStore(context: context).save(note)
        return true
    }

    /// ``deliver(_:at:note:context:registry:)``, except the words are never lost: if the note was deleted
    /// while this was transcribing, the transcript becomes a note of its own, where the deleted one was
    /// filed (`RULES.md` §2 — spoken words are not discarded).
    @discardableResult
    static func deliverKeepingWords(_ transcript: String,
                                    at anchor: MacVoiceAnchor,
                                    note: Note,
                                    context: ModelContext,
                                    registry: MacEditorRegistry = .shared) -> Note? {
        if deliver(transcript, at: anchor, note: note, context: context, registry: registry) { return note }
        guard note.deletedAt != nil else { return nil }
        return createQuickVoiceNote(from: transcript, projectID: note.projectID, context: context)
    }

    /// The note a Quick Voice capture earned, filed where the user was when they clicked the
    /// microphone — or nothing at all when the transcript has no visible text (`QuickVoiceNote`).
    @discardableResult
    static func createQuickVoiceNote(from transcript: String,
                                     projectID: UUID?,
                                     context: ModelContext) -> Note? {
        guard let note = QuickVoiceNote.make(from: transcript) else { return nil }
        note.projectID = projectID
        context.insert(note)
        try? SwiftDataNoteStore(context: context).save(note)
        return note
    }
}
