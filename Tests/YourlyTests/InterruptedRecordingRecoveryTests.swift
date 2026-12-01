import Testing
import Foundation
import AVFoundation
#if os(iOS)
@testable import Yourly
#else
@testable import AsToldMac
#endif

// A1 — a recording must survive the app being terminated during recording, finalization or upload.
// Everything here uses synthetic audio in a private directory; no real recording is read or touched.

// MARK: - Fixtures

/// A private directory per test, so recovery never sees another test's files or the app's own.
private func scratch() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("a1-recovery-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func recordingURL(in directory: URL, stem: String = UUID().uuidString, ext: String) -> URL {
    directory.appendingPathComponent("\(AVAudioRecorderService.tempPrefix)\(stem)").appendingPathExtension(ext)
}

/// Writes `seconds` of a quiet tone. With `leaveOpen`, returns a byte copy taken while the writer was
/// still open — exactly what a process killed at that instant leaves on disk.
@discardableResult
private func writeAudio(_ url: URL, seconds: Double, settings: [String: Any], leaveOpen: Bool = false) throws -> URL {
    let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    let staging = leaveOpen ? url.deletingLastPathComponent()
        .appendingPathComponent("staging-\(UUID().uuidString).\(url.pathExtension)") : url
    let file = try AVAudioFile(forWriting: staging, settings: settings,
                               commonFormat: .pcmFormatFloat32, interleaved: false)
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_410)!
    buffer.frameLength = 4_410
    var phase: Float = 0
    for _ in 0..<Int(seconds * 10) {
        for i in 0..<4_410 { buffer.floatChannelData![0][i] = sin(phase) * 0.2; phase += 0.06 }
        try file.write(from: buffer)
    }
    if leaveOpen {
        try FileManager.default.copyItem(at: staging, to: url)
        file.close()
        try? FileManager.default.removeItem(at: staging)
    } else {
        file.close()
    }
    return url
}

private var pcmSettings: [String: Any] { [
    AVFormatIDKey: Int(kAudioFormatLinearPCM), AVSampleRateKey: 44_100.0, AVNumberOfChannelsKey: 1,
    AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
] }

private var aacSettings: [String: Any] { [
    AVFormatIDKey: Int(kAudioFormatMPEG4AAC), AVSampleRateKey: 44_100.0, AVNumberOfChannelsKey: 1,
] }

private func setLastWritten(_ url: URL, _ date: Date) throws {
    try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
}

private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

/// A remembered slot with no `UserDefaults` behind it.
private final class SlotStore: RetainedRecordingStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var value: RetainedVoiceRecording?
    init(_ value: RetainedVoiceRecording? = nil) { self.value = value }
    var remembered: RetainedVoiceRecording? { lock.withLock { value } }
    func remember(_ recording: RetainedVoiceRecording) { lock.withLock { value = recording } }
    func forget() { lock.withLock { value = nil } }
}

// MARK: - The premise

/// Why A1 changed the capture format. If either of these ever stops being true, the design has to be
/// looked at again — not the test.
@MainActor
struct InterruptedRecordingPremiseTests {

    @Test func anAACFileCutOffMidWriteHoldsNothing() throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let url = try writeAudio(recordingURL(in: dir, ext: "m4a"), seconds: 2, settings: aacSettings, leaveOpen: true)
        #expect(RecordingEncoder.recordedSeconds(url) == nil || RecordingEncoder.recordedSeconds(url) == 0)
    }

    @Test func aPCMCaptureCutOffMidWriteKeepsItsAudio() throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let url = try writeAudio(recordingURL(in: dir, ext: "caf"), seconds: 2, settings: pcmSettings, leaveOpen: true)
        let seconds = try #require(RecordingEncoder.recordedSeconds(url))
        #expect(seconds > 1.5, "only \(seconds)s of 2s survived")
    }

    @Test func theCaptureFormatIsTheCrashTolerantOne() {
        #expect(AVAudioRecorderService.captureExtension == "caf")
        #expect(AVAudioRecorderService.captureSettings[AVFormatIDKey] as? Int == Int(kAudioFormatLinearPCM))
    }
}

// MARK: - Launch recovery

