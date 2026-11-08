import AppKit
import AVFoundation
import Foundation
import SwiftData
import Testing
@testable import AsToldMac

// M4.1 — Mac voice. The shared state machine's own behaviour (pause/resume, the cap, interruptions,
// retry, recovery, cleanup) is proven by the iPhone voice suites, which this target now compiles against
// the Mac build. These tests cover what is Mac-specific: where words land, which note they land in,
// Quick Voice notes and their project, the build gate, and the real macOS recorder.

/// A microphone that does what it is told. Simulated — never evidence about the real recorder.
@MainActor
private final class ScriptedRecorder: AudioRecording {
    var permission = true
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("\(AVAudioRecorderService.tempPrefix)\(UUID().uuidString)")
        .appendingPathExtension("m4a")
    var onCaptureEnded: ((RecordingStop) -> Void)?
    var isCapturing = false
    var level: Float { 0.4 }
    private(set) var pauses = 0
    private(set) var resumes = 0
    private(set) var cleaned: [URL] = []
    private(set) var cancelled = false

    func requestPermission() async -> Bool { permission }
    func start() throws -> URL { isCapturing = true; return url }
    func pause() { pauses += 1 }
    func resume() { resumes += 1 }
    func finish() async -> FinishedRecording? {
        isCapturing = false
        return FinishedRecording(url: url, assetSeconds: 2, bytes: 10)
    }
    func cancel() { cancelled = true; isCapturing = false }
    func cleanup(_ url: URL) { cleaned.append(url) }
    func interrupt() { onCaptureEnded?(.interrupted) }
}

private struct ScriptedService: TranscriptionService {
    var result: Result<TranscriptionResult, TranscriptionError>
    var sendsAudioOffDevice: Bool { false }
    func transcribe(audioURL: URL, requestID: UUID) async throws -> TranscriptionResult {
        try result.get()
    }
}

@MainActor
private func capture(_ recorder: ScriptedRecorder,
                     text: String = "spoken words",
                     failure: TranscriptionError? = nil,
                     origin: RetainedVoiceRecording.Origin = .note,
                     onTranscript: @escaping (String) -> Void) -> VoiceCaptureModel {
    let result: Result<TranscriptionResult, TranscriptionError> = failure.map { .failure($0) }
        ?? .success(TranscriptionResult(text: text, detectedLanguages: ["en"]))
    return VoiceCaptureModel(recorder: recorder,
                             service: ScriptedService(result: result),
                             consent: AlwaysGrantedTranscriptionConsent(),
                             allowance: AlwaysAvailableVoiceAllowance(),
                             retention: NoRetainedRecordingStore(),
                             origin: origin,
                             onTranscript: onTranscript)
}

/// Waits until the capture has left the transient states, without sleeping past any of them.
@MainActor
private func settle(_ model: VoiceCaptureModel) async {
    for _ in 0..<400 {
        if model.phase != .finishing && model.phase != .transcribing { return }
        await Task.yield()
    }
}

@MainActor
private func makeContext() throws -> ModelContext {
    ModelContext(try NoteStoreContainer.make(inMemory: true))
}

@MainActor
private func fetch(_ id: UUID, in context: ModelContext) throws -> Note? {
    try context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })).first
}

// MARK: - Anchor

@Suite("Mac voice — insertion anchor")
struct MacVoiceAnchorTests {
    @Test func caretInBodyAnchorsAtCaret() {
        let id = UUID()
        #expect(MacVoiceAnchor.capture(noteID: id, caret: 5, body: "Hello world").offset == 5)
    }

    @Test func noCaretAppendsToEnd() {
        let body = "Seward లో two nights 🌊"
        let anchor = MacVoiceAnchor.capture(noteID: UUID(), caret: nil, body: body)
        // UTF-16 length, not Character count — the coordinate the parser and the text view share.
        #expect(anchor.offset == (body as NSString).length)
        #expect(anchor.offset != body.count)
    }

    @Test func caretIsClampedIntoTheBody() {
        #expect(MacVoiceAnchor.capture(noteID: UUID(), caret: 999, body: "abc").offset == 3)
        #expect(MacVoiceAnchor.capture(noteID: UUID(), caret: -4, body: "abc").offset == 0)
    }
}

