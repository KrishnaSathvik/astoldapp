import Foundation
import Testing
@testable import Yourly

private struct MockAuthenticator: Authenticating {
    let result: Bool
    func authenticate(reason: String) async -> Bool { result }
}

/// Answers a scripted sequence, so a test can unlock a session first and then fail a later attempt.
private final class ScriptedAuthenticator: Authenticating, @unchecked Sendable {
    private let mutex = NSLock()
    private var results: [Bool]

    init(_ results: [Bool]) { self.results = results }

    func authenticate(reason: String) async -> Bool {
        mutex.withLock { results.isEmpty ? false : results.removeFirst() }
    }
}

/// Mimics the real system sheet: presenting it makes the scene resign active and become active
/// again while `authenticate` is still in flight.
private final class SceneChurnAuthenticator: Authenticating, @unchecked Sendable {
    private let mutex = NSLock()
    private var _calls = 0
    var calls: Int { mutex.withLock { _calls } }
    nonisolated(unsafe) var duringPrompt: (@MainActor @Sendable () async -> Void)?

    func authenticate(reason: String) async -> Bool {
        let isFirst = mutex.withLock { _calls += 1; return _calls == 1 }
        if isFirst { await duringPrompt?() }   // only once, so a regression fails instead of hanging
        return true
    }
}

/// An enabled lock that has already been unlocked in this session — the warm, in-app state.
@MainActor
private func unlockedSession(_ authenticator: Authenticating) async -> AppLockModel {
    let model = AppLockModel(enabled: true, authenticator: authenticator)
    await model.attemptUnlock()
    #expect(model.phase == .unlocked)
    return model
}

@MainActor
struct AppLockStateTests {
    @Test func enableRequiresSuccessfulAuth() async {
        let model = AppLockModel(enabled: false, authenticator: MockAuthenticator(result: true))
        let ok = await model.enable()
        #expect(ok)
        #expect(model.enabled)
        #expect(model.phase == .unlocked)
    }

    @Test func enableFailsWhenAuthFails() async {
        let model = AppLockModel(enabled: false, authenticator: MockAuthenticator(result: false))
        let ok = await model.enable()
        #expect(!ok)
        #expect(!model.enabled)
    }

    @Test func resignActiveCoversWhenEnabled() async {
        let model = await unlockedSession(ScriptedAuthenticator([true]))
        model.willResignActive()
        #expect(model.phase == .covered)
    }

    @Test func resignActiveDoesNothingWhenDisabled() {
        let model = AppLockModel(enabled: false, authenticator: MockAuthenticator(result: true))
        model.willResignActive()
        #expect(model.phase == .unlocked)
    }

    @Test func becomeActiveUnlocksOnAuthSuccess() async {
        let model = await unlockedSession(ScriptedAuthenticator([true, true]))
        model.willResignActive()          // -> covered
        await model.didBecomeActive()      // auth succeeds -> unlocked
        #expect(model.phase == .unlocked)
    }

    @Test func becomeActiveStaysLockedOnAuthFailure() async {
        let model = await unlockedSession(ScriptedAuthenticator([true, false]))
        model.willResignActive()          // -> covered
        await model.didBecomeActive()      // auth fails -> locked, content never revealed
        #expect(model.phase == .locked)
    }

    @Test func disableUnlocks() async {
        let model = await unlockedSession(ScriptedAuthenticator([true]))
        model.willResignActive()
        model.disable()
        #expect(!model.enabled)
        #expect(model.phase == .unlocked)
    }
}

@MainActor
struct AppLockColdLaunchTests {
    /// Cold launch (app was terminated, or relaunched from Xcode) with the lock enabled:
    /// there is no prior `.covered` transition, so the model must start locked on its own.
    @Test func coldLaunchStartsLockedWhenEnabled() {
        let model = AppLockModel(enabled: true, authenticator: MockAuthenticator(result: true))
        #expect(model.phase == .locked)
    }

    @Test func coldLaunchStartsUnlockedWhenDisabled() {
        let model = AppLockModel(enabled: false, authenticator: MockAuthenticator(result: true))
        #expect(model.phase == .unlocked)
    }

    /// Becoming active from a cold-launch `.locked` phase must authenticate, not fall through.
    @Test func becomeActiveFromColdLaunchAuthenticates() async {
        let model = AppLockModel(enabled: true, authenticator: MockAuthenticator(result: true))
        await model.didBecomeActive()
        #expect(model.phase == .unlocked)
    }

