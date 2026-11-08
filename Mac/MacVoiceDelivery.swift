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

/// Compatibility entry points for Mac callers. A returned Note means inserted, not persisted;
/// callers that need acknowledgement inspect their delivery/session. Production editors route
/// through the app-owned save registry, whose insertion callback belongs to the current owner.
@MainActor
enum MacVoiceDelivery {
    @discardableResult
    static func deliver(_ transcript: String, at anchor: MacVoiceAnchor, note: Note,
                        context: ModelContext, registry: MacEditorRegistry = .shared,
                        saves: EditorSaveRegistry,
                        delivery: TranscriptDelivery) -> Bool {
        guard note.id == anchor.noteID, note.deletedAt == nil else { return false }
        return delivery.deliver(transcript, to: note, atUTF16: anchor.offset,
                                projectID: note.projectID, context: context, saves: saves).succeeded
    }

    @discardableResult
    static func deliverKeepingWords(_ transcript: String, at anchor: MacVoiceAnchor, note: Note,
                                    context: ModelContext, registry: MacEditorRegistry = .shared,
                                    saves: EditorSaveRegistry,
                                    delivery: TranscriptDelivery) -> Note? {
        guard note.id == anchor.noteID else { return nil }
        delivery.deliver(transcript, to: note, atUTF16: anchor.offset,
                         projectID: note.projectID, context: context, saves: saves)
        return delivery.note
    }

    @discardableResult
    static func createQuickVoiceNote(from transcript: String, projectID: UUID?, context: ModelContext,
                                    saves: EditorSaveRegistry,
                                    delivery: TranscriptDelivery) -> Note? {
        delivery.deliver(transcript, projectID: projectID, context: context, saves: saves)
        return delivery.note
    }
}
