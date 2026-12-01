import CryptoKit
import Foundation
import Security
import StoreKit

/// The Mac's counterpart to `AppAttestClient` — account-bound proof of possession
/// (`docs/m4.0-mac-voice-security.md` §5).
///
/// Registration (once per install, and again whenever the relay asks the Mac to re-verify): Apple's
/// signed `AppTransaction` + a per-install P-256 public key, signed over a one-time challenge →
/// `POST /v1/mac/register`. Per recording: a fresh challenge, signed together with the SHA-256 of the
/// **exact audio being uploaded** → three headers on `/v1/transcriptions`.
///
/// What this proves and what it does not: possession of a key enrolled under an Apple Account that
/// obtained As Told. It does **not** prove a genuine binary — no Apple API offers that on Mac — and the
/// key is not attested even when it lives in the Secure Enclave (§5e). The relay's per-account limits
/// and daily budgets carry the rest.
///
/// **The messages are byte-for-byte the relay's** (`transcription-service/src/security/mac/proof.ts`).
actor MacRelayAuth {
    static let handshakeTimeout: TimeInterval = 12

    private let baseURL: URL
    private let session: URLSession
    private let keys: MacProofKeyProviding
    private let transactions: MacAppTransactionProviding
    private let storage: MacKeyIDStorage
    private var registration: Task<String, Error>?

    init(baseURL: URL,
         session: URLSession = .shared,
         keys: MacProofKeyProviding = KeychainMacProofKeys(),
         transactions: MacAppTransactionProviding = StoreKitAppTransactions(),
         storage: MacKeyIDStorage = UserDefaultsMacKeyIDStorage()) {
        self.baseURL = baseURL
        self.session = session
        self.keys = keys
        self.transactions = transactions
        self.storage = storage
    }

    // MARK: Messages (shared with the relay)

    static func registerMessage(challenge: String, signedAppTransaction: String, publicKey: String) -> String {
        ["astold-mac-register-v1", challenge, sha256Hex(Data(signedAppTransaction.utf8)), publicKey]
            .joined(separator: "\n")
    }

    static func requestMessage(challenge: String, audio: Data) -> String {
        ["astold-mac-request-v1", challenge, sha256Hex(audio)].joined(separator: "\n")
    }

    static func unenrollMessage(challenge: String, keyID: String) -> String {
        ["astold-mac-unenroll-v1", challenge, keyID].joined(separator: "\n")
    }

    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Per request

    /// The three headers for one upload of `audio`. Throws a `TranscriptionError` the voice flow
    /// already knows how to present: transport failures as such, and setup problems as `setupRequired`.
    func headers(for audio: Data) async throws -> [String: String] {
        let keyID = try await registeredKeyID()
        let key = try keys.loadOrCreate()
        let challenge = try await fetchChallenge()
        let signature = try key.sign(Data(Self.requestMessage(challenge: challenge, audio: audio).utf8))
        return [
            "x-mac-key-id": keyID,
            "x-mac-challenge": challenge,
            "x-mac-signature": signature.base64EncodedString(),
        ]
    }

    /// The relay refused this key (unknown, expired, or asking to re-verify). The next request
    /// registers again — the **same** key, which the relay treats as idempotent.
    func invalidateRegistration() {
        storage.saveKeyID(nil)
        registration = nil
    }

    /// "Forget This Mac": frees this Mac's slot on the relay, signed by its own key, then forgets the
    /// key locally. The only way a user can free a slot without support (§5a).
    func forgetThisMac() async throws {
        guard let keyID = storage.loadKeyID() else { keys.remove(); return }
        let key = try keys.loadOrCreate()
        let challenge = try await fetchChallenge()
        let signature = try key.sign(Data(Self.unenrollMessage(challenge: challenge, keyID: keyID).utf8))
        var request = URLRequest(url: baseURL.appending(path: "v1/mac/unenroll"))
        request.httpMethod = "POST"
        request.timeoutInterval = Self.handshakeTimeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode([
            "keyId": keyID, "challenge": challenge, "signature": signature.base64EncodedString(),
        ])
        let (status, _) = try await send(request)
        // 401 means the relay no longer knows this key — the slot is already free.
        guard (200..<300).contains(status) || status == 401 else { throw TranscriptionError.serviceUnavailable }
        storage.saveKeyID(nil)
        keys.remove()
    }

    // MARK: Registration

    private func registeredKeyID() async throws -> String {
        if let stored = storage.loadKeyID() { return stored }
        if let registration { return try await registration.value }
        let task = Task { try await register() }
        registration = task
        defer { registration = nil }
        return try await task.value
    }

    private struct RegisterResponse: Decodable { let keyId: String }
    private struct ErrorResponse: Decodable { let error: String?; let supportCode: String? }

    private func register() async throws -> String {
        let signedTransaction = try await transactions.signedAppTransaction()
        let key = try keys.loadOrCreate()
        let challenge = try await fetchChallenge()
        let message = Self.registerMessage(challenge: challenge, signedAppTransaction: signedTransaction,
                                           publicKey: key.publicKeyBase64)
        let signature = try key.sign(Data(message.utf8))

        var request = URLRequest(url: baseURL.appending(path: "v1/mac/register"))
        request.httpMethod = "POST"
        request.timeoutInterval = Self.handshakeTimeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode([
            "signedAppTransaction": signedTransaction,
            "publicKey": key.publicKeyBase64,
            "challenge": challenge,
            "signature": signature.base64EncodedString(),
        ])
        let (status, data) = try await send(request)
        switch status {
        case 200:
            guard let keyID = try? JSONDecoder().decode(RegisterResponse.self, from: data).keyId else {
                throw TranscriptionError.invalidResponse
            }
            storage.saveKeyID(keyID)
            return keyID
        case 429:
            let body = try? JSONDecoder().decode(ErrorResponse.self, from: data)
            if body?.error == "enrollment_limit" {
                throw TranscriptionError.setupRequired(.tooManyMacs(supportCode: body?.supportCode))
            }
            throw TranscriptionError.rateLimited
        case 401:
            let body = try? JSONDecoder().decode(ErrorResponse.self, from: data)
            if body?.error == "app_record_invalid" { throw TranscriptionError.setupRequired(.appStoreRequired) }
            throw TranscriptionError.serviceUnavailable
        default:
            throw TranscriptionError.serviceUnavailable
        }
    }

    // MARK: Transport

    private struct ChallengeResponse: Decodable { let challenge: String }

    private func fetchChallenge() async throws -> String {
        var request = URLRequest(url: baseURL.appending(path: "v1/mac/challenge"))
        request.httpMethod = "POST"
        request.timeoutInterval = Self.handshakeTimeout
        let (status, data) = try await send(request)
        guard status == 200, let decoded = try? JSONDecoder().decode(ChallengeResponse.self, from: data) else {
            throw status == 429 ? TranscriptionError.rateLimited : TranscriptionError.serviceUnavailable
        }
        return decoded.challenge
    }

    private func send(_ request: URLRequest) async throws -> (Int, Data) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw TranscriptionError.invalidResponse }
            return (http.statusCode, data)
        } catch let error as URLError {
            throw TranscriptionError.transport(error)
        }
    }
}