// MARK: - Delivery

@Suite("Mac voice — delivery into a note")
@MainActor
struct MacVoiceDeliveryTests {
    @Test func insertsAtTheAnchorAndLeavesEverythingElseAlone() throws {
        let context = try makeContext()
        let note = Note(title: "Trip", body: "Day one. Day three.")
        context.insert(note)
        let anchor = MacVoiceAnchor(noteID: note.id, offset: ("Day one. " as NSString).length)

        #expect(MacVoiceDelivery.deliver("Day two.", at: anchor, note: note, context: context,
                                         registry: MacEditorRegistry(), saves: EditorSaveRegistry(), delivery: TranscriptDelivery()))
        #expect(note.body == "Day one. Day two. Day three.")
        #expect(note.title == "Trip")
        #expect(try fetch(note.id, in: context)?.body == "Day one. Day two. Day three.")
    }

    @Test func aTranscriptForANoteDeletedMeanwhileBecomesItsOwnNote() throws {
        let context = try makeContext()
        let project = UUID()
        let note = Note(title: "Trip", body: "Day one.", projectID: project)
        context.insert(note)
        let anchor = MacVoiceAnchor.capture(noteID: note.id, caret: nil, body: note.body)
        try SwiftDataNoteStore(context: context).delete(note)   // deleted from the sidebar mid-transcription

        let kept = try #require(MacVoiceDelivery.deliverKeepingWords("Spoken while it was deleted.", at: anchor,
                                                                       note: note, context: context,
                                                                       registry: MacEditorRegistry(), saves: EditorSaveRegistry(), delivery: TranscriptDelivery()))
        #expect(kept.id != note.id)
        #expect(kept.body == "Spoken while it was deleted.")
        #expect(kept.projectID == project)
        #expect(kept.deletedAt == nil)
        #expect(note.body == "Day one.", "the deleted note is not written into")
    }

    @Test func aLiveNoteStillGetsItsTranscriptInPlace() throws {
        let context = try makeContext()
        let note = Note(title: nil, body: "First.")
        context.insert(note)
        let anchor = MacVoiceAnchor.capture(noteID: note.id, caret: nil, body: note.body)
        let kept = MacVoiceDelivery.deliverKeepingWords("Second.", at: anchor, note: note, context: context,
                                                        registry: MacEditorRegistry(), saves: EditorSaveRegistry(), delivery: TranscriptDelivery())
        #expect(kept?.id == note.id)
        #expect(note.body == "First. Second.")
    }

    @Test func appendsWhenThereWasNoCaret() throws {
        let context = try makeContext()
        let note = Note(title: nil, body: "First thought.")
        context.insert(note)
        let anchor = MacVoiceAnchor.capture(noteID: note.id, caret: nil, body: note.body)

        MacVoiceDelivery.deliver("Second thought.", at: anchor, note: note, context: context,
                                 registry: MacEditorRegistry(), saves: EditorSaveRegistry(), delivery: TranscriptDelivery())
        #expect(note.body == "First thought. Second thought.")
    }

    @Test func preservesTheWordsVerbatimIncludingCodeSwitching() throws {
        let context = try makeContext()
        let note = Note(title: nil, body: "")
        context.insert(note)
        let spoken = "I was thinking maybe మనం Anchorage లో stay చేయుండా two nights Seward లో"

        MacVoiceDelivery.deliver(spoken, at: MacVoiceAnchor(noteID: note.id, offset: 0),
                                 note: note, context: context, registry: MacEditorRegistry(), saves: EditorSaveRegistry(), delivery: TranscriptDelivery())
        #expect(note.body == spoken)
    }

    @Test func appliesTheShippedStructureCommands() throws {
        let context = try makeContext()
        let note = Note(title: nil, body: "")
        context.insert(note)

        let spoken = "Heading. Why winter feels different. New paragraph. I visited in January."
        MacVoiceDelivery.deliver(spoken, at: MacVoiceAnchor(noteID: note.id, offset: 0),
                                 note: note, context: context, registry: MacEditorRegistry(), saves: EditorSaveRegistry(), delivery: TranscriptDelivery())
        // Same parser as iPhone: clearly spoken commands become structure; the words are untouched.
        #expect(note.body == VoiceStructureParser.apply(spoken, into: "", atUTF16: 0).text)
        #expect(note.body.contains("Why winter feels different"))
        #expect(note.body.contains("I visited in January."))
        #expect(!note.body.contains("New paragraph"))
    }

    @Test func aCommandWordInsideASentenceStaysAWord() throws {
        let context = try makeContext()
        let note = Note(title: nil, body: "")
        context.insert(note)
        MacVoiceDelivery.deliver("I want a new paragraph here.", at: MacVoiceAnchor(noteID: note.id, offset: 0),
                                 note: note, context: context, registry: MacEditorRegistry(), saves: EditorSaveRegistry(), delivery: TranscriptDelivery())
        #expect(note.body == "I want a new paragraph here.")
    }

    @Test func refusesADeletedNoteOrTheWrongNote() throws {
        let context = try makeContext()
        let note = Note(title: nil, body: "kept")
        context.insert(note)

        let elsewhere = MacVoiceAnchor(noteID: UUID(), offset: 0)
        #expect(!MacVoiceDelivery.deliver("x", at: elsewhere, note: note, context: context,
                                          registry: MacEditorRegistry(), saves: EditorSaveRegistry(), delivery: TranscriptDelivery()))
        note.deletedAt = .now
        let here = MacVoiceAnchor(noteID: note.id, offset: 0)
        #expect(!MacVoiceDelivery.deliver("x", at: here, note: note, context: context,
                                          registry: MacEditorRegistry(), saves: EditorSaveRegistry(), delivery: TranscriptDelivery()))
        #expect(note.body == "kept")
    }

    @Test func anEditorWithNoTextViewFallsBackToTheStoredNote() throws {
        // A registered editor whose view has gone (the M3.5 note-switch shape) must not swallow the
        // transcript: delivery falls through to the stored note.
        let context = try makeContext()
        let note = Note(title: nil, body: "Start.")
        context.insert(note)
        let registry = MacEditorRegistry()
        let detached = MacBodyEditorActions()
        registry.register(detached, for: note.id)

        MacVoiceDelivery.deliver("End.", at: MacVoiceAnchor(noteID: note.id, offset: 6),
                                 note: note, context: context, registry: registry, saves: EditorSaveRegistry(), delivery: TranscriptDelivery())
        #expect(note.body == "Start. End.")
    }
}

