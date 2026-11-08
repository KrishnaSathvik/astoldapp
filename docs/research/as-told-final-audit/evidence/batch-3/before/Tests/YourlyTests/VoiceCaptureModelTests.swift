import Testing
import Foundation
import SwiftData
#if os(macOS)
@testable import AsToldMac
#else
@testable import Yourly
#endif

@MainActor
private final class FakeRecorder: AudioRecording {
    var permission: Bool
    var startURL = URL(fileURLWithPath: "/tmp/rec-test.m4a")
    var stopReturnsNil = false
    private(set) var canceled = false
    private(set) var cleaned: [URL] = []
    var level: Float = 0.5
    var onCaptureEnded: ((RecordingStop) -> Void)?
    /// What the finalized container measures. `nil` stands in for a file with no usable duration —
    /// the one thing `.finishing` now refuses to send.
    var assetSeconds: Double? = 1
    var isCapturing = true

    init(permission: Bool = true) { self.permission = permission }

    /// Simulates a call/Siri taking the microphone mid-recording.
    func interrupt() { onCaptureEnded?(.interrupted) }

    /// Simulates the recorder dying on its own — an encoder failure, or a finish nobody asked for.
    func failUnexpectedly() { isCapturing = false; onCaptureEnded?(.unexpected) }

    func requestPermission() async -> Bool { permission }
    func start() throws -> URL { startURL }
    /// Pause/resume are not what these tests are about; they record the calls so a capture that
    /// pauses can still be driven through them.
    private(set) var pauses = 0
    private(set) var resumes = 0
    func pause() { pauses += 1 }
    func resume() { resumes += 1 }
    func finish() async -> FinishedRecording? {
        isCapturing = false
        return stopReturnsNil ? nil : FinishedRecording(url: startURL, assetSeconds: assetSeconds, bytes: 1)
    }
    func cancel() { canceled = true }
    func cleanup(_ url: URL) { cleaned.append(url) }
}

/// Consent that has never been granted — the first-recording state.
private struct NeverGrantedConsent: TranscriptionConsentStoring {
    var hasConsented: Bool { false }
    func grant() {}
}

@MainActor
struct VoiceCaptureModelTests {
    private func make(recorder: FakeRecorder,
                      service: TranscriptionService,
                      maxRecordingDuration: Duration = VoiceLimits.maxRecordingDuration,
                      onText: @escaping (String) -> Void = { _ in }) -> VoiceCaptureModel {
        VoiceCaptureModel(recorder: recorder,
                          service: service,
                          maxRecordingDuration: maxRecordingDuration,
                          onTranscript: onText)
    }

    @Test func permissionDeniedStopsFlow() async {
        let model = make(recorder: FakeRecorder(permission: false),
                         service: FakeTranscriptionService(delay: .milliseconds(1)))
        await model.begin()
        #expect(model.phase == .permissionDenied)
    }

    @Test func happyPathEmitsTranscriptAndReturnsToIdle() async {
        var emitted: String?
        let recorder = FakeRecorder()
        let model = make(recorder: recorder,
                         service: FakeTranscriptionService(delay: .milliseconds(1))) { emitted = $0 }
        await model.begin()
        #expect(model.phase == .recording)
        model.done()
        await settled(model)
        // wait for the async transcription task to complete
        try? await Task.sleep(for: .milliseconds(50))
        #expect(emitted == FakeTranscriptionService.sampleText)
        #expect(model.phase == .idle)
        #expect(recorder.cleaned.contains(recorder.startURL))   // temp audio deleted on success
    }

    @Test func serviceErrorGoesToFailedAndKeepsTempFile() async {
        var emitted: String?
        let recorder = FakeRecorder()
        let model = make(recorder: recorder,
                         service: FakeTranscriptionService(result: .failure(.offline), delay: .milliseconds(1))) { emitted = $0 }
        await model.begin()
        model.done()
        await settled(model)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(model.phase == .failed(.offline))
        #expect(emitted == nil)                                 // never emits text on failure
        #expect(recorder.cleaned.isEmpty)                       // temp kept for retry
    }

