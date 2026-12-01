# As Told — Phase A correctness and reliability

**Dates:** 2026-11-11 to 2026-11-12. **Starting point:** branch `feat/astold-unified-mac-ios`, checkpoint `e0de210`. **Nothing committed or pushed.** No deployment, no Cushn change, no personal notes or recordings read; every check used synthetic data, the iPhone audit simulators, or a throwaway Mac test library in the app's own temporary folder.

| Item | Finding | Result |
|---|---|---|
| A1 | Recording lost on crash / force-quit (P0) | **Fixed.** Reproduced and fixed; real-recorder and kill-and-relaunch proof on iPhone Simulator |
| A2 | AT-006 failed-save restart recovery | **Fixed.** Local recovery drafts; kill-and-relaunch proof on iPhone Simulator |
| A3 | LA-004 Mac quit-time flush | **Fixed and measured.** Normal quit was already safe; quit during failing saves now leaves a recovery draft |
| A3 | LA-005 Mac zero-window launch | **Root cause found.** A stray launch argument is read as a document to open. Normal launches show a window. No app change |
| A4 | AT-017 multi-line Undo | **Narrowed, still open.** The undo stack is correct; the first hardware ⌘Z after an edit-menu Select All never reaches it |
| A4 | LA-015 emptying a note bypassed Recently Deleted | **Fixed** |
| A4 | AT-015 compact Mac calendar | **Unchanged code, not re-rendered.** Mac UI runner blocked on automation authorization |

## A1 — Crash-safe voice recording recovery

**Root cause, measured.** `AVAudioRecorder` wrote AAC `.m4a`. The MPEG-4 index is written only when the file is closed, so a process killed mid-recording leaves nothing any reader can open. Every word was lost, regardless of what the launch sweep did.

| Experiment | Result |
|---|---|
| Writer killed with `SIGKILL` 4.0 s in: AAC `.m4a` | unreadable |
| Same, AAC in `.caf` / PCM in `.wav` | 0 s readable |
| Same, **16-bit PCM in `.caf`** | **3.91 s readable** |
| Real `AVAudioRecorder` (simulator), byte copy taken at 2.5 s while still recording, old AAC format | unreadable (`nil`) |
| Same, new PCM `.caf` format | **2.27 s readable**, offered by recovery |

**Changes**
- **Capture format** (`AVAudioRecorderService`). The microphone now writes 16-bit mono PCM `.caf` at the same 44.1 kHz.
- **Upload format** (`RecordingEncoder`). Immediately before upload, the `.caf` is encoded to the same mono AAC `.m4a` as before, so the relay sees no change. The `.caf` is deleted only after the `.m4a` exists, measures, and has been adopted (and re-remembered if it was retained). A termination at any point leaves at least one readable copy. A failed encode keeps the capture for Retry and is never uploaded.
- **Launch recovery** (`InterruptedRecordingRecovery`, `LaunchVoiceRecovery`, once per process before any capture can start).
  - A left-behind recording that holds at least one second of audio and is under 24 hours old (measured from when it was last written) is kept and offered on the existing one-recording recovery surface.
  - If the slot is already taken, the recording waits, inside its own 24 hours, for a later launch.
  - Unreadable files, for example while the device is locked, are kept and not offered.
  - No-audio files, sub-second files, and anything past 24 hours are deleted as before.
- **Consent.** A recovered recording that may predate the transcription disclosure asks for it before sending (`.interrupted` origin; Not Now keeps it). Retry refuses while a send is in flight, so double taps send once.
- **Copy.** "We saved a recording from when As Told last closed." with **Transcribe** and **Delete Recording**, on both platforms.
- **Cleanup.** Cancel now also deletes an encoded upload. The Mac's hosted-test runs no longer write to the real retention slot.
- **Unchanged.** The five-minute cap, no playback, no audio list, nothing uploaded without a tap, and audio kept separate from notes.

**Tests (all synthetic):**
- New unit suites: premise, recovery, encoded upload and consent. These include the leave-during-encode, double-tap and cancel-after-encode cases.
- Real-recorder suite: serialized, needs microphone access on the simulator, which was granted on the audit SE simulator.
- Three kill-and-relaunch UI tests on the real app: recording is killed mid-capture, then (a) offered and only transcribed on tap, (b) deleted and never offered again, or (c) dismissed and offered again next launch.

| Run | Result |
|---|---|
| iOS voice + recovery unit suites | 227 passed, 3 skipped (no microphone at that time) |
| iOS real-recorder suite after granting microphone | 3 of 3 |
| iOS kill/relaunch + existing recovery UI tests | 13 of 13 |
| Mac voice + recovery unit suites (clean build) | 204 passed, 5 skipped (no microphone on the Mac test host) |

## A2 — Durable failed-save recovery (AT-006)

