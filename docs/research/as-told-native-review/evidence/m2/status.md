# M2 evidence — explicit save outcomes and durable editor baselines

Date: 2026-10-30. **Implemented; focused native verification passed.** This is bounded verification, not release certification. M2 and M3 remain release gates; M3 transcript recovery is separate and unimplemented here.

## Reproduced causes and correction

The original Mac save path mutated the Note before a throwing save, then compared the next editor buffer against that mutated model. The injected-error reproducer actually failed: retry attempted only one write instead of two and left the context dirty (`reproduction.txt`, exit 65; the original test is retained in `reproduction.swift`). The corrected regression passes.

`EditorSaveSession` stores a value snapshot of the last acknowledged title/body, using exact UTF-8 equality. Inserted, unattached, or already-mutated models do not establish a saved baseline. Only a successful write advances the baseline; failure leaves the latest edits dirty. Attempt generations stop an older acknowledgement from clearing newer attempts. Explicit outcomes distinguish saved, unchanged, discarded, failed, and superseded operations.

App-owned sessions retain failed edits after navigation and Mac window handoff. The error-only banner offers Retry; retry uses the latest pending words. Sync holds remain until successful persistence, and ordinary writing still autosaves. No routine Save button was introduced.

A real hosted Mac window-close test initially failed (`window-close-1.txt`): `onDisappear` alone did not flush the body before closure. The correction handles `NSWindow.willCloseNotification`, keeps finish idempotent, and releases the editing claim only after the final flush. A waiting second window then acquires the retained pending state. Old finished editors cannot subsequently save over the new owner.

Deletion first commits registered live editor buffers. Failed delete/restore operations restore their prior deletion state, expose Retry, and acknowledge only successfully persisted notes. They never roll back the entire context or overwrite unrelated pending content. Empty-draft disposal retains its explicit failure outcome.

## Executed checks

- Final Mac selection: **21 Swift Testing tests in 8 suites**, including all 29 M1 title-persistence scenarios, two M1 hosted title sequences, injected save failures, generation checks, empty-draft retry, registry ownership, native table-cell flush, and the parameterized close/navigation handoff test.
- Final iOS selection: **32 Swift Testing tests in 7 suites**: editor behavior, empty-draft durability, shared titles, injected failures, hosted navigation, existing deletion retention, and injected delete/restore failure tests.
- Production Mac UI: **1 XCTest test** through Learning folder → editor → Back → reopen, repeated with title, body-only and untouched navigation. Reported separately from persistence-function and hosted-view tests.
- Failure → retry → independently reopened disk containers verifies exact pending content on both platforms. Delete/restore failure → retry → disk reopening also passed. Synthetic stores disable automatic saves during the controlled persistence tests.
- `git diff --check` passed. Saved baseline hashes confirm unrelated local work was preserved. Incremental patches and `final-manifest.json` identify this milestone's changes independently of preexisting repository edits.

Exact commands and raw outcomes are in `mac-final-4.txt`, `mac-ui-final-3.txt` and `ios-final-2.txt`. Earlier successful runs (`mac-final-2.txt`, `ios-final.txt`, `mac-ui-final-2.txt`) independently record 21 Mac tests, 32 iOS tests, and the one UI test. `table-cell-check.txt` passed one actual selected test; the earlier selector without parentheses selected an empty suite and is not counted as a pass for that scenario. The attempted combined native/UI selection (`mac-final-3.txt`) was rejected before building because the UI target belongs to a separate scheme; final runs use the existing schemes separately. Repeated runs are not added together as extra coverage.

## Native scenarios versus limits

The Mac hosted tests use real NSWindows and native text views. They type before the debounce deadline, close a window or replace the hosted editor for navigation, transfer to an already-waiting second window, type newer words, close, retry, and reopen the disk store. The iOS hosted test uses a UIWindow/UIHostingController and native text input, leaves and reopens the editor, retries retained edits, and reopens the disk store. These lifecycle tests are not substitutes for the separate production-navigation UI test.

Retry is invoked through production session/deletion methods in the injected-error tests; no claim is made that an XCUITest clicked the error banner during a simulated disk failure. The table-cell test exercises the native commit operation; the full background/scene lifecycle with an actively edited cell has not been separately driven end to end. These presentation/lifecycle combinations remain release-validation work.

There are no remaining Xcode license/toolchain blockers. SwiftUI state-during-update diagnostics, XCTest display-coordinate warnings, and iOS keyboard/SDK diagnostics appeared despite passing assertions; their broader investigation belongs in M6. This was not a full test-suite run.

Failed edits remain recoverable in memory while As Told remains running. **Crash, force-quit, OS termination, and restart recovery before a successful retry are not provided or verified.** A successful retry followed by a fresh disk-container reopen is verified. No transcript recovery storage or delivery acknowledgement was added; M3 must distinguish insertion, persistence and restart recovery. Existing iOS no-op timestamp behavior remains for M4. Calendar changes here only surface deletion errors; M5 freshness/selection correctness still comes before appearance work.

## Exact changed files

- `Core/Persistence/EditorSaveSession.swift` (new), `Core/DesignSystem/SaveFailureBanner.swift` (new).
- `Features/Editor/EditorModel.swift`, `Features/Editor/EditorView.swift`.
- `App/AppRootView.swift`, `Mac/AsToldMacApp.swift`, `Mac/MacRootView.swift`, `Mac/MacNoteEditorView.swift`.
- `Core/Persistence/NoteDeletion.swift`, `Core/Persistence/RecentlyDeletedNotes.swift`.
- `Features/Home/HomeView.swift`, `Features/Calendar/CalendarPage.swift` (delete retry presentation and preflight only).
- `Tests/AsToldMacTests/MacNotePersistenceTests.swift`, `Tests/YourlyTests/EditorModelTests.swift`, `Tests/YourlyTests/NoteStoreDeleteTests.swift`.
- Review milestone/validation documents and this evidence directory. The ignored generated Xcode project adds references for the two new shared files; `project.yml` is unchanged.

M1's shared stored-title contract is preserved. Models, migrations, body format, sync algorithm, and voice delivery remain unchanged. No commit, push, deployment, or cloud-environment change was performed.

The task-created iOS simulator was deleted after testing. Synthetic Mac lifecycle stores were removed only after test hosts exited; cleanup logs are retained alongside the test evidence.

## M3 follow-up

M3 subsequently verified actual Mac Retry interaction through XCUITest and hosted active-table lifecycle across delivery, inactive scene phase, navigation and window handoff. The iOS banner interaction and active-cell OS-background checks remain on the [release checklist](../../09-release-checklist.md). See [M3 evidence](../m3/status.md); restart recovery remains an explicit unimplemented decision.
