import SwiftUI

/// App-lock state machine. See docs/05-architecture.md §18 and RULES.md §3.
///  - unlocked: content visible
///  - covered:  app not active; content hidden before the app-switcher snapshot
///  - locked:   app active but awaiting authentication
@MainActor @Observable
final class AppLockModel {
    enum Phase: Equatable { case unlocked, covered, locked }

    /// How an already-enabled lock is opened. Fixed by how the lock was turned on, and stored as the
    /// presence of a chosen code. What the device can do at launch never changes it (RULES.md §3).
    enum UnlockMethod: Equatable { case deviceAuthentication, chosenCode }

    private(set) var phase: Phase {
        didSet {
            if phase == .unlocked { hasOpenedSinceLaunch = true }
            if phase != oldValue { onPhaseChange?(phase) }
        }
    }
    private(set) var enabled: Bool { didSet { if !enabled { phase = .unlocked } } }

    private let authenticator: Authenticating
    private let passcodes: PasscodeStoring
    private let security: AppLockSecurityStoring
    private let now: @Sendable () -> Date

    /// Called synchronously with each phase change, so a window can hide before a system snapshot.
    var onPhaseChange: ((Phase) -> Void)?
    /// False until the first unlock of this launch, while no protected view has been built.
    private(set) var hasOpenedSinceLaunch = true
    /// True when the last prompt was the extra device-passcode step after a biometric change.
    private(set) var needsDevicePasscodeForBiometricChange = false
    /// How Settings turns the lock **on**: true uses Face ID or Touch ID, false asks for a code chosen
    /// in the app. A reading taken at launch, so it says nothing about how an existing lock opens.
    let usesDeviceAuthentication: Bool
    private let reason = "Unlock your notes"
    /// Guards against a second prompt: the system authentication sheet itself makes the scene
    /// resign active and become active again, which re-enters `didBecomeActive()` mid-flight.
    private var isAuthenticating = false

