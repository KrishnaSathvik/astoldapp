# Batch 3 — acknowledged sync and folder writes

2026-11-04. Scope: **AT-003 and AT-004 only**, on the existing dirty local tree. Both findings now have demonstrated failure cases and local fixes. Final focused units pass: **42 iOS / 37 Mac**. Each platform has passing results for all four native folder failure→Retry journeys. Both products remain **not ready for release**; Home touch targets, Mac minimum-window layout and other audit gates remain open.

Batch 2's full-suite results are the baseline, not a newly run full-suite certification. No full unit/UI suite, unchanged-screen capture, real cloud operation, schema change, commit, push or deployment was performed. Batch 1, Batch 2 and M1/M2/M3 mechanisms are preserved.

## AT-003 — reproduced causes and repair

The initial injected-failure selection failed all **4 selected test functions** (three sync tests and one folder test with four operation arguments), normally exiting **65**. These assertions expect correct behavior; their failure is the reproduction. [Original test source](evidence/batch-3/ReproductionTests.swift), [log](evidence/batch-3/reproduction.log), [summary](evidence/batch-3/reproduction-summary.json).

The sync reproductions demonstrate:

- A library save failure during deferred release clears the in-memory deferred snapshot and advances its base before persistence succeeds.
- A metadata save failure leaves an in-memory acknowledgement that the independently reopened metadata file does not contain.
- A subsequent successful send callback clears `couldNotSaveLocally`. The previous adapter also converted a thrown send acknowledgement into an empty success outcome; this source path is now removed.

These are confirmed failure-handling defects, not a claim of observed permanent loss in real iCloud. The test fixtures contain synthetic words only.

`SyncCoordinator` now stages metadata in a separate context and serializes pending local operations around the existing merge implementation. Readers see durable metadata. A library-write failure retains the operation and re-merges against current disk state on Retry, preserving later local edits. If the library write succeeds but metadata fails, Retry resumes the metadata write without repeating the library merge or creating a second conflict copy. Later callbacks queue behind the failure; upload derivation cannot turn a failed local operation into an empty successful diff. Deferred records remain durable until acknowledged, and a renewed editor hold keeps Retry from writing underneath that editor. Downloaded asset words are retained in memory while their local write is pending.

`SyncController` reports local persistence failure explicitly and keeps it ahead of unrelated success/network callbacks. Sync Now/Retry completes required local writes first. Engine state bytes are held during transfers and failed local applies, so an advanced cursor is not persisted over a failed apply. Last-synced time cannot advance while that failure remains. Status copy no longer promises unchanged notes after a partial write, and a first round without an acknowledged sync time says “Waiting to sync.” These final string-only corrections were source-checked; no extra UI run was performed for copy. The batch provider preserves pending records when local derivation fails. Existing persisted deferred changes can be released after relaunch when no editor holds them.

An additional focused test exposed `ModelContext.delete(model:)` deleting metadata immediately, outside the later `save()` fault seam. Zone/account metadata resets now stage individual row deletions and save them before publishing reset success. [Failing edge test](evidence/batch-3/ios-edges.log), [final passing iOS selection](evidence/batch-3/ios-unit-final.log). There is no schema or merge-policy change.

Coverage includes independent library/metadata failures, partial success between stores, repeated events, deferred release, send conflicts, remote deletion, newer local edits, renewed editor holds, independent disk reopen, deferred-state reopen, exactly two preserved conflict versions, cursor-save failure, metadata reset failure and asset-file disappearance before Retry. The complete existing local `SyncTwoDeviceTests` selection passes on both platforms.

## AT-004 — reproduced causes and repair

Before repair, injected create/rename/move/delete write failures leave the live model and query results displaying the failed change. Existing callers suppress the thrown error; the move sheet dismisses unconditionally. The initial regression demonstrates all four store-state failures; the original move-dismissal behavior was also verified in source, not claimed as a separate baseline UI execution.

`SwiftDataProjectStore` now writes only organizational changes in an isolated context. It updates live organizational fields after acknowledgement; it does not flush or roll back another editor's pending title/body. Deleting a folder still retains every member note as standalone, including its words and original creation date. Deleted notes and unavailable destinations cannot be resurrected by a move.

`FolderMutations` retains failed intent in process and exposes an error-only Retry through the existing `SaveFailureBanner`. Home, library selection/context actions, the move picker, Mac sidebar/context/drop actions and Mac folder actions use that outcome. Create/navigation and deletion/move navigation callbacks run only after success. The iOS move picker remains open after a failed write and dismisses only after an acknowledged move.

