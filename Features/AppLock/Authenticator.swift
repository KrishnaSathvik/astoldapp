import Foundation
import LocalAuthentication
import Security

/// Abstraction over device-owner authentication so the lock state machine stays testable.
protocol Authenticating: Sendable {
    func authenticate(reason: String) async -> Bool
    /// Whether the system can offer any prompt at all. False on a device with no passcode.
    var isAvailable: Bool { get }
    /// Identifies the enrolled Face ID or Touch ID set. Nil when biometrics can't be used right now.
    var biometricEnrollmentState: Data? { get }
    /// Apple's own passcode prompt, with no biometric path through it.
    func authenticateWithDevicePasscode(reason: String) async -> Bool
}

extension Authenticating {
    var isAvailable: Bool { true }
    var biometricEnrollmentState: Data? { nil }
    func authenticateWithDevicePasscode(reason: String) async -> Bool { false }
}

/// Real biometric/passcode authentication via LocalAuthentication (RULES.md §3, docs/06-tech-stack.md §12).
struct DeviceAuthenticator: Authenticating {
    func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = "Cancel"
        var error: NSError?
        // Face ID or Touch ID when it can be used now, otherwise the device passcode. So a lockout, a
        // denied permission or a removed enrollment still has to prove the device owner. A lock that
        // was turned on with a chosen code never reaches this.
        let policy: LAPolicy = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
            ? .deviceOwnerAuthenticationWithBiometrics
            : .deviceOwnerAuthentication
        guard context.canEvaluatePolicy(policy, error: &error) else { return false }
        return await withCheckedContinuation { continuation in
            context.evaluatePolicy(policy, localizedReason: reason) { success, _ in
                continuation.resume(returning: success)
            }
        }
    }

    var isAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    var biometricEnrollmentState: Data? {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return nil }
        return context.domainState.biometry.stateHash
    }

    func authenticateWithDevicePasscode(reason: String) async -> Bool {
        await Task.detached { DevicePasscodeGate.verify(reason: reason) }.value
    }
}

/// Apple's passcode prompt with no biometric path. LocalAuthentication has no passcode-only policy, so
/// this reads a throwaway Keychain item protected by `.devicePasscode`, and the system asks for the
/// passcode. The item holds nothing of value and is removed afterwards.
private enum DevicePasscodeGate {
    private static var identity: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.astold.app.lock-passcode-gate",
            kSecAttrAccount as String: "gate",
            kSecUseDataProtectionKeychain as String: true,
        ]
    }

    static func verify(reason: String) -> Bool {
        guard let access = SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .devicePasscode, nil
        ) else { return false }
        SecItemDelete(identity as CFDictionary)
        defer { SecItemDelete(identity as CFDictionary) }

        var item = identity
        item[kSecValueData as String] = Data([1])
        item[kSecAttrAccessControl as String] = access
        let added = SecItemAdd(item as CFDictionary, nil)
        guard added == errSecSuccess else {
            #if os(macOS)
            // A Mac build without a data-protection Keychain entitlement cannot use this gate.
            // Staying shut would strand the owner, so it asks Apple for device-owner authentication.
            if added == errSecMissingEntitlement { return evaluateDeviceOwner(reason: reason) }
            #endif
            return false
        }

        let context = LAContext()
        context.localizedReason = reason
        var read = identity
        read[kSecReturnData as String] = true
        read[kSecMatchLimit as String] = kSecMatchLimitOne
        read[kSecUseAuthenticationContext as String] = context
        var result: CFTypeRef?
        return SecItemCopyMatching(read as CFDictionary, &result) == errSecSuccess
    }

    #if os(macOS)
    private static func evaluateDeviceOwner(reason: String) -> Bool {
        let semaphore = DispatchSemaphore(value: 0)
        let box = ResultBox()
        LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
            box.value = success
            semaphore.signal()
        }
        semaphore.wait()
        return box.value
    }

    private final class ResultBox: @unchecked Sendable { var value = false }
    #endif
}

/// What the lock is called on this device. Face ID where that is the sensor, Touch ID on a Mac.
enum AppLockCopy {
    static var title: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        switch context.biometryType {
        case .touchID: return "Lock with Touch ID"
        case .faceID: return "Lock with Face ID"
        default: return "Lock"
        }
    }

    static var symbol: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        switch context.biometryType {
        case .touchID: return "touchid"
        case .faceID: return "faceid"
        default: return "lock"
        }
    }

    /// Face ID or Touch ID is enrolled and can be used. A simulator with neither is false,
    /// which is the case that must not fall through to the system passcode page.
    static var hasBiometry: Bool {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else {
            return false
        }
        switch context.biometryType {
        case .faceID, .touchID: return true
        default: return false
        }
    }
}
