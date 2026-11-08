# Batch 1 — AT-001: unchanged iOS saves

Scope: the current local tree, preserving M1/M2/M3. No other batch, commit, push, deployment or cloud-environment change is included.

## Implementation

`EditorModel.flush()` now uses `EditorSaveSession.hasUnsavedChanges` and its acknowledged value baseline. A clean flush returns `.unchanged` before canonicalizing existing body markers; a dirty flush lets the session decide whether the normalized candidate needs a write instead of forcing one. `finish()` normalizes titles only when there are unsaved changes, and avoids assigning an already-identical title. Even a previously persisted whitespace-only title is left byte-for-byte unchanged when merely read; actual title edits still follow the existing normalization rule. New drafts, actual content changes and failed writes retain the existing save/retry path. Native-buffer commit order and transcript delivery were not changed.

This deliberately does not infer durability from a mutable Note matching the editor buffer. It uses the existing M2 acknowledgement, including its failure flag. Retry is still required after a failed write even if the writer undoes back to the old baseline. Successful writes advance the baseline; untouched follow-up exits do not stamp another edit.

The original [anomaly probe](evidence/AuditNoOpProbe.swift), [anomaly log](evidence/ios-focused.log), and [pre-fix EditorModel](evidence/batch-1/EditorModel.before.swift) remain intact. Correct-behavior regressions live in `EditorNoOpSaveTests`, alongside the existing EditorModel tests. A native cell test extends `ShareLatestEditTests`; new navigation tests are in `NavigationHandoffUITests.swift`. Existing assertions were not weakened.

[Exact production change](evidence/batch-1/EditorModel.patch). [Source-scope verification](evidence/batch-1/source-verification.json): only EditorModel and three test files changed among the 273 source files captured by the audit. The owning autosave description in `docs/05-architecture.md` was updated; no product/privacy rule changed.

## Verification record

The pre-fix run executed seven new Swift Testing functions: six failed and one passed, with 24 assertion issues, including parameterized cases. [Log](evidence/batch-1/red.log). Assertions completed, but Xcode stalled finalizing the bundle; it was interrupted, then terminated (exit 143). No readable summary bundle exists for that run. This is logged evidence of red assertions, not a successfully completed test command.

After the fix, the focused selection passed **43 test functions across nine suites** (56 cases in the device summary), zero failures: new no-op cases, existing EditorModel/empty-draft/failure/lifecycle coverage, native pending-cell/share checks, and M3 transcript acknowledgement/delivery/cancellation. [Log](evidence/batch-1/focused.log), [summary](evidence/batch-1/focused-summary.json).

The first UI selection passed the existing real table-cell-edit → Back → reopen journey. The new folder read test stalled after tapping Learning, before editor entry. A native sample shows repeated SwiftUI layout processing; it does not establish the root cause. The audit simulator app was terminated after evidence capture, so the final lost-connection assertion is induced by that termination, not proof of an app crash. [UI log](evidence/batch-1/ui.log), [summary](evidence/batch-1/ui-summary.json), [sample](evidence/batch-1/navigation-idle-sample.txt), [screen](evidence/batch-1/navigation-idle.png). The isolated rerun again exceeded its execution allowance while opening Learning; its independent standalone-note case passed. [Isolated log](evidence/batch-1/ui-isolated.log), [summary](evidence/batch-1/ui-isolated-summary.json). The repeat confirms the folder route is an unresolved verification blocker, not a waived flake. It occurs before editor entry; root cause remains unestablished and folder code was not changed.

The existing SwiftUI state-update warning also appears in the passing table UI journey. Synthetic FakeDevice teardown produces SQLite open-file cleanup diagnostics. Neither is silently treated as resolved by this batch; lifecycle investigation remains AT-010/Batch 6.

The final clean-title edge case was rebuilt and verified again: all **43 focused unit functions** passed, followed by the standalone production navigation case (**1 passed**). [Final-build log](evidence/batch-1/focused-final.log). Xcode then stalled during bundle finalization and was terminated (exit 143); the assertions passed, but this command is not recorded as a normally completed green run. The earlier focused command did complete successfully. The full selection below uses `-collect-test-diagnostics never` to avoid verbose diagnostic collection; assertions remain enabled and unchanged.

After the final UI journey, a read-only SQLite check of the isolated simulator's default store verified the expected six-note fixture and exact `updatedAt == createdAt` values for every seeded row, including the read note. [Disk timestamps](evidence/batch-1/production-disk-timestamps.json). Independent-container disk reopen and zero pending fake-sync work also pass in the unit regressions. Home order and displayed edit time survived actual Back/background/relaunch; folder-order production proof remains blocked by the navigation hang. This does not claim real iCloud verification.

A queued full command using the prior binary was stopped before results were accepted (exit -15); [superseded log](evidence/batch-1/full-unit-superseded.log). Its result is excluded. The final full selection runs the rebuilt final implementation.

## Final full-unit result and handoff

**1,443 passed, 4 failed, 0 skipped — 1,447 test functions across 194 suites; exit 65.** [Log](evidence/batch-1/full-unit.log), [summary](evidence/batch-1/full-unit-summary.json). All new Batch 1 tests pass in the full selection. The remaining failures exactly match the original audit:

- `SyncTwoDeviceTests.aDeletionReachesTheOtherDeviceAndSurvivesThePurge` — AT-007, obsolete immediate-purge expectation.
- `TableCellEditingFlowTests.aCellEditIsOneUndoStep` — AT-002.
- `TableCellCommitLifecycleTests.returnFollowedByResignationCommitsOnce` — AT-002.
- `TableCellCommitLifecycleTests.aCellEditEndedByFocusLossIsStillOneUndoStep` — AT-002.

AT-001's save-boundary correction is implemented and verified. The full suite is not green, and the folder-route production check remains blocked under AT-008. Retain those distinctions. The next proposed batch is Batch 2; it was not started. No application files outside EditorModel changed. No commit, push, deployment or cloud changes were performed.

The edit/undo no-op regression restores the model values to the acknowledged baseline; it does not certify native UndoManager behavior. The three existing native table-undo full-suite failures remain explicitly open under AT-002.