A newer action for the same entity supersedes its earlier failed intent. Retry resolves IDs and compares relevant durable state: another owner's newer move/rename, a removed destination or a deleted note cancels obsolete intent without invoking a success callback. Folder deletion preserves active editor buffers and ownership; it does not manufacture a content save. Independent disk checks verify both the requested organizational mutation and that unrelated unacknowledged words remain pending in memory.

Native UI checks exercise create, rename, move and delete failures followed by the actual Retry button on **both platforms**. Mac move/delete checks reopen the preserved note and verify its seeded title and body. Debug injection is opt-in for synthetic launches (`-inMemoryStore` / `-resetStore` plus `-failFolderWrites`); production defaults do not inject errors.

## Exact verification

Counts are selected test functions reported by xcresult, not parameter-argument counts. Commands completed normally; none is a zero-selected pass. [Exact command lines and exits](evidence/batch-3/command-results.json). Raw bundles are under `/private/tmp`; logs and summaries are persisted here.

| Selection | Result | Exit | Evidence |
| --- | --- | --- | --- |
| Final focused iOS units: sync faults/retry/cursors/edges, folder faults/retry, complete fake-device suite, existing ProjectStore tests | **42 passed, 0 failed, 0 skipped** | 0 | [Log](evidence/batch-3/ios-unit-final.log), [summary](evidence/batch-3/ios-unit-final-summary.json) |
| Final focused Mac units: same shared fault/retry/cursor/edge suites and complete fake-device suite | **37 passed, 0 failed, 0 skipped** | 0 | [Log](evidence/batch-3/mac-unit-final.log), [summary](evidence/batch-3/mac-unit-final-summary.json) |
| Initial iOS focused run: 37 units + 4 new folder UI tests | **40 passed, 1 failed**; create/rename/delete UI pass, move selector ambiguous | 65 | [Log](evidence/batch-3/focused-ios.log), [summary](evidence/batch-3/focused-ios-summary.json) |
| Corrected iOS move UI + then-current 40 focused units | **41 passed, 0 failed** | 0 | [Log](evidence/batch-3/ios-final.log), [summary](evidence/batch-3/ios-final-summary.json) |
| Initial Mac folder UI selection | **2 passed, 2 failed**; create/rename pass | 65 | [Log](evidence/batch-3/mac-ui.log), [summary](evidence/batch-3/mac-ui-summary.json) |
| Final Mac delete/move UI rerun | **2 passed, 0 failed** | 0 | [Log](evidence/batch-3/mac-ui-pass.log), [summary](evidence/batch-3/mac-ui-pass-summary.json) |

Thus **four unique folder UI journeys per platform have passing results**, across the commands above. This is not represented as a single eight-test green run. Intermediate UI failures were defects in the new tests: an iOS picker/Home label collision; a Mac alert button ambiguity; the wrong seeded note title; combined Mac static text exposing its text in `value`; and a body assertion that mistakenly expected the title in the body. Selectors and expectations were corrected against the actual synthetic tree and seed source, retaining failure, membership and content checks. Intermediate logs (`mac-ui-corrected`, `mac-ui-final`, `mac-ui-verified`) remain in the command record. No unconditional launch retries or timeout increases were added.

Testing stayed focused. The metadata-reset failure justified rerunning the affected persistence selection and adding two edge checks; it did not trigger full-suite or screenshot reruns. Existing lifecycle/QoS/temporary-store diagnostics were not treated as new passes or fixed under this batch.

## Changes and preservation

[Source verification](evidence/batch-3/source-verification.json) compares against this batch's starting local tree: **14 changed Swift source/test files, 249 unchanged, 263 total**. Exact patches are under `evidence/batch-3/patches/`. EditorModel, structured-editor production code, the Batch 2 undo harness, EditorSaveSession and the Batch 2 retention clock store remain byte-identical. No model/schema file changed. The existing M1/M2/M3 mechanisms were not rewritten. Owning architecture documents now describe the acknowledgement boundaries. `git diff --check` passes.

## Status and remaining gaps

- **AT-003: repaired in local fault-injection/fake-device coverage.** Real CKSyncEngine delivery order, real iCloud convergence and distributed/physical-device behavior were not exercised. Cursor tests drive controller callbacks with synthetic state bytes; they do not instantiate a live engine.
- **AT-004: repaired in focused store and native UI coverage.** Folder Retry intent is in memory while its owner is alive. This adds no failed-operation restart store or broader recovery promise.
- Full suites were **not rerun**; retain Batch 2's passing baseline separately from these current focused results.
- AT-010 lifecycle diagnostics, AT-011 Home touch targets, AT-013/014/015 Mac layout, AT-005 calendar and AT-006/009 recovery/distribution gates remain open. M3 transcript delivery remains implemented; restart recovery is separate.

Next backlog item is Batch 4's coordinated Mac compact-header/sidebar/calendar-layout work. It was not started.
