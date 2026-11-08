import Foundation
import LocalAuthentication

/// Abstraction over device-owner authentication so the lock state machine stays testable.
protocol Authenticating: Sendable {
    func authenticate(reason: String) async -> Bool
}

/// Real biometric/passcode authentication via LocalAuthentication (RULES.md §3, docs/06-tech-stack.md §12).
struct DeviceAuthenticator: Authenticating {
    func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = "Cancel"
        var error: NSError?
        // Face ID or Touch ID when the device has it, with the device passcode as Apple's fallback.
        // A device with neither never reaches this — As Told asks for its own code instead of
        // presenting the system passcode page.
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