**Design** (`Core/Persistence/FailedSaveDrafts.swift`, small by intent; no SwiftData entity or migration):
- **When a draft is written.** Only when an editor save fails. The session writes its latest title and body to one JSON file, refreshes it on every further failure, and deletes it on its next success.
- **Where it lives.** Files sit in `Application Support/Unsaved Writing`, which is:
  - protected with `completeUnlessOpen` on iPhone, and owner-only;
  - excluded from iCloud, device and Time Machine backups;
  - outside SwiftData, so no sync path sees them;
  - never logged.
- **Scope.** A session never deletes another process's draft.
- **At the next launch:**
  - A draft whose words already reached the note, or whose recovery already made its note, is removed silently. The recovered note reuses the draft id, so an interrupted recovery is never duplicated.
  - Every other draft is offered behind App Lock: **Recover as New Note** (the last saved note is never overwritten), **Discard**, or **Not Now**.
- **Wiring.** Both platforms are wired. On the Mac, the offer comes before any editor opens.

**Proof.** Unit suites cover writing and removal, live-session exclusion, cross-process safety, staleness, duplicate prevention, folder fallback, discard, Not Now, backup exclusion and permissions.

UI tests on the real iPhone app, with every save failing and autosave off for that test library only, then the process killed:
- the writing is offered and recovered once;
- discarded, it never comes back;
- after Not Now, it is offered again.

| Run | Result |
|---|---|
| iOS editor/save/draft suites + UI | 52 of 52 unit, 3 of 3 kill/relaunch UI (after fixing two defects in my own tests: an `unowned` capture, and a row query that matched the alert) |
| Mac draft suites (clean build) | 25 of 25, 0 state-update warnings |

## A3 — Mac quit and launch (LA-004, LA-005)

**LA-004.** Measured, not assumed. The check:
1. A DEBUG-only hook (`-macDebugTypeThenQuit`, test library only) types into a new note and holds that editor's autosave at 60 s.
2. It then calls `NSApp.terminate`, the ⌘Q path.
3. The throwaway store is read with `sqlite3`.

- **Before the fix:** a normal quit already kept the words through the existing scene-phase and window-close flushes.
- **Added:** `EditorSaveRegistry.flushAllForTermination()` on `NSApplication.willTerminateNotification`. It commits every open editor, including the debounce and table cells, and retries detached failed sessions. Anything that still fails has already left an A2 draft, so quitting is never held up.

| Quit check | Result |
|---|---|
| Normal quit, fixed build | 5 of 5 kept the words, no drafts |
| Quit while every save fails | 3 of 3: nothing in the note, one recovery draft with the words |
| Unit: quit flush commits open + detached sessions; counts and drafts a failure | 2 of 2 (Mac) |

**LA-005.** Window counts measured with Core Graphics, without automation (`evidence/phase-a/a3-measurements.txt`).

| Launch arguments | Usable windows |
|---|---|
| None besides `-inMemoryStore` | 1 (repeated) |
| A value-less flag followed by a `-key value` pair (e.g. `-inMemoryStore -ApplePersistenceIgnoreState YES`) | 0 |
| The same pair placed first, or the flag given a value | 1 |

Interpretation:
- **Cause.** AppKit pairs launch arguments, and the one stray token is taken as a document to open. A document-open launch does not present the default `WindowGroup` window.
- **Normal launches.** Dock, Finder or `open` with no arguments don't produce a stray, and every one showed a window.
- **No app change.** `.defaultLaunchBehavior(.presented)` was tried and did not change the 0-window case, so it was reverted.
- **The UI tests' ⌘N workaround.** The standard UI-test argument list shows a window under `open`. The XCUITest launch path itself could not be rerun.

**Blocked.** The Mac UI-test runner failed with "Timed out while enabling automation mode": macOS needs the owner to authorize UI automation. `MacQuitAndLaunchUITests` (quit right after typing, relaunch) is written and builds, but has not run.

## A4 — Additional correctness

**AT-017 (P1 → narrowed).**
- **Tests added.** A hosted test types the three lines key by key, lets the run loop turn between keys, converts and undoes once, for all three list styles. It passes.
- **Probe of the real app,** logging undo-manager notifications (`evidence/phase-a/at017-undo-manager-probe.txt`):
  - The conversion registers one inverse, and the first undo that reaches the manager restores the lines exactly.
  - The UI test's first ⌘Z after an **edit-menu Select All** produces no will-undo at all; it never reaches the text view's undo manager. With no edit menu, one ⌘Z undoes.
  - The text view is first responder in the key window, and the menu is gone (0 items) at conversion. Dismissing the edit-menu interaction before converting changed nothing.
