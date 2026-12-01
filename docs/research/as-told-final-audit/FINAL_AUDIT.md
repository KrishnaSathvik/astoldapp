# As Told — final release-readiness audit

Audit date: **2026-11-04**, America/Chicago. Scope: current local native iOS and macOS tree, including uncommitted implementation. **The original audit changed no application code. Authorized Batch 1, Batch 2, Batch 3 and Batch 4 follow-ups are recorded below; no commit, push, deployment, cloud-schema change or release was performed.**

## Verdict

**Overall: NOT READY. iOS: NOT READY. macOS: NOT READY. Redesign: focused Mac minimum-window gate passes after Batch 4; exhaustive verification incomplete.**

Both Debug applications compile, and both unsigned Release compilations succeed. Batch 2 supplied passing full local unit selections. Batch 3 passes focused persistence checks (42 iOS / 37 Mac units plus four folder Retry journeys per platform across separate commands); full suites were not rerun. The broader iOS UI gate remains red on AT-011. Release compilation evidence below belongs to the original audit, not a new Batch 3 signed/distribution check. AT-001 was reproduced in the audit and is now fixed by the authorized Batch 1 follow-up; the original evidence remains preserved. Batch 3 reproduces and repairs folder mutation and synchronization acknowledgement failures locally; real cloud/distribution proof remains open. The Mac Release configuration deliberately disables voice pending its distribution/security gates. The original Mac visual follow-up reproduced broken minimum-window headers, sidebar overlap and calendar overflow (AT-013–015); Batch 4 now resolves these in focused native/visual coverage. Focused persistence repairs are present and substantially verified; they should be preserved.

This is a consolidated audit with explicit coverage gaps, not certification of every requested combination. Mac desktop capture returned an unrelated foreground window; that image and the result bundle containing it were removed. The initial Mac desktop captures were stopped. After the user made the desktop available, a one-image preflight correctly showed As Told and an isolated follow-up captured current Mac screens (section 3). The original unrelated capture remains excluded. Native accessibility trees and test assertions do not substitute for rendered inspection. Physical-device, VoiceOver, real iCloud and production-transcription checks remain unverified.

## Phase B7 final design verification — 2026-11-24

**The design milestone (B1–B7) is accepted within its verified scope; the verdict above is unchanged: NOT READY.** [B7 report](../as-told-design-audit/PHASE_B7_FINAL_VERIFICATION.md).

- **Milestone runs:** full iOS unit suite **1,616/1,616** pass. Full Mac unit suite **436/436** pass; this is the first complete Mac unit run on this tree, after the Phase A runner hang. Unsigned Release builds for the iOS Simulator and macOS both succeed.
- **Targeted iOS UI regression (SE simulator), 90 tests:** 86 pass and 4 fail.
  - One B4 AX5 key-reach test had a fixture defect on the 667-pt screen. After the fixture fix it passes.
  - One paste test passes in isolation.
  - One plain-text paste test is intermittent (1 of 3) with no cause established.
  - AT-017 still fails.
- **Fixed in B7:**
  - iPhone list markers crowding or overlapping their words at AX5: the gutter is now measured, and stays 28 pt at the default size.
  - The last `textTertiary` readers, including the Mac body's table pipes and empty code-block fences: now `textSecondary`, at least 4.5:1 in Light, Dark and Increase Contrast.
  - The Mac title caret jumping to the end after a normalized mid-title paste. This was confirmed in the real field first.
  - `EmptyDraftHomeUITests`: a stale fixture (the seed now files "Alaska" in a folder); 2/2 pass.
- **Verified:** Mac title Return-to-body, through the real field in hosted tests.
- **Still not verified:**
  - **Mac UI automation:** pending because no isolated macOS user or VM exists. XCUITest was not run on the owner's desktop.
  - **All real-device checks:** pending. No physical-device result is claimed.

## Batch 5 completed focused verification — 2026-11-05

**AT-005 is now a reproduced local defect with a reactive month-query repair.** [Batch 5 report](BATCH_5.md) records stale iOS counts and stale Mac counts/rows before the repair, then passing local/fake-sync create/delete/restore journeys on both platforms. Targeted results: Mac 5/5 calendar methods plus a 1/1 visible-second-window repeat; iOS 16/16 calendar/date methods plus 1/1 native editor/Back journey. Native date signals and deterministic timezone/DST/leap/year checks pass. No full suites or layout screenshot matrix were rerun. The initial Mac native attempt was blocked by local UI-automation authentication. After user-confirmed approval, the single month/Today/Back test passed normally (1/1, exit 0) using existing build products. AT-005 is resolved within this focused local scope; startup/restoration and physical/real-cloud gates remain separate. Later batches remain unstarted.

## Batch 4 verification update — 2026-11-05

**AT-013/014/015 are resolved in focused Mac coverage.** [Changes, exact results, visual evidence and limitations](BATCH_4.md). After local authentication, the six prepared methods passed normally (6/6, exit 0); four calendar methods passed again with stronger empty-day visibility checks (4/4, exit 0). Inspected screenshots and native interactions cover actual 640×452 and 1180×788 windows, both appearances, long headings, sidebar final-row/pinned-control interaction, 4/5/6-week calendars, empty and eleven-note days, final-note opening and Back selection. This closes the three layout findings, not broader readiness. Zero-window startup required an explicit native Command-N precondition; normal restoration and runtime warnings remain unresolved. Prior repairs are preserved, full suites were not rerun, and the subsequent Batch 5 follow-up is recorded above. The report now distinguishes blocked November 4 attempts from successful November 5 captures.

## Batch 3 implementation update — 2026-11-04

**AT-003 and AT-004 are repaired in focused local coverage.** [Reproduction, changes, exact command results and limits](BATCH_3.md). Injected writes first demonstrated incorrect live folder state, lost in-memory deferral/acknowledgement state and a sync error erased by a later event. Metadata staging, ordered retry/checkpointing and cursor gating now preserve required local writes; folder mutations publish success only after persistence and retain error-only Retry intent. The move sheet stays open on failure. Newer intent/deletion and active editor buffers are covered.

Final focused units: **42/42 iOS, 37/37 Mac**, each exit 0. All four unique folder create/rename/move/delete Retry journeys have passing native results on each platform; intermediate test-selector failures and their command exits remain visible in BATCH_3.md. This is not a claim that a single eight-test UI run passed. Full suites and unchanged screens were not rerun; Batch 2 remains the full-suite baseline. No real cloud, schema, commit, push or deployment changes. Home touch-target remains open; Mac layout findings were subsequently resolved by Batch 4.

## Batch 2 implementation update — 2026-11-04 (historical baseline)

**AT-002 and AT-007 are repaired; AT-008 folder-navigation and fixture fixes pass their local gates.** [Root causes, exact patches, command results and remaining blockers](BATCH_2.md). The folder hang was an application state/layout loop, reproduced without XCTest. Table undo was a native punctuation defect plus test responder isolation problems. Retention and most stale UI failures were fixture defects, not product retention failures. Full iOS units: **1,449/1,449, exit 0** on the audit Max; Mac local units: **321/321, exit 0**. Mac UI: **18/18, exit 0**. Broader iOS navigation/calendar: **21/22, exit 65**, retaining Home's small-hit-area audit failure (AT-011). Final SE combined verification: **1,449 unit + 7 native UI tests = 1,456/1,456, exit 0**; independent read-only disk reopen preserves all six seeded timestamps.

Batch 1 is preserved. No later batch has started. M3 delivery remains implemented and passing; restart recovery remains separate. The historical Batch 1/original-audit counts below are retained as evidence and superseded by this update.

## Batch 1 implementation update — 2026-11-04 (historical)

**AT-001 is implemented and its core regressions pass.** [Implementation and exact verification record](BATCH_1.md). The final full iOS unit selection ran **1,447 test functions in 194 suites: 1,443 passed, 4 failed, 0 skipped; exit 65**. The failures are exactly the audit's retention fixture and three table-undo cases (AT-007/002); the suite is **not green**. [Final log](evidence/batch-1/full-unit.log), [summary](evidence/batch-1/full-unit-summary.json).

Focused coverage passed all 43 unit functions, including current M2/M3 coverage, and the final-build standalone production UI journey passed. A separate real table-cell UI journey passed. Exact stored timestamps were unchanged in the six-note synthetic disk fixture after Back/background/relaunch. The **folder** navigation attempt stalled before editor entry and repeated under an isolated timeout; its order/timestamp journey remains blocked under AT-008. Passing standalone navigation does not certify folder navigation. Two Xcode bundle-finalization stalls and one superseded run are explicitly recorded in the implementation report, not hidden behind a green command claim.