    @Test func becomeActiveFromColdLaunchStaysLockedOnFailure() async {
        let model = AppLockModel(enabled: true, authenticator: MockAuthenticator(result: false))
        await model.didBecomeActive()
        #expect(model.phase == .locked)
    }

    /// The system sheet churns the scene while the prompt is up; that must not stack a second prompt.
    @Test func systemSheetSceneChurnDoesNotPromptTwice() async {
        let authenticator = SceneChurnAuthenticator()
        let model = AppLockModel(enabled: true, authenticator: authenticator)
        authenticator.duringPrompt = { @MainActor [weak model] in
            guard let model else { return }
            model.willResignActive()
            await model.didBecomeActive()
        }
        await model.attemptUnlock()
        #expect(authenticator.calls == 1)
        #expect(model.phase == .unlocked)
    }
}

private final class MemoryPasscodeStore: PasscodeStoring, @unchecked Sendable {
    private let mutex = NSLock()
    private var record: Data?

    func hasPasscode() -> Bool { mutex.withLock { record != nil } }

    func set(_ code: String) -> Bool {
        guard let made = AppPasscode.makeRecord(code) else { return false }
        mutex.withLock { record = made }
        return true
    }

    func matches(_ code: String) -> Bool {
        mutex.withLock { record.map { AppPasscode.matches(code, record: $0) } ?? false }
    }

    func clear() { mutex.withLock { record = nil } }
}

/// A device that cannot offer any prompt, such as one with no passcode.
private struct UnavailableAuthenticator: Authenticating {
    func authenticate(reason: String) async -> Bool { false }
    var isAvailable: Bool { false }
}

private final class CountingAuthenticator: Authenticating, @unchecked Sendable {
    private let mutex = NSLock()
    private var _calls = 0
    var calls: Int { mutex.withLock { _calls } }
    func authenticate(reason: String) async -> Bool {
        mutex.withLock { _calls += 1 }
        return true
    }
}

@MainActor
struct AppPasscodeLockTests {
    @Test func aSaltedRecordMatchesOnlyThatCode() throws {
        let record = try #require(AppPasscode.makeRecord("123456"))
        #expect(AppPasscode.matches("123456", record: record))
        #expect(!AppPasscode.matches("654321", record: record))
        #expect(!AppPasscode.isWellFormed("12345"))
        #expect(!AppPasscode.isWellFormed("12345a"))
    }

    @Test func chosenCodeUnlocksAndAWrongCodeStaysLocked() {
        let store = MemoryPasscodeStore()
        let model = AppLockModel(
            enabled: false,
            authenticator: CountingAuthenticator(),
            usesDeviceAuthentication: false,
            passcodes: store
        )
        #expect(model.enable(withPasscode: "123456"))
        #expect(model.enabled)
        #expect(model.phase == .unlocked)
        model.willResignActive()
        #expect(model.phase == .covered)
        #expect(!model.unlock(withPasscode: "000000"))
        #expect(model.phase == .covered)
        #expect(model.unlock(withPasscode: "123456"))
        #expect(model.phase == .unlocked)
    }

    /// A code lock asks for its code on the app's own screen. No system passcode page.
    @Test func becomingActiveWithAChosenCodeDoesNotPresentSystemAuthentication() async {
        let authenticator = CountingAuthenticator()
        let store = MemoryPasscodeStore()
        _ = store.set("123456")
        let model = AppLockModel(
            enabled: true,
            authenticator: authenticator,
            usesDeviceAuthentication: false,
            passcodes: store
        )
        await model.didBecomeActive()
        #expect(authenticator.calls == 0)
        #expect(model.phase == .locked)
        #expect(model.hasChosenCode)
    }

    @Test func disablingClearsTheChosenCode() {
        let store = MemoryPasscodeStore()
        let model = AppLockModel(
            enabled: false,
            authenticator: MockAuthenticator(result: true),
            usesDeviceAuthentication: false,
            passcodes: store
        )
        #expect(model.enable(withPasscode: "123456"))
        model.disable()
        #expect(!model.enabled)
        #expect(!model.unlock(withPasscode: "123456"))
        #expect(!store.hasPasscode())
    }
}