    init(
        enabled: Bool,
        authenticator: Authenticating,
        usesDeviceAuthentication: Bool = true,
        passcodes: PasscodeStoring = KeychainPasscodeStore(),
        security: AppLockSecurityStoring = KeychainAppLockSecurityStore(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.enabled = enabled
        self.authenticator = authenticator
        self.usesDeviceAuthentication = usesDeviceAuthentication
        self.passcodes = passcodes
        self.security = security
        self.now = now
        // Cold launch with the lock on: there is no prior `.covered` transition to escalate from,
        // so start locked rather than revealing notes before anyone authenticates.
        self.phase = enabled ? .locked : .unlocked
        self.hasOpenedSinceLaunch = !enabled
        if enabled { reconcileRetryWithClock() }
    }

    var hasChosenCode: Bool { passcodes.hasPasscode() }

    var unlockMethod: UnlockMethod { hasChosenCode ? .chosenCode : .deviceAuthentication }

    /// True while notes must be neither reachable nor readable behind the lock.
    var contentIsProtected: Bool { phase != .unlocked }

    /// Seconds before another code may be tried.
    var codeRetryDelay: TimeInterval {
        guard let notBefore = security.load().retryNotBefore else { return 0 }
        return max(0, notBefore.timeIntervalSince(now()))
    }

    /// A forgotten code can only be reset when Apple can verify the device owner.
    var canRecoverChosenCode: Bool {
        enabled && unlockMethod == .chosenCode && authenticator.isAvailable
    }

    /// Resets a forgotten code after Apple's device-passcode check. Returns whether it opened.
    /// The lock stays on and now opens with device authentication.
    func recoverChosenCode() async -> Bool {
        guard canRecoverChosenCode, !isAuthenticating else { return false }
        isAuthenticating = true
        defer { isAuthenticating = false }
        guard await authenticator.authenticateWithDevicePasscode(reason: "Reset your As Told code") else {
            return false
        }
        passcodes.clear()
        recordFreshCredential()
        phase = .unlocked
        return true
    }

    private func recordFreshCredential() {
        security.save(AppLockSecurityRecord(biometricBaseline: authenticator.biometricEnrollmentState))
    }

    private func recordWrongCode() {
        var record = security.load()
        let moment = now()
        record.failedAttempts += 1
        record.lastFailure = moment
        let wait = AppLockThrottle.delay(afterFailures: record.failedAttempts)
        record.retryNotBefore = wait > 0 ? moment.addingTimeInterval(wait) : nil
        security.save(record)
    }

    /// A clock moved back must neither end a wait nor stretch it: the wait simply starts again now.
    private func reconcileRetryWithClock() {
        var record = security.load()
        let moment = now()
        guard let last = record.lastFailure, moment < last else { return }
        record.lastFailure = moment
        let wait = AppLockThrottle.delay(afterFailures: record.failedAttempts)
        record.retryNotBefore = wait > 0 ? moment.addingTimeInterval(wait) : nil
        security.save(record)
    }

    /// The last device authentication could not even be offered, so the lock screen can say why.
    private(set) var deviceAuthenticationIsUnavailable = false

    /// Turn the lock on — requires a successful authentication. Returns whether it was enabled.
    /// A device without Face ID or Touch ID uses `enable(withPasscode:)` instead.
    func enable() async -> Bool {
        guard !enabled, usesDeviceAuthentication else { return false }
        guard await authenticator.authenticate(reason: reason) else { return false }
        passcodes.clear()
        recordFreshCredential()
        enabled = true
        phase = .unlocked
        return true
    }

    /// Turn the lock on with a code chosen in the app. The code stays in the Keychain.
    @discardableResult
    func enable(withPasscode code: String) -> Bool {
        // Choosing a code only ever creates a lock. It must never open or replace an existing one.
        guard !enabled, passcodes.set(code) else { return false }
        recordFreshCredential()
        enabled = true
        phase = .unlocked
        return true
    }

    /// Reveal notes when the chosen code matches. A miss leaves them locked.
    func unlock(withPasscode code: String) -> Bool {
        guard enabled, unlockMethod == .chosenCode, codeRetryDelay == 0 else { return false }
        guard passcodes.matches(code) else {
            recordWrongCode()
            return false
        }
        recordFreshCredential()
        phase = .unlocked
        return true
    }

    /// Settings turns the lock off from inside an unlocked session. A locked library cannot.
    func disable() {
        guard phase != .locked else { return }
        passcodes.clear()
        security.save(AppLockSecurityRecord())
        enabled = false
        phase = .unlocked
    }

    /// The scene is leaving the active state (inactive/background): cover content before the snapshot.
    func willResignActive() {
        guard enabled else { return }
        if phase == .unlocked { phase = .covered }
    }

    /// The scene became active: anything but an already-unlocked session requires authentication.
    func didBecomeActive() async {
        guard enabled else { phase = .unlocked; return }
        guard phase != .unlocked else { return }
        phase = .locked
        reconcileRetryWithClock()
        guard unlockMethod == .deviceAuthentication else { return }
        await attemptUnlock()
    }

    /// Try to authenticate and reveal content. Stays locked on failure/cancel — never exposes notes.
    func attemptUnlock() async {
        guard enabled else { phase = .unlocked; return }
        guard unlockMethod == .deviceAuthentication else { return }
        guard !isAuthenticating else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        var record = security.load()
        let enrollment = authenticator.biometricEnrollmentState
        // No enrollment reading means biometrics can't be used now, so Apple's prompt needs the
        // passcode anyway. No baseline is a lock from before baselines existed: it is adopted below.
        let enrollmentChanged = enrollment != nil && record.biometricBaseline != nil
            && enrollment != record.biometricBaseline
        needsDevicePasscodeForBiometricChange = enrollmentChanged
        let authenticated = enrollmentChanged
            ? await authenticator.authenticateWithDevicePasscode(reason: reason)
            : await authenticator.authenticate(reason: reason)
        if authenticated {
            if let enrollment, enrollment != record.biometricBaseline {
                record.biometricBaseline = enrollment
                security.save(record)
            }
            needsDevicePasscodeForBiometricChange = false
            deviceAuthenticationIsUnavailable = false
            phase = .unlocked
        } else {
            deviceAuthenticationIsUnavailable = !authenticator.isAvailable
            phase = .locked
        }
    }
}