// MARK: - Keys

/// A per-install signing key. DER-encoded ECDSA P-256 / SHA-256 signatures (the relay's `dsaEncoding: 'der'`).
struct MacProofKey: Sendable {
    let publicKeyBase64: String
    let signer: @Sendable (Data) throws -> Data

    func sign(_ data: Data) throws -> Data { try signer(data) }
}

protocol MacProofKeyProviding: Sendable {
    func loadOrCreate() throws -> MacProofKey
    func remove()
}

/// Secure Enclave first; a this-device-only Keychain software key when the Secure Enclave is
/// unavailable. The relay's guarantee is identical either way — it never had hardware evidence (§5e) —
/// so refusing would break the user and add no security.
struct KeychainMacProofKeys: MacProofKeyProviding {
    static let service = "com.astold.mac-voice-key"
    private static let seAccount = "secure-enclave"
    private static let softwareAccount = "software"

    func loadOrCreate() throws -> MacProofKey {
        if let blob = Self.read(account: Self.seAccount),
           let key = try? SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: blob) {
            return Self.wrap(key)
        }
        if let raw = Self.read(account: Self.softwareAccount),
           let key = try? P256.Signing.PrivateKey(rawRepresentation: raw) {
            return Self.wrap(key)
        }
        if SecureEnclave.isAvailable, let key = try? SecureEnclave.P256.Signing.PrivateKey() {
            // The data representation is an encrypted handle only this Secure Enclave can use.
            try Self.write(key.dataRepresentation, account: Self.seAccount)
            return Self.wrap(key)
        }
        let key = P256.Signing.PrivateKey()
        try Self.write(key.rawRepresentation, account: Self.softwareAccount)
        return Self.wrap(key)
    }

    func remove() {
        for account in [Self.seAccount, Self.softwareAccount] {
            SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: Self.service,
                           kSecAttrAccount: account] as CFDictionary)
        }
    }

    private static func wrap(_ key: SecureEnclave.P256.Signing.PrivateKey) -> MacProofKey {
        MacProofKey(publicKeyBase64: key.publicKey.derRepresentation.base64EncodedString()) { data in
            try key.signature(for: data).derRepresentation
        }
    }

    private static func wrap(_ key: P256.Signing.PrivateKey) -> MacProofKey {
        MacProofKey(publicKeyBase64: key.publicKey.derRepresentation.base64EncodedString()) { data in
            try key.signature(for: data).derRepresentation
        }
    }

    private static func read(account: String) -> Data? {
        var result: CFTypeRef?
        let status = SecItemCopyMatching([
            kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account,
            kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne,
        ] as CFDictionary, &result)
        return status == errSecSuccess ? result as? Data : nil
    }

    private static func write(_ data: Data, account: String) throws {
        SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service,
                       kSecAttrAccount: account] as CFDictionary)
        let status = SecItemAdd([
            kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account,
            kSecValueData: data,
            // Never synced, never restored onto another device: a key is one install.
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecAttrSynchronizable: false,
        ] as CFDictionary, nil)
        guard status == errSecSuccess else { throw TranscriptionError.serviceUnavailable }
    }
}