/// LA-002. A lock's credential is fixed when the lock is turned on. What the device can do at launch
/// (cancel, lockout, permission denied, enrollment removed, no hardware) must never change it.
@MainActor
struct AppLockBypassTests {
    /// `usesDeviceAuthentication` is the launch-time biometry reading. Both values must behave the same.
    @Test(arguments: [true, false])
    func aDeviceLockUnlocksThroughDeviceAuthenticationWhateverBiometryReadsAtLaunch(reading: Bool) async {
        let authenticator = CountingAuthenticator()
        let model = AppLockModel(enabled: true, authenticator: authenticator,
                                 usesDeviceAuthentication: reading, passcodes: MemoryPasscodeStore())
        await model.didBecomeActive()
        #expect(authenticator.calls == 1)
        #expect(model.phase == .unlocked)
    }

    /// Cancel, lockout, denial, removed enrollment and missing hardware all arrive here as a failure.
    @Test(arguments: [true, false])
    func aFailedDeviceAuthenticationNeverRevealsNotesOrChangesTheLock(reading: Bool) async {
        let store = MemoryPasscodeStore()
        let model = AppLockModel(enabled: true, authenticator: MockAuthenticator(result: false),
                                 usesDeviceAuthentication: reading, passcodes: store)
        await model.didBecomeActive()
        await model.attemptUnlock()
        #expect(model.phase == .locked)
        #expect(model.enabled)
        #expect(!store.hasPasscode())
    }

    @Test func choosingANewCodeCannotOpenAProtectedLibrary() {
        let store = MemoryPasscodeStore()
        let model = AppLockModel(enabled: true, authenticator: MockAuthenticator(result: false),
                                 usesDeviceAuthentication: false, passcodes: store)
        #expect(!model.enable(withPasscode: "111111"))
        #expect(model.phase == .locked)
        #expect(!store.hasPasscode())
    }

    @Test func aLockedLibraryCannotTurnItsOwnLockOff() {
        let store = MemoryPasscodeStore()
        _ = store.set("123456")
        let model = AppLockModel(enabled: true, authenticator: MockAuthenticator(result: false),
                                 usesDeviceAuthentication: false, passcodes: store)
        model.disable()
        #expect(model.enabled)
        #expect(model.phase == .locked)
        #expect(store.matches("123456"))
    }

    @Test func deviceAuthenticationCannotReplaceAnExistingCode() async {
        let store = MemoryPasscodeStore()
        _ = store.set("123456")
        let model = AppLockModel(enabled: true, authenticator: MockAuthenticator(result: true),
                                 usesDeviceAuthentication: true, passcodes: store)
        #expect(await !model.enable())
        #expect(model.phase == .locked)
        #expect(store.matches("123456"))
    }

    /// A code lock stays a code lock, even if Face ID becomes available later.
    @Test func aCodeLockIsNotOpenedByDeviceAuthentication() async {
        let store = MemoryPasscodeStore()
        _ = store.set("123456")
        let authenticator = CountingAuthenticator()
        let model = AppLockModel(enabled: true, authenticator: authenticator,
                                 usesDeviceAuthentication: true, passcodes: store)
        await model.didBecomeActive()
        await model.attemptUnlock()
        #expect(authenticator.calls == 0)
        #expect(model.phase == .locked)
        #expect(model.unlock(withPasscode: "123456"))
        #expect(model.phase == .unlocked)
    }

    @Test func repeatedWrongCodesStayLockedAndKeepTheCode() {
        let store = MemoryPasscodeStore()
        _ = store.set("123456")
        let clock = TestClock()
        let model = AppLockModel(enabled: true, authenticator: MockAuthenticator(result: true),
                                 usesDeviceAuthentication: false, passcodes: store,
                                 security: MemorySecurityStore(), now: { clock.now })
        for _ in 0..<50 {
            #expect(!model.unlock(withPasscode: "000000"))
            clock.advance(3_600)
        }
        #expect(model.phase == .locked)
        #expect(model.enabled)
        #expect(model.unlock(withPasscode: "123456"))
    }

    @Test func aRelaunchWithTheLockOnStartsLockedWithTheSameCredential() {
        let store = MemoryPasscodeStore()
        _ = store.set("123456")
        let first = AppLockModel(enabled: true, authenticator: MockAuthenticator(result: true),
                                 usesDeviceAuthentication: false, passcodes: store)
        #expect(first.unlock(withPasscode: "123456"))
        let relaunched = AppLockModel(enabled: true, authenticator: MockAuthenticator(result: true),
                                      usesDeviceAuthentication: true, passcodes: store)
        #expect(relaunched.phase == .locked)
        #expect(relaunched.hasChosenCode)
    }

