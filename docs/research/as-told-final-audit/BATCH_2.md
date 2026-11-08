# Batch 2 — regression gate repair

Scope: AT-002, AT-007 and AT-008 only. Existing local work, Batch 1, M1/M2/M3 preserved. No commits, pushes, deployments, real-cloud changes, sync/folder write-acknowledgement changes, Mac layout redesign, calendar implementation changes or recovery storage.

**Full local unit gates pass on both platforms.** Final SE verification also passed: all 1,449 unit tests plus seven native UI journeys, exit 0. Both products remain not ready for release because findings outside this batch remain open.

## AT-008: folder navigation and UI fixtures

The Learning-folder stall is an application defect, not merely an XCTest idle wait. The original six-note fixture reproduces it after a native tap. A one-folder/one-note fixture also loops when the app opens that route without an XCTest runner. Bounded two-second samples show the main thread repeatedly evaluating FolderNotesPage through SwiftUI/AttributeGraph; CPU is approximately one core. A bounded render trace shows repeated destination `@self` changes. The baseline command normally exits 65 after XCTest's two-minute execution allowance. [Baseline log](evidence/batch-2/folder-baseline.log), [sample](evidence/batch-2/folder-baseline-sample.txt), [minimal native sample](evidence/batch-2/minimal-native-sample.txt), [render trace](evidence/batch-2/minimal-render-trace.log). No human manual tap is claimed for the runner-free launch.

Home now represents folder/editor navigation with an explicit NavigationStack path. A folder remains an ancestor of its editor, and Back removes the editor route. An intermediate item-binding experiment fixed entry but lost the folder on Back; a nested item-destination experiment looped again and was stopped after sample/screen capture. Neither is retained. The accepted path passes repeated folder entry, note→Back, folder creation and new-note entry, plus the original folder and standalone unchanged-note journeys through background and disk relaunch: **3 passed, 0 failed, exit 0**. [Log](evidence/batch-2/path-ui.log), [summary](evidence/batch-2/path-ui-summary.json). Six seeded disk rows retain exact original timestamps. [Disk check](evidence/batch-2/production-disk-timestamps.json).

Stale iOS root-note journeys now select an actual standalone fixture instead of looking for Alaska at Home when it belongs to Learning. Folder navigation has its own production regressions. Calendar UI fixture time is pinned in both app and test to the same mid-month date; no calendar implementation changed.

Mac UI defects were fixtures/selectors, distinct from the iOS application loop. Accessibility containment preserves child control identifiers; the workspace Group's broad identifier was removed because it replaced destination identifiers. Tests retain semantic checks for Calendar, Settings, search-result destination and style choices. Empty-folder copy matches current accepted copy. File-menu/Settings tests use populated libraries, where the sidebar exists. The Work fixture opens its newest note initially; a click on the already-selected Work row does not change native List selection. The test now selects Learning then Work and retains **2→3 notes** assertions. A rejected 1-note expectation is recorded in intermediate logs, not retained. Style verification uses folder→note navigation rather than the debug direct-open flag. The launch helper no longer retries launches.

All **18 Mac UI journeys pass, exit 0**, including M1 title persistence and M3 save-failure Retry journeys. [Log](evidence/batch-2/mac-ui-final.log), [summary](evidence/batch-2/mac-ui-final-summary.json). One intermediate debug direct-open launch had zero windows; final native navigation passed without retries. This does not prove every debug launch/scene-restoration combination reliable.

## AT-007: retention fixture

Production retention remains 30 days with the existing inclusive purge boundary (`deletedAt <= now - interval`). SwiftDataNoteStore accepts a clock defaulting to Date.init; fake-device saves, deletion, purge and coordinator clocks now agree. Tests cover one second before, exactly at and one second after expiry, relaunch, restoration just before expiry, propagation to the other fake device and survival of later purge.

