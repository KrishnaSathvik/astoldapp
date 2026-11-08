# Evidence-backed implementation plan

The original audit was planning only. M1 implementation was subsequently authorized; its current status is below. M2 is now implemented with focused native verification; M3 delivery fixes now have focused native verification; restart recovery remains a separate decision. M4–M7 remain separate. M2/M3 release gates are not waived. P0 denotes data/content integrity or saving risk, P1 demonstrated functional usability problems, P2 optional polish. Static risk does not become a reproduced defect merely because its potential severity is P0.

## Implementation order

1. Restore ability to run the existing Xcode workflows and establish focused baselines in isolated stores.
2. **First bounded milestone: preserve Mac titles exactly (M1 below).** Small, deterministic and independently reviewable.
3. Address local save acknowledgement/failure handling and voice delivery risk (M2/M3) before release. The small first milestone does not downgrade these priorities.
4. Remove no-op iOS edits (M4), then reproduce/fix calendar state issues (M5).
5. Execute keyboard/touch/fidelity checks and fix only confirmed gaps (M6). Optional Today/localized-header polish (M7) follows core correctness, consistent with existing M6→M7 product sequencing.

No item changes bundle IDs, enables production voice, deploys CloudKit schema, touches user cloud data, adds a paywall, or changes the body format.

## M1 — Preserve Mac title source (P0, FIX, high confidence)

**Status (2026-10-30): VERIFIED.** The Mac save path preserves untouched optional titles, calls the shared storedTitle helper only for deliberate title edits, and leaves updatedAt unchanged on untouched navigation. The final unit/hosted run passed **7 tests in 3 suites**, including all 29 persistence scenarios and two real hosted-editor lifecycle sequences. A separate **1-test UI run passed** through actual folder/Back navigation. Disk-container reopening and local sync-record encoding passed; UI navigation is reported separately from those checks. The license and Xcode component blockers are resolved. See [M1 evidence](evidence/m1/status.md), including source snapshots at the verified boundary and the historical test-harness failures. No required M1 check remains blocked. M2 may now proceed; M3 stays separate.

**Accepted clarification:** an existing whitespace-only title must not normalize merely on open/leave or a body-only edit; only a changed title uses the shared normalization contract. M2 must track a durable saved baseline that advances only after successful persistence. M3 must distinguish inserted, persisted and recoverable text across editor close and process restart. M2/M3 remain release gates. M5 is a correctness investigation first; calendar appearance follows freshness/selection checks.

**Problem/evidence:** F02; MacNoteEditorView.persist at line 294 trims nonempty titleText. The shared storedTitle helper and iOS tests explicitly preserve it. Opening a whitespace-bearing iOS note on Mac can rewrite its title without deliberate editing.

**Before → after:** `"  Alaska  "` saved/opened on Mac becomes `"Alaska"` → exact nonempty title survives; rows may still use normalizedTitle for tidy display. Whitespace-only title still becomes nil at the appropriate edit boundary.