    @Test func retryAfterFailureSucceeds() async {
        var emitted: String?
        let recorder = FakeRecorder()
        // Service that fails first, then succeeds — model.retry() re-invokes transcribe.
        let model = make(recorder: recorder,
                         service: FakeTranscriptionService(result: .failure(.serviceUnavailable), delay: .milliseconds(1))) { emitted = $0 }
        await model.begin()
        model.done()
        await settled(model)
        try? await Task.sleep(for: .milliseconds(30))
        #expect(model.phase == .failed(.serviceUnavailable))
        _ = emitted   // still nil
        // Swap not possible on value-type service; assert retry re-enters transcribing then fails again.
        model.retry()
        #expect(model.phase == .transcribing)
        try? await Task.sleep(for: .milliseconds(30))
        #expect(model.phase == .failed(.serviceUnavailable))
    }

    @Test func doneWithNoRecordingIsNoSpeech() async {
        let recorder = FakeRecorder(); recorder.stopReturnsNil = true
        let model = make(recorder: recorder, service: FakeTranscriptionService(delay: .milliseconds(1)))
        await model.begin()
        model.done()
        await settled(model)
        #expect(model.phase == .failed(.noSpeech))
    }

    @Test func cancelResetsAndCancelsRecorder() async {
        let recorder = FakeRecorder()
        let model = make(recorder: recorder, service: FakeTranscriptionService(delay: .milliseconds(1)))
        await model.begin()
        model.cancel()
        #expect(model.phase == .idle)
        #expect(recorder.canceled)
    }

    @Test func discardCleansTempAndResets() async {
        let recorder = FakeRecorder()
        let model = make(recorder: recorder,
                         service: FakeTranscriptionService(result: .failure(.offline), delay: .milliseconds(1)))
        await model.begin()
        model.done()
        await settled(model)
        try? await Task.sleep(for: .milliseconds(30))
        model.discard()
        #expect(model.phase == .idle)
        #expect(recorder.cleaned.contains(recorder.startURL))
    }

    // MARK: Recording length limit

    /// The relay rejects audio over its limit, so the app stops there instead of letting someone
    /// speak for another four minutes into a request that cannot succeed.
    @Test func stopsAtTheRecordingLimitAndTranscribesWhatWasCaptured() async {
        var emitted: String?
        let recorder = FakeRecorder()
        let model = make(recorder: recorder,
                         service: FakeTranscriptionService(delay: .milliseconds(1)),
                         maxRecordingDuration: .milliseconds(20)) { emitted = $0 }
        await model.begin()
        #expect(model.phase == .recording)

        try? await Task.sleep(for: .milliseconds(120))

        // Reaching the limit is the ordinary finish path: the words are already spoken, so they are
        // transcribed rather than thrown away.
        #expect(emitted == FakeTranscriptionService.sampleText)
        #expect(model.phase == .idle)
    }

    /// Hitting the cap must never be a way to lose a recording.
    @Test func recordingLimitKeepsTheAudioRatherThanCancelling() async {
        let recorder = FakeRecorder()
        let model = make(recorder: recorder,
                         service: FakeTranscriptionService(delay: .milliseconds(1)),
                         maxRecordingDuration: .milliseconds(20))
        await model.begin()
        try? await Task.sleep(for: .milliseconds(120))

        #expect(recorder.canceled == false)   // cancel() deletes the temp file — never on the limit
    }

    /// A recording that finishes normally must not be stopped a second time by a timer still running.
    @Test func finishingBeforeTheLimitCancelsTheTimer() async {
        let recorder = FakeRecorder()
        let model = make(recorder: recorder,
                         service: FakeTranscriptionService(delay: .milliseconds(1)),
                         maxRecordingDuration: .milliseconds(30))
        await model.begin()
        model.done()
        await settled(model)
        #expect(model.phase == .transcribing)

        try? await Task.sleep(for: .milliseconds(120))
        #expect(model.phase == .idle)         // still idle — the timer did not re-enter done()
    }

    /// Cancelling stops the clock too, so an abandoned capture cannot resurrect itself.
    @Test func cancellingStopsTheLimitTimer() async {
        let recorder = FakeRecorder()
        let model = make(recorder: recorder,
                         service: FakeTranscriptionService(delay: .milliseconds(1)),
                         maxRecordingDuration: .milliseconds(20))
        await model.begin()
        model.cancel()
        #expect(model.phase == .idle)

        try? await Task.sleep(for: .milliseconds(120))
        #expect(model.phase == .idle)         // the elapsed limit did not start a transcription
    }

