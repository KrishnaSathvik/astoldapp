# Validation and open questions

**M1 follow-up (2026-10-30): VERIFIED.** The exact focused command passed 6 tests; the final combined unit/hosted run passed 7 tests in 3 suites, and a separate production-navigation UI test passed. All 29 persistence scenarios ran, plus two hosted lifecycle sequences and one UI sequence. See [M1 evidence/status](evidence/m1/status.md) for exact commands, outcomes, source snapshots and historical harness failures. M2/M3 remain release gates. The original audit results below are historical, not the current M1 verification status.

**M2 follow-up (2026-10-30): implemented; focused native verification passed.** Injected-error reproduction, durable baselines, explicit outcomes, Retry, retained navigation/window-handoff edits, disk reopen, and delete/restore acknowledgement are covered. Final focused coverage is 21 Mac tests and 32 iOS tests, plus one production Mac navigation UI test. [M2 evidence/status](evidence/m2/status.md) distinguishes unit checks, hosted lifecycle scenarios, production UI navigation, and untested release combinations. M2/M3 remain release gates; no transcript or crash recovery is claimed.

**M3 follow-up (2026-10-30): delivery fixes implemented; focused native verification passed.** Shared acknowledgement and iOS immediate-navigation overwrite failures were reproduced and corrected. Final selections pass 65 Mac tests, 56 iOS tests, and 2 production Mac UI tests. [Evidence](evidence/m3/status.md) separates fake service tests, hosted native scenarios and production UI interaction. [Remaining release checks](09-release-checklist.md) and the [restart-recovery proposal](evidence/m3/restart-recovery-decision.md) remain explicit; no crash/restart recovery or new storage is claimed.

## Checks performed in this review

| Check | Exact workflow / evidence | Outcome |
|---|---|---|
| Branch/HEAD/status | `git branch --show-current`, `git rev-parse HEAD`, `git status --short`; evidence/initial-status.txt | Dirty local tree recorded; HEAD 8ad41c26f5585ade1e833f28038ade176055f474 |
| Research discovery | `rg --files` and read apple-notes-research/docs/00–16 | All 17 present; bounded static/documentation dossier |
| Source/config inspection | Current Swift files, project.yml, pbxproj, shared schemes and entitlements | Static findings only; no compilation inference |
| Toolchain | `xcodebuild -version` | Exit 0; Xcode 27.1, 27A9275; evidence/check-1.txt |
| Project listing | `xcodebuild -list -project Yourly.xcodeproj` | Exit 69, unaccepted Xcode license; evidence/check-2.txt |
| Simulator discovery | `xcrun simctl list devices booted` | Exit 69, same license block; evidence/check-3.txt |
| Mac targeted test | `xcodebuild test -project Yourly.xcodeproj -scheme AsToldMac -destination platform=macOS -only-testing:AsToldMacTests/MacNavigationTests -derivedDataPath /private/tmp/as-told-native-review-mac` | Exit 69 before build/test; evidence/check-4.txt |
| iOS targeted test attempt | `xcodebuild test -project Yourly.xcodeproj -scheme Yourly -destination 'generic/platform=iOS Simulator' -only-testing:YourlyTests/EditorModelTests -derivedDataPath /private/tmp/as-told-native-review-ios` | Exit 69 before destination validation/build/test; evidence/check-5.txt. A concrete simulator UUID must replace generic destination for a real test run. |
| Calendar source | GitHub connector repository metadata, commit, tree, README/LICENSE and components/stores/helpers | Pinned b4a9e8bb927724cf69ba34013b221114ab9456c3; source review successful |
| Calendar live sample | Playwright navigate→Month→synthetic event→Escape→390×844 | Month/detail flows observed; mobile screenshot saved/inspected. Not a full keyboard/dark/overflow test. |
| Artifact checks | Local link/file/manifest validation recorded in evidence/report-validation.txt | See saved results; no native pass count inferred |

**Native tests passed during the original audit: zero.** No native test case reached execution. These are environment blocks, not failing assertions. Xcode's license must be reviewed/accepted by the person operating the Mac before native validation can resume; this review did not accept legal terms or change toolchain configuration. The environment block does not prevent delivering source-backed planning.

Existing M3.5/M4.1 reports contain historical passes and known UI failures; those apply to their named snapshots/toolchains. The M5 checklist remains an open release-readiness input. Test names and files establish intended coverage only. No live cloud integration, production relay call, real recording, personal clipboard inspection, app installation or database mutation was performed.

## Next checks, isolated and ordered