    @Test func anUnavailableDeviceAuthenticationIsReportedAndStaysLocked() async {
        let model = AppLockModel(enabled: true, authenticator: UnavailableAuthenticator(),
                                 usesDeviceAuthentication: true, passcodes: MemoryPasscodeStore())
        await model.didBecomeActive()
        #expect(model.deviceAuthenticationIsUnavailable)
        #expect(model.phase == .locked)
    }

    @Test func aCancelledPromptIsNotReportedAsUnavailable() async {
        let model = AppLockModel(enabled: true, authenticator: MockAuthenticator(result: false),
                                 usesDeviceAuthentication: true, passcodes: MemoryPasscodeStore())
        await model.didBecomeActive()
        #expect(!model.deviceAuthenticationIsUnavailable)
        #expect(model.phase == .locked)
    }

    @Test func contentIsProtectedInEveryPhaseExceptUnlocked() async {
        let off = AppLockModel(enabled: false, authenticator: MockAuthenticator(result: true))
        #expect(!off.contentIsProtected)
        let model = AppLockModel(enabled: true, authenticator: MockAuthenticator(result: true),
                                 passcodes: MemoryPasscodeStore())
        #expect(model.contentIsProtected)
        await model.attemptUnlock()
        #expect(!model.contentIsProtected)
        model.willResignActive()
        #expect(model.contentIsProtected)
    }

    @Test func backgroundAndForegroundNeverRevealWithoutAuthenticating() async {
        let model = await unlockedSession(ScriptedAuthenticator([true, false, false]))
        model.willResignActive()
        #expect(model.phase == .covered)
        await model.didBecomeActive()
        #expect(model.phase == .locked)
        model.willResignActive()
        #expect(model.phase == .locked)
        await model.didBecomeActive()
        #expect(model.phase == .locked)
    }
}

private final class TestClock: @unchecked Sendable {
    private let mutex = NSLock()
    private var current = Date(timeIntervalSince1970: 1_800_000_000)
    var now: Date { mutex.withLock { current } }
    func advance(_ seconds: TimeInterval) { mutex.withLock { current.addTimeInterval(seconds) } }
}

private final class MemorySecurityStore: AppLockSecurityStoring, @unchecked Sendable {
    private let mutex = NSLock()
    private var record = AppLockSecurityRecord()
    func load() -> AppLockSecurityRecord { mutex.withLock { record } }
    func save(_ record: AppLockSecurityRecord) { mutex.withLock { self.record = record } }
}

/// A device whose every answer a test controls.
private final class FakeLockDevice: Authenticating, @unchecked Sendable {
    private let mutex = NSLock()
    private var _ownerCalls = 0, _passcodeCalls = 0
    var ownerCalls: Int { mutex.withLock { _ownerCalls } }
    var passcodeCalls: Int { mutex.withLock { _passcodeCalls } }
    var ownerResult = true
    var passcodeResult = true
    var available = true
    var enrollment: Data?

    var isAvailable: Bool { available }
    var biometricEnrollmentState: Data? { enrollment }

    func authenticate(reason: String) async -> Bool {
        mutex.withLock { _ownerCalls += 1 }
        return ownerResult
    }

    func authenticateWithDevicePasscode(reason: String) async -> Bool {
        mutex.withLock { _passcodeCalls += 1 }
        return passcodeResult
    }
}

/// LA-011: wrong codes cost time, survive a relaunch, and never lock the owner out for good.
@MainActor
struct AppLockThrottleTests {
    private let code = "123456", wrong = "000000"

    private func codeLock(_ passcodes: MemoryPasscodeStore, _ security: MemorySecurityStore,
                          _ clock: TestClock) -> AppLockModel {
        if !passcodes.hasPasscode() { _ = passcodes.set(code) }
        return AppLockModel(enabled: true, authenticator: FakeLockDevice(), usesDeviceAuthentication: false,
                            passcodes: passcodes, security: security, now: { clock.now })
    }

    @Test func theWaitsGrowAndStopAtAnHour() {
        #expect((1...4).allSatisfy { AppLockThrottle.delay(afterFailures: $0) == 0 })
        #expect((5...9).map { AppLockThrottle.delay(afterFailures: $0) } == [30, 60, 300, 900, 3_600])
        #expect(AppLockThrottle.delay(afterFailures: 500) == 3_600)
    }