// MARK: - App transaction

protocol MacAppTransactionProviding: Sendable {
    /// Apple's **signed** `AppTransaction` (`jwsRepresentation`) — never the unsigned JSON.
    func signedAppTransaction() async throws -> String
}

/// StoreKit's cached app transaction. `AppTransaction.refresh()` is deliberately never called: on
/// macOS it can put an App Store sign-in prompt in front of someone who only pressed a microphone.
struct StoreKitAppTransactions: MacAppTransactionProviding {
    func signedAppTransaction() async throws -> String {
        do {
            let result = try await AppTransaction.shared
            if case .verified(let transaction) = result {
                MacAppIdentityRecord.store(
                    bundleID: transaction.bundleID,
                    environment: transaction.environment.rawValue,
                    appID: transaction.appID
                )
            }
            return result.jwsRepresentation
        } catch {
            #if DEBUG
            // Dev-signed builds get no AppTransaction (measured 2026-10-09: StoreKitError.unknown).
            // A local relay with MAC_DEV_ACCEPT_UNSIGNED accepts this; production refuses it at boot.
            return MacDevelopmentIdentity.token
            #else
            throw TranscriptionError.setupRequired(.appStoreRequired)
            #endif
        }
    }
}

#if DEBUG
/// A stable per-install development identity, for local relays only.
enum MacDevelopmentIdentity {
    static var token: String {
        let key = "macDevelopmentIdentity"
        if let id = UserDefaults.standard.string(forKey: key) { return "dev-identity:\(id)" }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: key)
        return "dev-identity:\(id)"
    }
}
#endif

// MARK: - Key id storage

protocol MacKeyIDStorage: Sendable {
    func loadKeyID() -> String?
    func saveKeyID(_ keyID: String?)
}

/// The relay's id for this install's key. Public, not a secret — the private key is in the Keychain.
struct UserDefaultsMacKeyIDStorage: MacKeyIDStorage {
    static let defaultsKey = "macRelayKeyID"
    func loadKeyID() -> String? { UserDefaults.standard.string(forKey: Self.defaultsKey) }
    func saveKeyID(_ keyID: String?) { UserDefaults.standard.set(keyID, forKey: Self.defaultsKey) }
}
