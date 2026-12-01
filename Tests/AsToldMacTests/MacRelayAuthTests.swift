import CryptoKit
import Foundation
import Testing
@testable import AsToldMac

// M4.2 — the Mac's relay client. The network is a URLProtocol stub (simulated); the keys and
// signatures are real CryptoKit, and the messages are pinned to the relay's own test vectors
// (`transcription-service/test/macAuth.test.ts`).

private final class MemoryKeys: MacProofKeyProviding, @unchecked Sendable {
    let key = P256.Signing.PrivateKey()
    private(set) var removed = false
    func loadOrCreate() throws -> MacProofKey {
        let key = key
        return MacProofKey(publicKeyBase64: key.publicKey.derRepresentation.base64EncodedString()) {
            try key.signature(for: $0).derRepresentation
        }
    }
    func remove() { removed = true }
}

private final class MemoryKeyID: MacKeyIDStorage, @unchecked Sendable {
    var value: String?
    func loadKeyID() -> String? { value }
    func saveKeyID(_ keyID: String?) { value = keyID }
}

private struct FixedTransaction: MacAppTransactionProviding {
    var jws = "header.payload.signature"
    func signedAppTransaction() async throws -> String { jws }
}

/// Answers by path; records every request so tests can inspect what was sent.
private final class StubRelay: URLProtocol {
    nonisolated(unsafe) static var responses: [String: (Int, Data)] = [:]
    nonisolated(unsafe) static var requests: [URLRequest] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var recorded = request
        if let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                data.append(buffer, count: n)
            }
            stream.close()
            recorded.httpBody = data
        }
        Self.requests.append(recorded)
        let (status, body) = Self.responses[request.url!.path] ?? (404, Data())
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

private func stubbedSession() -> URLSession {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubRelay.self]
    return URLSession(configuration: config)
}

private func json(_ object: [String: String]) -> Data { try! JSONSerialization.data(withJSONObject: object) }

@Suite("Mac relay auth — messages", .serialized)
struct MacRelayMessageTests {
    @Test func messagesMatchTheRelayByteForByte() {
        // Same independent vector the relay pins: sha256("audio").
        #expect(MacRelayAuth.sha256Hex(Data("audio".utf8))
                == "6ed8919ce20490a5e3ad8630a4fab69475297abd07db73918dd5f36fcfaeb11b")
        #expect(MacRelayAuth.requestMessage(challenge: "C", audio: Data("audio".utf8))
                == "astold-mac-request-v1\nC\n6ed8919ce20490a5e3ad8630a4fab69475297abd07db73918dd5f36fcfaeb11b")
        #expect(MacRelayAuth.registerMessage(challenge: "C", signedAppTransaction: "JWS", publicKey: "PK")
                == "astold-mac-register-v1\nC\n\(MacRelayAuth.sha256Hex(Data("JWS".utf8)))\nPK")
        #expect(MacRelayAuth.unenrollMessage(challenge: "C", keyID: "K") == "astold-mac-unenroll-v1\nC\nK")
    }
}

@Suite("Mac relay auth — enrollment and signing", .serialized)
@MainActor
struct MacRelayAuthTests {
    init() {
        StubRelay.requests = []
        StubRelay.responses = ["/v1/mac/challenge": (200, json(["challenge": "chal-1"]))]
    }