**Likely files/types:** `Mac/MacNoteEditorView.swift` (owning editor's persist); existing `Core/Persistence/TitleNormalization.swift` contract reused, not redefined; `Tests/AsToldMacTests/MacNotePersistenceTests.swift` and/or MacEditorParityTests; focused Mac UI regression if needed to drive actual editor saving. Read `Tests/YourlyTests/EditorModelTests.swift` and StoredTitleTests as expectations, not evidence Mac already passes.

**Responsibilities:** Mac change only; shared helper unchanged; iOS regression check. No model/migration or sync algorithm change. Dependencies: working toolchain and synthetic fixture, none of the references.

**Acceptance:** leading/trailing/repeated spaces, Telugu/Hindi and emoji titles survive actual Mac edit→leave→fresh disk-container reopen. Whitespace-only title normalizes; untouched title does not advance updatedAt. A title edited in Mac and passed through SyncRecordCoding keeps the exact intended value. Display normalization stays read-only. The test must invoke the editor's real save path rather than only testing the helper.

**Risk/rollback:** empty-title dirty checks or repeated saves may change; assert them. Revert the isolated save-path patch if regression occurs; no migration rollback or data rewrite is required. Previously trimmed characters cannot be reconstructed automatically. Unresolved: current runtime manifestation; source violation itself is high confidence.

## M2 — Make local save outcome explicit (P0, FIX/RISK, high confidence in suppression)

**Status (2026-10-30): IMPLEMENTED; focused native checks passed.** The failure reproducer went red before the correction. A durable value baseline, explicit outcomes, error-only Retry, retained pending sessions, ordered Mac window-claim handoff, and acknowledged delete/restore outcomes are implemented. Verification covers 21 Mac tests, 32 iOS tests, and a separate production Mac navigation UI test. See [M2 evidence](evidence/m2/status.md) for exact results, changed files, lifecycle scenarios and limits. This does not certify force-quit/restart recovery or waive M2/M3 release gates. M3 subsequently completed actual Mac error-banner interaction and hosted Mac active-cell lifecycle checks. iOS banner/active-cell OS-background checks remain on the [release checklist](09-release-checklist.md).

**Problem/evidence:** F01. Both platforms suppress save failures. Mac's in-memory equality guard can mistake a failed write for a clean buffer. Mac scene inactivity has no explicit editor flush comparable to iOS. The suppressed retry and missing window-close flush were subsequently reproduced under injected errors; see the follow-up evidence above.

**Before → after:** failed disk save can look indistinguishable from success → retain dirty editor state, show concise actionable failure, retry the same note safely, and only clear dirty state after acknowledged persistence. Keep automatic saving; do not add a routine Save button. An error-only Retry action is distinct from requiring Save for ordinary editing.

**Likely files:** `Features/Editor/EditorModel.swift`, `EditorView.swift`; `Mac/MacNoteEditorView.swift`, `Mac/AsToldMacApp.swift` only if lifecycle reproduction requires it; `Core/Persistence/NoteStore.swift`, SwiftDataNoteStore, NoteDeletion and RecentlyDeletedNotes where outcome must be surfaced. Extend EditorModelTests with injected throwing store and Mac persistence tests with a minimal injectable persistence seam. Avoid a general coordinator hierarchy.

**Responsibilities:** shared result/error contract if both need it; native presentation and lifecycle handling stay separate. Keep content out of error strings/logs. No schema/migration. Depend on M1 only for clean title regression expectations; can otherwise be developed independently.

**Required saved baseline:** compare edits against the last successfully persisted snapshot, not an already-mutated Note. Advance that baseline only after persistence succeeds; a failed save must remain dirty and retryable. The M1 extraction deliberately retains the existing failure behavior and does not implement this gate.

**Acceptance:** one injected failure leaves words visible and dirty; subsequent success persists them exactly into a reopened temporary store; failure does not discard an empty-looking but pending structured edit; close/background/note-switch commits cell edits; retry cannot overwrite a newer note or claim owner. Failed delete/restore is not presented as durable success. Verify no infinite retry, no accidental cloud calls, no content diagnostics.

**Risk/rollback:** dismissal and sync-hold ordering can regress. Keep failure-state changes isolated and revert presentation separately from persistence handling. Do not clear buffers on failure. Confidence high in missing error handling, medium in specific lifecycle consequence; reproduce quit-before-400-ms before adding termination machinery. Resolve how a user may leave an unsaved editor before implementing that UI.

## M3 — Prove transcript delivery under a failed save (P0, INVESTIGATE, medium confidence in loss outcome)

**Status (2026-10-30): DELIVERY FIXES IMPLEMENTED; focused native verification passed.** A shared completion-announcement failure was reproduced on both platforms, and actual iOS native-buffer overwrite on immediate navigation was reproduced and corrected. All paths reuse `EditorSaveSession`; current-owner routing, per-capture duplicate protection, pending retry, late cancellation, exact text and disk reopening are covered. Final coverage: 65 Mac tests, 56 iOS tests, and 2 production Mac UI tests. See [M3 evidence](evidence/m3/status.md), [release checklist](09-release-checklist.md), and the separate [restart-recovery decision](evidence/m3/restart-recovery-decision.md). **Restart recovery remains unimplemented and unclaimed; M3 is not release-certified.** No new recovery storage or successful-audio retention was introduced.

**Problem/evidence:** F10; onTranscript callback has no persistence outcome and audio is cleaned immediately afterward. MacVoiceDelivery direct and quick paths swallow save errors; live insertion relies on editor autosave.

**Before → after target:** transcription success is treated as delivery success → insertion/persistence failures remain visible with the transcript available for retry, and success is announced truthfully. Preserve immediate successful-transcription audio cleanup unless the owner explicitly approves a contract change.

**Likely files/types:** VoiceCaptureModel delivery boundary; EditorModel.insertVoiceTranscript; HomeView quick capture; MacVoiceDelivery and MacBodyEditorActions; VoiceDraftPersistenceTests, VoiceCaptureModelTests, MacVoiceTests. Reuse M2 save outcomes. No default model change.

**First step/acceptance:** use a fake service and throwing persistence dependency; cover quick capture, active editor, closed original editor, deleted original note, second-window claim and cancellation race. Assert exact text retained, no misleading success announcement, no duplicate note on retry and no audio upload repeated automatically. Separately verify disk reopen on a successful retry. Do not send real audio.

**Durability states:** inserted means present in the editor; persisted means an acknowledged write survives fresh disk-container reopen; recoverable means text can be recovered after editor close and app restart even when its intended save failed. Test those boundaries separately before deciding whether recovery storage is necessary. In-memory visibility alone satisfies neither of the latter two states.

**Decision gate:** if an in-memory retry cannot satisfy durability without a recovery artifact or changed retention, document the concrete privacy/storage tradeoff and seek a product-contract decision; no silent exception. This is the only proposed item with a potential locked-contract dependency, not a reason to block the other work.

**Risk/rollback:** duplicate insertions and retention leaks. Keep stable delivery identity and cancellation-generation behavior; rollback new delivery plumbing independently. Tests of current failure behavior come before deciding implementation shape. No transcription model/prompt/language change.

## M4 — Reading must not mark a note edited (P1, FIX, high static confidence)

**Problem/evidence:** F03. iOS finish/flush always calls store.save; save always changes updatedAt. Folder lists sort on that timestamp. Mac already avoids unchanged writes.

**Before → after:** opening/leaving an untouched note moves it in updatedAt-sorted surfaces → reading leaves timestamp and sync pending state unchanged; typing, title normalization that changes storage, checklist toggles, voice and table edits still save.

**Files:** EditorModel and EditorModelTests; EditorView only if pending-edit handoff needs adjustment. Keep SwiftDataNoteStore's ordinary save behavior for other callers. Shared responsibilities: use existing canonical source/title semantics and sync snapshots; no migration.

**Dependencies/verification:** M2 dirty-versus-durable distinction must be considered so a failed save is not skipped as a no-op. Test unchanged open/background/finish, changed-then-undone text, title whitespace, checkbox normalization, live cell commit and voice. Compare updatedAt and pending records; preserve createdAt and content. Runtime row ordering check with two synthetic notes.

**Risk/rollback:** missing a real update through an untracked mutation. Revert editor-level dirty optimization if needed; do not migrate timestamps or retroactively guess edit dates. Confidence high in source behavior; UI disruption magnitude unmeasured.

## M5 — Calendar membership stays current (P1, conditional FIX/ADAPT)

**Problem/evidence:** F04. Cached Mac counts/day rows do not observe notes; iOS counts can diverge from reactive rows. Mac stepping can show a selected-day panel outside the visible month. Day/timezone rollover has no explicit refresh trigger.

**Before → after:** leaving/reopening or tapping again may be needed to reconcile state → visible day membership/counts update after create/delete/restore/sync; month and selected-day policy is explicit; Back retains the selected visit. Proposed Mac stepping policy matches iOS: today when entering its month, otherwise first day. If preserving an offscreen day is intentional, keep it and make that contract explicit instead.

**Files:** MacWorkspaceView.MacCalendarPane, MacNavigation; CalendarPage; shared MonthGrid/MonthMath/AppClock only for a small reusable seam. Existing tests: MonthDaysTests, NoteCalendarQueryTests, MacNavigationTests; add targeted calendar UI coverage. Shared data ownership stays SwiftData; per-window selection remains MacNavigation. No schema or createdAt mutation.

**Order/acceptance:** reproduce two-window create/delete/restore while calendar stays open; then implement smallest query/invalidation change. Test nonvisible changes do not reset day or expand state. Cover DST spring/fall, midnight, timezone change, Monday/Sunday first week, locale month labels, leap February, Jan31 stepping, selected Today and Back. Fixed data: 0/1/3/11 notes per day; exact spoken count and all rows reachable. Do not refetch all notes on every keystroke.

**Risk/rollback:** excessive refresh, scroll jumps and new selection surprise. Keep refresh and selection-policy changes separately reviewable; revert either independently with no data effects. Confidence high that snapshots lack explicit note observation, medium that SwiftUI parent updates won't mask every case; runtime reproduction required before reporting a visible defect. No day/week scheduling views.

## M6 — Verify complete native input and transfer flows (P1 if defect confirmed, otherwise validation)

**Problem/evidence:** F05/F07/F08/F09 and dossier F-D4-01/F-D4-03 raise bounded questions; this review has no measured screen-reader or performance defect.

**Before → after target:** unverified touch/focus/transfer boundaries → demonstrably usable core flows with only confirmed defects fixed. Files likely affected: HomeView header, CalendarPage controls; MacRootView commands, MacSidebarView, MacFolderView, MacWorkspaceView, MacEditorClaims; native body/clipboard adapters only where a failing fixture identifies a problem. Shared exporter/parser remains canonical.

**Acceptance:** iPhone core hit regions ≥44×44 without overlapping at smallest supported width; VoiceOver labels and selection/count cues; keyboard focus survives folder→note→Back→search→result, modal dismissal and two windows. Long notes (e.g. 100 KB then 1 MB synthetic corpus), long tables and resize do not lose selection/text. Record hardware, input method, elapsed times and sample size before choosing optimizations. Test plain/HTML/RTF/Markdown/private clipboard flavors with Telugu/Hindi, combining accents, emoji, pipes, URLs, code indentation and checklists. Account for allowed formatting loss; no word loss.

**Scope/dependencies:** native tooling first; M2 before claim failure handoff checks. No migration. Prioritize blockers to capture/open/edit before cosmetic differences. Touch bounds and focus fixes stay platform-specific. Roll back individual layout/command changes; keep fixture evidence. Confidence in risk medium/low pending measurement; no promise to add abstraction, index, pagination or preview popover.

## M7 — Optional calendar return and formatting polish (P2, ADAPT)

**Problem/evidence:** F06, iPhone has no one-step Today. CalendarPage uses explicit `MMMM yyyy` rather than locale-selected field order. Reference Today is useful; its fixed widths/faint type are not.

**Before → after:** repeated month arrows to return → Today restores visible month and selected day; localized month header order. Mac keeps existing Today. Files: CalendarPage and focused navigation UI tests; MonthMath reused; no model/shared redesign.

**Acceptance/dependencies:** after M5, test action from distant month, current month/different selected day, full weekday/date announcement and large text/narrow screen. If header crowds, choose native placement based on measured fit. No new view tabs or event concepts. Risk is header density; rollback is presentation-only. High confidence in affordance absence, unmeasured benefit magnitude.

## What stays outside this plan

No storage/editor/sync rewrite, new scheduling fields, full-library export/import, account/workspace menus, HR workflows, category colors or visual copying. Search sort parity is an open policy question; do not silently unify it. Previously built cards, voice pause/resume, folders, sharing and recovery are not new milestones.