@MainActor
struct InterruptedRecordingRecoveryTests {
    let now = Date()

    @Test func aRecordingATerminatedProcessLeftIsOfferedBackNotDeleted() throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let url = try writeAudio(recordingURL(in: dir, ext: "caf"), seconds: 2, settings: pcmSettings, leaveOpen: true)
        let written = now.addingTimeInterval(-600)
        try setLastWritten(url, written)
        let store = SlotStore()

        let outcome = InterruptedRecordingRecovery.recover(store: store, directory: dir, now: now)
        AVAudioRecorderService.purgeAbandonedRecordings(in: dir, now: now, keeping: outcome.spared)

        let offered = try #require(outcome.offered)
        #expect(offered.url.lastPathComponent == url.lastPathComponent)
        #expect(offered.origin == .interrupted)
        // The 24 hours run from when the audio was last written, never from "now".
        #expect(abs(offered.retainedAt.timeIntervalSince(written)) < 1)
        #expect(store.remembered?.url.lastPathComponent == url.lastPathComponent)
        #expect(exists(url), "the sweep deleted the recording recovery had just kept")
    }

    @Test func aCaptureThatHoldsNoAudioIsStillSwept() throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let garbage = recordingURL(in: dir, ext: "m4a")
        try Data("not audio".utf8).write(to: garbage)
        let short = try writeAudio(recordingURL(in: dir, ext: "caf"), seconds: 0.5, settings: pcmSettings)
        let store = SlotStore()

        let outcome = InterruptedRecordingRecovery.recover(store: store, directory: dir, now: now)
        AVAudioRecorderService.purgeAbandonedRecordings(in: dir, now: now, keeping: outcome.spared)

        #expect(outcome.offered == nil)
        #expect(store.remembered == nil)
        #expect(!exists(garbage))
        #expect(!exists(short), "under the one-second minimum is the existing no-speech rule")
    }

    @Test func aRecordingPastItsTwentyFourHoursGoes() throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let url = try writeAudio(recordingURL(in: dir, ext: "caf"), seconds: 2, settings: pcmSettings)
        try setLastWritten(url, now.addingTimeInterval(-TimeInterval(VoiceLimits.retryLifetimeSeconds) - 1))

        let outcome = InterruptedRecordingRecovery.recover(store: SlotStore(), directory: dir, now: now)
        AVAudioRecorderService.purgeAbandonedRecordings(in: dir, now: now, keeping: outcome.spared)

        #expect(outcome.offered == nil)
        #expect(!exists(url))
    }

    @Test func aFileThatCannotBeReadIsNeverDeletedForIt() throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let url = try writeAudio(recordingURL(in: dir, ext: "caf"), seconds: 2, settings: pcmSettings)
        let store = SlotStore()

        // As if file protection kept it closed: the launch happened while the device was locked.
        let outcome = InterruptedRecordingRecovery.recover(store: store, directory: dir, now: now,
                                                           assessing: { _, _ in .unreadable })
        AVAudioRecorderService.purgeAbandonedRecordings(in: dir, now: now, keeping: outcome.spared)

        #expect(outcome.offered == nil, "nothing can be offered that could not be checked")
        #expect(store.remembered == nil)
        #expect(exists(url))
    }

    @Test func theOneSlotIsNotTakenFromARecordingAlreadyInIt() throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let kept = try writeAudio(recordingURL(in: dir, ext: "m4a"), seconds: 2, settings: aacSettings)
        let earlier = RetainedVoiceRecording(url: kept, retainedAt: now.addingTimeInterval(-60), origin: .note)
        let store = SlotStore(earlier)
        let survivor = try writeAudio(recordingURL(in: dir, ext: "caf"), seconds: 2, settings: pcmSettings)

        let outcome = InterruptedRecordingRecovery.recover(store: store, directory: dir, now: now)
        AVAudioRecorderService.purgeAbandonedRecordings(in: dir, now: now, keeping: outcome.spared)

        #expect(outcome.offered?.url.lastPathComponent == kept.lastPathComponent)
        #expect(store.remembered?.origin == .note, "recovery replaced a recording the user could still retry")
        #expect(exists(kept))
        #expect(exists(survivor), "a second survivor waits for a later launch, inside its own 24 hours")

        // The user deals with the first one; the next launch offers the second.
        store.forget()
        try FileManager.default.removeItem(at: kept)
        let next = InterruptedRecordingRecovery.recover(store: store, directory: dir, now: now)
        #expect(next.offered?.url.lastPathComponent == survivor.lastPathComponent)
    }

    @Test func aFinishedEncodeIsPreferredOverTheCaptureItCameFrom() throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let stem = UUID().uuidString
        let capture = try writeAudio(recordingURL(in: dir, stem: stem, ext: "caf"), seconds: 2, settings: pcmSettings)
        let upload = try RecordingEncoder.encodeNow(capture)

        let outcome = InterruptedRecordingRecovery.recover(store: SlotStore(), directory: dir, now: now)

        #expect(outcome.offered?.url.lastPathComponent == upload.lastPathComponent)
        #expect(!exists(capture))
        #expect(exists(upload))
    }

    @Test func anEncodeCutOffMidWayFallsBackToTheCapture() throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let stem = UUID().uuidString
        let capture = try writeAudio(recordingURL(in: dir, stem: stem, ext: "caf"), seconds: 2, settings: pcmSettings)
        let partial = recordingURL(in: dir, stem: stem, ext: "m4a")
        try writeAudio(partial, seconds: 1, settings: aacSettings, leaveOpen: true)

        let outcome = InterruptedRecordingRecovery.recover(store: SlotStore(), directory: dir, now: now)

        #expect(outcome.offered?.url.lastPathComponent == capture.lastPathComponent)
        #expect(exists(capture))
        #expect(!exists(partial))
    }

    @Test func aBuildThatRemembersNothingStillDeletesNothingRecoverable() throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let url = try writeAudio(recordingURL(in: dir, ext: "caf"), seconds: 2, settings: pcmSettings)

        let outcome = InterruptedRecordingRecovery.recover(store: NoRetainedRecordingStore(), directory: dir, now: now)
        AVAudioRecorderService.purgeAbandonedRecordings(in: dir, now: now, keeping: outcome.spared)

        #expect(outcome.offered == nil)
        #expect(exists(url))
    }

    @Test func otherFilesInTheDirectoryAreNeverTouched() throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let other = dir.appendingPathComponent("someone-else.caf")
        try writeAudio(other, seconds: 2, settings: pcmSettings)

        let outcome = InterruptedRecordingRecovery.recover(store: SlotStore(), directory: dir, now: now)
        AVAudioRecorderService.purgeAbandonedRecordings(in: dir, now: now, keeping: outcome.spared)

        #expect(outcome.offered == nil)
        #expect(exists(other))
    }
}

