import Testing
import Foundation
import AVFoundation
import SwiftUI
#if os(macOS)
import AppKit
@testable import AsToldMac
#else
@testable import Yourly
#endif

/// The capture's account of itself must match the recorder's.
///
/// Every test here is a regression test for one of two defects found by audit on 2026-08-30, both of
/// which produced the same user-visible outcome — a note holding the first few seconds of a much
/// longer thought, reported as a success:
///
///  1. `AVAudioRecorder` had no delegate, so a recorder that stopped on its own was invisible. The
///     capture went on saying `recording`, the timer went on counting, and **Done** then finalized
///     whatever had been written before the failure and uploaded it like an ordinary recording.
///  2. `.finishing` set a phase and moved straight on, so the upload could begin while the encoder
///     was still writing the container.
@MainActor
private final class LifecycleRecorder: AudioRecording {
    var startURL = URL(fileURLWithPath: "/tmp/rec-lifecycle.m4a")
    /// What the finalized container measures. `nil` is a file with no usable duration.
    var assetSeconds: Double? = 12
    var isCapturing = true
    var level: Float = 0.4
    var onCaptureEnded: ((RecordingStop) -> Void)?

    var finishedBytes: Int? = 4096
    private(set) var pauses = 0
    private(set) var resumes = 0
    /// Runs inside `resume()`, for a recorder that cannot reopen the microphone.
    var onResume: (() -> Void)?
    private(set) var finishes = 0
    private(set) var canceled = false
    private(set) var cleaned: [URL] = []

    /// Held so a test can decide *when* finalization completes, which is the only way to observe
    /// that nothing is uploaded while it is still in flight.
    var finishGate: (() async -> Void)?

    func requestPermission() async -> Bool { true }
    func start() throws -> URL { isCapturing = true; return startURL }
    func pause() { pauses += 1 }
    func resume() { resumes += 1; onResume?() }

    func finish() async -> FinishedRecording? {
        finishes += 1
        await finishGate?()
        isCapturing = false
        return FinishedRecording(url: startURL, assetSeconds: assetSeconds, bytes: finishedBytes)
    }

    func cancel() { canceled = true; isCapturing = false }
    func cleanup(_ url: URL) { cleaned.append(url) }

    /// The recorder dying on its own: an encoder failure, or a finish nobody asked for.
    func failUnexpectedly() { isCapturing = false; onCaptureEnded?(.unexpected) }
    /// A call or Siri taking the microphone — a different fact, and still never a discard.
    func interrupt() { onCaptureEnded?(.interrupted) }
}

/// Counts uploads so a test can prove one did *not* happen.
private actor CountingService: TranscriptionService {
    private(set) var calls = 0
    private let text: String

    init(text: String = "captured words") { self.text = text }

    nonisolated var sendsAudioOffDevice: Bool { false }

    func transcribe(audioURL: URL, requestID: UUID) async throws -> TranscriptionResult {
        calls += 1
        return TranscriptionResult(text: text, detectedLanguages: [], allowanceExhaustedUntil: nil)
    }

    func callCount() -> Int { calls }
}

@MainActor
struct VoiceRecorderLifecycleTests {

    private func make(recorder: LifecycleRecorder,
                      service: TranscriptionService,
                      onText: @escaping (String) -> Void = { _ in }) -> VoiceCaptureModel {
        VoiceCaptureModel(recorder: recorder,
                          service: service,
                          retention: NoRetainedRecordingStore(),
                          onTranscript: onText)
    }

    // MARK: - Fix 1: the recorder can no longer stop unnoticed

    /// The delegate is the whole mechanism. Without conformance there is no callback, and without a
    /// callback every other test in this file is asserting against a fiction.
    @Test func theRecorderServiceIsItsOwnDelegate() {
        #expect((AVAudioRecorderService() as Any) is AVAudioRecorderDelegate)
    }

    /// The defect, stated as a test: a capture may not still call itself `recording` once the
    /// recorder underneath it has stopped.
    @Test func anUnexpectedStopCannotLeaveTheCaptureRecording() async {
        let recorder = LifecycleRecorder()
        let model = make(recorder: recorder, service: CountingService())
        await model.begin()
        #expect(model.phase == .recording)

        recorder.failUnexpectedly()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(model.phase != .recording)
        #expect(model.phase == .stoppedUnexpectedly)
    }