1. Enumerate simulator destinations after license resolution; select a concrete available iPhone UUID. Run focused EditorModelTests, title tests, MacNavigationTests, MacEditorClaimsTests, MacEditorParityTests and MacNotePersistenceTests using existing schemes. Keep network integration suites out of this initial run.
2. Run app UI fixtures with existing debug in-memory launch switches (`-inMemoryStore`, plus Mac simulated microphone when relevant). These must not become a durability test: use a separate temporary on-disk NoteStoreContainer URL for reopen verification. Inspect any launch arguments before running; no real library purge.
3. Reproduce F02 through the Mac editor, not just a helper. Reproduce F03 by recording updatedAt before/after untouched iPhone open/leave. Inject F01 save failure, preserving the same note identity and buffer. Test normal quit within debounce and live-cell exit on Mac.
4. Reproduce F04 with calendar held visible while another Mac window creates/deletes/restores a synthetic note. Compare day membership, dots and exact spoken count; repeat with coordinator-applied synthetic remote change (no cloud). Record selected-day policy before altering it.
5. Test F10 fake transcription with failed note save. Verify no silent success or word disappearance, no repeat upload, no new retention exception. Keep audio-cleanup policy explicit.
6. Run relevant native UI suites for navigation, table commit, undo, share cancellation, voice retry and claims. Re-run only failing cases in isolation to distinguish environment failures. Broaden to full native regression only after bounded changes land; do not cite historical counts as current.
7. Existing M5 real-device/CloudKit checks need designated test endpoints and the project's approval boundaries; they are deferred, not silently executed. Production schema promotion/distribution stays outside this task.

## Synthetic acceptance corpus

Use ordinary synthetic text, never copied personal notes: `  Alaska  ` title; whitespace-only title; Telugu `నమస్తే`, Hindi `नमस्ते`, English code-switching; composed/decomposed accents; emoji with modifiers/ZWJ; heading/list/checklist; URL with label; fenced code and literal diagrams; table with escaped pipe and line breaks. Compare canonical source separately from public readable exports. Test latest uncommitted cell, caret insertion, undo/redo, close/reopen and share/cancel. Keep exact expected conversion losses rather than declaring all representations identical.

Calendar fixtures: 0/1/3/11 notes on a day, created near midnight, later edited on another day, soft deleted/restored, DST transitions, leap February, week start Sunday/Monday and a timezone change. Calendar should remain createdAt-based. Long-note corpus starts at 100 KB and grows only to answer a measured issue; record machine/window size/theme/input method and actual results.

## Decisions still open

| Question | Why it matters | Smallest resolving check / current recommendation |
|---|---|---|
| How may users leave after failed save? | Error UI alone cannot promise persistence | Failure-injected editor flow, retain dirty state and offer retry; no routine Save button |
| Can voice delivery recover from failed local persistence without a retention change? | Audio is cleaned after service success | Fake service + failing store; use M2 outcome seam, escalate only an actual required contract change |
| Does Mac normal quit commit within debounce and commit a live table cell? | onDisappear may not cover every termination path | Synthetic temporary-store normal quit/reopen; do not force-crash a real library |
| Must month stepping move selected day? | Current Mac and iOS policies differ | Proposed within-month selection; verify intended Mac workflow before adopting |
| How much calendar cache staleness is masked by SwiftUI recreation? | Source lacks explicit invalidation but redraw lifetimes vary | Two-window live membership test |
| Should search preserve query after opening a Mac result? | Current behavior intentionally routes to owning folder | Keyboard flow trial; do not add a third panel |
| Should search order match across platforms? | iOS createdAt versus Mac updatedAt | Seed equal timestamps and later edits; document policy before sorting changes |
| Are header controls truly smaller than 44 points? | Label frames alone are not measured hit areas | Accessibility frame/hit test on narrow iPhone; enlarge invisible target if needed |
| Do claims release only after successful final save? | Handoff and sync hold must not expose stale content | Two windows plus injected save error; hide/minimize/close variants |
| What breaks at minimum Mac height / large text / long note? | No performance or geometry measurement yet | 640×420, 1180×760, both themes, long cells and mixed scripts; optimize evidence only |
| Do restored tombstones converge with older 24-hour clients? | Existing sync design notes the retention-version risk | Pure coordinator fixtures first; approved isolated device test later |

## Completion boundary

This review delivers the requested investigation, comparison and implementation proposal with explicit native-runtime limitations. It does not certify release readiness. Keep existing local-first String storage, native editors, opt-in sync, built voice features and Mac two-panel navigation. The first bounded milestone is M1 title fidelity; the highest-risk follow-up is persistence acknowledgement, including voice delivery. Calendar and native interaction improvements follow their targeted verification. Neither reference justifies a wholesale redesign.
