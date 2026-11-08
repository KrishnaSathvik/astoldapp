# M3 transcript delivery evidence

Date: 2026-10-30. **Delivery fixes implemented; focused native verification passed. Restart recovery remains an explicit, unimplemented product-contract decision.** M1 stays verified. M2/M3 release gates are not waived.

## Reproduced problems

1. With fake transcription and an injected failing `EditorSaveSession` write, the shared capture returned to idle, cleaned successful-transcription audio, and announced “Transcript added” despite the unacknowledged delivery. The baseline assertion failed on both native builds (`reproduction-mac.txt`, `reproduction-ios.txt`). The iOS assertion executed and failed, but Xcode stalled afterward; that task-owned process was interrupted/terminated (final exit -9), not reported as a successful test command.
2. The first real hosted iOS delivery/navigation test exposed a separate overwrite: inserting into the model, then immediately leaving, committed the native text view's old buffer over the transcript. `ios-2.txt` records the three failing content assertions. Synchronous native insertion fixed this; subsequent runs pass active delivery immediately followed by navigation, closed-editor delivery, reopened-editor delivery, and reading-only insertion without taking keyboard focus.
3. Source inspection found iOS Quick Capture only inserting into a context, Mac direct/quick helpers suppressing persistence errors, and callbacks retaining mutable destination/editor state. These paths now use the shared acknowledged save session. The six-route failure matrix is post-correction coverage; it is not presented as six separate pre-correction UI reproductions.

## Four distinct states

| State | Evidence / behavior |
|---|---|
| Transcription completed | Fake service returned text; the capture announces **Transcription complete**. Successful-transcription audio cleanup remains immediate. |
| Text inserted | A per-capture `TranscriptDelivery` identifies its one destination and applies text once. Active delivery resolves the current editor owner, commits pending cells, and updates the native buffer synchronously. Closed/deleted/discarded destinations use the same ordinary-note rules, with a replacement note when the original no longer exists. |
| Text persisted | Only `EditorSaveSession`'s acknowledged baseline establishes durability. Failed delivery stays dirty and retryable; independently opened disk containers verify exact content after successful retry. |
| Text recoverable after restart | **Not implemented or claimed.** A separate reader cannot see the failed transcript before retry. No successful-write acknowledgement means the words may exist only in memory. The test does not pretend to be a process-kill/restart demonstration. |

`TranscriptDelivery` owns insertion identity, not a second save-state system. It delegates persistence and retry to the existing `EditorSaveSession` / app-owned registry. Repeated callbacks do not reinsert text or create another note; a changed payload for the same receipt is rejected. Retry writes the latest pending content, preserving intervening edits, without calling transcription again. Current-owner insertion callbacks replace stale ones on handoff.

Quick and recovered captures keep one delivery identity in the capture callback. iOS Quick Capture snapshots the folder at capture start, rather than reading mutable navigation state on completion. Leaving its surface now uses the existing `finishOnLeave` contract. A cancellation-generation check also prevents a late microphone-permission response from starting a cancelled recording.

## Executed verification

- **65 Mac Swift Testing tests in 14 suites**: shared fake-capture/delivery tests, Mac delivery/flow/quick-note tests, cancellation and late callbacks, announcements, M1 title/hosted lifecycle, M2 durability and window handoff, and active table-cell lifecycle. Final command/result: `mac-final-3.txt` (preceding full run: `mac-final-2.txt`).
- **56 iOS Swift Testing tests in 11 suites**: shared delivery/cancellation, voice/consent/audio recovery, voice-created draft persistence, M2 save failures, and actual hosted editor lifecycle. Final command/result: `ios-final-3.txt`.
- **2 production Mac XCUITests**: the M1 folder/Back title smoke and actual error-banner Retry interaction. `mac-ui.txt` verifies the banner appears after an injected failure, Retry is clicked, the banner disappears, and the exact edited title survives leaving/reopening. That UI library is in memory; disk durability is proved separately by the disk-container tests.
- `git diff --check` passed; `final-source-manifest.json`, incremental `patches/`, and pre-change hashes preserve the boundary from existing local work.

Tests and parameterized scenarios are not interchangeable counts, and repeated runs are not added together:

- Shared delivery test: **six routes per platform** — quick, closed, active, transferred, deleted, discarded. Every route injects a failed write, checks exact UTF-8 multilingual/emoji/combining-character text, rejects duplicate/stale callbacks, preserves a captured folder and newer edits, retries without another transcription call, and reopens an independent disk container. Before retry, an independent reader confirms the failed transcript is absent.
- iOS hosted test: **five routes** — typed-note control, active transcript followed immediately by navigation, closed-editor delivery, reopened-editor delivery, and reading-only delivery without keyboard focus. Actual UIKit input and the production editor registration are exercised.
- Mac hosted table test: **four routes** — active transcript delivery, injected inactive scene phase, navigation, and real window closure with a waiting second owner. An open native table cell is committed before save/delivery and survives successful retry plus disk reopen. These are hosted native lifecycle checks; they are not claims about OS suspension/termination.
- Existing late-service-result, cancellation, consent, and recovery suites remain separate from destination-persistence tests. All services/recorders used here are fake or synthetic; no real audio was uploaded.

## Harness findings and remaining release checks

The hosted AppKit accessibility tree did not expose SwiftUI's virtual Retry button. Failed accessibility-probing attempts are retained in `mac-3.txt` and `mac-lifecycle-*.txt`; they are not UI passes. The final test activates Retry through XCUITest in the real app. Its narrow Debug injection is enabled only by an explicit test flag and an **in-memory** container; it is unavailable for disk-backed libraries and release builds. One intermediate compilation error in that seam was fixed before final passing runs.

The iOS overwrite regression was a real content failure, not a selector problem. Its correction updates the native text buffer through the existing undoable external-edit path, then flushes the same save session.

SwiftUI state-during-update, XCTest display-coordinate, SDK/keyboard diagnostics still appear in native harnesses despite passing assertions. Broader investigation remains M6 work. This is focused verification, not the full release suite.

See [release checklist](../../09-release-checklist.md): actual Mac Retry interaction is covered; iOS banner interaction and active-table OS-background/suspension validation remain open. M4 no-op timestamp changes, M5 calendar correctness and visual polish are separate and untouched here.

## Restart recovery decision

No transcript file, retained successful audio, recovery entity, model migration, or changed cleanup lifetime was introduced. Successful transcription still cleans audio even if destination persistence fails. In-memory retry is established; crash/force-quit/OS-termination recovery is not.

[Smallest concrete restart-recovery proposal](restart-recovery-decision.md) specifies retained content, protection, lifetime, atomic cleanup/deduplication, deletion behavior, backup considerations and sync exclusion. It requires a separate product-contract decision before implementation. The proposal explains why merely adding a transcript file cannot guarantee duplicate-free recovery around a crash.

## Exact changed files
- `Mac/MacVoiceDelivery.swift`
- `Mac/MacRootView.swift`
- `Mac/MacQuickVoice.swift`
- `Mac/MacNoteEditorView.swift`
- `Tests/AsToldMacTests/MacVoiceTests.swift`
- `Tests/AsToldMacTests/MacNotePersistenceTests.swift`
- `Tests/AsToldMacUITests/MacNewNoteControlUITests.swift`
- `Tests/YourlyTests/EditorModelTests.swift`
- `Tests/YourlyTests/VoiceAnnouncementTests.swift`
- `Tests/YourlyTests/VoiceCaptureModelTests.swift`
- `Features/Home/HomeView.swift`
- `Features/Voice/RecoveredRecordingView.swift`
- `Features/Voice/VoiceCaptureModel.swift`
- `Features/Voice/QuickVoiceCaptureView.swift`
- `Features/Editor/BodyTextView.swift`
- `Features/Editor/EditorView.swift`
- `Core/Persistence/EditorSaveSession.swift`
- `Core/Voice/TranscriptDelivery.swift`

Owning documentation: `docs/10-voice-v2.md`; review milestones, validation notes and the new release checklist; M2 status cross-reference; M3 evidence. The ignored generated Xcode project adds only the shared `TranscriptDelivery.swift` references (`generated-project.patch`); `project.yml` is unchanged by M3.

The shared title contract, note body format, models/migrations, sync algorithm, transcription service/prompt, audio retention lifetime and successful-transcription cleanup remain unchanged. Existing local work was preserved. No commit, push, deployment, or cloud-environment change was made.

Task-only simulator and synthetic lifecycle stores were cleaned after test hosts exited (`cleanup.txt`). No real library was removed.