    /// An encoder failure must not arrive looking like Done. Nothing is uploaded, no transcript is
    /// emitted, and the capture does not slide to `idle` behind a note that has already been made.
    @Test func anUnexpectedStopIsNeverAnOrdinarySuccess() async {
        var emitted: String?
        let recorder = LifecycleRecorder()
        let service = CountingService()
        let model = make(recorder: recorder, service: service) { emitted = $0 }
        await model.begin()

        recorder.failUnexpectedly()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(emitted == nil)
        #expect(await service.callCount() == 0)
        #expect(model.phase == .stoppedUnexpectedly)
    }

    /// And it must not throw the words away either. What was captured is kept and retained, so it
    /// survives Back and the process ending exactly as a failed upload's recording does
    /// (`RULES.md` §2).
    @Test func anUnexpectedStopKeepsWhatWasCaptured() async {
        let recorder = LifecycleRecorder()
        let model = make(recorder: recorder, service: CountingService())
        await model.begin()

        recorder.failUnexpectedly()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(model.retainedRecording != nil)
        #expect(recorder.cleaned.isEmpty)
    }

    /// A first recording that stopped unexpectedly must not be persisted for a later surface to
    /// offer back: the recovery path treats a retained recording as one whose disclosure was already
    /// accepted, because until this state existed one could only be created after a *sent* upload.
    /// The audio is still held for the decision on screen — it is only the memory of it that waits.
    @Test func anUnexpectedStopBeforeTheDisclosureIsNotRememberedAcrossTheProcess() async {
        let recorder = LifecycleRecorder()
        let store = RecordingMemory()
        let model = VoiceCaptureModel(recorder: recorder,
                                      service: CountingService(),
                                      consent: NeverGranted(),
                                      retention: store,
                                      onTranscript: { _ in })
        await model.begin()

        recorder.failUnexpectedly()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(model.phase == .stoppedUnexpectedly)
        #expect(store.remembered == nil, "an undisclosed recording is not persisted")
        #expect(recorder.cleaned.isEmpty, "and it is still there to decide about")
    }

    /// The user's decision, and only the user's: from the unexpected-stop state, **Transcribe**
    /// sends what survived.
    @Test func theUserCanSendWhatSurvivedAnUnexpectedStop() async {
        var emitted: String?
        let recorder = LifecycleRecorder()
        let model = make(recorder: recorder, service: CountingService()) { emitted = $0 }
        await model.begin()
        recorder.failUnexpectedly()
        try? await Task.sleep(for: .milliseconds(50))

        model.transcribeCaptured()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(emitted == "captured words")
    }

    /// The timer is arithmetic over a monotonic clock and knows nothing about the microphone, so it
    /// went on climbing over a recorder that had already died. It stops when the capture actually
    /// stops, whichever way it stopped.
    @Test func theRecordedClockStopsWhenTheRecorderDoes() async {
        let recorder = LifecycleRecorder()
        let model = make(recorder: recorder, service: CountingService())
        await model.begin()

        recorder.failUnexpectedly()
        try? await Task.sleep(for: .milliseconds(30))
        let atStop = model.elapsedRecording
        try? await Task.sleep(for: .milliseconds(60))

        #expect(model.elapsedRecording == atStop)
    }

    /// An interruption is still an interruption. A call or Siri finishes the capture and transcribes
    /// what was said — the locked behavior (`RULES.md` §2) — and the new ending must not have
    /// quietly captured it.
    @Test func anInterruptionStillFinishesAndTranscribes() async {
        var emitted: String?
        let recorder = LifecycleRecorder()
        let model = make(recorder: recorder, service: CountingService()) { emitted = $0 }
        await model.begin()

        recorder.interrupt()
        try? await Task.sleep(for: .milliseconds(80))

        #expect(emitted == "captured words")
        #expect(model.phase == .idle)
    }

    // MARK: - Fix 3: `.finishing` is a step, not a label