// MARK: - The capture: encode before upload, and never two sends

/// Hands back a real PCM capture, as `AVAudioRecorderService` now does.
@MainActor
private final class CaptureRecorder: AudioRecording {
    var level: Float { 0 }
    var onCaptureEnded: ((RecordingStop) -> Void)?
    var isCapturing: Bool { false }
    let url: URL
    private(set) var canceled = false
    init(url: URL) { self.url = url }
    func requestPermission() async -> Bool { true }
    func start() throws -> URL { url }
    func pause() {}
    func resume() {}
    func finish() async -> FinishedRecording? {
        FinishedRecording(url: url, assetSeconds: RecordingEncoder.recordedSeconds(url),
                          bytes: (try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? Int)
    }
    func cancel() { canceled = true; try? FileManager.default.removeItem(at: url) }
    func cleanup(_ url: URL) { try? FileManager.default.removeItem(at: url) }
}

/// Records what it was sent, and can be told to wait or fail.
private final class InspectingService: TranscriptionService, @unchecked Sendable {
    private let lock = NSLock()
    private var _sent: [URL] = []
    private var _readable: [Bool] = []
    let offDevice: Bool
    let delay: Duration
    let result: Result<TranscriptionResult, TranscriptionError>

    init(offDevice: Bool = false, delay: Duration = .zero,
         result: Result<TranscriptionResult, TranscriptionError> = .success(TranscriptionResult(text: "words", detectedLanguages: []))) {
        self.offDevice = offDevice; self.delay = delay; self.result = result
    }
    var sendsAudioOffDevice: Bool { offDevice }
    var sent: [URL] { lock.withLock { _sent } }
    var sentWasReadableAudio: [Bool] { lock.withLock { _readable } }

