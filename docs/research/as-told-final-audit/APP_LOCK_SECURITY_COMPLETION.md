# App Lock Security Completion (LA-007, LA-011, recovery, enrollment)

2026-11-08. **Implemented and passing in focused local tests on iPhone Simulator and macOS.** Real Face ID and Touch ID, the real device-passcode prompt, the real Keychain, VoiceOver, the app-switcher snapshot and live Mac menus are **not verified**. This is not a security certification, and neither platform is release-ready. Nothing was committed or pushed.

Builds on `APP_LOCK_SECURITY_REPAIR.md` (LA-002). All changes are uncommitted on top of `87a91a5`.

## Root causes

| Finding | Cause |
|---|---|
| **LA-007, iPhone:** note content stayed in the accessibility tree while locked | The lock was drawn over a live library. `accessibilityHidden` did not remove content hosted inside a `NavigationStack`. Sheets, full-screen covers and the keyboard sit above an overlay in any case. |
| **LA-007, Mac:** focus, sheets and commands stayed live | An overlay does not resign the first responder or cover sheets, which are separate windows. Menu commands read focused values that stayed set. |
| **LA-007, Mac, found during this work:** note titles stayed readable | `accessibilityHidden` hides SwiftUI text and the editor but **not the rows of a native `List`**. The sidebar and search results are both `List`s. The window title also kept the note or folder name, which the Window menu, Mission Control and accessibility can read. |
| **LA-011:** unlimited code guesses | Nothing counted failures. |
| **Forgotten code:** no way back in | A chosen code had no recovery path. |
| **Enrollment:** a newly added face or finger opened existing notes | The lock did not compare the biometric set with the one it was enabled under. |

## Implementation decisions

**iPhone: hide the main window while locked.** Tearing the library down was rejected. Navigation, sheets, `EditorModel` and `VoiceCaptureModel` are view state, and leaving the screen ends a recording through `finishOnLeave`. A hidden window removes rendering, accessibility, sheets, covers and the keyboard while keeping that state. The separate lock window (`AppLockWindowController`) is needed because the lock cannot be shown inside a hidden window. An opacity-based approach and `accessibilityHidden` alone were both tried and failed the UI tests.

**Mac: no separate lock window.** A hosted accessibility test shows that `accessibilityHidden` removes SwiftUI content and the editor on Mac, so a second window per scene is not justified. It is supplemented where it falls short:

- `List`s leave the window while locked (`absentBehindLock`). Their selection lives outside the list and comes back. Sidebar scroll position does not.
- The window title becomes "As Told" while locked.
- `MacLockIsolation` hides sheets and child windows and resigns the first responder.
- Window and editor actions are withdrawn, and New Note is guarded, so menus cannot act.

**Both platforms: nothing protected is built before the first unlock of a launch.**

**Wrong codes.** Four free attempts, then 30 seconds, 1, 5 and 15 minutes, then 1 hour for each further failure. The record lives in the device Keychain (`WhenUnlockedThisDeviceOnly`, no secrets in it) and survives relaunch. If the clock moves backward, the wait restarts. Notes are never touched.

**Recovery.** "Forgot your code?" appears only when device authentication is available, and uses Apple's prompt. On success the code is cleared and the library opens. The lock stays on and falls back to device authentication until a new code is set. Biometrics being unavailable, failing or being cancelled never resets a code. Setup states: "As Told asks for this code to open. Your device passcode can reset it." As the owner accepted, this makes the code an additional privacy barrier, not an independent security factor.

**Enrollment.** The biometric state hash is recorded when the lock is enabled. If it has changed, the next unlock requires the device passcode, and only that success adopts the new set. A lock enabled before this change has no recorded state, so it adopts the current one after its next successful unlock.

**Device-passcode prompt.** Apple's APIs only: a throwaway Keychain item protected by `.devicePasscode` forces the passcode rather than biometrics. No imitation UI, stored passcode or recovery credential exists.

**Database.** No code path resets, deletes or re-keys the note database.

## Changed files

- **Shared lock:** `Features/AppLock/AppLockModel.swift`, `AppPasscodeStore.swift`, `Authenticator.swift`, `LockView.swift`
- **iPhone:** `App/AppRootView.swift`, `App/DebugSupport.swift` (debug-only lock-code launch argument and in-memory stores)
- **Mac:** `Mac/MacRootView.swift`, `AsToldMacApp.swift`, `MacNoteEditorView.swift`, `MacSidebarView.swift`, `MacWorkspaceView.swift`
- **Rules:** `RULES.md` §1 and §3
- **Tests:** `Tests/YourlyTests/AppLockStateTests.swift`, `Tests/YourlyUITests/NavigationUITests.swift`, `Tests/AsToldMacTests/MacNavigationTests.swift`

