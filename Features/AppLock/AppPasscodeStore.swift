import CryptoKit
import Foundation
import Security

/// A six-digit code chosen in As Told, for a device that has no Face ID or Touch ID.
/// The code itself is not stored — only a salted hash, in the Keychain, on this device.
enum AppPasscode {
    static let length = 6

    static func isWellFormed(_ code: String) -> Bool {
        code.count == length && code.allSatisfy(\.isNumber)
    }

    /// Salt length byte, salt, then SHA-256(salt + code). Nil when the system cannot supply a salt.
    static func makeRecord(_ code: String) -> Data? {
        guard isWellFormed(code) else { return nil }
        var salt = Data(count: 16)
        let status = salt.withUnsafeMutableBytes { buffer -> OSStatus in
            guard let base = buffer.baseAddress else { return errSecParam }
            return SecRandomCopyBytes(kSecRandomDefault, buffer.count, base)
        }
        guard status == errSecSuccess else { return nil }
        var packed = Data([UInt8(salt.count)])
        packed.append(salt)
        packed.append(digest(code, salt: salt))
        return packed
    }

    static func matches(_ code: String, record: Data) -> Bool {
        guard isWellFormed(code), record.count > 1 else { return false }
        let saltCount = Int(record[record.startIndex])
        guard saltCount > 0, record.count == 1 + saltCount + SHA256.byteCount else { return false }
        let salt = record.dropFirst(1).prefix(saltCount)
        let hash = record.suffix(SHA256.byteCount)
        return digest(code, salt: Data(salt)) == Data(hash)
    }

    private static func digest(_ code: String, salt: Data) -> Data {
        var input = salt
        input.append(Data(code.utf8))
        return Data(SHA256.hash(data: input))
    }
}

/// Lock state that must survive a relaunch. Holds no code and no biometric data.
struct AppLockSecurityRecord: Codable, Equatable, Sendable {
    var failedAttempts = 0
    var lastFailure: Date?
    var retryNotBefore: Date?
    var biometricBaseline: Data?
}

protocol AppLockSecurityStoring: Sendable {
    func load() -> AppLockSecurityRecord
    func save(_ record: AppLockSecurityRecord)
}

/// Progressive waits after repeated wrong codes. Capped, so the owner is never locked out for good.
enum AppLockThrottle {
    private static let steps: [TimeInterval] = [30, 60, 300, 900, 3_600]
    private static let freeAttempts = 4

    static func delay(afterFailures failures: Int) -> TimeInterval {
        guard failures > freeAttempts else { return 0 }
        return steps[min(failures - freeAttempts - 1, steps.count - 1)]
    }
}

/// Kept in the Keychain on this device, so reinstalling or relaunching does not clear a wait.
final class KeychainAppLockSecurityStore: AppLockSecurityStoring, @unchecked Sendable {
    private let identity: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.astold.app.lock-security",
        kSecAttrAccount as String: "state",
    ]

    func load() -> AppLockSecurityRecord {
        var query = identity
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data,
              let record = try? JSONDecoder().decode(AppLockSecurityRecord.self, from: data) else {
            return AppLockSecurityRecord()
        }
        return record
    }

    func save(_ record: AppLockSecurityRecord) {
        guard let data = try? JSONEncoder().encode(record) else { return }
        SecItemDelete(identity as CFDictionary)
        var item = identity
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }
}

protocol PasscodeStoring: Sendable {
    func hasPasscode() -> Bool
    @discardableResult func set(_ code: String) -> Bool
    func matches(_ code: String) -> Bool
    func clear()
}

/// Keychain record for the chosen code. Never logs the code.
final class KeychainPasscodeStore: PasscodeStoring, @unchecked Sendable {
    private let service = "com.astold.app.lock-code"
    private let account = "passcode"

    func hasPasscode() -> Bool { load() != nil }

    func set(_ code: String) -> Bool {
        guard let record = AppPasscode.makeRecord(code) else { return false }
        clear()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: record,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    func matches(_ code: String) -> Bool {
        guard let record = load() else { return false }
        return AppPasscode.matches(code, record: record)
    }

    func clear() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }

    private func load() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }
}
