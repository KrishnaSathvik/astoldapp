import CryptoKit
import Foundation
import Testing
@testable import AsToldMac

/// Real end to end against a **locally running relay** — not a stub. Proves the Swift client and the
/// TypeScript relay agree on every byte: message formats, SHA-256 of the audio, SPKI keys, DER
/// signatures, enrollment, and the transcription route's Mac branch.
///
/// Opt-in, because it needs a relay process:
///   relay:  NODE_ENV=development MAC_VOICE_ENABLED=true MAC_DEV_ACCEPT_UNSIGNED=true npm run dev
///   test:   TEST_RUNNER_RELAY_E2E_URL=http://127.0.0.1:8787 TEST_RUNNER_RELAY_E2E_AUDIO=/path/clip.m4a \
///           xcodebuild … -only-testing:AsToldMacTests/MacRelayEndToEndTests test
///
/// Identity is the development identity (dev-signed builds get no AppTransaction); the Apple-signed
/// path is covered by the relay's own tests against Apple's library and needs a TestFlight build to
/// exercise for real.
@Suite("Mac relay — end to end against a local relay", .serialized)
struct MacRelayEndToEndTests {
    static let url = ProcessInfo.processInfo.environment["RELAY_E2E_URL"].flatMap(URL.init(string:))
    static let audio = ProcessInfo.processInfo.environment["RELAY_E2E_AUDIO"].map(URL.init(fileURLWithPath:))

    private final class SecureEnclaveKeys: MacProofKeyProviding, @unchecked Sendable {
        let key: SecureEnclave.P256.Signing.PrivateKey? = try? SecureEnclave.P256.Signing.PrivateKey()
        let fallback = P256.Signing.PrivateKey()
        func loadOrCreate() throws -> MacProofKey {
            if let key {
                return MacProofKey(publicKeyBase64: key.publicKey.derRepresentation.base64EncodedString()) {
                    try key.signature(for: $0).derRepresentation
                }
            }
            let fallback = fallback
            return MacProofKey(publicKeyBase64: fallback.publicKey.derRepresentation.base64EncodedString()) {
                try fallback.signature(for: $0).derRepresentation
            }
        }
        func remove() {}
    }

    private final class MemoryKeyID: MacKeyIDStorage, @unchecked Sendable {
        var value: String?
        func loadKeyID() -> String? { value }
        func saveKeyID(_ keyID: String?) { value = keyID }
    }

    @Test(.enabled(if: url != nil && audio != nil, "Set RELAY_E2E_URL and RELAY_E2E_AUDIO to run"))
    func registersSignsAndTranscribesThroughTheRealRelay() async throws {
        let url = try #require(Self.url)
        let audioURL = try #require(Self.audio)
        let storage = MemoryKeyID()
        let keys = SecureEnclaveKeys()
        let auth = MacRelayAuth(baseURL: url, keys: keys, transactions: StoreKitAppTransactions(), storage: storage)
        let service = await MacTranscriptionConfig.makeRelayService(baseURL: url, auth: auth)

        let result = try await service.transcribe(audioURL: audioURL, requestID: UUID())
        #expect(!result.text.isEmpty)
        #expect(storage.value != nil)                       // enrolled through /v1/mac/register

        // A second recording reuses the enrollment and still signs over its own audio.
        let again = try await service.transcribe(audioURL: audioURL, requestID: UUID())
        #expect(!again.text.isEmpty)

        // "Forget This Mac" frees the slot on the relay; the next request enrolls afresh.
        try await auth.forgetThisMac()
        #expect(storage.value == nil)
    }
}