The offline-purged case now really purges after 30 days. With no acknowledged deletion snapshot, the existing coordinator reconstructs a tombstone at first send; the remote note becomes hidden immediately and its retention begins then. The test checks that existing behavior and advances the same clocks through final removal. No sync acknowledgement logic was changed.

The full local Mac selection, including the complete two-device suite, passes **321 tests across 57 suites, exit 0**. [Log](evidence/batch-2/mac-unit.log), [summary](evidence/batch-2/mac-unit-summary.json). Real CloudKitIntegrationTests and MacRelayEndToEndTests were explicitly excluded; this is local fake-device evidence, not real iCloud validation.

## AT-002: table undo investigation

The three original full-suite assertions remain intact. A full diagnostic run reproduces all three. Window-scene/key-window setup and teardown alone did not resolve them. With the punctuation fix, a scene-backed harness removed the original edit/end failure; the two cases that keep a cell focused still failed until the replacement path also guarded the active cell input controller. Focused-only passes were not accepted as a full gate.

A corrected native probe establishes prose keyboard focus before sending Undo. Earlier normalized coordinates landed in another table cell after the keyboard resized the viewport; those failures were harness errors, not proof of product undo failure. With focus verified, native Undo restores the cell words but changes hidden table rules from `---` to `—`. An NSTextStorage delegate stack identifies UIKit's `UITextInputController.checkSmartPunctuationForWordInRange` inside replacement, before application restyling or binding synchronization. [Native reproduction](evidence/batch-2/native-undo-focus.log), [mutation stack](evidence/batch-2/mutation-stack.log).

Rejected experiments remain in the evidence log: direct storage with UIKit's private undo manager raised an exception; a separate undo manager broke native typing Undo; temporary unrefreshed traits and attributed replacement did not prevent punctuation mutation. No such rejected implementation is accepted merely because a focused unit selection passed. [Investigation record](evidence/batch-2/experiments.md).

The accepted implementation keeps UIKit's existing UndoManager and exact inverse registration. Cell commits replace only their changed source span. During structural replacement, the prose control and active text field temporarily disable smart dashes, refresh the cached input traits, then restore the original typing policy. This applies to Undo and Redo as well as commit; ordinary typing remains on the native stack. The regression checks exact source with default/yes/no dash preferences. The shared test harness uses a scene-backed root controller/window, ends editing, detaches its delegate, clears its own undo actions and restores the prior key window on teardown. Original assertions remain intact.

No delayed callback was observed making the delimiter mutation: the captured call stack is synchronous inside UIKit replacement. Existing asynchronous SwiftUI focus callbacks were not changed. Other test helpers still emit lifecycle/window warnings; those are not claimed resolved. The full iOS Max unit selection now passes **1,449 tests in 194 suites, 0 failed/0 skipped, exit 0**. [Log](evidence/batch-2/responder-unit.log), [summary](evidence/batch-2/responder-unit-summary.json). The same final code passes **1,449 SE unit tests plus seven native UI journeys (1,456 total), 0 failed/0 skipped, exit 0**. These include cold-reading/warm-prose native cell edit→commit→Undo→Redo, multi-line Undo, edited-table Back/reopen, repeated folder entry/creation and both unchanged-note background/relaunch journeys. [Final log](evidence/batch-2/final-ios.log), [summary](evidence/batch-2/final-ios-summary.json). A separate read-only reopen of the final simulator database confirms **6/6 exact original timestamps**. [Final disk values](evidence/batch-2/final-production-disk-timestamps.json).

## Verification record

Counts below are selected test functions as reported by xcresult, not counts of parameterized arguments. Exact full command lines are the opening lines of each linked log and recorded with exits in [command results](evidence/batch-2/command-results.json). Every final completed selection has nonzero tests. No retries or increased waits were added to conceal failures.