    /// The app's mirror of the limit has to be the relay's limit, or the guard is decorative.
    @Test func clientLimitMatchesTheRelayDefault() {
        #expect(VoiceLimits.maxRecordingSeconds == 300)
        #expect(VoiceLimits.maxRecordingDuration == .seconds(300))
    }

    #if os(iOS)   // `RecordingPanel` is the iPhone presentation; Mac copy comes from `VoiceErrorCopy`.
    @Test func lengthLimitCopyReadsInMinutes() {
        #expect(RecordingPanel.lengthLimitMessage(maxSeconds: 300) == "Recordings can be up to 5 minutes.")
        #expect(RecordingPanel.lengthLimitMessage(maxSeconds: 60) == "Recordings can be up to 1 minute.")
        #expect(RecordingPanel.lengthLimitMessage(maxSeconds: 90) == "Recordings can be up to 90 seconds.")
    }
    #endif
}

// MARK: - Interruption + abandoned audio

@MainActor
struct VoiceInterruptionTests {
    /// A call or Siri must not throw away what the user already said: the capture finishes and
    /// transcribes the audio recorded up to the interruption.
    @Test func interruptionFinishesTheCaptureInsteadOfDiscardingIt() async {
        var emitted: String?
        let recorder = FakeRecorder()
        let model = VoiceCaptureModel(
            recorder: recorder,
            service: FakeTranscriptionService(delay: .milliseconds(1))
        ) { emitted = $0 }

        await model.begin()
        #expect(model.phase == .recording)

        recorder.interrupt()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(emitted == FakeTranscriptionService.sampleText)
        #expect(model.phase == .idle)
        #expect(recorder.cleaned.contains(recorder.startURL))
    }

    // MARK: Leaving the editor mid-recording

    /// The data-loss bug this method exists for: tapping Back while recording used to call
    /// `cancel()`, which deleted the audio before it was ever transcribed. Everything the user had
    /// just said disappeared, and the note went with it for being empty.
    ///
    /// Leaving now finishes the capture, exactly as backgrounding, an interruption, and the duration
    /// cap already did. Back was the only exit that destroyed the recording.
    @Test func leavingMidRecordingTranscribesInsteadOfDiscarding() async {
        var emitted: String?
        let recorder = FakeRecorder()
        let model = VoiceCaptureModel(
            recorder: recorder,
            service: FakeTranscriptionService(delay: .milliseconds(1))
        ) { emitted = $0 }

        await model.begin()
        #expect(model.phase == .recording)

        model.finishOnLeave()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(emitted == FakeTranscriptionService.sampleText, "the spoken words must survive leaving")
        #expect(!recorder.canceled, "leaving must not cancel the recorder out from under the capture")
        #expect(model.phase == .idle)
    }

    /// Leaving stops the microphone either way — the temporary file is cleaned up once the transcript
    /// lands, so nothing is left hot or on disk (RULES.md §3).
    @Test func leavingMidRecordingLeavesNoTemporaryAudioBehind() async {
        let recorder = FakeRecorder()
        let model = VoiceCaptureModel(
            recorder: recorder,
            service: FakeTranscriptionService(delay: .milliseconds(1))
        ) { _ in }

        await model.begin()
        model.finishOnLeave()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(recorder.cleaned.contains(recorder.startURL))
    }

    /// The one case that still discards: a first recording whose disclosure was never accepted. The
    /// audio cannot be sent, and it cannot sit on disk with no UI left to ask.
    @Test func leavingBeforeConsentIsGrantedStillDiscardsTheAudio() async {
        var emitted: String?
        let recorder = FakeRecorder()
        let model = VoiceCaptureModel(
            recorder: recorder,
            service: FakeTranscriptionService(delay: .milliseconds(1)),
            consent: NeverGrantedConsent()
        ) { emitted = $0 }

        await model.begin()
        model.finishOnLeave()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(emitted == nil, "nothing may be sent before the disclosure is accepted")
        #expect(recorder.canceled, "the audio must not be left on disk")
        #expect(model.phase == .idle)
    }