    func transcribe(audioURL: URL, requestID: UUID) async throws -> TranscriptionResult {
        let readable = (RecordingEncoder.recordedSeconds(audioURL) ?? 0) > 0
        lock.withLock { _sent.append(audioURL); _readable.append(readable) }
        if delay > .zero { try? await Task.sleep(for: delay) }
        return try result.get()
    }
}

private struct Consent: TranscriptionConsentStoring {
    final class Box: @unchecked Sendable { var granted: Bool; init(_ g: Bool) { granted = g } }
    let box: Box
    init(_ granted: Bool) { box = Box(granted) }
    var hasConsented: Bool { box.granted }
    func grant() { box.granted = true }
}

@MainActor
private func waitUntil(_ model: VoiceCaptureModel, timeout: Duration = .seconds(5),
                       _ done: (VoiceCaptureModel.Phase) -> Bool) async {
    let start = ContinuousClock.now
    while !done(model.phase), start.duration(to: .now) < timeout {
        try? await Task.sleep(for: .milliseconds(20))
    }
}

@MainActor
struct EncodedUploadTests {

    @Test func theCaptureIsSentAsTheUsualAACUploadAndBothFilesGoOnSuccess() async throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let capture = try writeAudio(recordingURL(in: dir, ext: "caf"), seconds: 2, settings: pcmSettings)
        let service = InspectingService()
        var text: [String] = []
        let model = VoiceCaptureModel(recorder: CaptureRecorder(url: capture), service: service,
                                      consent: Consent(true), retention: SlotStore(),
                                      onTranscript: { text.append($0) })
        await model.begin()
        model.done()
        await waitUntil(model) { $0 == .idle }

        #expect(text == ["words"])
        #expect(service.sent.map(\.pathExtension) == ["m4a"])
        #expect(service.sentWasReadableAudio == [true], "the upload was not a complete, measurable file")
        #expect(!exists(capture))
        #expect(!exists(RecordingEncoder.uploadURL(for: capture)))
    }

    @Test func aFailedSendKeepsTheEncodedRecordingAndRemembersIt() async throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let capture = try writeAudio(recordingURL(in: dir, ext: "caf"), seconds: 2, settings: pcmSettings)
        let store = SlotStore()
        let model = VoiceCaptureModel(recorder: CaptureRecorder(url: capture),
                                      service: InspectingService(result: .failure(.offline)),
                                      consent: Consent(true), retention: store, onTranscript: { _ in })
        await model.begin()
        model.done()
        await waitUntil(model) { if case .failed = $0 { return true }; return false }