    @Test func registersOnceThenSignsEachUploadOverItsOwnAudio() async throws {
        StubRelay.responses["/v1/mac/register"] = (200, json(["keyId": "key-1", "enrollment": "enrolled"]))
        let keys = MemoryKeys()
        let storage = MemoryKeyID()
        let auth = MacRelayAuth(baseURL: URL(string: "https://relay.test")!, session: stubbedSession(),
                                keys: keys, transactions: FixedTransaction(), storage: storage)

        let audio = Data("recording bytes".utf8)
        let headers = try await auth.headers(for: audio)
        #expect(headers["x-mac-key-id"] == "key-1")
        #expect(headers["x-mac-challenge"] == "chal-1")
        #expect(storage.value == "key-1")

        // The signature verifies over exactly this audio, and not over any other.
        let signatureB64 = try #require(headers["x-mac-signature"])
        let signatureDER = try #require(Data(base64Encoded: signatureB64))
        let signature = try P256.Signing.ECDSASignature(derRepresentation: signatureDER)
        let signed = Data(MacRelayAuth.requestMessage(challenge: "chal-1", audio: audio).utf8)
        let swapped = Data(MacRelayAuth.requestMessage(challenge: "chal-1", audio: Data("other".utf8)).utf8)
        #expect(keys.key.publicKey.isValidSignature(signature, for: signed))
        #expect(!keys.key.publicKey.isValidSignature(signature, for: swapped))

        // The registration sent the signed transaction and a signature over the register message.
        let register = try #require(StubRelay.requests.first { $0.url?.path == "/v1/mac/register" })
        let body = try #require(try JSONSerialization.jsonObject(with: register.httpBody ?? Data()) as? [String: String])
        #expect(body["signedAppTransaction"] == "header.payload.signature")

        _ = try await auth.headers(for: audio)
        #expect(StubRelay.requests.filter { $0.url?.path == "/v1/mac/register" }.count == 1)
    }

    @Test func aFullAccountSurfacesTheSupportCode() async {
        StubRelay.responses["/v1/mac/register"] =
            (429, json(["error": "enrollment_limit", "supportCode": "ABCD-1234-EF56"]))
        let auth = MacRelayAuth(baseURL: URL(string: "https://relay.test")!, session: stubbedSession(),
                                keys: MemoryKeys(), transactions: FixedTransaction(), storage: MemoryKeyID())
        await #expect(throws: TranscriptionError.setupRequired(.tooManyMacs(supportCode: "ABCD-1234-EF56"))) {
            _ = try await auth.headers(for: Data())
        }
        #expect(VoiceErrorCopy.message(for: .setupRequired(.tooManyMacs(supportCode: "ABCD-1234-EF56")))
            .contains("ABCD-1234-EF56"))
        // A setup problem keeps the recording: it is fixed outside the audio and the same audio is sent.
        #expect(TranscriptionError.setupRequired(.tooManyMacs(supportCode: nil)).isRetryableVoiceFailure)
    }

    @Test func anInvalidAppRecordSaysTheAppStoreVersionIsNeeded() async {
        StubRelay.responses["/v1/mac/register"] = (401, json(["error": "app_record_invalid"]))
        let auth = MacRelayAuth(baseURL: URL(string: "https://relay.test")!, session: stubbedSession(),
                                keys: MemoryKeys(), transactions: FixedTransaction(), storage: MemoryKeyID())
        await #expect(throws: TranscriptionError.setupRequired(.appStoreRequired)) {
            _ = try await auth.headers(for: Data())
        }
    }

    @Test func forgetThisMacUnenrollsSignedByItsOwnKeyAndForgetsLocally() async throws {
        StubRelay.responses["/v1/mac/unenroll"] = (204, Data())
        let keys = MemoryKeys()
        let storage = MemoryKeyID()
        storage.value = "key-1"
        let auth = MacRelayAuth(baseURL: URL(string: "https://relay.test")!, session: stubbedSession(),
                                keys: keys, transactions: FixedTransaction(), storage: storage)
        try await auth.forgetThisMac()
        #expect(storage.value == nil)
        #expect(keys.removed)
        let request = try #require(StubRelay.requests.first { $0.url?.path == "/v1/mac/unenroll" })
        let body = try #require(try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: String])
        let signatureB64 = try #require(body["signature"])
        let signatureDER = try #require(Data(base64Encoded: signatureB64))
        let signature = try P256.Signing.ECDSASignature(derRepresentation: signatureDER)
        #expect(keys.key.publicKey.isValidSignature(
            signature, for: Data(MacRelayAuth.unenrollMessage(challenge: "chal-1", keyID: "key-1").utf8)))
    }

    @Test func theRelayServiceUsesAudioBoundHeadersAndReRegistersOnceOn401() async throws {
        StubRelay.responses["/v1/mac/register"] = (200, json(["keyId": "key-1", "enrollment": "existing"]))
        StubRelay.responses["/v1/transcriptions"] = (401, json(["error": "reverify_required"]))
        let storage = MemoryKeyID()
        let session = stubbedSession()
        let auth = MacRelayAuth(baseURL: URL(string: "https://relay.test")!, session: session,
                                keys: MemoryKeys(), transactions: FixedTransaction(), storage: storage)
        let service = MacTranscriptionConfig.makeRelayService(baseURL: URL(string: "https://relay.test")!,
                                                             session: session, auth: auth)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("rec-\(UUID()).m4a")
        try Data("audio".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }

        await #expect(throws: TranscriptionError.serviceUnavailable) {
            _ = try await service.transcribe(audioURL: file, requestID: UUID())
        }
        let uploads = StubRelay.requests.filter { $0.url?.path == "/v1/transcriptions" }
        #expect(uploads.count == 2)                                   // one repair, never a loop
        #expect(uploads.allSatisfy { $0.value(forHTTPHeaderField: "x-mac-signature") != nil })
        #expect(uploads.allSatisfy { $0.value(forHTTPHeaderField: "x-attest-assertion") == nil })
        #expect(StubRelay.requests.filter { $0.url?.path == "/v1/mac/register" }.count == 2) // re-verified
    }
}