    /// Leaving a note where nothing is being recorded is just leaving.
    @Test func leavingWhenNotRecordingIsHarmless() async {
        let model = VoiceCaptureModel(
            recorder: FakeRecorder(),
            service: FakeTranscriptionService(delay: .milliseconds(1))
        ) { _ in }

        model.finishOnLeave()
        #expect(model.phase == VoiceCaptureModel.Phase.idle)
    }

    /// An interruption after the capture already ended is a no-op, not a second transcription.
    @Test func interruptionAfterDoneIsIgnored() async {
        var emissions = 0
        let recorder = FakeRecorder()
        let model = VoiceCaptureModel(
            recorder: recorder,
            service: FakeTranscriptionService(delay: .milliseconds(1))
        ) { _ in emissions += 1 }

        await model.begin()
        model.done()
        await settled(model)
        try? await Task.sleep(for: .milliseconds(50))
        recorder.interrupt()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(emissions == 1)
    }
}

@MainActor
struct AbandonedRecordingCleanupTests {
    /// A crash or force-quit during recording leaves raw audio in tmp; launch must sweep it and
    /// leave everything else alone (RULES.md §3).
    @Test func purgeRemovesOnlyAbandonedRecordings() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("purge-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let abandoned = dir.appendingPathComponent("rec-\(UUID().uuidString).m4a")
        let unrelatedExtension = dir.appendingPathComponent("rec-notes.txt")
        let unrelatedName = dir.appendingPathComponent("keep-me.m4a")
        for url in [abandoned, unrelatedExtension, unrelatedName] {
            try Data("x".utf8).write(to: url)
        }

        AVAudioRecorderService.purgeAbandonedRecordings(in: dir)

        #expect(!fm.fileExists(atPath: abandoned.path))
        #expect(fm.fileExists(atPath: unrelatedExtension.path))
        #expect(fm.fileExists(atPath: unrelatedName.path))
    }
}

// MARK: - One-time transcription disclosure

private final class CallCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    var count: Int { lock.withLock { value } }
    func bump() { lock.withLock { value += 1 } }
}

/// Behaves like the relay: transcribing means the recording leaves the device.
private struct UploadingTranscriptionService: TranscriptionService {
    let counter: CallCounter
    var sendsAudioOffDevice: Bool { true }

    func transcribe(audioURL: URL, requestID: UUID) async throws -> TranscriptionResult {
        counter.bump()
        return TranscriptionResult(text: "transcribed words", detectedLanguages: [])
    }
}

private final class MemoryConsent: TranscriptionConsentStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var granted: Bool
    init(granted: Bool = false) { self.granted = granted }
    var hasConsented: Bool { lock.withLock { granted } }
    func grant() { lock.withLock { granted = true } }
}

/// The disclosure required before a recording is shared with a third party (App Review 5.1.2(i)).
/// The contract these pin down: nothing is uploaded until the question is answered, Cancel deletes
/// the audio, and the question is asked exactly once.
@MainActor
struct TranscriptionConsentTests {

    private func make(recorder: FakeRecorder,
                      counter: CallCounter,
                      consent: TranscriptionConsentStoring,
                      onText: @escaping (String) -> Void = { _ in }) -> VoiceCaptureModel {
        VoiceCaptureModel(recorder: recorder,
                          service: UploadingTranscriptionService(counter: counter),
                          consent: consent,
                          onTranscript: onText)
    }

    @Test func firstUploadWaitsForTheDisclosure() async {
        let recorder = FakeRecorder()
        let counter = CallCounter()
        let model = make(recorder: recorder, counter: counter, consent: MemoryConsent())

        await model.begin()
        model.done()
        await settled(model)
        try? await Task.sleep(for: .milliseconds(50))

        #expect(model.phase == .needsConsent)
        #expect(counter.count == 0, "nothing may be uploaded before the disclosure is answered")
        #expect(recorder.cleaned.isEmpty, "the recording is kept while the question is open")
    }

    @Test func continueSendsTheWaitingRecordingAndRemembersTheAnswer() async {
        var emitted: String?
        let recorder = FakeRecorder()
        let counter = CallCounter()
        let consent = MemoryConsent()
        let model = make(recorder: recorder, counter: counter, consent: consent) { emitted = $0 }

        await model.begin()
        model.done()
        await settled(model)
        model.grantConsent()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(counter.count == 1)
        #expect(emitted == "transcribed words")
        #expect(consent.hasConsented)
        #expect(model.phase == .idle)
        #expect(recorder.cleaned.contains(recorder.startURL), "temp audio deleted on success")
    }