        let upload = RecordingEncoder.uploadURL(for: capture)
        #expect(model.retainedRecording?.url == upload)
        #expect(store.remembered?.url.lastPathComponent == upload.lastPathComponent)
        #expect(exists(upload))
        #expect(!exists(capture), "two copies of one recording were left behind")
    }

    @Test func aCaptureThatCannotBeEncodedIsKeptForRetry() async throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let capture = recordingURL(in: dir, ext: "caf")
        try Data(repeating: 1, count: 4_096).write(to: capture)
        let recorder = CaptureRecorder(url: capture)
        let service = InspectingService()
        let model = VoiceCaptureModel(recorder: recorder, service: service, consent: Consent(true),
                                      retention: SlotStore(), onTranscript: { _ in })
        // Measured as unreadable, but non-empty after a long-enough clock: kept, not deleted.
        await model.begin()
        try await Task.sleep(for: .milliseconds(1_100))
        model.done()
        await waitUntil(model) { $0 == .stoppedUnexpectedly }
        model.transcribeCaptured()
        await waitUntil(model) { if case .failed = $0 { return true }; return false }

        #expect(service.sent.isEmpty, "something unencodable was uploaded")
        #expect(model.retainedRecording?.url == capture)
        #expect(exists(capture))
    }

    @Test func cancellingAfterTheEncodeDeletesTheUploadToo() async throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let capture = try writeAudio(recordingURL(in: dir, ext: "caf"), seconds: 2, settings: pcmSettings)
        let service = InspectingService(delay: .seconds(2))
        let model = VoiceCaptureModel(recorder: CaptureRecorder(url: capture), service: service,
                                      consent: Consent(true), retention: SlotStore(), onTranscript: { _ in })
        await model.begin()
        model.done()
        let upload = RecordingEncoder.uploadURL(for: capture)
        let start = ContinuousClock.now
        while service.sent.isEmpty, start.duration(to: .now) < .seconds(5) { try await Task.sleep(for: .milliseconds(20)) }

        model.cancel()

        #expect(!exists(upload), "a cancelled recording would be offered back at the next launch")
        #expect(!exists(capture))
    }

    @Test func leavingWhileEncodingKeepsOneRememberedRecording() async throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let capture = try writeAudio(recordingURL(in: dir, ext: "caf"), seconds: 180, settings: pcmSettings)
        let store = SlotStore()
        let service = InspectingService()
        let model = VoiceCaptureModel(recorder: CaptureRecorder(url: capture), service: service,
                                      consent: Consent(true), retention: store, origin: .note, onTranscript: { _ in })
        await model.begin()
        model.done()
        for _ in 0..<10_000 where model.phase != .transcribing { await Task.yield() }
        #expect(model.phase == .transcribing)
        #expect(service.sent.isEmpty, "precondition: the encode should still be running")
        model.finishOnLeave()            // Back, mid-upload: claim the recording, abandon the attempt
        try await Task.sleep(for: .seconds(2))

        let remembered = try #require(store.remembered)
        #expect(exists(dir.appendingPathComponent(remembered.url.lastPathComponent)),
                "the remembered recording is not the one on disk")
        #expect(service.sent.isEmpty, "an abandoned attempt was sent after its encode finished")
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasPrefix(AVAudioRecorderService.tempPrefix) }
        #expect(files.count == 1, "expected exactly one copy, found \(files)")
    }
}

@MainActor
struct RecoveredRecordingConsentTests {

    @Test func aRecordingRecoveredAfterTerminationAsksForTheDisclosureBeforeSending() async throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let capture = try writeAudio(recordingURL(in: dir, ext: "caf"), seconds: 2, settings: pcmSettings)
        let recording = RetainedVoiceRecording(url: capture, retainedAt: .now, origin: .interrupted)
        let service = InspectingService(offDevice: true)
        let consent = Consent(false)
        let model = VoiceCaptureModel(recovering: recording, service: service, consent: consent,
                                      allowance: AlwaysAvailableVoiceAllowance(), retention: SlotStore(recording),
                                      onTranscript: { _ in })

        model.retry()
        #expect(model.phase == .needsConsent)
        try await Task.sleep(for: .milliseconds(200))
        #expect(service.sent.isEmpty, "recovered audio left the device before the disclosure was accepted")

        model.grantConsent()
        await waitUntil(model) { $0 == .idle }
        #expect(service.sent.count == 1)
        #expect(consent.hasConsented)
    }

    @Test func aRecordingKeptAfterAFailedSendIsNotAskedAboutTwice() async throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let kept = try writeAudio(recordingURL(in: dir, ext: "m4a"), seconds: 2, settings: aacSettings)
        let recording = RetainedVoiceRecording(url: kept, retainedAt: .now, origin: .quickVoice)
        let service = InspectingService(offDevice: true)
        let model = VoiceCaptureModel(recovering: recording, service: service,
                                      allowance: AlwaysAvailableVoiceAllowance(), retention: SlotStore(recording),
                                      onTranscript: { _ in })
        model.retry()
        await waitUntil(model) { $0 == .idle }
        #expect(service.sent.count == 1)
    }

    @Test func tappingTranscribeTwiceSendsOnce() async throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let kept = try writeAudio(recordingURL(in: dir, ext: "m4a"), seconds: 2, settings: aacSettings)
        let recording = RetainedVoiceRecording(url: kept, retainedAt: .now, origin: .interrupted)
        let service = InspectingService(delay: .milliseconds(400))
        let model = VoiceCaptureModel(recovering: recording, service: service, consent: Consent(true),
                                      allowance: AlwaysAvailableVoiceAllowance(), retention: SlotStore(recording),
                                      onTranscript: { _ in })
        model.retry()
        model.retry()
        try await Task.sleep(for: .milliseconds(100))
        model.retry()
        await waitUntil(model) { $0 == .idle }
        #expect(service.sent.count == 1, "one recording was sent \(service.sent.count) times")
    }

    @Test func theInterruptedOfferSaysWhatHappened() {
        #expect(VoiceErrorCopy.recoveryTitle(for: .interrupted) != VoiceErrorCopy.recoveryTitle)
        #expect(VoiceErrorCopy.recoverySendLabel(for: .interrupted) == VoiceErrorCopy.transcribeCapturedLabel)
        #expect(VoiceErrorCopy.recoveryNotice(for: .interrupted) != nil)
        #expect(VoiceErrorCopy.recoveryNotice(for: .quickVoice) == nil)
    }
}