`project.yml` and the Xcode project are unchanged.

## Test results

Focused runs only, on the final code. No full suite was run.

| Run | Result |
|---|---|
| iOS App Lock unit tests (8 suites) | **46 of 46 passed** |
| iOS UI tests, simulator `AsTold-FinalAudit-SE` | **5 of 5 passed** |
| Mac unit and hosted accessibility tests (3 suites) | **21 of 21 passed** |
| Release compile, iOS Simulator and macOS (unsigned) | Both succeeded |
| Mac XCUITests | **Not run** (they take over the desktop and quit a running As Told) |
| Full iOS and Mac suites | **Not run** (excluded by the brief) |

Before the implementation: 22 unit-test issues and 4 of 5 UI tests failed on iOS, and the Mac focus, sheet and accessibility tests failed. During the work:

- The Mac `List` check first crashed because of a bug in the test's tree walker, not the app. It then failed its own control, because the walker could not see list rows at all. With the walker fixed, it reported the real leak.
- The real-sidebar test fails with the sidebar gate removed and passes with it restored.

## Coverage by required check

"Automated" means the test uses fakes for Apple's authentication and, except where noted, an in-memory store.

| Check | Status |
|---|---|
| Locked accessibility-tree isolation | iPhone: automated UI test. Mac: hosted test on a representative view and on the real sidebar. **The full Mac window and live VoiceOver are unverified.** |
| Editor focus and keyboard while locked | iPhone: UI test. Mac: two-window focus test. |
| Sheets and full-screen covers at lock time | iPhone: full-screen cover UI test. Mac: sheet hidden and restored. |
| Secondary Mac windows and menu commands | Isolation is applied per window and tested on two windows. **Menus and the window title are checked by source reading only.** |
| Repeated wrong-code delays | Automated |
| Relaunch during a delay | Automated, with a new model on the same store. **The real Keychain is unverified.** |
| Failed and cancelled recovery | Automated with fakes. **The real prompt is unverified.** |
| Biometric enrollment changes | Automated with fakes. **Real enrollment hashes are unverified.** |
| Device-passcode fallback | Automated with fakes. **The real prompt is unverified.** |
| Successful unlock and note restoration | iPhone: UI tests restore an open note and a cover. |
| Background and foreground transitions | Automated at model level. Re-lock is covered by a UI test. **The app-switcher snapshot is unverified.** |

## Known limits

- Moving the device clock **forward** shortens a wait. Only backward moves are detected.
- If the security record cannot be read from the Keychain, it is treated as empty, which resets the failure count.
- Keyboard focus is not restored after unlock. The note and its text are.
- On Mac, the sidebar's scroll position resets after a lock.
- On Mac, if the Keychain reports a missing entitlement (unsigned builds), the passcode gate falls back to device-owner authentication, which may accept Touch ID. Signed builds must be checked.
- Other Mac surfaces backed by native views were checked by test type, not exhaustively: `TextField`, `ScrollView` and an `NSTextView` body are covered.

## Manual verification checklist (unverified)

Needs a signed build on real hardware.

**iPhone**
1. Face ID lock: leave and return. Cancel the prompt: the app stays locked.
2. Fail Face ID until it locks out: the device passcode is offered, and notes stay hidden until it succeeds.
3. Add or reset a face in Settings, then return: Face ID alone must not open. The device passcode is required. The next unlock uses Face ID normally.
4. Remove the device passcode: the lock stays closed and asks to set a passcode.
5. Chosen code: five wrong entries start a 30-second wait. Force-quit and relaunch: the wait continues.
6. "Forgot your code?": cancel changes nothing. The correct device passcode opens the app and clears the code, and notes are intact.
7. With VoiceOver on and a note open: lock, then swipe through everything. Only the lock screen is announced.
8. Check the app-switcher snapshot with a note open: no text is readable.
9. Lock during a recording: the recording survives and the note is intact after unlock.

**Mac**

10. Touch ID lock with a sidebar, a search and a second window open. Lock: with VoiceOver and Accessibility Inspector, no note or folder name is exposed in any window.
11. While locked, check the Window menu and Mission Control: titles read "As Told".
12. While locked, try New Note, the Format and Voice menus, and shortcuts: nothing acts.
13. Lock with a Rename Folder alert open, and with a voice note recording: both are hidden, and both are back after unlock.
14. Confirm a signed build uses the device-passcode gate rather than the entitlement fallback.

## Remaining release gates

- Everything in the manual checklist above
- Full iOS and Mac test suites, and Mac XCUITests with the owner's approval
- A signed build exercising the real Keychain items
- Independent security review, if a security claim will be made publicly. `RULES.md` still treats the lock as an access gate, not encryption
- Owner review of the setup wording for code recovery