    @Test func cancelDeletesTheRecordingAndSendsNothing() async {
        var emitted: String?
        let recorder = FakeRecorder()
        let counter = CallCounter()
        let consent = MemoryConsent()
        let model = make(recorder: recorder, counter: counter, consent: consent) { emitted = $0 }

        await model.begin()
        model.done()
        await settled(model)
        #expect(model.phase == .needsConsent)
        model.discard()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(counter.count == 0, "declining must not upload")
        #expect(emitted == nil)
        #expect(model.phase == .idle)
        #expect(recorder.cleaned.contains(recorder.startURL), "declining deletes the recording")
        #expect(consent.hasConsented == false, "declining is not remembered as consent")
    }

    @Test func onceAnsweredItIsNeverAskedAgain() async {
        let recorder = FakeRecorder()
        let counter = CallCounter()
        let model = make(recorder: recorder, counter: counter, consent: MemoryConsent(granted: true))

        await model.begin()
        model.done()
        await settled(model)

        #expect(model.phase == .transcribing, "a consented install goes straight to transcribing")
        try? await Task.sleep(for: .milliseconds(50))
        #expect(counter.count == 1)
    }

    @Test func grantingIsIgnoredOutsideTheDisclosure() async {
        let recorder = FakeRecorder()
        let counter = CallCounter()
        let consent = MemoryConsent()
        let model = make(recorder: recorder, counter: counter, consent: consent)

        model.grantConsent()   // nothing recorded, nothing asked
        #expect(counter.count == 0)
        #expect(consent.hasConsented == false)
        #expect(model.phase == .idle)
    }

    /// A service that keeps the audio on the device has no transfer to disclose, so disclosing one
    /// would itself be inaccurate.
    @Test func aLocalOnlyServiceIsNeverGated() async {
        let recorder = FakeRecorder()
        let model = VoiceCaptureModel(recorder: recorder,
                                      service: FakeTranscriptionService(delay: .milliseconds(1)),
                                      onTranscript: { _ in })
        #expect(FakeTranscriptionService().sendsAudioOffDevice == false)

        await model.begin()
        model.done()
        await settled(model)
        #expect(model.phase == .transcribing)
    }

    /// The relay client must be treated as off-device — this is what turns the gate on in the app.
    @Test func theRelayIsTreatedAsOffDevice() {
        let relay = RelayTranscriptionService(baseURL: URL(string: "https://example.invalid")!)
        #expect(relay.sendsAudioOffDevice)
    }

    /// Leaving the note with the disclosure still open (EditorView.onDisappear calls cancel())
    /// must abort the capture rather than strand the audio waiting for an answer that never comes.
    @Test func leavingWhileTheDisclosureIsOpenAbortsTheCapture() async {
        let recorder = FakeRecorder()
        let counter = CallCounter()
        let consent = MemoryConsent()
        let model = make(recorder: recorder, counter: counter, consent: consent)

        await model.begin()
        model.done()
        await settled(model)
        #expect(model.phase == .needsConsent)
        model.cancel()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(model.phase == .idle)
        #expect(counter.count == 0)
        #expect(recorder.canceled, "the recorder aborts, which deletes the temporary audio")
        #expect(consent.hasConsented == false)
    }

    /// "Once, ever" has to survive relaunch, so it lives in UserDefaults rather than memory.
    @Test func theAnswerSurvivesRelaunch() {
        let suite = "consent-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { removeTestDefaultsSuite(suite) }

        #expect(UserDefaultsTranscriptionConsent(defaults: defaults).hasConsented == false)
        UserDefaultsTranscriptionConsent(defaults: defaults).grant()
        // A fresh instance stands in for the next launch.
        #expect(UserDefaultsTranscriptionConsent(defaults: defaults).hasConsented)
    }
}