// MARK: - The real recorder

/// The whole premise, asked of `AVAudioRecorder` itself: what is on disk *while it is still recording*
/// is what a terminated process leaves. Runs only where the host already has microphone access.
@Suite("Real recorder survives termination", .serialized)
@MainActor
struct RealRecorderTerminationTests {
    nonisolated static var microphoneGranted: Bool { AVAudioApplication.shared.recordPermission == .granted }

    /// The baseline A1 replaced: the old AAC `.m4a` capture, copied at the same instant, holds nothing.
    @Test(.enabled(if: RealRecorderTerminationTests.microphoneGranted, "Microphone access not granted to the test host"))
    func theOldAACCaptureMidRecordingWasUnrecoverable() async throws {
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        #if os(iOS)
        try AVAudioSession.sharedInstance().setCategory(.record)
        try AVAudioSession.sharedInstance().setActive(true)
        #endif
        let url = dir.appendingPathComponent("old-format.m4a")
        let recorder = try AVAudioRecorder(url: url, settings: RecordingEncoder.uploadSettings)
        #expect(recorder.record())
        try await Task.sleep(for: .milliseconds(2_500))
        let snapshot = dir.appendingPathComponent("snapshot.m4a")
        try FileManager.default.copyItem(at: url, to: snapshot)
        recorder.stop()
        let seconds = RecordingEncoder.recordedSeconds(snapshot)
        print("old AAC mid-recording snapshot: seconds=\(String(describing: seconds))")
        #expect(seconds == nil || seconds == 0)
    }

    @Test(.enabled(if: RealRecorderTerminationTests.microphoneGranted, "Microphone access not granted to the test host"))
    func whatARealRecorderHasWrittenMidRecordingIsRecoverable() async throws {
        let recorder = AVAudioRecorderService()
        let url = try recorder.start()
        defer { recorder.cleanup(url); try? FileManager.default.removeItem(at: RecordingEncoder.uploadURL(for: url)) }
        try await Task.sleep(for: .milliseconds(2_500))

        // The instant of the crash: copy the bytes while the recorder still has the file open.
        let dir = try scratch(); defer { try? FileManager.default.removeItem(at: dir) }
        let snapshot = dir.appendingPathComponent(url.lastPathComponent)
        try FileManager.default.copyItem(at: url, to: snapshot)
        let seconds = RecordingEncoder.recordedSeconds(snapshot)
        print("real recorder mid-recording snapshot: seconds=\(String(describing: seconds))")
        #expect(url.pathExtension == "caf")
        #expect((seconds ?? 0) >= 1.0, "a crash now would lose the recording")

        let outcome = InterruptedRecordingRecovery.recover(store: SlotStore(), directory: dir)
        #expect(outcome.offered != nil, "recovery did not offer back what the recorder had written")

        let finished = try #require(await recorder.finish())
        #expect(finished.isTranscribable)
        let upload = try await RecordingEncoder.encode(finished.url)
        #expect((RecordingEncoder.recordedSeconds(upload) ?? 0) >= 2.0)
    }
}