    /// Nothing may be sent while the recorder is still closing its file. The gate holds finalization
    /// open; the capture must sit in `.finishing` with no upload made.
    @Test func nothingIsUploadedWhileTheFileIsStillBeingFinalized() async {
        let recorder = LifecycleRecorder()
        let service = CountingService()
        let model = make(recorder: recorder, service: service)
        let gate = AsyncGate()
        recorder.finishGate = { await gate.wait() }

        await model.begin()
        model.done()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(model.phase == .finishing)
        #expect(await service.callCount() == 0)

        await gate.open()
        try? await Task.sleep(for: .milliseconds(80))

        #expect(await service.callCount() == 1)
    }

    /// A container with no usable duration is not a recording. The relay measures the same way and
    /// refuses what it cannot measure, so this is refused here rather than a round trip later.
    @Test func anUnmeasurableContainerIsNeverUploaded() async {
        let recorder = LifecycleRecorder()
        recorder.assetSeconds = nil
        let service = CountingService()
        let model = make(recorder: recorder, service: service)

        await model.begin()
        model.done()
        try? await Task.sleep(for: .milliseconds(80))

        #expect(await service.callCount() == 0)
        #expect(model.phase == .failed(.noSpeech))
    }

    /// The finalized file is measured on every ending, so the drift between what the microphone was
    /// open for and what the container holds is always available to be noticed.
    @Test func everyEndingGoesThroughFinalization() async {
        let recorder = LifecycleRecorder()
        let model = make(recorder: recorder, service: CountingService())
        await model.begin()

        recorder.failUnexpectedly()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(recorder.finishes == 1)
    }
}

/// A latch a test can hold closed, so "while this is still in flight" is a state the test controls
/// rather than a race it hopes to win.
private actor AsyncGate {
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var isOpen = false

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        let pending = waiters
        waiters = []
        for continuation in pending { continuation.resume() }
    }
}

/// Consent that has never been granted — the first-recording state.
private struct NeverGranted: TranscriptionConsentStoring {
    var hasConsented: Bool { false }
    func grant() {}
}

/// Remembers one recording, so a test can see whether anything was persisted.
///
/// A value type with a class box behind it: `RetainedRecordingStoring` is `Sendable` and its methods
/// are not isolated, so the store cannot be an actor-bound class — but a test still has to read back
/// what was written to it.
private struct RecordingMemory: RetainedRecordingStoring {
    private final class Box: @unchecked Sendable { var value: RetainedVoiceRecording? }
    private let box = Box()

    var remembered: RetainedVoiceRecording? { box.value }
    func remember(_ recording: RetainedVoiceRecording) { box.value = recording }
    func forget() { box.value = nil }
}


// MARK: - Voice data safety (LA-001)

private actor FailingService: TranscriptionService {
    private let error: TranscriptionError
    init(_ error: TranscriptionError) { self.error = error }
    nonisolated var sendsAudioOffDevice: Bool { false }
    func transcribe(audioURL: URL, requestID: UUID) async throws -> TranscriptionResult { throw error }
}

private final class MemoryRetention: RetainedRecordingStoring, @unchecked Sendable {
    var remembered: RetainedVoiceRecording?
    func remember(_ recording: RetainedVoiceRecording) { remembered = recording }
    func forget() { remembered = nil }
}

/// Every way a capture can end must keep what was said, and end only once.
@Suite("Voice data safety")
@MainActor
struct VoiceDataSafetyTests {
    private let wait = Duration.milliseconds(80)

    private func make(_ recorder: LifecycleRecorder, _ service: TranscriptionService,
                      retention: RetainedRecordingStoring = NoRetainedRecordingStore(),
                      minimumKept: Duration = VoiceLimits.minimumKeptRecording,
                      onText: @escaping (String) -> Void = { _ in }) -> VoiceCaptureModel {
        VoiceCaptureModel(recorder: recorder, service: service, minimumKeptRecording: minimumKept,
                          retention: retention, onTranscript: onText)
    }

    @Test func doneWhileRecordingTranscribesOnce() async {
        let recorder = LifecycleRecorder(), service = CountingService()
        var text = ""
        let model = make(recorder, service) { text = $0 }
        await model.begin()
        model.done()
        try? await Task.sleep(for: wait)
        #expect(recorder.finishes == 1)
        #expect(await service.callCount() == 1)
        #expect(text == "captured words")
        #expect(model.phase == .idle)
    }