@Suite("Mac app identity record")
struct MacAppIdentityRecordTests {
    @Test func recordsOnlyThePublicIdentity() throws {
        let text = try #require(MacAppIdentityRecord.text(
            bundleID: "com.astold.app", environment: "Sandbox", appID: 1234567890))
        #expect(text == "bundleID=com.astold.app\nenvironment=Sandbox\nappID=1234567890\n")
        #expect(MacAppIdentityRecord.text(bundleID: "com.astold.app", environment: "Sandbox", appID: nil)?
            .contains("appID=\n") == true)
    }

    @Test func refusesTransactionMaterial() {
        let jws = "header.payload.signature"
        #expect(MacAppIdentityRecord.text(bundleID: "com.astold.app", environment: jws, appID: 1) == nil)
        #expect(MacAppIdentityRecord.text(bundleID: "com astold", environment: "Sandbox", appID: 1) == nil)
        #expect(MacAppIdentityRecord.text(bundleID: "com.astold.app", environment: "Sandbox", appID: 0) == nil)
    }

    @Test func writesTheRedactedFileAndNothingElse() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("astold-identity-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        MacAppIdentityRecord.store(bundleID: "com.astold.app", environment: "Sandbox", appID: 42, directory: directory)
        MacAppIdentityRecord.store(bundleID: "com.astold.app", environment: "header.payload.signature",
                                   appID: 42, directory: directory)
        let url = directory.appendingPathComponent("AsTold").appendingPathComponent(MacAppIdentityRecord.fileName)
        let written = try String(contentsOf: url, encoding: .utf8)
        #expect(written == "bundleID=com.astold.app\nenvironment=Sandbox\nappID=42\n")
        let files = try FileManager.default.subpathsOfDirectory(atPath: directory.path).sorted()
        #expect(files == ["AsTold", "AsTold/\(MacAppIdentityRecord.fileName)"])
    }
}

@Suite("Mac relay auth — Secure Enclave on this Mac")
struct MacSecureEnclaveTests {
    /// Real hardware: a Secure Enclave key signs, and the signature verifies with the public key the
    /// relay receives. Possession, not attestation (§5e).
    @Test(.enabled(if: SecureEnclave.isAvailable, "No Secure Enclave on this machine"))
    func secureEnclaveKeySignsVerifiably() throws {
        let key = try SecureEnclave.P256.Signing.PrivateKey()
        let message = Data(MacRelayAuth.requestMessage(challenge: "c", audio: Data([1, 2, 3])).utf8)
        let signature = try key.signature(for: message)
        let publicKey = try P256.Signing.PublicKey(derRepresentation: key.publicKey.derRepresentation)
        #expect(publicKey.isValidSignature(signature, for: message))
    }
}
