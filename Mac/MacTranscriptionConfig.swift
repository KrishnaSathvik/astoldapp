import Foundation

/// How the Mac reaches transcription — the Mac's counterpart to the iPhone's `TranscriptionConfig`.
///
/// **Never the App Attest relay client.** App Attest is unsupported on Mac, so the iPhone's attested
/// path would only ever send unattested requests the relay is right to refuse. Mac relay access is the
/// account-bound proof-of-possession design in `docs/m4.0-mac-voice-security.md` (`MacRelayAuth`).
///
/// - **Debug builds** offer voice against the on-device fake, or against a loopback relay named in
///   user defaults, so the recording engine and the signed flow can be exercised locally.
/// - **Beta builds** (TestFlight) offer voice only against the relay baked into Info.plist as
///   `MacVoiceRelayURL` — the isolated staging relay. They are release builds: no development identity
///   is compiled in, so they need a real Apple-signed `AppTransaction`.
/// - **Release builds** (App Store) offer voice against the production relay baked into Info.plist as
///   `MacVoiceRelayURL` (enabled 2026-12-01). They need a real Apple-signed `AppTransaction`:
///   Production for App Store installs, Sandbox for App Review (RULES.md §3).
enum MacTranscriptionConfig {
    /// Whether this build offers voice. Gates every Mac voice entry point.
    static var isVoiceAvailable: Bool {
        #if DEBUG
        true
        #else
        configuredRelayURL != nil
        #endif
    }

    /// Shown where a voice control would be when this build cannot transcribe.
    static let unavailableHelp = "Voice arrives on Mac once secure transcription is ready"

    /// The relay a Debug build talks to, when one is configured: the `transcribeBaseURL` default
    /// (`defaults write com.astold.app transcribeBaseURL http://127.0.0.1:8787`). Never the iPhone's
    /// production relay by default — a Mac build has no approved production path yet.
    static var debugRelayURL: URL? {
        guard let raw = UserDefaults.standard.string(forKey: "transcribeBaseURL"), !raw.isEmpty else { return nil }
        return URL(string: raw)
    }

    /// The relay this build was configured with at build time (`MacVoiceRelayURL`, set by the Release
    /// and Beta configurations). Not overridable at run time.
    static var configuredRelayURL: URL? {
        relayURL(fromInfoValue: Bundle.main.object(forInfoDictionaryKey: "MacVoiceRelayURL"))
    }

    /// An Info.plist value is a usable relay only if it is a non-empty HTTPS URL with a host. Anything
    /// else — missing, empty, an unexpanded `$(…)`, plain HTTP — leaves voice off.
    static func relayURL(fromInfoValue value: Any?) -> URL? {
        guard let raw = (value as? String)?.trimmingCharacters(in: .whitespaces), !raw.isEmpty,
              let url = URL(string: raw), url.scheme == "https", let host = url.host(), !host.isEmpty
        else { return nil }
        return url
    }

    private static var relayURL: URL? {
        #if DEBUG
        debugRelayURL
        #else
        configuredRelayURL
        #endif
    }

    /// One `MacRelayAuth` per process, so an install registers once and every request is signed.
    private static let auth: MacRelayAuth? = relayURL.map { MacRelayAuth(baseURL: $0) }

    @MainActor
    static func makeService() -> TranscriptionService {
        #if DEBUG
        if let stand_in = MacDebugVoice.service() { return stand_in }
        if let url = debugRelayURL, let auth { return makeRelayService(baseURL: url, auth: auth) }
        return FakeTranscriptionService()
        #else
        // Beta: the staging relay. Release: the production relay. Apple-signed transactions only; a build
        // with no configured relay refuses honestly.
        if let url = configuredRelayURL, let auth { return makeRelayService(baseURL: url, auth: auth) }
        return UnavailableTranscriptionService()
        #endif
    }

    /// The shared relay client with Mac proof of possession attached: every upload is signed over its
    /// own audio, and a rejected key re-registers once (the same repair App Attest gets on iPhone).
    static func makeRelayService(baseURL: URL, session: URLSession = .shared, auth: MacRelayAuth) -> RelayTranscriptionService {
        var service = RelayTranscriptionService(baseURL: baseURL, session: session)
        service.audioBoundHeaders = { _, audio in try await auth.headers(for: audio) }
        service.attestationRejected = { await auth.invalidateRegistration() }
        return service
    }

    /// "Forget This Mac", when a relay is configured. Frees this Mac's enrollment slot.
    static func forgetThisMac() async throws {
        try await auth?.forgetThisMac()
    }

    static var canForgetThisMac: Bool { auth != nil }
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
