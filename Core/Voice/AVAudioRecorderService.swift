import Foundation
import AVFoundation
#if os(macOS)
import AppKit
#endif

/// The parts of `AVAudioRecorder` that decide whether a recording's file gets closed. A seam so the
/// finalization order can be proven without a microphone.
protocol AudioFileWriter: AnyObject {
    var isRecording: Bool { get }
    @discardableResult func record() -> Bool
    func pause()
    func stop()
    func updateMeters()
    func averagePower(forChannel channelNumber: Int) -> Float
}

extension AVAudioRecorder: AudioFileWriter {}

/// Real recorder: AVAudioRecorder → temporary mono AAC `.m4a` with a random name in the app's
/// temp dir, file-protected. Temp audio never goes to Photos/Documents and is deleted on
/// cancel/cleanup (RULES.md §3, docs/04-voice-transcription.md §6–7).
///
/// **One recorder for iPhone and Mac** (M4.1, `docs/11-unified-mac-ios.md`). Everything that decides
/// whether a user's words survive — finalization, measurement, the unexpected-stop report, the sweep —
/// is shared. Only the *sources* of an interruption differ: iOS has an audio session that reports
/// calls, Siri, and route changes; macOS has no session, so the Mac listens for the recording input
/// disconnecting and for the system going to sleep. Both arrive at the same `.interrupted` ending,
/// which finishes safely and never discards (`docs/10-voice-v2.md` §14).
@MainActor
final class AVAudioRecorderService: NSObject, AudioRecording {
    /// Prefix for every temporary recording, so an abandoned file is identifiable at launch.
    nonisolated static let tempPrefix = "rec-"

    /// What the microphone writes: 16-bit mono PCM in a `.caf`, at the sample rate the app always
    /// recorded at. Chosen because it survives the process being killed mid-sentence — an AAC `.m4a`
    /// does not (`RecordingEncoder`). It is encoded to the usual `.m4a` just before upload.
    nonisolated static let captureExtension = "caf"
    static let captureSettings: [String: Any] = [
        AVFormatIDKey: Int(kAudioFormatLinearPCM),
        AVNumberOfChannelsKey: 1,
        AVSampleRateKey: 44_100.0,
        AVLinearPCMBitDepthKey: 16,
        AVLinearPCMIsFloatKey: false,
        AVLinearPCMIsBigEndianKey: false,
        AVLinearPCMIsNonInterleaved: false,
    ]

    /// Every extension a temporary recording can have: the capture, and the upload encoded from it.
    nonisolated static let recordingExtensions: Set<String> = [captureExtension, "m4a"]

    /// Whether a file in the temporary directory is one of As Told's recordings.
    nonisolated static func isTemporaryRecording(_ url: URL) -> Bool {
        url.lastPathComponent.hasPrefix(tempPrefix) && recordingExtensions.contains(url.pathExtension.lowercased())
    }

    /// How long `finish()` will wait for the encoder to confirm it has closed the file.
    ///
    /// A **liveness** bound, not a settling delay, and the difference matters. Correctness here does
    /// not rest on this number: what makes the file safe to send is that it was *measured*
    /// afterwards, and an unmeasurable container is refused whether it arrived late or on time. This
    /// exists only so that a delegate callback that never comes — a class of AVFoundation failure
    /// nobody can rule out from here — leaves the user on a failure screen instead of on
    /// "Transcribing…" forever.
    static let finalizationDeadline: Duration = .seconds(3)

    private var recorder: AudioFileWriter?
    private var currentURL: URL?
    private var interruptionObserver: NSObjectProtocol?
    private var routeObserver: NSObjectProtocol?
    #if os(macOS)
    /// The input the recording opened on, so a disconnect of some *other* microphone is not mistaken
    /// for this one going away.
    private var inputDeviceID: String?
    #endif

    /// Resumed when the encoder confirms the file is closed. `finish()` waits on it.
    private var finalization: CheckedContinuation<Void, Never>?
    /// Whether the stop now in progress is one this class asked for. A delegate finish that arrives
    /// while this is false is the recorder stopping on its own, which is the whole point of Fix 1.
    private var isFinishing = false
    /// So an encode error followed by a finish callback reports one ending rather than two.
    private var hasReportedUnexpectedStop = false
    /// The encoder has said it is finished, so there is nothing left to stop or wait for.
    private var hasWriterFinished = false

    var onCaptureEnded: ((RecordingStop) -> Void)?

    var isCapturing: Bool { recorder?.isRecording ?? false }