- **Classification.** A UIKit hardware-key delivery issue after an edit-menu session, not an undo-stack defect.
- **Left as is.** The UI test is unchanged and still fails. All probes and the diagnostic test were removed.
- **Still to check:** on a real device, a hardware keyboard and the shake or three-finger undo.

**LA-015 (fixed).**
- **What changed.** Emptying a note whose words ever reached disk, and leaving, now moves it to Recently Deleted holding its last words, so restoring brings them back. A draft that never held words is still removed outright.
- **On failure.** If the move cannot be saved, the note stays as the writer left it and Retry tries again.
- **Tests.** 4 new tests. The existing `failedFinishDoesNotDiscardEmptyLookingPendingEdits` asserted the old hard delete; its final expectation now asserts the new contract, and its failed-save check is unchanged.
- **Gap.** No immediate Undo banner for this path.

**AT-015.**
- **Code unchanged.** `MacCalendarLayout` / `MonthGrid` are byte-identical to the Batch 4-verified code. The only change since `87a91a5` in `MacWorkspaceView` is App Lock hiding on the search pane.
- **Not re-rendered.** A rendered recheck needs the Mac UI runner (above).

**Pre-existing, not fixed.** `EmptyDraftHomeUITests` (2 tests) fail identically on checkpoint `e0de210`: they look for the seeded "Alaska" note as a standalone Home row, but the seed now places it in a folder.

## A5 — Milestone runs (once each)

| Run | Result |
|---|---|
| Full iOS unit suite (SE simulator, microphone granted) | **1,570 of 1,570**, 0 skipped, **0** state-update warnings |
| Full Mac unit suite | **Not run.** Three attempts from clean builds hung with "The test runner hung before establishing connection". A pending macOS UI-automation authorization (`automationmode-writer`, started by the blocked Mac UI-test attempt) was still waiting; after that, even a focused 2-test selection hung. Focused Mac suites earlier in Phase A passed (204 voice/recovery, 25 drafts, 17 drafts + quit flush, 0 state-update warnings) |
| Unsigned Release, iOS Simulator | succeeded |
| Unsigned Release, macOS | succeeded |
| Relevant UI regressions (iOS) | 13 voice recovery, 3 failed-save recovery, draft lifecycle, structured editor undo (AT-017 still fails), empty-draft home (pre-existing failure) |

## Files changed

- **Core:**
  - new `Core/Voice/RecordingEncoder.swift`, `Core/Voice/InterruptedRecordingRecovery.swift`, `Core/Persistence/FailedSaveDrafts.swift`
  - changed `AVAudioRecorderService`, `RetainedVoiceRecording`, `VoiceErrorCopy`, `VoiceDiagnostics`, `EditorSaveSession`
- **iOS:** `VoiceCaptureModel`, `RecoveredRecordingView`, `HomeView`, `EditorModel`, `AppRootView`, `DebugSupport`
- **Mac:** `AsToldMacApp` (quit flush; DEBUG test store and type-then-quit hook), `MacRootView`, `MacQuickVoice`, `MacNoteEditorView`
- **Tests:**
  - new `InterruptedRecordingRecoveryTests`, `FailedSaveDraftTests` (includes quit-flush and LA-015 suites), `VoiceTerminationRecoveryUITests`, `FailedSaveRecoveryUITests`, `MacQuitAndLaunchUITests`
  - changed `StructuredEditorUndoTests`, `EditorModelTests`
- **Docs:** `RULES.md` (§2 voice recovery, §3 temporary audio and capture format, autosave failure drafts, empty drafts, tech stack, release gate), `docs/10-voice-v2.md` (sweep table), `FINAL_AUDIT.md` and this report.
- **Project:** `project.yml` (new tests in the Mac target).

## Remaining risks and unverified items

- **Real devices.** Not verified on a real iPhone or Mac: crash recovery with a real microphone, a force-quit from the app switcher, and a locked-device launch (unreadable files are kept by design). iOS may also purge the temporary folder under storage pressure; recordings were not relocated, under `RULES.md` §3.
- **Duplicate transcription.** A crash after a transcript was inserted but before its audio was deleted could offer that recording again; the window is milliseconds. A crash mid-upload can mean a recording the relay already transcribed is offered again; it is sent only on tap.
- **Mac UI tests.** Blocked until the owner authorizes UI automation. That blocks `MacQuitAndLaunchUITests`, an AT-015 rendered recheck, and the LA-005 XCUITest launch path.
- **AT-017** remains open as above. **LA-015** has no Undo banner.
- **A2 drafts** are only as durable as the write itself. If the draft write also fails, the words survive only in memory, as before.

**Phase B readiness.** No P0 data-loss or privacy issue found in Phase A remains open. Before or alongside Phase B:
- the Mac UI-runner authorization;
- AT-017's device check;
- the stale empty-draft UI tests;
- real-device verification of A1 to A3.
