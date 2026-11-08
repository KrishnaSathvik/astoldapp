#if DEBUG
import Foundation

/// Debug-only stand-ins for Mac voice, driven by launch arguments. Never compiled into Release.
///
/// - `-macVoiceSimulatedMic` — a simulated microphone (synthetic levels, a placeholder file) so the
///   recording states can be captured for screenshots without a live microphone prompt. Anything
///   produced this way is **simulated** and must be labelled so; the real recorder is
///   `AVAudioRecorderService`.
/// - `-macVoiceFailure retryable|noSpeech` — the fake service fails, to show the failure surfaces.
/// - `-macVoiceAutoStart quick` — opens Quick Voice at launch; `-macVoiceAutoPause` pauses it and
///   `-macVoiceAutoDone` finishes it shortly after it starts, so those states can be captured.
/// - `-macVoiceAutoStart note` — starts in-note voice in the selected note at launch.
@MainActor
enum MacDebugVoice {
    private static var args: [String] { ProcessInfo.processInfo.arguments }

    private static func value(after flag: String) -> String? {
        guard let i = args.firstIndex(of: flag), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
    }

    static var autoStart: String? { value(after: "-macVoiceAutoStart") }

    static func recorder() -> AudioRecording? {
        args.contains("-macVoiceSimulatedMic") ? SimulatedMicrophone() : nil
    }

    static func service() -> TranscriptionService? {
        switch value(after: "-macVoiceFailure") {
        case "retryable":
            return FakeTranscriptionService(result: .failure(.offline))
        case "noSpeech":
            return FakeTranscriptionService(result: .failure(.noSpeech))
        default:
            return nil
        }
    }

    /// Screenshot driving: `-macVoiceAutoPause` pauses, `-macVoiceAutoDone` finishes, ~2 s in.
    static func drive(_ capture: VoiceCaptureModel) async {
        let pause = args.contains("-macVoiceAutoPause")
        let done = args.contains("-macVoiceAutoDone")
        guard pause || done else { return }
        try? await Task.sleep(for: .seconds(2))
        if pause { capture.pause() }
        if done { capture.done() }
    }
}

/// A microphone that is not one. Synthetic levels, an elapsed-time-sized placeholder file.
@MainActor
final class SimulatedMicrophone: AudioRecording {
    private var url: URL?
    private var started = Date()
    private var tick = 0.0
    private(set) var isCapturing = false
    var onCaptureEnded: ((RecordingStop) -> Void)?

    func requestPermission() async -> Bool { true }

    func start() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(AVAudioRecorderService.tempPrefix)\(UUID().uuidString)")
            .appendingPathExtension("m4a")
        FileManager.default.createFile(atPath: url.path, contents: Data())
        self.url = url
        started = Date()
        isCapturing = true
        return url
    }

    func pause() { isCapturing = false }
    func resume() { isCapturing = true }

    func finish() async -> FinishedRecording? {
        isCapturing = false
        guard let url else { return nil }
        return FinishedRecording(url: url, assetSeconds: max(1, Date().timeIntervalSince(started)), bytes: 0)
    }

    func cancel() {
        isCapturing = false
        if let url { cleanup(url) }
    }

    func cleanup(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
        if self.url == url { self.url = nil }
    }

    var level: Float {
        tick += 0.35
        return Float(0.35 + 0.3 * sin(tick) + 0.2 * sin(tick * 2.7))
    }
}
#endif