    func requestPermission() async -> Bool {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return true
        case .denied: return false
        case .undetermined:
            return await AVAudioApplication.requestRecordPermission()
        @unknown default:
            return false
        }
    }

    func start() throws -> URL {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        // `.record` (not `.playAndRecord`): the app never plays audio back, and the narrower
        // category keeps AirPods out of the low-quality bidirectional call route.
        try session.setCategory(.record, mode: .default, options: [])
        try session.setActive(true)
        #endif

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Self.tempPrefix)\(UUID().uuidString)")
            .appendingPathExtension(Self.captureExtension)

        let recorder = try AVAudioRecorder(url: url, settings: Self.captureSettings)
        recorder.isMeteringEnabled = true
        // The recorder now has somewhere to report to. Without this the app could not tell a
        // finished recording from a failed one, and an encoder that died mid-thought went on being
        // drawn as "Listening" with a live timer over it.
        recorder.delegate = self
        guard recorder.record() else { throw TranscriptionError.serviceUnavailable }

        #if os(iOS)
        // Protect the temp file at rest.
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path
        )
        #else
        // macOS has no per-file data protection class. The file lives in the sandbox container's own
        // temporary directory, which no other app can read, and is owner-only on disk.
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600], ofItemAtPath: url.path
        )
        #endif

        adopt(recorder, writingTo: url)
        observeInterruptions()
        observeRouteChanges()
        return url
    }

    /// Take charge of a writer that has begun recording into `url`.
    func adopt(_ writer: AudioFileWriter, writingTo url: URL) {
        recorder = writer
        currentURL = url
        isFinishing = false
        hasReportedUnexpectedStop = false
        hasWriterFinished = false
    }

    /// `AVAudioRecorder.pause()` holds the file open, and `record()` continues writing into it — so a
    /// paused-and-resumed capture is one container whose duration is the audio actually recorded, which
    /// is what the relay measures and what `docs/10-voice-v2.md` §5 requires. Nothing is concatenated,
    /// because nothing is ever split.
    func pause() {
        recorder?.pause()
    }

    /// A recorder that cannot reopen the microphone has ended the capture, whatever the app believes.
    func resume() {
        guard let recorder, !recorder.record() else { return }
        reportUnexpectedStop()
    }

    /// Close the recorder, wait for the encoder to say so, and measure what it left behind.
    ///
    /// The order is the invariant: **stop → confirmed → deactivate → measure → (caller) upload**.
    /// It used to be stop-and-return, with the audio session torn down in the same breath as the
    /// encoder was told to finish, and the file read by the uploader microseconds later. Nothing in
    /// that sequence ever established that the container was complete.
    func finish() async -> FinishedRecording? {
        endSessionObservation()
        guard let recorder, let url = currentURL else { return nil }

        // Only the encoder's own report means the file is closed. `isRecording` cannot answer that:
        // it is false while paused, by the user or by a call, and an open file with no `stop()` has
        // no container to measure (LA-001). If the system already stopped it without saying so,
        // `stop()` does nothing and the deadline ends the wait.
        if !hasWriterFinished {
            isFinishing = true
            await withCheckedContinuation { continuation in
                finalization = continuation
                recorder.stop()
                startFinalizationDeadline()
            }
        }

        self.recorder = nil
        isFinishing = false
        // Only now: deactivating the session while the encoder is still flushing is the ordering
        // most likely to truncate the container it is about to be asked for.
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
        return await Self.measure(url)
    }

    func cancel() {
        endSessionObservation()
        isFinishing = true
        recorder?.stop()
        resolveFinalization()
        if let url = currentURL { cleanup(url) }
        recorder = nil
        currentURL = nil
        isFinishing = false
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    func cleanup(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
        if currentURL == url { currentURL = nil }
    }

    var level: Float {
        guard let recorder else { return 0 }
        recorder.updateMeters()
        // Map dBFS (~ -60...0) to 0...1.
        let power = recorder.averagePower(forChannel: 0)
        let clamped = max(-60, min(0, power))
        return (clamped + 60) / 60
    }

    // MARK: - Finalization

    /// Measure the finished container the same way the relay will.
    ///
    /// `assetSeconds == nil` means the file carries no usable duration — the moov box never landed,
    /// or nothing was ever encoded into it. That is not a recording, and the caller is expected to
    /// treat it as one that captured nothing rather than spend an upload learning the same thing.
    private static func measure(_ url: URL) async -> FinishedRecording {
        let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? Int
        let seconds = try? await AVURLAsset(url: url).load(.duration).seconds
        guard let seconds, seconds.isFinite, seconds > 0 else {
            return FinishedRecording(url: url, assetSeconds: nil, bytes: bytes)
        }
        return FinishedRecording(url: url, assetSeconds: seconds, bytes: bytes)
    }

    /// Bound the wait described on `finalizationDeadline`. Resolving early is safe: the measurement
    /// that follows is what decides whether the file may be sent.
    private func startFinalizationDeadline() {
        Task { [weak self] in
            try? await Task.sleep(for: Self.finalizationDeadline)
            self?.resolveFinalization()
        }
    }

    /// Resume the finalization wait exactly once.
    private func resolveFinalization() {
        guard let finalization else { return }
        self.finalization = nil
        finalization.resume()
    }

    /// The encoder's account of a finish. One this class asked for releases `finish()` to go and
    /// measure the file; one nobody asked for is the recorder ending the capture on its own.
    func writerDidFinish(successfully: Bool) {
        hasWriterFinished = true
        resolveFinalization()
        if !successfully || !isFinishing { reportUnexpectedStop() }
    }

    func writerDidFail() {
        hasWriterFinished = true
        resolveFinalization()
        reportUnexpectedStop()
    }

    /// The recorder stopped and nobody asked it to. Report it once, as its own kind of ending.
    private func reportUnexpectedStop() {
        guard !isFinishing, !hasReportedUnexpectedStop, recorder != nil else { return }
        hasReportedUnexpectedStop = true
        onCaptureEnded?(.unexpected)
    }

    #if os(iOS)
    // MARK: - Interruptions

    /// A phone call or Siri stops the recorder for us. Rather than losing what was already spoken,
    /// hand control back to the capture model so it can finish with the audio captured so far.
    ///
    /// Only `.began` is acted on. An interruption that has *ended* deliberately does nothing: the
    /// microphone is never reopened without the user asking for it (`docs/10-voice-v2.md` §14), and a
    /// capture that resumed itself after a phone call would be recording a room nobody meant to record.
    private func observeInterruptions() {
        endInterruptionObservation()
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
            MainActor.assumeIsolated {
                guard let self, self.recorder != nil else { return }
                self.onCaptureEnded?(.interrupted)
            }
        }
    }

    private func endInterruptionObservation() {
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
        interruptionObserver = nil
    }

    // MARK: - Audio routes

    /// AirPods connecting or disconnecting, a headset unplugged, the system moving the input
    /// (`docs/10-voice-v2.md` §14).
    ///
    /// The policy is `AudioRouteChange`'s, not this method's: all this one does is read the
    /// notification, ask, and — where the answer is "check again once this has settled" — go and
    /// check. Losing the input the recording was using finishes the capture through the same path a
    /// phone call takes: the audio recorded so far is already on disk, and it goes on to
    /// transcription rather than being thrown away. Everything else is left alone, so one continuous
    /// container stays one continuous container.
    ///
    /// **The route is in transition while this notification is being delivered.** A snapshot of
    /// `currentRoute.inputs` taken here reports an empty list for an instant during changes the
    /// recording survives perfectly well, and treating that instant as proof the microphone is gone
    /// ends captures that had no reason to end. So an empty read is a question, not an answer.
    private func observeRouteChanges() {
        endRouteObservation()
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            let system = raw.flatMap(AVAudioSession.RouteChangeReason.init(rawValue:)) ?? .unknown
            let reason = AudioRouteChange.Reason(system)
            let hasInput = !AVAudioSession.sharedInstance().currentRoute.inputs.isEmpty
            MainActor.assumeIsolated {
                guard let self, self.recorder != nil else { return }
                switch AudioRouteChange.decision(for: reason, hasInput: hasInput) {
                case .keepRecording:
                    return
                case .finishSafely:
                    self.onCaptureEnded?(.interrupted)
                case .confirmInputLoss:
                    self.confirmInputLoss()
                }
            }
        }
    }

    /// Ask the session, not the transition, whether there is still a microphone.
    ///
    /// Two settled facts rather than one transient one, and either is enough to keep recording:
    ///
    /// - `isInputAvailable` is a property of the **session**, not a snapshot of a route mid-change.
    ///   It answers the question the empty route list only appeared to answer.
    /// - `recorder.isRecording` is the recording itself still being open. A recorder that AVFoundation
    ///   has actually torn down reports `false` here — and if it does, the delegate has already said
    ///   so through `reportUnexpectedStop()`, so this path does not need to guess about it either.
    ///
    /// Deliberately no delay and no retry loop. If the input is genuinely gone, both of these are
    /// already false; if it is not, waiting would only postpone the same answer.
    private func confirmInputLoss() {
        let session = AVAudioSession.sharedInstance()
        guard !session.isInputAvailable, !(recorder?.isRecording ?? false) else { return }
        onCaptureEnded?(.interrupted)
    }

    private func endRouteObservation() {
        if let routeObserver {
            NotificationCenter.default.removeObserver(routeObserver)
        }
        routeObserver = nil
    }

    #else
    // MARK: - Interruptions (macOS)

    /// The Mac has no audio session to report calls, Siri, or route changes, so it listens for the two
    /// things that actually take a Mac's microphone away mid-thought:
    ///
    /// - **The input the recording opened on disconnects** — AirPods leaving, a USB microphone pulled.
    ///   The same fact as iOS's `.oldDeviceUnavailable`, so it reaches the same policy
    ///   (`AudioRouteChange.decision(for: .inputDeviceLost, …)` → finish safely). A *new* device
    ///   appearing is deliberately not observed: it never ends a recording on iPhone either.
    /// - **The system going to sleep.** A closed lid suspends capture; what was said before it closed
    ///   goes on to transcription, exactly as backgrounding does on iPhone.
    ///
    /// Losing app focus is **not** an interruption on the Mac. Recording while you glance at another
    /// window is ordinary Mac behaviour, and the microphone stays the user's to stop.
    private func observeInterruptions() {
        endInterruptionObservation()
        inputDeviceID = AVCaptureDevice.default(for: .audio)?.uniqueID
        interruptionObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.recorder != nil else { return }
                self.onCaptureEnded?(.interrupted)
            }
        }
    }

    private func endInterruptionObservation() {
        if let interruptionObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(interruptionObserver)
        }
        interruptionObserver = nil
    }

    private func observeRouteChanges() {
        endRouteObservation()
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVCaptureDevice.wasDisconnectedNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let lostID = (note.object as? AVCaptureDevice)?.uniqueID
            MainActor.assumeIsolated {
                guard let self, self.recorder != nil else { return }
                // Only the microphone this recording is using. Unknown on both sides means the
                // system could not say which input it opened on, and a disconnect is then treated as
                // the conservative case: finish with what was captured.
                let reason: AudioRouteChange.Reason =
                    (self.inputDeviceID == nil || lostID == self.inputDeviceID) ? .inputDeviceLost : .other
                if AudioRouteChange.decision(for: reason, hasInput: true) == .finishSafely {
                    self.onCaptureEnded?(.interrupted)
                }
            }
        }
    }

    private func endRouteObservation() {
        if let routeObserver {
            NotificationCenter.default.removeObserver(routeObserver)
        }
        routeObserver = nil
    }

    #endif

    /// Both observations end together: they are two halves of one question — is this recorder still
    /// listening? — and a stopped recorder must answer neither.
    private func endSessionObservation() {
        endInterruptionObservation()
        endRouteObservation()
    }

    // MARK: - Abandoned temp audio

    /// Deletes temporary recordings nobody can still be offered. Called once per launch, after
    /// `InterruptedRecordingRecovery` has decided which recordings survive (`RULES.md` §3).
    ///
    /// `keeping` names the recordings that may still be offered back — the one retained after a
    /// retryable failure, and recordings a terminated process left behind that still hold audio — and
    /// each is spared only while it is inside `VoiceLimits.retryLifetime`. Past that, it is deleted
    /// exactly like any other: the 24 hours are a ceiling on how long audio may exist, not a promise to
    /// keep it (`docs/10-voice-v2.md` §13). With no list, everything goes, which is what a test reset
    /// asks for.
    static func purgeAbandonedRecordings(in directory: URL = FileManager.default.temporaryDirectory,
                                         now: Date = .now,
                                         keeping retained: [RetainedVoiceRecording] = []) {
        let fm = FileManager.default
        let spared = Set(
            retained.filter { !$0.hasExpired(at: now) }.map { $0.url.standardizedFileURL }
        )
        guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        else { return }
        for file in files where isTemporaryRecording(file) {
            guard !spared.contains(file.standardizedFileURL) else { continue }
            try? fm.removeItem(at: file)
        }
    }
}

// MARK: - AVAudioRecorderDelegate

/// The recorder's own account of what happened to it.
///
/// Nothing observed these before, which is what allowed the two states this file now cannot be in:
/// a capture whose file was never confirmed closed before it was uploaded, and a capture whose
/// encoder had failed while the app went on drawing a live timer over it.
extension AVAudioRecorderService: AVAudioRecorderDelegate {

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder,
                                                     successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.writerDidFinish(successfully: flag)
        }
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder,
                                                      error: Error?) {
        Task { @MainActor [weak self] in
            self?.writerDidFail()
        }
    }
}