// MARK: - Registry

@Suite("Mac voice — editor registry")
@MainActor
struct MacEditorRegistryTests {
    @Test func aTornDownEditorCannotUnregisterItsReplacement() {
        let registry = MacEditorRegistry()
        let id = UUID()
        let old = MacBodyEditorActions()
        let fresh = MacBodyEditorActions()
        registry.register(old, for: id)
        registry.register(fresh, for: id)      // the note reopened before the old view finished leaving
        registry.unregister(old, for: id)      // the old view's teardown
        #expect(registry.editor(for: id) === fresh)
    }

    @Test func registrationsAreWeak() {
        let registry = MacEditorRegistry()
        let id = UUID()
        do {
            let actions = MacBodyEditorActions()
            registry.register(actions, for: id)
            #expect(registry.editor(for: id) != nil)
        }
        #expect(registry.editor(for: id) == nil)
    }
}

// MARK: - End to end through the shared state machine

@Suite("Mac voice — capture to note")
@MainActor
struct MacVoiceFlowTests {
    @Test func inNoteCaptureLandsAtTheCaretCapturedAtStart() async throws {
        let context = try makeContext()
        let note = Note(title: nil, body: "Before. After.")
        context.insert(note)
        let anchor = MacVoiceAnchor.capture(noteID: note.id, caret: 8, body: note.body)
        let recorder = ScriptedRecorder()
        let model = capture(recorder, text: "Middle.") {
            MacVoiceDelivery.deliver($0, at: anchor, note: note, context: context,
                                     registry: MacEditorRegistry(), saves: EditorSaveRegistry(), delivery: TranscriptDelivery())
        }

        await model.begin()
        #expect(model.phase == .recording)
        model.pause()
        #expect(model.phase == .paused)
        model.resume()
        model.done()
        await settle(model)

        #expect(model.phase == .idle)
        #expect(note.body == "Before. Middle. After.")
        #expect(recorder.cleaned == [recorder.url])        // temp audio deleted on success
    }