| Selection | Result | Normal command exit | Evidence |
| --- | --- | --- | --- |
| Full iOS units + seven affected native journeys, audit SE | 1,456 passed (1,449 unit + 7 UI), 0 failed | 0 | [Log](evidence/batch-2/final-ios.log), [summary](evidence/batch-2/final-ios-summary.json) |
| Full iOS units, audit Max | 1,449 passed, 0 failed, 194 suites | 0 | [Log](evidence/batch-2/responder-unit.log), [summary](evidence/batch-2/responder-unit-summary.json) |
| Full local Mac units | 321 passed, 0 failed, 57 suites | 0 | [Log](evidence/batch-2/mac-unit.log), [summary](evidence/batch-2/mac-unit-summary.json) |
| MacNewNoteControlUITests complete class | 18 passed, 0 failed | 0 | [Log](evidence/batch-2/mac-ui-final.log), [summary](evidence/batch-2/mac-ui-final-summary.json) |
| iOS NavigationUITests + NavigationHandoffUITests + CalendarDayNotesUITests | 21 passed, 1 failed | 65 | [Log](evidence/batch-2/ios-ui-journeys.log), [summary](evidence/batch-2/ios-ui-journeys-summary.json) |
| Folder/create/no-op Back/background/relaunch selection | 3 passed, 0 failed | 0 | [Log](evidence/batch-2/path-ui.log), [summary](evidence/batch-2/path-ui-summary.json) |
| Native editing checks, preceding candidate | 4 passed, 0 failed | 0 | [Log](evidence/batch-2/native-final.log), [summary](evidence/batch-2/native-final-summary.json) |

The one broader iOS UI failure is `NavigationUITests.testHomeAccessibilityAudit`: **Hit area is too small** (AT-011). Its assertion remains unchanged. All four CalendarDayNotes tests and all four navigation-handoff tests pass. This verifies repaired fixtures and exercised navigation; it does not settle AT-005 freshness/date-boundary risks or replace physical-device accessibility/VoiceOver testing.

Mac unit selection explicitly excludes real CloudKit integration and Mac relay end-to-end tests; all local fake-device two-device tests are included on both platforms. No real-cloud pass is claimed. Raw xcresult bundles reside in `/private/tmp`; summaries/logs and bounded diagnostic artifacts are persisted here. Earlier failing experiments are retained with their actual outcomes in [the experiment record](evidence/batch-2/experiments.md); interrupted exit-143 runs are not passes. Logs named `ios-unit-final` and `native-final` are intermediate attempts, not the final combined SE gate.

## Change preservation

[Verification](evidence/batch-2/source-verification.json) confirms 245 of 260 starting Swift files unchanged, no missing files, and 15 scoped source/test changes. `git diff --check` passes. [Baseline hashes](evidence/batch-2/source-baseline.json), [changed source list](evidence/batch-2/changed-source-files.json) and patches under `evidence/batch-2/patches/` compare against the original dirty working tree, not HEAD. EditorModel's verified Batch 1 code is byte-identical to the start of this batch. TableCardView's experimental changes were fully reverted to its starting bytes. M1/M2/M3 mechanisms were not rewritten; their unit tests and relevant Mac title/transcript retry UI tests pass.

## Finding handoff

- **AT-002: repaired.** Native product defect and contributing test isolation defect demonstrated; original assertions, full iOS units and final native Undo/Redo pass.
- **AT-007: repaired locally.** Obsolete fixture corrected; complete two-device suite passes on both platforms, with 30-day retention unchanged.
- **AT-008: folder loop and stale fixtures repaired; overall UI/release verification remains partial.** Every previously failing current journey was rerun; Home accessibility still fails under AT-011. The debug direct-open/window-restoration anomaly remains documented, not waived by native-route passes.

Next backlog item is Batch 3 (AT-003/004), which was not started.

## Remaining limitations

Lifecycle warnings remain tracked under AT-010; accessibility/touch-target defects remain AT-011 and are not waived. Mac minimum-window layout findings AT-013/014/015, persistence acknowledgement risks AT-003/004, calendar correctness AT-005 and recovery/release gates AT-006/009 remain outside this batch. M3 transcript delivery is implemented; restart recovery remains separate.