At the end of Batch 1, only that batch had been implemented. No M1/M2/M3 mechanism, restart-recovery policy, sync environment, folder layout or other batch was changed. The 15 findings retain their distinctions: confirmed defects, test defects, static risks and release gates are not interchangeable.

## 1. Reproducible baseline (original audit)

- Branch: `feat/astold-unified-mac-ios`; HEAD: `8ad41c26f5585ade1e833f28038ade176055f474`.
- Source identity is the **working tree**, not just HEAD: [SHA-256 manifest](evidence/source-manifest.json), [initial git status](evidence/git-status.txt), [diff statistics](evidence/git-diff-stat.txt).
- Existing changes include the two-panel Mac shell, iOS library placement/colors, privacy lock/passcode, Recently Deleted, save sessions/Retry, transcript delivery, editor claims, settings, tests and owning specifications. `LibraryBottomBar.swift` was already staged for deletion. Numerous new implementation files were already untracked. Nothing was reset or staged by this audit.
- Host: MacBook Pro Mac15,6, M3 Pro (12 CPU cores), 18 GB RAM; macOS 26.6.2 (25G83); Xcode 27.1 (27A9275). [Environment](evidence/environment.md), [Swift version](evidence/swift-version.txt).
- Targets: `Yourly`, `YourlyTests`, `YourlyUITests`, `AsToldMac`, `AsToldMacTests`, `AsToldMacUITests`. Schemes: `Yourly`, `AsToldMac`, `AsToldMacUI`, `AsToldMacBeta`. Configurations: Debug, Beta, Release. Deployment minimum: iOS/macOS 26.0. iPhone portrait scope; no iPad/Catalyst expansion.
- Fresh audit simulators: SE (3rd generation), 375×667 points, UUID `F39CC887-C232-4476-8F8F-78929281E580`; 17 Pro Max, UUID `227FA254-9C4A-4F1E-A997-1FB44C3F40CC`; iOS 26.3 runtime. Existing user simulators were not reset.
- Mac unit/UI fixtures use an in-memory library; existing durability tests use temporary disk stores. iOS runs use the newly created simulator. Real CloudKit and relay end-to-end tests were explicitly excluded. No production service or personal note store was queried.

### Build and unit results

Exact invocations appear at the beginning of each linked log. All builds specify their configuration explicitly; project-default Beta is not mistaken for Release.

| Run | Configuration / destination | Result | Evidence |
|---|---|---|---|
| Mac app + unit build/test, `AsToldMac` | Debug, `platform=macOS`, isolated DerivedData | **319 passed, 1 failed, 0 skipped**, 320 total, 57 suites; exit 65 | [log](evidence/mac-unit.log), [summary](evidence/mac-unit-summary.json) |
| iOS app + test build, `Yourly` | Debug, fresh SE UUID | **TEST BUILD SUCCEEDED** | [log](evidence/ios-build.log) |
| iOS full unit selection, `YourlyTests` | Debug, fresh SE UUID | **1,435 passed, 4 failed, 0 skipped**, 1,439 total, 193 suites; exit 65 | [log](evidence/ios-unit.log), [summary](evidence/ios-unit-summary.json) |
| Mac app, `AsToldMac` | Release, macOS, `CODE_SIGNING_ALLOWED=NO` | **BUILD SUCCEEDED** | [log](evidence/mac-release.log) |
| iOS app, `Yourly` | Release, generic iOS Simulator, `CODE_SIGNING_ALLOWED=NO` | **BUILD SUCCEEDED** | [log](evidence/ios-release.log) |
| iOS focused table suites + audit timestamp probe | Debug, SE | **16 passed in 3 suites**; the three table failures do **not** reproduce in this isolated selection | [log](evidence/ios-focused.log) |
| iOS selected UI journeys + seven-state capture | Debug, SE | **18 passed, 8 failed**, 26 total | [log](evidence/ios-ui-small.log), [summary](evidence/ios-ui-small-summary.json) |
| iOS seven-state capture | Debug, 17 Pro Max | **1 passed**, 14 screenshots | [log](evidence/ios-ui-max.log), [summary](evidence/ios-ui-max-summary.json) |
| Mac visual identity preflight | Debug, idle desktop | **1 passed**, correct app capture | [log](evidence/mac-visual-preflight.log) |
| Mac first visual matrix | Debug, idle desktop | **1 failed**; seven missing-window states plus unrelated-process crash diagnostic | [log](evidence/mac-visual-final.log), [summary](evidence/mac-visual-final-summary.json) |
| Mac missing-state visual follow-up | Debug, Command-N fallback for all eight launches | **1 passed**, 16 captures; visual defects found despite passing capture assertions | [log](evidence/mac-visual-reopen.log), [summary](evidence/mac-visual-reopen-summary.json) |
| Mac existing UI suite + initial audit capture | Debug, in-memory store | **11 passed, 8 failed**, 19 total; includes 18 existing tests and 1 audit capture test | [log](evidence/mac-ui.log), [summary](evidence/mac-ui-summary.json) |

The focused command also named a Swift Testing method without its matching test identifier; **that sync-method filter selected zero tests**. Its command success is not a sync pass. Use the complete `SyncTwoDeviceTests` suite or enumerate the exact identifier. Excluded cloud/relay tests are exclusions, not the summary's skipped-test count. Unsigned simulator Release compilation is not a signed iPhone archive, notarization or distribution pass.

The temporary screenshot/probe project lives under `/private/tmp/as-told-audit-harness`. It references the same application sources and appends audit-only tests to copies of test files. [Screenshot harness](evidence/AuditScreenshots.swift), [timestamp probe](evidence/AuditNoOpProbe.swift), and logs document this distinction. The probe deliberately asserts the observed anomaly; its passing result is evidence of the defect, not desired behavior. Initial temporary-project build attempts failed on project/source-root resolution, then succeeded; those are harness failures, not application build failures.

### Mac UI failure interpretation

Current passing journeys include first-note/sidebar reveal, first-folder creation from empty state, folder→note in place, keyboard note/voice commands, quick-voice cancellation, conflict Keep Both, M1 title preservation through Back, and actual save-error Retry followed by reopen.

Seven existing UI tests failed: calendar lookup; populated-library folder creation; new note in folder; search-result cell lookup; settings lookup; File-menu lookup; style chooser/window launch. The eighth failure is the audit capture fixture. These are **test failures, not seven demonstrated product defects**:

- Calendar/Settings are present in the synthetic AX tree but their identifier is overwritten by `mac-sidebar`; tests search for `mac-open-calendar`/`mac-open-settings`.
- Empty-folder text is now `No notes in Trips yet`, while the test expects a final period.
- Search finds `1 Result`, then fails looking for a `.cells` descendant. The test did not reach the result-opening action.
- Settings is tested from an empty library where the current accepted shell hides the sidebar. It needs the menu route or a populated fixture.
- Other failures need an individual rerun and inspection; no flake waiver is granted. Further Mac desktop driving was initially stopped after the capture isolation failure. The later authorized visual pass restores screenshot evidence, but individual reruns were pending at audit time; Batch 2 now passes all 18 existing Mac UI tests.

Synthetic AX trees are retained in [Mac UI attachments](evidence/mac-ui-attachments/manifest.json); no unrelated screenshot is retained. The browser image was neither interpreted as As Told nor used to judge the design.

## 2. Contract reconciliation and references

`RULES.md` §0a and current unified direction win over older iPhone-only/no-folder language. Keep **two Mac panels**, folder contents in the workspace, note replacement with Back, and explicit Open in New Window. The November 4 fixed 270-point sidebar rule supersedes expectations of a draggable sidebar. It is not a resize defect merely because the divider is fixed.

The repository guide's “no application code yet” and “voice Phase 2A only” statements are stale. Current sources contain native applications, pause/resume, retained-recording recovery, sharing, folders, lock and settings. Do not build those again. The canonical mockup remains a visual reference, but its old wordmark, Home hierarchy and recorder controls cannot override later rules. The current monochrome unified direction and latest layout decisions are the comparison baseline; old warm-background prose needs reconciliation rather than a silent palette reversal.

The iPhone calendar contract specifies one scroll surface and capped/expandable day rows. Mac currently uses separate month/day regions and an uncapped scrolling day list with counts. The two-panel decision does not explicitly settle every calendar presentation exception. Record that ambiguity and obtain a deliberate contract clarification before applying iPhone layout rules wholesale to Mac. Search sorting is also intentionally different in code (iOS createdAt; Mac updatedAt); no requirement establishes identical ordering.

