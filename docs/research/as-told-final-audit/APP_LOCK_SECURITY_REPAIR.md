# App Lock Security Repair (LA-002)

2026-11-08. **The bypass is closed in focused local coverage.** Real Face ID and Touch ID, VoiceOver, and release builds are not verified, and neither platform is release-ready. Nothing was committed or pushed.

## Root cause

`AppRootView` built the lock with `usesDeviceAuthentication: AppLockCopy.hasBiometry`, a reading of what biometrics could do at that moment. `LockView` and `AppLockModel` used that reading to decide how an **existing** lock opens.

A lock turned on with Face ID stores no code. After a lockout, denied permission or removed enrollment at cold launch, the reading was false and no code existed, so `LockView` showed **first-time setup**. Then:

- **Cancel** called `disable()`, which removed the lock and revealed the notes.
- **Entering any new code twice** called `enable(withPasscode:)`, which unlocked the notes and replaced the lock.

Setup and unlock were one code path, with no check that a lock already existed.

## Authentication behaviour

| Situation | Before | After |
|---|---|---|
| Face ID lock, biometrics work | Apple prompt | Unchanged |
| Face ID lock, biometrics unavailable at cold launch | **Setup screen, bypass** | Apple's authentication, falling back to the device passcode; stays locked on failure |
| Cancelled or failed prompt | Locked | Locked |
| Lock screen: Cancel | **Disables the lock** | Not offered |
| Choosing a code while a lock exists | **Unlocks and replaces it** | Refused |
| `disable()` while locked | **Removes the lock** | Refused |
| `enable()` while a lock exists | **Could replace a code** | Refused |
| Code lock, biometry becomes available later | Face ID prompt, code ignored | Code still required |
| Device cannot offer any authentication | Setup screen | Locked, and says to set a device passcode |
| Library controls behind the lock | Enabled | Disabled |
| Mac menu commands while locked | Live | Window actions withdrawn |

The credential is now `AppLockModel.unlockMethod`: a stored chosen code means `.chosenCode`, otherwise `.deviceAuthentication`. `usesDeviceAuthentication` now only decides how Settings turns the lock **on**. `enabled` can no longer be set from outside the model.

## Files changed

| File | Change |
|---|---|
| `Features/AppLock/AppLockModel.swift` | `unlockMethod`, `contentIsProtected`, `deviceAuthenticationIsUnavailable`, guards on `enable`, `enable(withPasscode:)`, `disable`; private `enabled` setter |
| `Features/AppLock/LockView.swift` | Unlock only, no setup or Cancel; unavailable message; `protectedBehindLock` |
| `Features/AppLock/Authenticator.swift` | `isAvailable`; corrected comment |
| `App/AppRootView.swift`, `Mac/MacRootView.swift` | Content disabled while protected; Mac window actions withdrawn |
| `RULES.md` §1 and §3 | Lock method fixed at setup; the lock screen never disables or sets up |
| Tests | `AppLockStateTests.swift`, `NavigationUITests.swift`, `MacNavigationTests.swift` |

## Tests executed

All selections used isolated DerivedData. The iOS runs used the `AsTold-FinalAudit-SE` simulator. The Mac run was hosted unit tests only. No full suite ran.

| Run | Result |
|---|---|
| Red, before the fix | iOS: 13 failed expectations across 5 bypass tests; the UI test also failed |
| After the state-machine fix | Bypass tests passed. 3 expectations for stubbed behaviours failed, and the UI test failed because "New note" was reachable behind the lock |
| **Final iOS unit tests** | **28 of 28 passed** |
| **Final iOS UI tests** | **2 of 2 passed**, including one expected failure recording LA-007 |
| **Final Mac hosted tests, clean build** | **17 of 17 passed** (`MacAppLockConfigurationTests`, `MacNavigationTests`) |

Two earlier Mac runs failed before any test ran, with "Could not launch AsToldMacTests" (RunningBoard error 5), on incremental rebuilds. A clean build passed.

| Requested case | Coverage |
|---|---|
| Biometric unlock, cancel, lockout, denial, enrollment change, no hardware | Fakes. Each reaches the model as success or failure, tested at both launch readings |
| Relaunch with a lock enabled | Model test |
| Setup versus existing lock | Model tests |
| Repeated incorrect passcodes | 50 wrong codes stay locked, correct code still opens |
| Background and foreground | Model tests |
| Protected UI isolation | Model test plus iOS UI test. Partial, see below |

One existing test changed. `becomingActiveWithoutBiometryDoesNotPresentSystemAuthentication` required no prompt for an enabled lock with no code, which was the bypass state. It now covers a lock with a chosen code, and the no-code case is tested separately.

The simulator reports authentication as available, so the on-screen "set a device passcode" message was verified only at model level.

## Security assumptions

- A person who knows the device passcode is the device owner, matching Apple's own fallback.
- The app lock is an access gate, not encryption (`RULES.md` §3).
- A lock with no stored code uses device authentication. If the Keychain code is unreadable, the lock fails closed to Apple's authentication.

## Open: LA-007 is only partly addressed

Controls behind the lock are disabled, but these remain:

1. **Reproduced:** note text inside `NavigationStack` remains in the accessibility tree while locked. `accessibilityHidden` does not reach it, and neither did `opacity(0)`, which was tried and removed. The UI test records this as an expected failure.
2. **Static, not reproduced:** iOS sheets and full-screen covers, including the table reader, present above the root overlay and could remain on top of the lock.
3. **Static, not reproduced:** a hardware keyboard can still type into the focused editor behind the lock. Mac sheets have the same concern.

A separate lock window that hides the main window would address all three. That belongs to the LA-007 item.

## Remaining manual verification (real devices)

- [ ] Face ID and Touch ID: success, cancel, and system passcode fallback
- [ ] Lockout from repeated failures, then cold launch: passcode prompt, no setup screen
- [ ] Face ID permission denied for As Told, then cold launch
- [ ] Remove all enrolled biometrics, then cold launch
- [ ] Remove the device passcode: stays locked and shows the message
- [ ] App-switcher snapshot, background and foreground, repeated launches
- [ ] VoiceOver and Full Keyboard Access on the lock screen
- [ ] A focused title field after unlocking, since disabling content may drop focus
- [ ] Mac: Touch ID and password, locked menu commands, lock across multiple windows
- [ ] Release builds on both platforms

## Decisions for the owner

1. **Forgotten chosen code.** There is no recovery, by design. Options: keep it, accepting that the library is unreachable, or allow device-owner authentication as recovery, which is more forgiving but no longer needs the code.
2. **Attempt limits (LA-011).** Wrong codes are unlimited. A delay after repeated failures would be a small addition.
3. **Biometric enrollment changes.** A newly enrolled face or finger is accepted, as Apple's prompt allows. Detecting changes would add a re-authentication step.
4. **Device passcode prompt in a rare case.** A device with no biometrics and a lost Keychain code now gets the system passcode prompt, the only secure route left. `RULES.md` otherwise avoids that page on such devices.