    @Test func aFifthWrongCodeRefusesEvenTheRightCodeUntilTheWaitEnds() {
        let clock = TestClock()
        let model = codeLock(MemoryPasscodeStore(), MemorySecurityStore(), clock)
        for _ in 0..<4 { #expect(!model.unlock(withPasscode: wrong)) }
        #expect(model.codeRetryDelay == 0)
        #expect(!model.unlock(withPasscode: wrong))
        #expect(model.codeRetryDelay == 30)
        #expect(!model.unlock(withPasscode: code))
        #expect(model.phase == .locked)
        clock.advance(30)
        #expect(model.codeRetryDelay == 0)
        #expect(model.unlock(withPasscode: code))
    }

    @Test func aCorrectCodeClearsTheCount() {
        let clock = TestClock()
        let security = MemorySecurityStore()
        let model = codeLock(MemoryPasscodeStore(), security, clock)
        for _ in 0..<4 { _ = model.unlock(withPasscode: wrong) }
        #expect(model.unlock(withPasscode: code))
        #expect(security.load().failedAttempts == 0)
    }

    @Test func relaunchingDuringAWaitDoesNotEndIt() {
        let clock = TestClock()
        let passcodes = MemoryPasscodeStore(), security = MemorySecurityStore()
        let first = codeLock(passcodes, security, clock)
        for _ in 0..<5 { _ = first.unlock(withPasscode: wrong) }
        clock.advance(10)
        let relaunched = codeLock(passcodes, security, clock)
        #expect(relaunched.codeRetryDelay == 20)
        #expect(!relaunched.unlock(withPasscode: code))
    }

    @Test func movingTheClockBackDoesNotEndAWaitOrStrandTheOwner() {
        let clock = TestClock()
        let passcodes = MemoryPasscodeStore(), security = MemorySecurityStore()
        let first = codeLock(passcodes, security, clock)
        for _ in 0..<5 { _ = first.unlock(withPasscode: wrong) }
        clock.advance(-86_400)
        let relaunched = codeLock(passcodes, security, clock)
        #expect(relaunched.codeRetryDelay == 30)
        clock.advance(30)
        #expect(relaunched.codeRetryDelay == 0)
        #expect(relaunched.unlock(withPasscode: code))
    }
}

@MainActor
struct AppLockRecoveryTests {
    private func codeLock(_ device: FakeLockDevice, _ passcodes: MemoryPasscodeStore,
                          _ security: MemorySecurityStore = MemorySecurityStore()) -> AppLockModel {
        _ = passcodes.set("123456")
        return AppLockModel(enabled: true, authenticator: device, usesDeviceAuthentication: false,
                            passcodes: passcodes, security: security)
    }

    @Test func aFailedOrCancelledRecoveryChangesNothing() async {
        let device = FakeLockDevice()
        device.passcodeResult = false
        let passcodes = MemoryPasscodeStore()
        let model = codeLock(device, passcodes)
        #expect(model.canRecoverChosenCode)
        #expect(await !model.recoverChosenCode())
        #expect(model.phase == .locked)
        #expect(model.enabled)
        #expect(passcodes.matches("123456"))
    }

    @Test func recoveryUsesThePasscodePromptNotBiometrics() async {
        let device = FakeLockDevice()
        let model = codeLock(device, MemoryPasscodeStore())
        #expect(await model.recoverChosenCode())
        #expect(device.passcodeCalls == 1)
        #expect(device.ownerCalls == 0)
    }

    @Test func aSuccessfulRecoveryOpensClearsTheCodeAndKeepsTheLockOn() async {
        let passcodes = MemoryPasscodeStore(), security = MemorySecurityStore()
        let model = codeLock(FakeLockDevice(), passcodes, security)
        _ = model.unlock(withPasscode: "000000")
        #expect(await model.recoverChosenCode())
        #expect(model.phase == .unlocked)
        #expect(model.enabled)
        #expect(!passcodes.hasPasscode())
        #expect(security.load().failedAttempts == 0)
    }

    @Test func noRecoveryIsOfferedWithoutDeviceOwnerAuthentication() async {
        let device = FakeLockDevice()
        device.available = false
        let passcodes = MemoryPasscodeStore()
        let model = codeLock(device, passcodes)
        #expect(!model.canRecoverChosenCode)
        #expect(await !model.recoverChosenCode())
        #expect(device.passcodeCalls == 0)
        #expect(passcodes.matches("123456"))
    }