There are **two M1–M7 numbering systems**. Section 5 reports the native-review repair milestones first, then the unified-product milestones. Historical evidence from October 30 is not silently applied to November 4.

The Apple Notes dossier establishes documented/static boundaries, not runtime architecture. The [calendar reference](https://github.com/kargulstudio/calender-app-design) is a browser prototype, not a native storage/sync template. Adapt Today/selection clarity, overflow reachability and focused shortcuts only when useful. Do not import HR workflows, event durations, frameworks or fixed dimensions. [Detailed reference assessment](evidence/reference-review.md).

## 3. Rendered redesign and accessibility

**28 synthetic screenshots captured:** seven states × light/dark × SE (375×667 points) and 17 Pro Max (440×956 points). Both capture tests passed. Representative images were inspected; the whole collection is indexed in [screenshots](evidence/screenshots/INDEX.md). The requested exhaustive matrix is not claimed: both appearances, selected screens and synthetic states are a sample, not proof of every sheet, error, long title, large table, Dynamic Type category or transition.

**Visual observations:** The sampled library keeps folders above standalone notes, readable title/body hierarchy and bottom search; colored Home actions are the current implementation, not an audit-requested palette change. Welcome and empty states fit the small screen. Structured editor samples show readable headings, lists and checklists. The SE long-note caret and accessory controls remain above the keyboard in the inspected captures. The Max long-note capture instead contains Apple's first-use keyboard tutorial: it proves neither the normal keyboard nor its dismissal. Calendar fits the width, distinguishes selection and activity, and puts day notes below the grid; small-screen content continues below the viewport. No direct Today-return action is present. Selected-day activity dots are intentionally hidden in source, not inferred missing data. Settings rows are readable at default size; faint placeholder/date/weekday text deserves measured contrast review, but no contrast-ratio violation is asserted without measurement.

**iOS UI failures:** `testHomeAccessibilityAudit` reports a small hit area. Six tests expecting an existing root-level note fail before the relevant editor/swipe journey: `NavigationHandoffUITests/testOpeningAnExistingNoteHandsOverCleanly`, and Navigation tests for existing-note Back, editor accessibility, reading without keyboard, swipe delete and body-tap editing. `DebugSupport.swift:1218–1249` now places “Alaska trip idea” inside Learning, while these tests look at the root. `CalendarDayNotesUITests/testADayWithNoNotesSaysSoInPlace` fails trying to tap October 31 while November is displayed: its `daysAgo: 4` calculation crosses the month boundary on November 4, and the test never navigates to that month (`NavigationUITests.swift:356`). This is a date-dependent fixture flaw, not demonstrated empty-day rendering failure; an individually corrected-fixture rerun remains pending. These failures do not prove the underlying editor/deletion behavior is broken. Settings accessibility, new-note keyboard/Back, selected calendar journeys and all three selected fake voice failure/retry/recovery journeys pass. Single-test reproduction remains required for unresolved failures; no automatic flake waiver is granted.

**Unverified rendered states:** large accessibility text, real VoiceOver, search results, folder sheets/error states, long titles, large tables/code, full voice-state matrix, normal large-iPhone keyboard and transition recordings. The screenshots demonstrate only the exact seeded states shown, not the requested exhaustive redesign certification.

**Mac follow-up (user-authorized idle desktop, approximately 13:58–14:06):** the preflight correctly captured As Told. The first full capture pass produced empty and structured-editor states in both appearances plus dark Settings. The editor was actually resized to **640×452** and **1180×788** points; an initial window was **1346×812**. Requested 640×448 was clamped to 640×452, so filenames ending `640` do not claim the requested height. The fixed 270-point sidebar, title, toolbar, wrapped paragraphs and list/checklist rendering remain readable in the inspected narrow editor captures. Different scroll positions are not evidence of missing content. These are captured samples, not proof of all long-title/table/code or ownership states. Full-screen/maximized, large text, keyboard-only focus and restored-window reliability remain open.

The first full capture test **failed**: seven seeded-screen launches exposed no window despite retry, and XCTest separately reported `com.google.Chrome crashed`. This is not an As Told crash attribution. A follow-up uses the existing Command-N command only when no window exists, opening the main scene while retaining seeded navigation. All eight fallback launches required Command-N. That follow-up passed its capture assertions (1 test, 0 failures) and produced 16 images. Its visual results cannot waive the original launch failures. Across both passes, the final index contains **24 Mac screen/size/theme images**, with the later dark Settings capture selected for the index. The initial failed pass and preflight retain separate logs; no failures were erased. [First-pass log](evidence/mac-visual-final.log), [summary](evidence/mac-visual-final-summary.json), [follow-up harness](evidence/MacVisualFollowup.swift), [follow-up log](evidence/mac-visual-reopen.log), [summary](evidence/mac-visual-reopen-summary.json), [Mac image index](evidence/screenshots/MAC_INDEX.md).

**Historical November 4 observations (superseded for AT-013–015 by Batch 4):** At 1180×788, sampled folder, calendar, search and Settings screens show readable hierarchy and no observed overlapping content. Search displays the synthetic query and two results with folder context. At 640×452, both themes reproduce AT-013–015: squeezed headers, sidebar content behind pinned controls, and calendar overflow. The original rendered redesign therefore failed that minimum-size gate despite passing capture assertions. Batch 4 subsequently verifies the repaired layout and native interactions; see its separate evidence.

**Accessibility:** identifiers and semantic labels are evidence of implementation only. Actual VoiceOver reading order, announcements, focus return, reduced motion and accessibility text remain open. iOS Home's icon label frames are 36×36 and Profile 40×40 with plain button style; the automated Home accessibility audit reports a too-small hit area and its element attachment identifies Calendar (AT-011). Other controls still require measured validation. Mac's smaller desktop controls are not subject to the iPhone touch-target rule.

## 4. Prioritized findings

Severity follows the requested definition: P0 requires demonstrated content loss/corruption, critical privacy failure or an unusable core workflow. **No P0 application defect was demonstrated in this audit.** Potential content-integrity consequences below retain their static-risk classification.

### AT-001 — P1 — Untouched iOS saves advanced updatedAt — fixed in Batch 1

**Status:** implemented; focused and full-selection regressions pass for AT-001. Batch 2 now also verifies folder→note→Back, background/relaunch and exact unchanged disk timestamps. [Batch 1 report](BATCH_1.md).

**Original classification/repro:** a persisted nonempty note with an old timestamp, opened through `EditorModel` and finished without editing, returned `.saved` and advanced `updatedAt` despite `hasUnsavedChanges == false`. Original title/body were preserved. [Original anomaly probe](evidence/AuditNoOpProbe.swift), [original execution](evidence/ios-focused.log). This evidence is retained, not rewritten to imply the old code passed.

**Implemented change:** `Features/Editor/EditorModel.swift` now skips clean flushes using `EditorSaveSession`'s acknowledged value baseline, avoids clean-read marker/title normalization, and stops forcing writes. New drafts, pending native buffers committed into the model and failed writes remain dirty; editing back to a baseline after a failure still retries. Actual title edits retain normalization. No session/registry, transcript-delivery, timestamp schema or sync algorithm was changed. [Exact patch](evidence/batch-1/EditorModel.patch).

**Regression evidence:** no-op Back/background; nil/spaced/previously stored whitespace-only titles; untouched tolerated markers; edit then undo to baseline; unrelated pending draft; real title/body/checklist/table/voice changes; failed save→Retry; native pending-cell commit; independent disk reopen; no new fake-sync pending work. Final full selection includes the passing new regressions. Production standalone navigation preserves displayed edit time/order, and [disk values](evidence/batch-1/production-disk-timestamps.json) preserve exact timestamps for all six seeded notes. The real table edit survives Back/reopen. Folder-opening stalled in Batch 1; the Batch 2 path fix and production regression now pass (see BATCH_2.md).

**Remaining risk/rollback:** skipping a genuinely unacknowledged write is the material risk; the existing M2 failure/baseline tests and M3 delivery tests remain passing. Revert only this bounded guard if those guarantees regress, not the M1/M2/M3 machinery. No migration or timestamp repair. A timestamp-only change never by itself proved a sync upload; the test now also verifies zero pending work against a locally acknowledged fake cloud. **Confidence:** high for the fixed save boundary; folder production traversal is now verified in Batch 2.

### AT-002 — P1 — Table-cell undo fails in the full iOS unit run but passes in isolation

**Batch 2 status: repaired; full local iOS unit gate passes.** This is now a confirmed product defect with contributing test-window isolation defects, not merely an unconfirmed suite-order problem. A native focused Undo reproduced hidden `---` becoming `—`; a bounded storage-delegate stack traced it to UIKit smart punctuation during replacement. Structural replacements now guard the active input controller's cached dash policy and preserve native UndoManager behavior; the test harness owns/tears down its scene-backed window and undo state. Original assertions remain. Final Max unit selection: **1,449/1,449, exit 0**; SE passes **1,449 unit + 7 native UI tests, exit 0**, including cell commit/Undo/Redo and navigation persistence. [Batch 2 report](BATCH_2.md). The original reproduction below is historical.

**Classification:** reproduced suite-level regression; user-visible defect unconfirmed. **Release impact:** full regression gate is red and editor undo reliability is unresolved.

**Repro:** run all `YourlyTests`; three assertions fail in `TableCellInteractionTests.swift:172,285,304`: edit a cell to Homer/Fairbanks, end/advance/resign editing, undo once. Expected: original source restored. Actual in full run: source equality fails. The isolated two-suite selection passes all 15 tests. [Full log](evidence/ios-unit.log), [focused log](evidence/ios-focused.log).

**Files:** `Tests/YourlyTests/TableCellInteractionTests.swift`, `StructuredEditorUndoTests.Harness`; `Features/Editor/BodyTextView.swift` undo registration; table-card commit paths. **Smallest fix:** identify the preceding test/state contamination or reproduce through a real table-edit/Undo UI journey before changing production undo. Do not delete or weaken assertions. **Regression:** deterministic full-suite green plus single-cell Return, focus loss, navigation and undo/redo through native controls. **Dependencies:** isolated simulator and stable harness teardown. **Confidence:** high in observed test outcomes; low in attribution to production code versus shared native test state.

### AT-003 — P1 — Sync local-save failures can lose error/acknowledgement state

**Batch 3 status: confirmed locally and repaired.** Injected library/metadata failures demonstrated premature in-memory acknowledgement/deferral changes and loss of the displayed local-write error. Staged metadata plus ordered local retry now distinguish library failure from library-success/metadata-failure; later callbacks cannot acknowledge past failed work. Retry re-merges newer edits or completes only the outstanding metadata checkpoint. Cursor/save/reset failures, repeated events, exactly-once conflict preservation, renewed editor holds and independent disk reopen pass on both platforms. [Batch 3 report and evidence](BATCH_3.md). No real-cloud permanent data-loss claim or integration pass is made. The original static finding below is historical.

**Classification:** static risk, not reproduced data loss. **Release impact:** local-first sync correctness requires a focused failure test before enabling release claims.

**Precondition/repro protocol:** hold a note, queue a remote snapshot, inject failure in the library or metadata write during release/apply/sent acknowledgement; then process another engine event and reopen both stores. Expected: failed work remains pending/retryable, hold/deferred state is not prematurely cleared, and Settings does not imply success. Current source removes holds/deferred fields before commit; `SyncController.release` uses `try?`; sent-event handling replaces a thrown `handleSent` with an empty `SyncSendOutcome`, and `engineSent` clears `issue` from that empty outcome. Mutable metadata survives on its separate context, so later saves require examination.

**Files:** `Core/Sync/SyncCoordinator.swift:401` release and `:421` commit; `Core/Sync/SyncController.swift:159`, `:354`, `:388`, `:478`; `SyncMetadataStore.swift`. **Smallest fix:** add a local failure seam/test, preserve or restore pending/deferred metadata on failure, propagate an explicit local-persistence issue, and only advance acknowledgements after the relevant durable writes. No sync rewrite/schema change. **Regression:** failing library save, failing metadata save, deferred release, sent conflict, repeated events, restart and exactly-once conflict preservation using local fakes. **Dependencies:** none on real iCloud; keep separate from editor/UI changes. **Confidence:** high in swallowed-error paths; actual loss/convergence consequences unverified.

### AT-004 — P1 — Folder operations still suppress persistence errors

**Batch 3 status: confirmed locally and repaired.** All four injected store mutations exposed unacknowledged live changes. Organizational writes now commit in an isolated context, preserving unrelated pending words. Shared outcome/Retry handling covers iOS and Mac callers, including move-sheet dismissal and native navigation only on success. Newer intent and deletion cancel obsolete retries; folder deletion keeps notes and editor ownership. Focused independent-reopen tests and actual create/rename/move/delete Retry journeys pass on both platforms. [Batch 3 report](BATCH_3.md). Intent retention is in process, with no added restart store. The original static finding below is historical.

**Classification:** static risk. **Release impact:** folder create/rename/move/delete can look complete without an acknowledged save.

**Repro protocol:** inject a failing `ProjectStore`/context save; rename/move/delete from each platform, or create a folder. Expected: actionable error and retained retryable intent, without falsely dismissing success. Source mutates models before saving and callers use `try?`; iOS move sheet dismisses unconditionally. This is separate from the repaired `NoteDeletion`/editor paths.

**Files:** `Core/Persistence/ProjectStore.swift:24–65`; `Features/Home/HomeView.swift:210`; `Features/Library/LibraryNotesList.swift:90,105,302,321`; `MoveToProjectSheet.swift:38,62`; `Mac/MacSidebarView.swift:314–335`; `Mac/MacFolderView.swift:133`; `Mac/MacRootView.swift:251`.

**Smallest fix:** acknowledge folder mutations and surface failure at the initiating UI; preserve latest membership/rename intent without context-wide rollback of another editor. **Regression:** injected create/rename/move/delete failure→Retry→fresh disk reopen, notes retained on folder deletion, open editor ownership. **Dependencies:** reuse M2 outcome principles, not a new global coordinator. **Confidence:** high static; no failing filesystem UI reproduction performed.

### AT-005 — P1 — Calendar membership/count snapshots lack live invalidation

**Batch 5 status: resolved in focused local coverage — 2026-11-05.** iOS cached counts were stale while its day rows updated. Mac's cached counts and rows stayed stale after local and fake-sync changes. A month-bounded Query now drives both; no whole-library fetch per keystroke. CreatedAt membership and existing visibility rules are preserved. See [BATCH_5.md](BATCH_5.md) and [exact command results](evidence/batch-5/command-results.json).

**Evidence:** corrected iOS reproduction: 1 failing method / 5 count assertions; Mac reproduction: 1 failing method / 10 count/row assertions. Repaired hosted journeys cover local and fake-remote create/delete/restore without reopening, including a separate visible Mac mutation window and matching rendered count/row IDs. Final focused selection: 5 Mac calendar methods pass; 16 iOS calendar/date methods and 1 native editor/Back journey pass, normal exit 0. A further Mac hosted visibility repeat passes 1/1. The separate Mac navigation selector matched zero methods and is not a pass; the initial XCTest navigation attempt was blocked at runner initialization and is not a pass either. After local approval, the subsequent `navigation-mac-approved` command passed its one native month/Today/Back method, normal exit 0.

**Selection/date behavior:** month stepping selects today in today's month, otherwise the first day; Mac's existing Today selects today and its month. Back/data refresh preserve the visit. Native day, clock, timezone and active-scene signals refresh presentation; timezone changes retain the civil selected date and recompute membership. Deterministic DST, leap-day and year-boundary checks pass without changing computer settings. iOS gains no Today button.

**Files:** `Core/Persistence/CalendarMonthQuery.swift`, `CalendarVisit.swift`, `CalendarDateUpdates.swift`; `Features/Calendar/CalendarPage.swift`, `MonthGrid.swift`; `Mac/MacWorkspaceView.swift`, `MacNavigation.swift`; shared hosted/native regressions detailed in BATCH_5.md. Batch 4 geometry and prior persistence/editor repairs remain intact. **Remaining limits:** normal startup/restoration (the test used the explicit Command-N window precondition), real iCloud, physical sleep/travel and exhaustive accessibility/scroll-offset proof remain separate. **Confidence:** high in reproduced snapshot invalidation and focused local repair; no claim of complete platform readiness.

### AT-006 — P1 — Pending text has no failed-save restart recovery

**Phase A status: fixed — 2026-11-11.** A failed save writes a local, backup-excluded, unsynced recovery draft; the next launch offers Recover as New Note / Discard / Not Now. Kill-and-relaunch UI proof on iPhone Simulator. See [PHASE_A_CORRECTNESS.md](PHASE_A_CORRECTNESS.md) §A2.

**Classification:** static risk / explicit existing product limitation, not demonstrated crash loss. **Release impact:** a failed save can leave typed/transcribed words only in process memory; do not claim restart durability.

**Repro protocol:** fake successful transcription, fail destination save, verify Retry state, then terminate and reopen an isolated store. Expected under a stronger recovery promise: words remain recoverable. Current implementation only retains `EditorSaveRegistry`/`TranscriptDelivery` state in memory; successful-transcription audio cleanup remains intact. Current tests prove successful Retry/disk reopen, not failed-save crash survival.

**Files:** `Core/Persistence/EditorSaveSession.swift`, `Core/Voice/TranscriptDelivery.swift`, `Features/Voice/VoiceCaptureModel.swift`; [existing decision proposal](../as-told-native-review/evidence/m3/restart-recovery-decision.md). **Smallest next step:** resolve the documented pending-text recovery contract, then implement only the approved lifecycle. Do not silently retain successful audio or add a transcript archive. **Regression:** process termination at each transaction boundary, duplicate delivery, original-note deletion, local-only protection/backup policy and no sync upload of pending records. **Dependencies:** explicit product/privacy decision for any new durable artifact. **Confidence:** high in in-memory-only design; termination experiment not executed.

### AT-007 — P1 — The 30-day retention change leaves an obsolete sync regression fixture

**Batch 2 status: resolved locally.** Shared fake-device/store clocks cover before/at/after the unchanged 30-day boundary, restoration, disk relaunch and local propagation. Complete two-device tests pass on iOS and Mac; real-cloud convergence remains outside this evidence. [Report](BATCH_2.md). The original finding below is historical.

**Classification:** reproduced test defect; not evidence that the app prematurely deletes notes. **Release impact:** both full unit runs are red, and retention convergence lacks a current passing boundary test.

**Repro:** `SyncTwoDeviceTests.aDeletionReachesTheOtherDeviceAndSurvivesThePurge` soft-deletes then immediately calls `purge()` and expects the local row to be absent. Five assertions fail on both platforms. Expected product behavior: remain recoverable for 30 days. Actual store correctly retains a recent deletion. FakeDevice's coordinator clock does not drive `SwiftDataNoteStore.purgeDeleted`, which uses real Date.

**Files:** `Tests/YourlyTests/SyncTwoDeviceTests.swift:156,320–343`; `Core/Persistence/DeletionRetention.swift`; `SwiftDataNoteStore.swift:35`; `SyncCoordinator.hardDeleteGrace`. **Smallest fix:** update the fixture to control deletion age and both clocks; test before, at and after 30 days, including restore and offline propagation. Do not shorten production retention to satisfy the old assertion. **Regression:** complete local two-device suite on both platforms. **Dependencies:** bounded test-clock seam if necessary. **Confidence:** high; separate local retention tests already pass.

### AT-008 — P1 — Native UI verification is not yet a trustworthy release gate

**Batch 2 status: folder defect and stale fixtures repaired; release gate remains partial.** The Learning hang is an application navigation/state loop, independently reproduced with a minimal fixture without an XCTest runner. An explicit folder/editor path fixes entry and Back. Three folder/no-op UI journeys pass; Mac UI is 18/18. Broader iOS navigation/calendar selection is 21/22, with the unchanged Home touch-target audit failure retained under AT-011. Identifier collisions and stale copy/root-note/calendar-clock fixtures were test/accessibility metadata defects, distinct from the application hang. [Report and bounded samples](BATCH_2.md). Original counts below are historical.

**Classification:** reproduced test failures plus unverified areas. **Release impact:** failed or stale selectors cannot certify navigation, accessibility or layout.

**Evidence:** Mac 11/19 pass with seven existing failures and one audit fixture failure; identifier/copy mismatches and empty-library assumptions described above. The SE selection has 18 passes and 8 failures out of 26; fixture mismatches prevent several seeded-note tests from reaching the intended screen (details in section 3). Shared desktop interference invalidated the initial Mac screenshot; the later idle-desktop preflight and follow-up restored partial rendered evidence. Expected: production routes exercised with stable semantic selectors, each failure individually reproduced, and images showing the actual app. Actual: partial coverage and unresolved harness failures.

**Files:** native UI test targets; `MacSidebarView`, `MacFolderView`, `MacRootView`; [logs](evidence/mac-ui.log). **Smallest fix:** make the fixture match accepted empty-library behavior, remove parent identifier collisions or select by stable semantic labels, and rerun each failing test on an isolated desktop. Copy mismatches are test maintenance, not redesign requests. **Regression:** all current UI cases with real selected-test counts; no unconditional retries masking failure. **Dependencies:** isolated native UI environment. **Confidence:** high in test failures, uncertain product impact.

### AT-009 — P1 — Mac Release voice remains deliberately unavailable

**Classification:** verified configuration behavior by source/build artifact, not an accidental regression. **Release impact:** cannot ship the required voice parity in this Release configuration.

**Repro:** build Mac Release and inspect `MacVoiceRelayURL`; `project.yml` leaves it empty, `MacTranscriptionConfig` disables voice outside Debug without an approved HTTPS relay. Debug fake voice is not production availability. **Files:** `project.yml:183–193`, `Mac/Info.plist`, `Mac/MacTranscriptionConfig.swift`; unified spec §4 deferred gates.

**Smallest action:** finish owner-led distributed `AppTransaction`, relay identity/hardening and production configuration gates in the approved release phase. **Regression:** signed distributed Mac build, approved staging environment, invalid/revoked auth, no client shared secret, real quality corpus; keep iPhone App Attest intact. **Dependencies:** owner-controlled release setup; no deploy performed here. **Confidence:** high in current configuration; real service behavior unverified.

### AT-010 — P2 — SwiftUI lifecycle warnings remain unexplained

**Batch 6 status: reproduced, root-caused and fixed — 2026-11-11.** Both sources are editor bridges writing state from a synchronous selection callback during a SwiftUI update: Mac `updateNSView` → `onSelectionChange` → `styleTick`; iOS `makeUIView` → `selectedRange` binding. Captured stacks, an A/B on the baseline, and 24 + 4 → 0 warnings. See [BATCH_6.md](BATCH_6.md).

**Classification:** reproduced runtime diagnostic, impact unverified. **Release impact:** investigate before trusting lifecycle stability; not automatically a crash or content-loss finding.

**Repro:** run Mac persistence/lifecycle suites; SwiftUI emits “Modifying state during view update, this will cause undefined behavior.” Current result bundle attributes warnings to hosted `MacNotePersistenceTests`; the iOS fake-service VoiceRetry UI run also emits this warning, so it is not exclusively a unit-fixture diagnostic. Tests pass their content assertions. Missing temporary-store errors also occur after synthetic fixture cleanup; SDK metadata/keyboard/display warnings are distinct categories.

**Files:** `Tests/AsToldMacTests/MacNotePersistenceTests.swift`, `MacNoteEditorView.swift`, native body-view bindings; [summary](evidence/mac-unit-summary.json), [log](evidence/mac-unit.log). **Smallest fix:** capture call stacks and isolate application updates versus fixture teardown; correct the demonstrated source, not blanket asynchronous dispatch. **Regression:** lifecycle and standalone app reproduction with no new warnings; exact text/undo/ownership unchanged. **Dependencies:** reliable hosted teardown. **Confidence:** high diagnostic reproduction; causality unresolved.

### AT-011 — P2 — Home Calendar fails the automated touch-target audit

**Batch 6 status: resolved in focused coverage — 2026-11-11.** The Home audit and `.hitRegion` audits pass. Home, month arrows and voice controls measure at least 44 × 44 with no overlap at 375 and 440 points and at Accessibility XXXL. Drawn glyphs are pixel-identical to the baseline. See [BATCH_6.md](BATCH_6.md). **Owner decision (2026-11-11):** capping the Home icon glyphs at the second-largest standard text size is accepted, provided labels and hit targets stay accessible at larger settings.

**Classification:** automated accessibility failure; the attached element image identifies the Home Calendar icon. [Issue text](evidence/ios-small-attachments/D63971F1-B40B-49BA-9F12-F3C3E3C2C085.txt), [flagged element](evidence/ios-small-attachments/D0B48817-83A7-448A-B913-0E1E1AE4D01F.png). **Precondition:** smallest supported iPhone, Home/Calendar, default and larger text. **Expected:** core targets ≥44×44 points with nonoverlapping hit regions. **Source:** Home labels are 36×36; Profile is 40×40; month arrows have no explicit minimum. A label frame alone does not prove the actual hit region.

**Files:** `Features/Home/HomeView.swift:160–207`, `Features/Calendar/CalendarPage.swift:110–125`. **Smallest fix:** enlarge invisible hit bounds while retaining glyph size and spacing; verify the whole row fits at 375 points. **Regression:** native hit-region audit, tapping target edges, VoiceOver labels and large-text geometry. **Dependencies:** rendered/AX evidence; do not enlarge Mac controls using this rule. **Isolated rerun:** the single `testHomeAccessibilityAudit` fails again with the same hit-area issue ([log](evidence/ios-home-accessibility.log)); this is not classified as a flake. **Confidence:** high in the reported Calendar issue; Profile and month-arrow compliance are separate unverified risks.

### AT-012 — P3 — iPhone Calendar has no direct Today return and fixes month-field order

**Classification:** visual/usability recommendation from source, not a demonstrated user failure. **Impact:** distant-month return requires repeated arrows; `MMMM yyyy` fixes field ordering. **Repro:** step several months away; inspect header. Expected improvement: Today resets visible month and selected date together, with locale-aware header formatting. Actual: only previous/next arrows. **Files:** `Features/Calendar/CalendarPage.swift:32,110–150`. **Smallest adaptation:** native Today action and localized month/year template, only after freshness and narrow/large-text fit checks. **Regression:** distant/current-month return, locale/week start, 375-point and accessibility sizes. **Dependencies:** AT-005. **Confidence:** high in affordance absence; benefit/placement remains a design recommendation, not a blocker. No unrelated calendar framework/features are proposed.

### AT-013 — P2 — Mac minimum-width page headers break ordinary names

**Batch 4 status: resolved in focused Mac coverage — 2026-11-05.** Adaptive title/action rows retain normal text sizes. The six-method native selection passed (exit 0); inspected ordinary and long folder/month headings at actual 640×452 and 1180×788 in both appearances are readable. See [BATCH_4.md](BATCH_4.md) and [visual review](evidence/batch-4/VISUAL_REVIEW.md).

**Classification:** reproduced visual defect in both appearances. **Preconditions/repro:** synthetic populated library; open Learning or Calendar, resize the outer window to 640×452 points. Expected: readable folder/month identity and identifiable actions. Actual: “Learning” wraps as “Learnin” / “g”, New Note truncates to “New…”, and November 2026 becomes “Nov” / “e…” while the subtitle wraps into three lines. [Folder light](evidence/screenshots/mac-light-folder-640.png), [folder dark](evidence/screenshots/mac-dark-folder-640.png), [calendar light](evidence/screenshots/mac-light-calendar-640.png). The 1180×788 counterparts do not show these defects.

**Files:** `Mac/MacLibraryComponents.swift:223` (`MacPageHeader` fixed icon/HStack and two-line title), `Mac/MacFolderView.swift:73`, `Mac/MacWorkspaceView.swift:206`. **Smallest fix:** adapt header layout to available workspace width, moving actions to a second row or using a compact header without changing the locked sidebar width. Do not shrink body text or truncate the month identity to preserve decoration. **Regression:** both themes at minimum/typical widths, long/localized month names, long folder names and keyboard focus; exact before/after images. **Dependencies:** coordinate header height with AT-015. **Confidence:** high, repeated light/dark captures; no editing/data-loss implication.

### AT-014 — P2 — Sidebar notes render beneath pinned search/navigation

**Batch 4 status: resolved in focused Mac coverage — 2026-11-05.** The native List is clipped above a separate opaque pinned-controls region. The six-method selection passed (exit 0); native checks require the last row inside the actual ScrollView viewport, open it successfully, and exercise Search/Calendar/Settings at both sizes and appearances. Inspected images show no text behind pinned controls. See [BATCH_4.md](BATCH_4.md) and [visual review](evidence/batch-4/VISUAL_REVIEW.md).

**Classification:** reproduced visual overlap in both appearances. **Preconditions/repro:** four folders and three standalone seeded notes; resize to 640×452. Expected: list content clipped/scrollable above the pinned search, Calendar and Settings area. Actual: Weekend plans/Book list text shows through and behind Search and Calendar, obscuring both navigation and note content. [Light](evidence/screenshots/mac-light-folder-640.png), [dark](evidence/screenshots/mac-dark-folder-640.png). Typical-height images show no overlap.

**Files:** `Mac/MacSidebarView.swift:127–145` bottom `safeAreaInset` without a solid background boundary. **Smallest fix:** give the pinned area an explicit canvas background and correct list viewport/inset clipping; retain scrolling so every note remains reachable. Do not hide notes or change the two-panel contract. **Regression:** minimum height, scrolling to last note, expanded library, pointer/keyboard selection and search focus in both themes. **Dependencies:** native List behavior; confirm hit testing independently. **Confidence:** high for visual collision; no claim that the last note is permanently unreachable.

### AT-015 — P1 — Calendar overflows into its day panel at minimum size

**Phase A recheck (2026-11-12): layout code unchanged since the Batch 4 verification; a rendered recheck is blocked until the owner authorizes Mac UI automation.**

**Batch 4 status: resolved in focused Mac coverage — 2026-11-05.** Measured headers, minimum grid height and compact whole-page scrolling prevent overlap. Six methods passed normally, followed by four strengthened calendar repeats (each command exit 0). Inspected 4/5/6-week grids and empty/eleven-note states remain usable at both sizes and appearances; native final-note opening and Back preserve the selected day. See [BATCH_4.md](BATCH_4.md) and [visual review](evidence/batch-4/VISUAL_REVIEW.md).

**Classification:** reproduced layout failure in both appearances. **Preconditions/repro:** November 2026 seeded calendar at 640×452. Expected: complete month grid and usable selected-day region with distinct boundaries. Actual: the separator crosses the final calendar week (29/30), and the selected-day note region is reduced to a clipped first-row sliver. [Light](evidence/screenshots/mac-light-calendar-640.png), [dark](evidence/screenshots/mac-dark-calendar-640.png); [typical-width/height comparison](evidence/screenshots/mac-light-calendar-1180.png). This is rendered geometry evidence, not a claim that calendar membership data is lost.

**Files:** `Mac/MacWorkspaceView.swift:150–166` competing flexible month/day layout, `:206` header; `Features/Calendar/MonthGrid.swift:75–104` minimum day size/spacing. **Smallest fix:** make compact-height layout honor the month grid's required height and provide a usable scrolling day region; settle the existing single-scroll/two-region contract before broad restructuring. Fix AT-013's header expansion first, then validate remaining overflow. **Regression:** 4/5/6-week months, minimum/typical heights, 0/1/3/11 selected-day notes, every day and note reachable by mouse and keyboard, both themes. **Dependencies:** AT-013; compact-height choice authorized and focused native/visual verification completed in Batch 4; distinct from AT-005's data freshness risk. **Confidence:** high in original reproduction and subsequent focused repair verification. **Release impact:** original minimum-window failure is resolved; broader release gates remain open.

### AT-016 — P2 — iPhone Calendar breaks at the largest accessibility text size

**B5/B7 status: resolved in simulator coverage — 2026-11-24.** B5 stacks the month header at accessibility sizes, so the month name is no longer hyphenated. It grows day cells to 44 pt with numbers capped at 28 pt, and adds the Large Content Viewer ([PHASE_B5](../as-told-design-audit/PHASE_B5_CALENDAR_EDITOR_ACCESSIBILITY.md)). In B7, `CalendarEditorAccessibilityTests`, `B5SurfacesUITests` and `NavigationUITests` pass again inside the full and targeted runs. **VoiceOver and the Large Content Viewer on a device are still pending.**

**Recorded 2026-11-11 (found during Batch 6; pre-existing, not caused by it). Status: open — accessibility defect, assigned to the design pass. Not cosmetic polish.**

**Classification:** reproduced accessibility layout failure. **Precondition/repro:** iPhone Calendar at Accessibility XXXL text, 375 and 440 points. **Expected:** the month name and every day number stay readable. **Actual:** the month title hyphenates ("No-vember") and day numbers collapse to "…", so the month cannot be read or navigated by date. [SE 375](evidence/batch-6/screenshots/se-375-calendar-ax-xxxl.png), [Pro Max 440](evidence/batch-6/screenshots/max-440-calendar-ax-xxxl.png). The month arrows themselves meet 44 × 44 (AT-011). **Files:** `Features/Calendar/CalendarPage.swift`, `Features/Calendar/MonthGrid.swift`. **Smallest fix:** an accessibility-size layout for the header and grid that keeps the month name whole and the day numbers legible (for example a stacked header and a scaled or alternative grid), decided in the design pass. **Regression:** every Dynamic Type size including AX5 on 375 and 440 points, VoiceOver day labels, selection and month navigation. **Confidence:** high, repeated on two device sizes.

### AT-017 — P1 — Undoing a multi-line conversion does not take one step

**Recorded 2026-11-11. Status: open — correctness defect, independently reproduced on the committed baseline.**

**B7 status: still open — 2026-11-24.** On the SE simulator the UI test passed 1 of 5 runs, and every failure was at the undo-restore step, never at the conversion. That is consistent with Phase A's key-routing diagnosis. A hardware-⌘A variant could not select text in the simulator, so it was removed and the original test was left unchanged. Not fixed and not waived; it needs a real-device hardware-keyboard, shake and three-finger undo check ([PHASE_B7](../as-told-design-audit/PHASE_B7_FINAL_VERIFICATION.md) §4.4).

**Phase A status: narrowed — 2026-11-12.** The conversion is exactly one undo step (hosted typed-lines test and undo-manager probe). The UI test's first hardware ⌘Z after an edit-menu Select All never reaches the undo manager; with no edit menu one ⌘Z undoes. UIKit key delivery, not the undo stack; real-device keyboard/shake check still needed. See [PHASE_A_CORRECTNESS.md](PHASE_A_CORRECTNESS.md) §A4.

**Classification:** reproduced UI-test failure, present before Batch 6. `StructuredEditorUITests.testUndoingAMultiLineConversionTakesOneStep` fails 2/2 on commit `87a91a5` and 2/2 on the Batch 6 tree, with the same failure. No earlier batch report recorded it. **Expected:** one Undo restores the lines exactly as they were before a multi-line structure conversion. **Actual:** the test's single-step Undo assertion fails. **Evidence:** `evidence/batch-6/undo-before-{1,2}.log` and `undo-after-{1,2}.log` (kept locally and in the encrypted backup; raw logs are not committed). **Files:** iOS structured-text conversion and its undo grouping in `Features/Editor/` (not yet traced). **Smallest action:** trace whether the conversion registers several undo actions or the test drives input differently from a user, then fix the demonstrated cause; do not change the test to pass. **Regression:** byte-exact restore after one Undo and Redo, single and multi-line, list and checklist conversions, both platforms' parity tests. **Dependencies:** the verbatim and undo contract in `RULES.md`. **Confidence:** high that the failure reproduces; root cause unknown.

## 5. Current milestone status

### Native-review repair plan (the M1–M7 referenced in the audit request)

| Milestone | Current-tree assessment | Evidence / remaining gate |
|---|---|---|
| M1 Mac title fidelity | **Implemented; current relevant unit/hosted tests and production navigation pass** | Mac unit and `testM1TitleSurvivesBodyEditAndFolderNavigation`; original title bytes and unchanged saves retained |
| M2 Save outcomes/durable baseline/Retry | **Implemented; focused behavior reconfirmed, release matrix partial** | Both unit selections include failure/retry/disk tests; actual Mac Retry UI passed; iOS banner click and OS-level lifecycle combinations still open |
| M3 Transcript delivery | **Implemented; current fake/native unit coverage passes** | Shared delivery identity, exact insertion, latest-buffer Retry, late/cancelled callback protection; no restart recovery claim (AT-006) |
| M4 No-op iOS timestamps | **Implemented in Batch 1; core regressions pass** | AT-001; exact disk timestamps, standalone and folder UI verified through Batch 2 |
| M5 Calendar correctness | **Local freshness/date/navigation repair verified within focused coverage** | AT-005 / BATCH_5.md: hosted second-window and deterministic rollover/DST/timezone proof pass; native Mac month/Today/Back also passes after authentication; real-cloud/physical lifecycle limits remain |
| M6 Native input/transfer/accessibility | **Partial; not complete** | Full local units pass after Batch 2; Home accessibility failure, UI gaps and warnings remain; AT-008/010/011 |
| M7 Today/localized header polish | **Not implemented; optional** | AT-012; does not precede reliability work |

### Unified-product milestones (`docs/11-unified-mac-ios.md`)

M1 native foundation and M2 shared redesign are implemented, not newly pending. M3 folders/editor parity is implemented; Batch 2 restores tested folder navigation and table Undo, while broader release verification remains incomplete. M4 local voice is built; Debug/fake tests do not close distribution gates. M5 optional sync is built; local retention, fake-device convergence and Batch 3 failure-acknowledgement checks pass, while actual multi-device checks remain open. M6 lock/sharing/Recently Deleted/settings are present; reliability and real authentication review remain incomplete. M7 full rendered quality pass is **not complete**. M8 owner-led QA and Release gates are separate and are not waived by this report.

## 6. Coverage matrix

“Unit” includes real native hosted tests where named; it does not mean a production-control journey or physical-device result.

| Workflow | iOS | Mac | Evidence / unverified boundary |
|---|---|---|---|
| Build / Release compile | Pass | Pass | Logs above; unsigned only |
| Welcome / appearance / settings | Unit + sampled screenshots/UI | Unit + repaired selected UI | Real lock setup/authentication and relaunch settings remain open |
| Create/type/autosave/leave/reopen | Unit/hosted coverage; UI subset | Unit/hosted + UI pass | Failed OS termination/restart not established |
| Exact title / empty / whitespace | Batch 1 no-op regressions pass | Current title fidelity pass | Preserve byte-level title contract |
| Folder create/move/rename/delete | Focused failure/retry/disk tests + four native Retry journeys pass | Shared focused failure/retry/disk tests + four native Retry journeys pass | AT-004 repaired locally; no full multi-window/OS-failure certification |
| Delete/Undo/restore/retention | Local boundary/fake-device suite passes | Local boundary/fake-device suite passes | AT-007 repaired in Batch 2; real-cloud convergence unverified |
| Structure/selection/undo | Full units and native table Undo/Redo pass after Batch 2 | Native parity/structure tests pass | Full real-input/IME/large-table matrix not covered |
| Copy/paste/share | Unit/parser/export coverage | Unit/native adapter coverage | Actual recipient negotiation/share cancellation not comprehensively executed |
| Voice quick/in-note/retry | Fake-service unit + selected UI | Fake/native unit; cancel UI pass | No real mic, call/Siri/AirPods, paid service, WER benchmark or release relay validation |
| Voice persistence vs restart | Retry/disk checks pass; restart limitation | Same | AT-006; do not conflate service success with durable recovery |
| Calendar | Math/query unit coverage; sampled UI | Math/navigation unit + repaired calendar UI pass | Live invalidation, DST/timezone/midnight two-window behavior open |
| Search | Unit + 1k/10k/25k algorithm benchmark | Unit + search-result opening/Back UI pass | Result Back/focus, hidden source matching and cross-window UX not fully exercised |
| Multiple windows / ownership | Not applicable to iPhone scope | Hosted claim/handoff/save tests pass | Production multi-window and normal quit/restoration/crash require separate proof |
| Optional sync | Complete local fake-device suite passes | Complete local fake-device suite passes | AT-003/007 repaired in local fakes; **no real multi-device iCloud verification** |
| Accessibility | Automated UI subset; full VoiceOver open | AX trees only | No actual screen-reader reading-order/keyboard-only release certification |
| Performance | Search-only measured sample | Local sync-diff test, not UI benchmark | Launch, typing, open, calendar navigation and resize not measured |
| Visual matrix | Partial iPhone states | Partial idle-desktop follow-up | No claim of successful full redesign |

## 7. Performance and diagnostic boundaries

The existing deterministic iOS search benchmark measured 1,000/10,000/25,000 synthetic multilingual notes × five queries in **0.0342 / 0.2733 / 0.6270 seconds**, and fetch+filter of 10,000 in-memory stored notes in **0.1862 seconds**. These are one measured sample per workload in a Debug simulator unit run, on the hardware above; builds were active around this audit, so the host was not a controlled idle benchmark. Existing test budgets passed. This measures synchronous matching/fetching, not perceived search latency, typing, launch or scrolling. No new targets or optimization claims are invented.

No launch-to-usable, typing latency, large-note open, calendar navigation or resizing distribution was measured. A future performance pass should use empty/representative/10k libraries, 100 KB and 1 MB synthetic notes plus wide tables/code, define start/end boundaries, repeat and report median/range on both platforms. Measure before changing indexing, paging or rendering architecture.

Diagnostics are separated: (1) application/hosted SwiftUI state-update warnings; (2) synthetic fixture temporary-store teardown errors; (3) SDK CA-event/keyboard/display/metadata warnings; (4) harness project setup and sandbox access failures. Passing assertions prove none of these harmless. No observed hang/crash has been attributed to the application without a reproducible stack and app-owned cause.

## 8. What already works and should remain

Keep local SwiftData as the default, optional private iCloud, canonical text with native UIKit/AppKit adapters, exact title storage, shared structured-text actions, platform-native navigation and single-note sharing. Keep Mac first-editor ownership and explicit window handoff. Keep the M2 durable baseline, pending Retry registry and M3 insertion identity/current-owner routing. Current unit results support those repairs; reverting them to silence tests would reopen established integrity bugs.

Keep fake service seams and independent disk-reopen tests. Keep successful-transcription audio cleanup and explicit retained-audio retry; do not replace them with automatic retranscription or new retention policy. Keep the accepted folder/workspace/Back model and current empty-library sidebar behavior.

## 9. Accepted fix backlog (updated during Batch 5)

The user's seven-batch order supersedes the original audit ordering. **Batches 1–6 are complete within documented coverage. Batch 7 remains untouched.** New open findings recorded after Batch 6: AT-016 (Calendar accessibility text, design pass) and AT-017 (multi-line Undo, correctness).

| Batch | Scope / status | Acceptance and constraints |
|---|---|---|
| **1** | **AT-001 implemented.** EditorModel no-op save guard, regressions and owning autosave documentation | Focused tests and AT-001 cases in full selection pass; standalone navigation and exact disk timestamps verified. Original Batch 1 full suite had four failures; Batch 2 now verifies folder traversal. No timestamp repair/migration. |
| **2** | **AT-002/007 repaired; AT-008 folder/fixture repairs verified, broader release gate partial.** | Explicit folder/editor path fixes the app loop; byte-preserving table Undo and isolated harness pass full iOS units; clock-controlled retention passes both platforms. Mac units 321/321, Mac UI 18/18; iOS navigation/calendar 21/22 with AT-011 touch-target failure retained. Final SE selection: 1,449 unit + 7 native UI tests, all pass, exit 0; see BATCH_2.md. |
| **3** | **AT-003/004 reproduced and repaired locally.** | Focused units 42 iOS / 37 Mac pass, exit 0; all four native folder Retry journeys have passing results per platform. Partial-write, repeated-event, cursor, disk-reopen and editor-ownership checks pass. Full suites not rerun; real cloud remains unverified. [BATCH_3.md](BATCH_3.md). |
| **4** | AT-013/014/015 — **resolved in focused native/visual coverage; 6/6 + 4/4 calendar repeats, normal exit 0**; [BATCH_4.md](BATCH_4.md) | **Repair compact headers before finalizing calendar height.** Coordinate action-row/header height with calendar space; clip/sidebar background above pinned controls. Both themes, 640×452 and typical sizes, 4/5/6-week months and reachable notes; preserve fixed 270-point sidebar and two panels. |
| **5** | AT-005 — **resolved within focused local date/freshness/native-navigation coverage**; [BATCH_5.md](BATCH_5.md) | Local/fake remote create/delete/restore, two-window invalidation, month selection, midnight/DST/timezone/year boundaries and all busy-day notes reachable. No new calendar features. |
| **6** | AT-010/011 — **AT-011 resolved in focused coverage; AT-010 reproduced, stack-traced on both platforms and fixed (28 → 0 warnings)**; [BATCH_6.md](BATCH_6.md) | Measured iPhone hit regions, VoiceOver/keyboard/large text, stack-backed lifecycle warning investigation; preserve text, selection, undo and ownership. Passing capture assertions do not waive visual defects. |
| **7** | AT-006/009 — recovery decision and distribution/device/cloud gates; **not started** | Explicit pending-text privacy/product decision before new durable storage; owner-led signed distribution, approved Mac relay/authentication, real voice corpus, physical-device interruption/authentication and actual multi-device cloud checks. No deploy or cloud change authorized here. |

AT-012 remains optional calendar polish, after correctness and compact layout; it is not a new release blocker. **Batches 5 and 6 are complete within their focused scope ([BATCH_6.md](BATCH_6.md), 2026-11-11). Batch 7 remains unstarted.** Do not undo the implemented M1/M2/M3 repairs or start later batches merely to make the suite look green.

## 10. Release blockers and open proof

Before release: resolve the remaining Home accessibility failure and broader verification gaps; retain the verified AT-001 fix; complete real-device/cloud integration proof for the locally repaired acknowledgement paths AT-003/004; settle AT-006's recovery promise; complete the remaining calendar integration/verification gates and preserve the now-verified compact Mac layout; complete isolated rendered/accessibility/native lifecycle coverage; close owner-controlled voice/distribution/cloud gates. Actual multi-device iCloud, physical-device microphone/authentication/interruption behavior, normal quit/restoration, force-quit recovery and full transfer/performance matrices remain explicitly unverified. Historical passes do not close them for this tree.

## 11. Answers

1. **Is iOS ready? No.** Release compilation passes; the regression gate and reliability/verification work above remain open.
2. **Is Mac ready? No.** Production voice is gated, UI verification is incomplete and persistence/sync risks remain.
3. **Does the redesign work across tested sizes/states? The Batch 4 Mac minimum/typical layout matrix now passes; exhaustive coverage remains incomplete.** iPhone and Mac captures now support sampled layouts, but full rendered, accessibility and lifecycle coverage remains incomplete.
4. **What must be fixed before release?** The remaining red regression evidence, remaining integration gaps in the repaired acknowledgement paths and any defects exposed by the remaining calendar/native/accessibility gates; complete the explicit release setup.
5. **What next?** Batches 1/2 are preserved and Batch 3 is implemented with focused passing evidence. Batch 4 is verified within the focused native/visual matrix. Batch 5 has passing focused freshness/date evidence and native navigation checks on both platforms. Batch 6 is next and remains unstarted.

## 12. Evidence integrity

[Source verification](evidence/source-verification.json) compares the initial SHA-256 manifest against the final audited application/test sources; no tracked manifest file changed. The original follow-up runner was canceled after the SE UI suite to prevent queued Mac desktop driving. Its later Mac commands were **not executed**; the Max capture was run separately. Raw result bundles live in temporary storage except the excluded initial Mac UI bundle and the later first visual-matrix bundle; explicit relevant evidence from the latter was exported before removal of automatic recordings/unrelated-process diagnostics. Persisted logs, summaries and synthetic screenshots are linked here. No app code fixes were made during the original audit; the later authorized Batch 1, Batch 2 and Batch 3 implementations are documented separately above. [Batch 2 source comparison](evidence/batch-2/source-verification.json) preserves the starting dirty-tree baseline and identifies the 15 scoped source/test changes.

**Mac follow-up integrity:** [273-file hash comparison](evidence/source-verification-mac-followup.json) confirms no application/test source changes since the original audit. Only the temporary copied harness and report/evidence changed. The raw first-pass bundle included an unrelated-process crash diagnostic and automatic desktop recording, so only explicit app captures, synthetic trees, logs and summary are retained as report evidence; those automatic artifacts are not used for findings. The user can resume desktop use.

**Historical Batch 1 gate update:** the current full unit selection retains the same four failures (AT-002/007); AT-008 additionally tracks the repeated folder-opening stall. AT-010 warnings still occur in the passing native table UI test. None was fixed or waived in Batch 1.

**Batch 3 integrity:** [263-file starting-tree comparison](evidence/batch-3/source-verification.json) identifies 14 scoped source/test changes and 249 unchanged files. The verified no-op save, structured-editor fix/harness, durable save-session code and retention clock store remain byte-identical. [Focused command results](evidence/batch-3/command-results.json) retain all observed normal exits, including the initial failing reproductions and corrected UI fixtures. No full-suite rerun or release/cloud certification is claimed.

**Batch 4 integrity:** [Command records](evidence/batch-4/command-results.json) preserve failures, the interrupted run and both normal passing completions. [Visual review](evidence/batch-4/VISUAL_REVIEW.md) records inspected image groups separately from passing assertions. Source changes remain limited to the five documented Mac layout/fixture/harness files; no full-suite rerun or release certification is claimed.