    @Test func switchingNotesMidRecordingStillDeliversToTheOriginalNote() async throws {
        // The data-loss shape M3.5 fixed for typing, now for voice: leaving a note while it records
        // must finish and transcribe into *that* note, never the one opened next.
        let context = try makeContext()
        let original = Note(title: "A", body: "Original.")
        let next = Note(title: "B", body: "Next.")
        context.insert(original)
        context.insert(next)
        let anchor = MacVoiceAnchor.capture(noteID: original.id, caret: nil, body: original.body)
        let model = capture(ScriptedRecorder(), text: "Spoken.") {
            MacVoiceDelivery.deliver($0, at: anchor, note: original, context: context,
                                     registry: MacEditorRegistry(), saves: EditorSaveRegistry(), delivery: TranscriptDelivery())
        }

        await model.begin()
        model.finishOnLeave()                 // the editor's teardown on note switch
        await settle(model)

        #expect(original.body == "Original. Spoken.")
        #expect(next.body == "Next.")
    }

    @Test func anInterruptionFinishesAndKeepsTheWords() async throws {
        let context = try makeContext()
        let note = Note(title: nil, body: "")
        context.insert(note)
        let recorder = ScriptedRecorder()
        let model = capture(recorder, text: "Before the lid closed.") {
            MacVoiceDelivery.deliver($0, at: MacVoiceAnchor(noteID: note.id, offset: 0),
                                     note: note, context: context, registry: MacEditorRegistry(), saves: EditorSaveRegistry(), delivery: TranscriptDelivery())
        }

        await model.begin()
        recorder.interrupt()                  // sleep / input lost on Mac → `.interrupted`
        await settle(model)
        #expect(note.body == "Before the lid closed.")
    }

    @Test func cancelLeavesTheNoteUntouchedAndDeletesTheAudio() async throws {
        let context = try makeContext()
        let note = Note(title: nil, body: "Unchanged.")
        context.insert(note)
        let recorder = ScriptedRecorder()
        let model = capture(recorder) {
            MacVoiceDelivery.deliver($0, at: MacVoiceAnchor(noteID: note.id, offset: 0),
                                     note: note, context: context, registry: MacEditorRegistry(), saves: EditorSaveRegistry(), delivery: TranscriptDelivery())
        }

        await model.begin()
        model.cancel()
        #expect(recorder.cancelled)
        #expect(model.phase == .idle)
        #expect(note.body == "Unchanged.")
    }

    @Test func aRetryableFailureKeepsTheRecordingAndRetryDelivers() async throws {
        let context = try makeContext()
        let note = Note(title: nil, body: "")
        context.insert(note)
        let recorder = ScriptedRecorder()
        let model = capture(recorder, failure: .offline) { _ in }

        await model.begin()
        model.done()
        await settle(model)
        #expect(model.phase == .failed(.offline))
        #expect(model.retainedRecording?.url == recorder.url)
        #expect(recorder.cleaned.isEmpty)                  // the words are still on disk
        #expect(VoiceErrorCopy.retainedNotice == "Your recording is still on this Mac.")
    }

    @Test func permissionDeniedNeverRecords() async throws {
        let recorder = ScriptedRecorder()
        recorder.permission = false
        let model = capture(recorder) { _ in Issue.record("no transcript without a microphone") }
        await model.begin()
        #expect(model.phase == .permissionDenied)
        #expect(!recorder.isCapturing)
    }
}

// MARK: - Quick Voice

