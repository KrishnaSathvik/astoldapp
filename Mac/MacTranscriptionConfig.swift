import Foundation

/// How the Mac reaches transcription — the Mac's counterpart to the iPhone's `TranscriptionConfig`.
///
/// **Never the App Attest relay client.** App Attest is unsupported on Mac, so the iPhone's attested
/// path would only ever send unattested requests the relay is right to refuse. Mac relay access is the
/// account-bound proof-of-possession design in `docs/m4.0-mac-voice-security.md`, which is not built
/// yet (M4.2) and must pass security review before a Mac build may send audio anywhere.
///
/// Until then (M4.1):
/// - **Debug builds** offer voice end to end against the on-device fake, so the recording engine, the
///   panels, insertion, and recovery can be exercised for real — the microphone, the file, the
///   finalization, the state machine — with only the network leg simulated.
/// - **Release builds** do not offer voice at all. The microphone controls stay disabled with an
///   honest explanation, rather than recording a thought that cannot be transcribed.
enum MacTranscriptionConfig {
    /// Whether this build offers voice. Gates every Mac voice entry point.
    static var isVoiceAvailable: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    /// Shown where a voice control would be when this build cannot transcribe.
    static let unavailableHelp = "Voice arrives on Mac once secure transcription is ready"

    @MainActor
    static func makeService() -> TranscriptionService {
        #if DEBUG
        return MacDebugVoice.service() ?? FakeTranscriptionService()
        #else
        return UnavailableTranscriptionService()
        #endif
    }
}

/// A service that refuses, for a build with no approved transcription path.
///
/// Reached only if a voice control were somehow enabled in such a build. It claims to send audio off
/// the device so the one-time disclosure is never skipped on its account, and it refuses before any
/// audio is read.
struct UnavailableTranscriptionService: TranscriptionService {
    func transcribe(audioURL: URL, requestID: UUID) async throws -> TranscriptionResult {
        throw TranscriptionError.serviceUnavailable
    }
}