    @Test func doneWhilePausedFinalizesAndTranscribes() async {
        let recorder = LifecycleRecorder(), service = CountingService()
        var text = ""
        let model = make(recorder, service) { text = $0 }
        await model.begin()
        model.pause()
        #expect(model.phase == .paused)
        model.done()
        try? await Task.sleep(for: wait)
        #expect(recorder.finishes == 1)
        #expect(text == "captured words")
        #expect(recorder.cleaned == [recorder.startURL], "audio goes only after the words arrive")
    }

    @Test func pauseResumeDoneIsOneRecording() async {
        let recorder = LifecycleRecorder(), service = CountingService()
        let model = make(recorder, service)
        await model.begin()
        model.pause()
        model.resume()
        model.done()
        try? await Task.sleep(for: wait)
        #expect(recorder.pauses == 1)
        #expect(recorder.resumes == 1)
        #expect(recorder.finishes == 1)
        #expect(await service.callCount() == 1)
    }

    @Test func backgroundingWhilePausedFinishesAndALaterDoneDoesNothing() async {
        let recorder = LifecycleRecorder(), service = CountingService()
        let model = make(recorder, service)
        await model.begin()
        model.pause()
        model.finishOnBackground()
        try? await Task.sleep(for: wait)
        model.done()
        try? await Task.sleep(for: wait)
        #expect(recorder.finishes == 1)
        #expect(await service.callCount() == 1)
    }

    @Test func anInterruptionWhilePausedKeepsTheAudio() async {
        let recorder = LifecycleRecorder(), service = CountingService()
        let model = make(recorder, service)
        await model.begin()
        model.pause()
        recorder.interrupt()
        try? await Task.sleep(for: wait)
        #expect(recorder.finishes == 1)
        #expect(await service.callCount() == 1)
        #expect(!recorder.canceled)
    }

    @Test func everyEndingArrivingAtOnceFinalizesOnce() async {
        let recorder = LifecycleRecorder(), service = CountingService()
        let model = make(recorder, service)
        await model.begin()
        model.pause()
        model.done()
        model.done()
        model.finishOnBackground()
        recorder.interrupt()
        model.finishOnLeave()
        model.finishOnLeave()
        try? await Task.sleep(for: wait)
        #expect(recorder.finishes == 1)
        #expect(await service.callCount() == 1)
        #expect(!recorder.canceled)
    }

    @Test func aFailedTranscriptionAfterPausedDoneKeepsTheRecording() async {
        let recorder = LifecycleRecorder(), store = MemoryRetention()
        let model = make(recorder, FailingService(.offline), retention: store)
        await model.begin()
        model.pause()
        model.done()
        try? await Task.sleep(for: wait)
        #expect(model.phase == .failed(.offline))
        #expect(model.retainedRecording?.url == recorder.startURL)
        #expect(store.remembered?.url == recorder.startURL)
        #expect(recorder.cleaned.isEmpty)
    }

    /// The defect: a file that failed to measure was treated as proof that nothing was said.
    @Test func capturedAudioThatCannotBeMeasuredIsKeptAndNotSentUnasked() async {
        let recorder = LifecycleRecorder(), service = CountingService()
        recorder.assetSeconds = nil
        let model = make(recorder, service, minimumKept: .milliseconds(20))
        await model.begin()
        try? await Task.sleep(for: .milliseconds(40))
        model.pause()
        model.done()
        try? await Task.sleep(for: wait)
        #expect(model.phase == .stoppedUnexpectedly)
        #expect(recorder.cleaned.isEmpty)
        #expect(await service.callCount() == 0)

        model.transcribeCaptured()
        try? await Task.sleep(for: wait)
        #expect(await service.callCount() == 1, "sending it is the user's decision")
    }

    @Test func anEmptyRecordingIsStillDeleted() async {
        let recorder = LifecycleRecorder()
        recorder.assetSeconds = nil
        let model = make(recorder, CountingService())
        await model.begin()
        model.done()
        try? await Task.sleep(for: wait)
        #expect(model.phase == .failed(.noSpeech))
        #expect(recorder.cleaned == [recorder.startURL])
    }