@Suite("Mac voice — Quick Voice notes")
@MainActor
struct MacQuickVoiceNoteTests {
    @Test func createsAnOrdinaryNoteInTheCapturedProject() throws {
        let context = try makeContext()
        let project = UUID()
        let note = try #require(MacVoiceDelivery.createQuickVoiceNote(from: "A thought.",
                                                                        projectID: project,
                                                                        context: context, saves: EditorSaveRegistry(), delivery: TranscriptDelivery()))
        let stored = try #require(try fetch(note.id, in: context))
        #expect(stored.body == "A thought.")
        #expect(stored.title == nil)                       // no invented title (§7)
        #expect(stored.projectID == project)
    }

    @Test func standaloneWhenNoProjectWasActive() throws {
        let context = try makeContext()
        let note = MacVoiceDelivery.createQuickVoiceNote(from: "Loose.", projectID: nil, context: context, saves: EditorSaveRegistry(), delivery: TranscriptDelivery())
        #expect(note?.projectID == nil)
    }

    @Test func anEmptyTranscriptCreatesNothing() throws {
        let context = try makeContext()
        #expect(MacVoiceDelivery.createQuickVoiceNote(from: "   \n", projectID: nil, context: context, saves: EditorSaveRegistry(), delivery: TranscriptDelivery()) == nil)
        #expect(try context.fetch(FetchDescriptor<Note>()).isEmpty)
    }

    @Test func theProjectIsTheOneCapturedAtTheClickNotAtDelivery() async throws {
        // The sheet carries the project from the click; the sidebar changing during transcription
        // cannot move the note (docs/10-voice-v2.md §3).
        let context = try makeContext()
        let atClick = UUID()
        var sidebarProject: UUID? = atClick
        let captured = sidebarProject
        var created: Note?
        let model = capture(ScriptedRecorder(), text: "Filed.", origin: .quickVoice) {
            created = MacVoiceDelivery.createQuickVoiceNote(from: $0, projectID: captured, context: context, saves: EditorSaveRegistry(), delivery: TranscriptDelivery())
        }
        await model.begin()
        sidebarProject = UUID()
        model.done()
        await settle(model)
        #expect(created?.projectID == atClick)
        #expect(sidebarProject != atClick)
    }
}

// MARK: - Build gate and recorder

@Suite("Mac voice — configuration")
@MainActor
struct MacVoiceConfigurationTests {
    @Test func debugBuildsOfferVoiceAgainstTheOnDeviceFake() {
        #if DEBUG
        #expect(MacTranscriptionConfig.isVoiceAvailable)
        // Hosted tests share the real app's defaults, so the owner's local relay (`npm run local:mac`)
        // may be configured. Either way the service must match it: fake without one, relay with one.
        let sendsOff = MacTranscriptionConfig.makeService().sendsAudioOffDevice
        #expect(sendsOff == (MacTranscriptionConfig.debugRelayURL != nil))
        #endif
    }

    @Test func onlyAnHTTPSRelayInInfoPlistEnablesANonDebugBuild() {
        #expect(MacTranscriptionConfig.relayURL(fromInfoValue: "https://as-told-relay-staging.fly.dev")?.host()
                == "as-told-relay-staging.fly.dev")
        // Release ships the key empty; an unexpanded build setting or plain HTTP must not count.
        #expect(MacTranscriptionConfig.relayURL(fromInfoValue: "") == nil)
        #expect(MacTranscriptionConfig.relayURL(fromInfoValue: nil) == nil)
        #expect(MacTranscriptionConfig.relayURL(fromInfoValue: "$(MAC_VOICE_RELAY_URL)") == nil)
        #expect(MacTranscriptionConfig.relayURL(fromInfoValue: "http://127.0.0.1:8787") == nil)
        #expect(MacTranscriptionConfig.relayURL(fromInfoValue: 42) == nil)
    }

    @Test func theDebugTestHostCarriesNoBakedInRelay() {
        // Only the Beta configuration sets MacVoiceRelayURL; Debug and Release leave it empty.
        #expect(MacTranscriptionConfig.configuredRelayURL == nil)
    }

    @Test func theUnavailableServiceRefusesAndNeverSkipsTheDisclosure() async {
        let service = UnavailableTranscriptionService()
        #expect(service.sendsAudioOffDevice)
        await #expect(throws: TranscriptionError.serviceUnavailable) {
            _ = try await service.transcribe(audioURL: URL(fileURLWithPath: "/dev/null"), requestID: UUID())
        }
    }
}