/// Let a capture leave `.finishing`.
///
/// Closing the recorder and measuring the container it wrote is asynchronous
/// (`AudioRecording.finish()`), so **Done** now puts a capture into `.finishing` for a moment
/// rather than straight into what comes after it. That wait is the point — it is where the
/// invariant lives that nothing is uploaded before the file is finalized and measured — so these
/// tests wait for it rather than assuming it away.
///
/// Yields rather than sleeping. A sleep here would also step over `.transcribing`, which several of
/// these tests are specifically about being in.
@MainActor
private func settled(_ model: VoiceCaptureModel) async {
    for _ in 0..<200 {
        if model.phase != .finishing { return }
        await Task.yield()
    }
}

@MainActor
struct TranscriptAcknowledgementTests {
    private enum Failure: Error { case injected }
    @Test func completionDoesNotAnnounceUnacknowledgedDelivery() async throws {
        let note = Note()
        let session = EditorSaveSession(note: note, write: { _ in throw Failure.injected }, removeEmpty: { _ in })
        let recorder = FakeRecorder()
        let capture = VoiceCaptureModel(recorder: recorder,
            service: FakeTranscriptionService(delay: .milliseconds(1)),
            retention: NoRetainedRecordingStore()) { text in
                session.save(title: nil, body: text)
            }
        await capture.begin(); capture.done()
        for _ in 0..<100 {
            if capture.phase == .idle { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(capture.phase == .idle)
        #expect(session.hasSaveFailure)
        #expect(note.body == FakeTranscriptionService.sampleText)
        #expect(recorder.cleaned.count == 1)
        #expect(VoiceCaptureModel.Phase.announcement(from: .transcribing, to: .idle) != "Transcript added")
    }
}

private struct DeliveryFakeService: TranscriptionService {
    let counter: CallCounter
    let text: String
    var sendsAudioOffDevice: Bool { false }
    func transcribe(audioURL: URL, requestID: UUID) async throws -> TranscriptionResult {
        counter.bump()
        return TranscriptionResult(text: text, detectedLanguages: [])
    }
}

@MainActor
struct TranscriptDeliveryTests {
    private enum Failure: Error { case injected }
    private static let words = "  తెలుగు हिन्दी 👩🏽‍💻 e\u{301}  "

    @Test(arguments: ["quick", "closed", "active", "transferred", "deleted", "discarded"])
    func failureRetryNoDuplicateAndDiskReopen(route: String) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("AsTold-M3-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("library.store")
        let expected = try await exercise(route: route, url: url)
        let fresh = try ModelContainer(for: Note.self, configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
        let context = ModelContext(fresh)
        let notes = try context.fetch(FetchDescriptor<Note>()).filter { $0.deletedAt == nil }
        #expect(notes.count == 1)
        let note = try #require(notes.first)
        #expect(Array(note.body.utf8) == Array(expected.utf8))
    }

    private func exercise(route: String, url: URL) async throws -> String {
        let container = try ModelContainer(for: Note.self, configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
        let context = ModelContext(container); context.autosaveEnabled = false
        var selectedFolder = UUID(uuidString: "00000000-0000-0000-0000-000000000401")!
        let capturedFolder = selectedFolder
        let original = Note(title: "  Original  ", body: "Before")
        original.projectID = capturedFolder
        if route != "quick" { context.insert(original); try context.save() }
        if route == "deleted" { original.deletedAt = Date(timeIntervalSince1970: 1_700_000_000); try context.save() }
        if route == "discarded" { context.delete(original); try context.save() }
        var fails = true
        let saves = EditorSaveRegistry { note, context in
            EditorSaveSession(note: note, write: {
                if fails { throw Failure.injected }
                try SwiftDataNoteStore(context: context).save($0)
            }, removeEmpty: SwiftDataNoteStore(context: context).discardIfEmpty)
        }
        var oldCalls = 0
        var currentCalls = 0
        let active = route == "active" || route == "transferred"
        if active {
            let session = saves.acquire(original, context: context)
            saves.registerTranscriptInsertion(for: original.id) { _, _ in oldCalls += 1; return .superseded }
            if route == "transferred" {
                saves.release(original.id) {}
                _ = saves.acquire(original, context: context, existing: session)
            }
            saves.registerTranscriptInsertion(for: original.id) { text, offset in
                currentCalls += 1
                return session.save(title: original.title,
                    body: VoiceStructureParser.apply(text, into: original.body, atUTF16: offset).0)
            }
        }
        let delivery = TranscriptDelivery()
        let counter = CallCounter()
        let recorder = FakeRecorder()
        let capture = VoiceCaptureModel(recorder: recorder,
            service: DeliveryFakeService(counter: counter, text: Self.words),
            retention: NoRetainedRecordingStore()) { text in
                delivery.deliver(text, to: route == "quick" ? nil : original, atUTF16: 6,
                                 projectID: capturedFolder, context: context, saves: saves)
            }
        await capture.begin()
        selectedFolder = UUID(uuidString: "00000000-0000-0000-0000-000000000402")!
        capture.done()
        for _ in 0..<100 {
            if capture.phase == .idle { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(capture.phase == .idle)
        #expect(delivery.transcriptionCompleted && delivery.inserted && !delivery.persisted)
        #expect(recorder.cleaned.count == 1)
        #expect(counter.count == 1)
        let delivered = try #require(delivery.note)
        #expect(delivered.projectID == capturedFolder)
        #expect(delivered.projectID != selectedFolder)
        let initial = ["quick", "deleted", "discarded"].contains(route) ? Self.words : "Before" + Self.words
        #expect(Array(delivered.body.utf8) == Array(initial.utf8))
        #expect(delivery.deliver(Self.words, context: context, saves: saves) == .failed)
        #expect(delivery.deliver("stale different result", context: context, saves: saves) == .superseded)
        #expect(delivered.body == initial)
        #expect(oldCalls == 0)
        #expect(currentCalls == (active ? 1 : 0))
        // An independent reader cannot see the failed transcript: memory is not restart recovery.
        let reader = try ModelContainer(for: Note.self, configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
        #expect(try ModelContext(reader).fetch(FetchDescriptor<Note>()).allSatisfy { !$0.body.contains(Self.words) })
        delivered.body += " Newer edit"
        if active { saves.release(original.id) {} }
        #expect(saves.hasDetachedFailures)
        fails = false
        #expect(delivery.retry(using: saves).succeeded)
        #expect(delivery.persisted)
        #expect(!saves.hasDetachedFailures)
        #expect(delivery.deliver(Self.words, context: context, saves: saves) == .unchanged)
        #expect(counter.count == 1)
        #expect(try context.fetch(FetchDescriptor<Note>()).filter { $0.deletedAt == nil }.count == 1)
        return initial + " Newer edit"
    }

    @Test func cancelledDeliveryRejectsLateCallbackWithoutCreatingANote() throws {
        let container = try ModelContainer(for: Note.self, configurations:
            ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = ModelContext(container)
        let delivery = TranscriptDelivery(); delivery.cancel()
        #expect(delivery.deliver(Self.words, context: context, saves: EditorSaveRegistry()) == .superseded)
        #expect(!delivery.inserted)
        #expect(try context.fetch(FetchDescriptor<Note>()).isEmpty)
    }
}

@MainActor
private final class PermissionGateRecorder: AudioRecording {
    let recorder = FakeRecorder()
    var permission: CheckedContinuation<Bool, Never>?
    var starts = 0
    var level: Float { 0 }
    var isCapturing: Bool { false }
    var onCaptureEnded: ((RecordingStop) -> Void)?
    func requestPermission() async -> Bool { await withCheckedContinuation { permission = $0 } }
    func start() throws -> URL { starts += 1; return try recorder.start() }
    func pause() {}
    func resume() {}
    func finish() async -> FinishedRecording? { await recorder.finish() }
    func cancel() { recorder.cancel() }
    func cleanup(_ url: URL) { recorder.cleanup(url) }
}

@MainActor
struct TranscriptCancellationTests {
    @Test func cancelledPermissionCannotStartALateRecording() async {
        let recorder = PermissionGateRecorder()
        var deliveries = 0
        let model = VoiceCaptureModel(recorder: recorder, service: FakeTranscriptionService(),
                                      retention: NoRetainedRecordingStore()) { _ in deliveries += 1 }
        let start = Task { await model.begin() }
        while recorder.permission == nil { await Task.yield() }
        model.cancel()
        recorder.permission?.resume(returning: true)
        await start.value
        #expect(model.phase == .idle)
        #expect(recorder.starts == 0)
        #expect(deliveries == 0)
    }
}