    @Test func aFileWithNoBytesIsNotAudioHoweverLongTheClockRan() async {
        let recorder = LifecycleRecorder()
        recorder.assetSeconds = nil
        recorder.finishedBytes = 0
        let model = make(recorder, CountingService(), minimumKept: .milliseconds(20))
        await model.begin()
        try? await Task.sleep(for: .milliseconds(40))
        model.done()
        try? await Task.sleep(for: wait)
        #expect(model.phase == .failed(.noSpeech))
        #expect(recorder.cleaned == [recorder.startURL])
    }

    /// `release()` used to forget whatever was remembered, including another capture's recording.
    @Test func aDifferentCaptureCannotForgetARetainedRecording() async {
        let store = MemoryRetention()
        let earlier = RetainedVoiceRecording(url: URL(fileURLWithPath: "/tmp/rec-earlier.m4a"), retainedAt: .now)
        store.remembered = earlier

        let succeeded = make(LifecycleRecorder(), CountingService(), retention: store)
        await succeeded.begin()
        succeeded.done()
        try? await Task.sleep(for: wait)
        #expect(succeeded.phase == .idle)
        #expect(store.remembered == earlier)

        let cancelled = make(LifecycleRecorder(), CountingService(), retention: store)
        await cancelled.begin()
        cancelled.cancel()
        #expect(store.remembered == earlier)
    }

    @Test func aResumeTheRecorderRefusesEndsTheCaptureAndKeepsTheAudio() async {
        let recorder = LifecycleRecorder(), service = CountingService()
        recorder.onResume = { [unowned recorder] in recorder.failUnexpectedly() }
        let model = make(recorder, service)
        await model.begin()
        model.pause()
        model.resume()
        try? await Task.sleep(for: wait)
        #expect(model.phase == .stoppedUnexpectedly)
        #expect(recorder.finishes == 1)
        #expect(recorder.cleaned.isEmpty)
    }
}

// MARK: - The file really gets closed

private final class FakeWriter: AudioFileWriter {
    var isRecording = true
    var recordSucceeds = true
    private(set) var stops = 0
    var onStop: (() -> Void)?

    @discardableResult func record() -> Bool { isRecording = recordSucceeds; return recordSucceeds }
    func pause() { isRecording = false }
    func stop() { stops += 1; isRecording = false; onStop?() }
    func updateMeters() {}
    func averagePower(forChannel channelNumber: Int) -> Float { 0 }
}

@Suite("Recorder finalization")
@MainActor
struct RecorderFinalizationTests {
    private let url = FileManager.default.temporaryDirectory.appendingPathComponent("finalization-\(UUID().uuidString).m4a")

    private func service(_ writer: FakeWriter) -> AVAudioRecorderService {
        let service = AVAudioRecorderService()
        service.adopt(writer, writingTo: url)
        writer.onStop = { [unowned service] in service.writerDidFinish(successfully: true) }
        return service
    }

    @Test func aPausedRecorderIsStoppedBeforeItsFileIsMeasured() async {
        let writer = FakeWriter()
        let service = service(writer)
        service.pause()
        #expect(!writer.isRecording, "AVAudioRecorder does not call a paused recording \"recording\"")
        #expect(await service.finish()?.url == url)
        #expect(writer.stops == 1)
    }

    /// A call or Siri pauses the recorder underneath the app, which is the same state.
    @Test func aRecorderTheSystemPausedIsStoppedToo() async {
        let writer = FakeWriter()
        let service = service(writer)
        writer.isRecording = false
        _ = await service.finish()
        #expect(writer.stops == 1)
    }

    @Test func aRecorderThatAlreadyFailedIsNotWaitedFor() async {
        let writer = FakeWriter()
        let service = service(writer)
        var endings: [RecordingStop] = []
        service.onCaptureEnded = { endings.append($0) }
        writer.isRecording = false
        service.writerDidFail()
        service.writerDidFail()
        let started = ContinuousClock.now
        _ = await service.finish()
        #expect(endings == [.unexpected])
        #expect(writer.stops == 0)
        #expect(started.duration(to: .now) < .seconds(1))
    }

    @Test func anEncoderThatNeverConfirmsStillLetsTheCaptureEnd() async {
        let writer = FakeWriter()
        let service = service(writer)
        writer.onStop = nil
        service.pause()
        let finished = await service.finish()
        #expect(finished?.url == url)
        #expect(writer.stops == 1)
    }