@Suite("Mac voice — real recorder")
@MainActor
struct MacRecorderTests {
    @Test func abandonedRecordingsAreSweptButTheRetainedOneIsSpared() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sweep-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let abandoned = dir.appendingPathComponent("rec-a.m4a")
        let retained = dir.appendingPathComponent("rec-b.m4a")
        let unrelated = dir.appendingPathComponent("other.m4a")
        for url in [abandoned, retained, unrelated] {
            FileManager.default.createFile(atPath: url.path, contents: Data([1]))
        }
        let keep = RetainedVoiceRecording(url: retained, retainedAt: .now, origin: .note)

        AVAudioRecorderService.purgeAbandonedRecordings(in: dir, keeping: [keep])

        #expect(!FileManager.default.fileExists(atPath: abandoned.path))
        #expect(FileManager.default.fileExists(atPath: retained.path))
        #expect(FileManager.default.fileExists(atPath: unrelated.path))
    }

    /// The real macOS microphone path: record, pause, resume, finish, measure. Needs microphone
    /// access already granted to the test host; otherwise it reports that it did not run rather than
    /// passing silently.
    @Test(.enabled(if: AVAudioApplication.shared.recordPermission == .granted,
                   "Microphone access not granted to the test host — real-recorder path not exercised"))
    func realRecorderProducesOneMeasuredContainerAcrossAPause() async throws {
        let recorder = AVAudioRecorderService()
        let url = try recorder.start()
        #expect(recorder.isCapturing)
        try await Task.sleep(for: .milliseconds(700))
        recorder.pause()
        try await Task.sleep(for: .milliseconds(300))
        recorder.resume()
        try await Task.sleep(for: .milliseconds(700))
        let finished = try #require(await recorder.finish())
        #expect(finished.url == url)
        #expect(finished.isTranscribable)
        recorder.cleanup(url)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}

// MARK: - In-note keyboard (M4 fix: Space must not pause while someone types elsewhere)

@Suite("Mac voice — in-note keys respect text focus")
struct MacVoiceKeysTests {
    @Test func spaceReturnEscapeActOnlyWhenNoTextInputHasFocus() {
        #expect(MacVoiceKeys.action(keyCode: MacVoiceKeys.space, modifiers: [], textInputHasFocus: false) == .togglePause)
        #expect(MacVoiceKeys.action(keyCode: MacVoiceKeys.returnKey, modifiers: [], textInputHasFocus: false) == .done)
        #expect(MacVoiceKeys.action(keyCode: MacVoiceKeys.keypadEnter, modifiers: [], textInputHasFocus: false) == .done)
        #expect(MacVoiceKeys.action(keyCode: MacVoiceKeys.escape, modifiers: [], textInputHasFocus: false) == .cancel)

        // Typing in a rename field, Search, or any text view: every key goes to the text.
        for key in [MacVoiceKeys.space, MacVoiceKeys.returnKey, MacVoiceKeys.escape] {
            #expect(MacVoiceKeys.action(keyCode: key, modifiers: [], textInputHasFocus: true) == nil)
        }
    }

    @Test func modifiedKeysAndOtherKeysPassThrough() {
        #expect(MacVoiceKeys.action(keyCode: MacVoiceKeys.space, modifiers: .command, textInputHasFocus: false) == nil)
        #expect(MacVoiceKeys.action(keyCode: MacVoiceKeys.returnKey, modifiers: .shift, textInputHasFocus: false) == nil)
        #expect(MacVoiceKeys.action(keyCode: 0 /* A */, modifiers: [], textInputHasFocus: false) == nil)
    }

    @MainActor
    @Test func aFocusedTextFieldCountsAsTextInput() throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
        window.contentView?.addSubview(field)
        #expect(!MacVoiceKeys.textInputHasFocus(in: window))      // nothing focused yet
        window.makeFirstResponder(field)
        #expect(MacVoiceKeys.textInputHasFocus(in: window))      // field editor or the field itself
        let readOnly = NSTextView(frame: .zero)
        readOnly.isEditable = false
        window.contentView?.addSubview(readOnly)
        window.makeFirstResponder(readOnly)
        #expect(!MacVoiceKeys.textInputHasFocus(in: window))     // the recording note's locked body
    }
}
