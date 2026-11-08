import SwiftUI

/// App-lock state machine. See docs/05-architecture.md §18 and RULES.md §3.
///  - unlocked: content visible
///  - covered:  app not active; content hidden before the app-switcher snapshot
///  - locked:   app active but awaiting authentication
@MainActor @Observable
final class AppLockModel {
    enum Phase: Equatable { case unlocked, covered, locked }

    private(set) var phase: Phase
    var enabled: Bool { didSet { if !enabled { phase = .unlocked } } }

    private let authenticator: Authenticating
    private let passcodes: PasscodeStoring
    /// True when Face ID or Touch ID can unlock. False asks for a code chosen in the app,
    /// and never presents the system passcode page.
    let usesDeviceAuthentication: Bool
    private let reason = "Unlock your notes"
    /// Guards against a second prompt: the system authentication sheet itself makes the scene
    /// resign active and become active again, which re-enters `didBecomeActive()` mid-flight.
    private var isAuthenticating = false

    init(
        enabled: Bool,
        authenticator: Authenticating,
        usesDeviceAuthentication: Bool = true,
        passcodes: PasscodeStoring = KeychainPasscodeStore()
    ) {
        self.enabled = enabled
        self.authenticator = authenticator
        self.usesDeviceAuthentication = usesDeviceAuthentication
        self.passcodes = passcodes
        // Cold launch with the lock on: there is no prior `.covered` transition to escalate from,
        // so start locked rather than revealing notes before anyone authenticates.
        self.phase = enabled ? .locked : .unlocked
    }

    var hasChosenCode: Bool { passcodes.hasPasscode() }

    /// Turn the lock on — requires a successful authentication. Returns whether it was enabled.
    /// A device without Face ID or Touch ID uses `enable(withPasscode:)` instead.
    func enable() async -> Bool {
        guard usesDeviceAuthentication else { return false }
        guard await authenticator.authenticate(reason: reason) else { return false }
        passcodes.clear()
        enabled = true
        phase = .unlocked
        return true
    }

    /// Turn the lock on with a code chosen in the app. The code stays in the Keychain.
    @discardableResult
    func enable(withPasscode code: String) -> Bool {
        guard passcodes.set(code) else { return false }
        enabled = true
        phase = .unlocked
        return true
    }

    /// Reveal notes when the chosen code matches. A miss leaves them locked.
    func unlock(withPasscode code: String) -> Bool {
        guard enabled, passcodes.matches(code) else { return false }
        phase = .unlocked
        return true
    }

    func disable() {
        passcodes.clear()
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
        guard usesDeviceAuthentication else { return }
        await attemptUnlock()
    }

    /// Try to authenticate and reveal content. Stays locked on failure/cancel — never exposes notes.
    func attemptUnlock() async {
        guard enabled else { phase = .unlocked; return }
        guard usesDeviceAuthentication else { return }
        guard !isAuthenticating else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        if await authenticator.authenticate(reason: reason) {
            phase = .unlocked
        } else {
            phase = .locked
        }
    }
}