    @Test func aResumeThatFailsIsReportedOnce() {
        let writer = FakeWriter()
        let service = service(writer)
        var endings: [RecordingStop] = []
        service.onCaptureEnded = { endings.append($0) }
        service.pause()
        writer.recordSucceeds = false
        service.resume()
        #expect(endings == [.unexpected])
    }
}

/// The lock hides a live capture. Hiding must not count as leaving it.
@Suite("Voice under the App Lock")
@MainActor
struct VoiceUnderLockTests {
    private struct Surface: View {
        var model: VoiceCaptureModel
        var isProtected: Bool
        var body: some View {
            Text("capture")
                .onDisappear { model.finishOnLeave() }
                .protectedBehindLock(isProtected)
        }
    }

    @Test func lockingAndUnlockingLeavesARecordingRunning() async throws {
        let recorder = LifecycleRecorder(), service = CountingService()
        let model = VoiceCaptureModel(recorder: recorder, service: service,
                                      retention: NoRetainedRecordingStore(), onTranscript: { _ in })
        await model.begin()
        let settle = Duration.milliseconds(300)
        #if os(iOS)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: Surface(model: model, isProtected: false))
        window.rootViewController = host
        window.isHidden = false
        try await Task.sleep(for: settle)
        // What `AppLockWindowController` does to the main window.
        host.rootView = Surface(model: model, isProtected: true)
        window.isHidden = true
        try await Task.sleep(for: settle)
        #expect(model.phase == .recording)
        window.isHidden = false
        host.rootView = Surface(model: model, isProtected: false)
        #else
        let host = NSHostingView(rootView: Surface(model: model, isProtected: false))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: settle)
        host.rootView = Surface(model: model, isProtected: true)
        try await Task.sleep(for: settle)
        #expect(model.phase == .recording)
        host.rootView = Surface(model: model, isProtected: false)
        #endif
        try await Task.sleep(for: settle)
        #expect(model.phase == .recording)
        #expect(recorder.finishes == 0)
        #expect(!recorder.canceled)
        model.done()
        try await Task.sleep(for: .milliseconds(80))
        #expect(await service.callCount() == 1)
        #if os(iOS)
        window.isHidden = true
        #endif
    }
}

// MARK: - The real recorder

/// Runs only where the host already has microphone access; otherwise it reports that it did not run.
@Suite("Real AVAudioRecorder")
@MainActor
struct RealRecorderDataSafetyTests {
    nonisolated static var microphoneGranted: Bool { AVAudioApplication.shared.recordPermission == .granted }

    private func directory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("real-recorder-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// The premise of LA-001, asked of AVFoundation itself.
    @Test(.enabled(if: RealRecorderDataSafetyTests.microphoneGranted, "Microphone access not granted to the test host"))
    func aPausedRealRecorderDoesNotCallItselfRecording() throws {
        let folder = try directory()
        defer { try? FileManager.default.removeItem(at: folder) }
        #if os(iOS)
        try AVAudioSession.sharedInstance().setCategory(.record)
        try AVAudioSession.sharedInstance().setActive(true)
        #endif
        let recorder = try AVAudioRecorder(url: folder.appendingPathComponent("probe.m4a"), settings: [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC), AVNumberOfChannelsKey: 1, AVSampleRateKey: 44_100.0,
        ])
        #expect(recorder.record())
        #expect(recorder.isRecording)
        recorder.pause()
        #expect(!recorder.isRecording)
        recorder.stop()
    }

    @Test(.enabled(if: RealRecorderDataSafetyTests.microphoneGranted, "Microphone access not granted to the test host"))
    func finishingWhilePausedProducesAMeasuredFile() async throws {
        let recorder = AVAudioRecorderService()
        let url = try recorder.start()
        defer { recorder.cleanup(url) }
        try await Task.sleep(for: .milliseconds(1200))
        recorder.pause()
        try await Task.sleep(for: .milliseconds(300))
        let finished = try #require(await recorder.finish())
        print("real paused finish: seconds=\(String(describing: finished.assetSeconds)) bytes=\(String(describing: finished.bytes))")
        #expect(finished.url == url)
        #expect(finished.isTranscribable)
        #expect((finished.assetSeconds ?? 0) > 0.5)
    }
}