    @Test func aDeviceLockHasNoCodeToRecover() async {
        let device = FakeLockDevice()
        let model = AppLockModel(enabled: true, authenticator: device, passcodes: MemoryPasscodeStore(),
                                 security: MemorySecurityStore())
        #expect(!model.canRecoverChosenCode)
        #expect(await !model.recoverChosenCode())
        #expect(model.phase == .locked)
    }
}

@MainActor
struct AppLockEnrollmentTests {
    private let original = Data([1]), changed = Data([2])

    private func deviceLock(_ device: FakeLockDevice, _ security: MemorySecurityStore) -> AppLockModel {
        AppLockModel(enabled: true, authenticator: device, passcodes: MemoryPasscodeStore(), security: security)
    }

    private func store(baseline: Data?) -> MemorySecurityStore {
        let security = MemorySecurityStore()
        security.save(AppLockSecurityRecord(biometricBaseline: baseline))
        return security
    }

    @Test func turningTheLockOnRecordsTheEnrollment() async {
        let device = FakeLockDevice()
        device.enrollment = original
        let security = MemorySecurityStore()
        let model = AppLockModel(enabled: false, authenticator: device, passcodes: MemoryPasscodeStore(), security: security)
        #expect(await model.enable())
        #expect(security.load().biometricBaseline == original)
    }

    @Test func anUnchangedEnrollmentUsesTheNormalPrompt() async {
        let device = FakeLockDevice()
        device.enrollment = original
        let model = deviceLock(device, store(baseline: original))
        await model.didBecomeActive()
        #expect(device.ownerCalls == 1)
        #expect(device.passcodeCalls == 0)
        #expect(model.phase == .unlocked)
    }

    @Test func aChangedEnrollmentRequiresTheDevicePasscodeNotFaceID() async {
        let device = FakeLockDevice()
        device.enrollment = changed
        let security = store(baseline: original)
        let model = deviceLock(device, security)
        await model.didBecomeActive()
        #expect(device.passcodeCalls == 1)
        #expect(device.ownerCalls == 0)
        #expect(model.phase == .unlocked)
        #expect(security.load().biometricBaseline == changed)
    }

    @Test func aFailedPasscodeAfterAChangeStaysLockedAndKeepsTheBaseline() async {
        let device = FakeLockDevice()
        device.enrollment = changed
        device.passcodeResult = false
        let security = store(baseline: original)
        let model = deviceLock(device, security)
        await model.didBecomeActive()
        #expect(model.phase == .locked)
        #expect(model.needsDevicePasscodeForBiometricChange)
        #expect(security.load().biometricBaseline == original)
    }

    /// Lockout or removed enrollment. Apple's prompt can only use the passcode then.
    @Test func unavailableBiometricsFallBackToAppleAuthentication() async {
        let device = FakeLockDevice()
        device.enrollment = nil
        let security = store(baseline: original)
        let model = deviceLock(device, security)
        await model.didBecomeActive()
        #expect(device.ownerCalls == 1)
        #expect(device.passcodeCalls == 0)
        #expect(model.phase == .unlocked)
        #expect(security.load().biometricBaseline == original)
    }
}

@MainActor
struct AppLockBoundaryTests {
    @Test func nothingProtectedIsBuiltBeforeTheFirstUnlock() async {
        let model = AppLockModel(enabled: true, authenticator: MockAuthenticator(result: true),
                                 passcodes: MemoryPasscodeStore(), security: MemorySecurityStore())
        #expect(!model.hasOpenedSinceLaunch)
        await model.attemptUnlock()
        #expect(model.hasOpenedSinceLaunch)
        model.willResignActive()
        #expect(model.hasOpenedSinceLaunch)
    }

    @Test func anUnlockedAppHasNothingToWaitFor() {
        let model = AppLockModel(enabled: false, authenticator: MockAuthenticator(result: true),
                                 passcodes: MemoryPasscodeStore(), security: MemorySecurityStore())
        #expect(model.hasOpenedSinceLaunch)
    }

    @Test func aPhaseChangeIsReportedBeforeTheCallReturns() async {
        let model = AppLockModel(enabled: true, authenticator: MockAuthenticator(result: true),
                                 passcodes: MemoryPasscodeStore(), security: MemorySecurityStore())
        await model.attemptUnlock()
        var seen: [AppLockModel.Phase] = []
        model.onPhaseChange = { seen.append($0) }
        model.willResignActive()
        #expect(seen == [.covered])
    }
}
