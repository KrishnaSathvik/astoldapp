# Batch 5 — Calendar freshness and date selection

2026-11-05. **AT-005 resolved within focused local coverage.** Data/date tests and both native navigation journeys pass. After user-confirmed local authentication, the single Mac month/Today/Back test passed normally (1/1, exit 0) using existing build products. The earlier authentication-blocked attempt remains recorded separately. Neither platform is release-ready.

## Reproduction and causes

The actual CalendarPage/MacCalendarPane stayed mounted in native hosting windows. A Debug-only preference observer reports the counts and row IDs supplied to rendering, without note text or logs. Local mutations use production stores; remote mutations use the existing FakeCloud/FakeDevice and real SyncCoordinator application path, never CloudKit networking.

- **Mac:** the pre-fix hosted journey failed with ten assertions: cached activity counts and day rows stayed empty after local create/restore and fake-remote create/delete/restore. The empty-baseline delete transition itself was not discriminating, because an already-stale empty view also looks empty after deletion. The repaired journey verifies every transition after first proving creation is visible.
- **iOS:** the corrected pre-fix journey failed with five count assertions while all row/selection checks passed. Its day Query already reacted; the manually fetched month-count dictionary did not. The first iOS attempt had an observer composition error and a covering second host; it is retained but superseded by `before-ios2`, not used as evidence of an iOS row defect.
- **Mac selection:** the old month action changed only calendarMonth, leaving calendarDay and cached rows in the prior month. The repair shares iOS's established first-day/today stepping policy. Deterministic navigation tests and the subsequent native month/Today/Back action journey pass.

The original audit called this a static risk. The hosted failures establish a local rendered-state defect. They are not merely repeated independent store fetches.

## Changes

- `Core/Persistence/CalendarMonthQuery.swift`: one month-bounded SwiftData Query, sorted by createdAt then ID, with the existing userVisibleNotes rule. The query projects per-day counts and visible notes. No polling or manual full-library fetch on saves/keystrokes.
- `Features/Calendar/CalendarPage.swift`: replace cached counts with that query; retain the selected-day Query, day cap/expansion and navigation state. Pass the same current calendar into date boundaries and the grid.
- `Mac/MacWorkspaceView.swift`: replace both cached arrays with query projections. The existing compact/tall layout is retained in MacCalendarLayout; header measurement, minimum grid height, scrolling regions, padding and two-panel navigation are unchanged.
- `Core/Persistence/CalendarVisit.swift`, `Mac/MacNavigation.swift`: share month stepping and preserve civil dates across timezone changes. Mac retains the calendar basis with its window visit, so returning from an editor can rebase a visit that began in another timezone.
- `Core/Persistence/CalendarDateUpdates.swift`, `Features/Calendar/MonthGrid.swift`: refresh on native day/timezone/clock notifications and appearance/active scene. Injected clock/calendar closures support deterministic tests; grid today's marker uses the refreshed time. No computer clock or timezone was changed.
- `Core/Persistence/CalendarRenderEvidence.swift`: Debug-only view preference emission of counts, selected date, today and row IDs; no content logging, persistence or release UI.
- `Tests/YourlyTests/CalendarFreshnessTests.swift`, `project.yml`: shared hosted regressions on both targets. `Tests/AsToldMacUITests/MacNewNoteControlUITests.swift` adds one selection-only native method, without captures. Owning visit semantics are documented in `docs/03-design-system.md`.

## Selection policy

Month arrows select the first day of the destination month, except that entering the month containing today selects today. Mac's existing Today control selects today and displays its month. iOS receives no new Today control. Opening/Back retains the visit. Data refresh does not change selection or assign new view identities/scroll positions. Midnight updates the today marker, not the reader's selected date. A timezone change preserves civil year/month/day and recalculates day boundaries/counts; stored createdAt is untouched.

## Exact focused results

All completed commands, selectors, observed exits and result-bundle paths are in [command-results.json](evidence/batch-5/command-results.json). Summaries and logs are retained beside it.

| Run | Normal exit | Actual result |
|---|---:|---|
| `before-mac` | 65 | 1 method failed, 10 freshness assertions. |
| `before-ios` | 65 | 1 method failed; observer/window setup defect, superseded. |
| `before-ios2` | 65 | 1 method failed, 5 stale-count assertions; rows updated. |
| `query-mac`, `query-ios` | 0 each | 1/1 repaired freshness method passed per platform. |
| `focused-mac` | 0 | 5/5 calendar methods passed; DST method has two argument cases. A separately named MacNavigation selector matched zero methods and is not counted as a pass. Navigation assertions also run inside the passing shared month/Today test. |
| `focused-ios` | 0 | 16/16 targeted calendar/date methods plus 1/1 existing native Calendar → note → Back method passed (17 total). |
| `visible-windows-mac` | 0 | 1/1 freshness method repeated after sizing the second native window so Calendar stays visible. Both windows asserted visible; native NSButton actions in the second window invoke production create/delete/restore stores. |
| `navigation-mac` | 65 | Runner initialization failed on local authentication. Zero application test methods executed; xcresult's one reported failure is the runner. |
| `navigation-mac-approved` | **0** | **1/1 native Mac navigation method passed**, normal completion, 28.854 seconds. `test-without-building` reused existing products after local authentication. |

The hosted freshness journey verifies local and fake-remote create/delete/restore, matching activity counts and row IDs without reopening Calendar, and stable selection. Mac uses the shared main model context used by production windows and a separate native mutation window. This is an integration harness using synthetic mutation controls, not a claim that the complete production editor/Recently Deleted UI flow was exercised again.

Additional checks cover empty drafts, title-only visibility, 0/1/3/11 notes, exclusion of another month, updatedAt not changing membership, a note becoming empty, injected midnight and timezone/clock notifications, March's 23-hour and November's 25-hour Chicago days, inclusive-start/exclusive-end timestamps, leap day and December→January stepping. The iOS native journey confirms the editor returns to the previously selected day. The final Mac native journey confirms November → December 1 → January 1, Today → November 15 with eleven notes, then November 14 → its note → Back with November 14 still selected and its row/count present. No test changes the system clock/timezone. No full suites were run.

## Preservation and remaining limits

[Source comparison](evidence/batch-5/source-verification.json) uses the starting dirty Batch 4 tree, not HEAD: six existing source/config files changed, five files added, 258 baseline files unchanged. Prior save, sync acknowledgement, folder persistence, editor ownership/Undo and M1/M2/M3 files remain unchanged. Batch 4's header/sidebar files and calendar geometry are preserved; its layout evidence is reused. No screenshot matrix was repeated.

The first Mac native selection attempt required local authentication for “Enable UI Automation.” [testmanagerd diagnostics](evidence/batch-5/authentication.log) preserve the reason. After the user confirmed local approval, one retry executed and passed; no repeated runners or security-setting changes were used. The explicit native Command-N precondition was needed to establish a window, so normal startup/restoration remains a separate unresolved gate. This does not invalidate the subsequent calendar interactions, and does not claim the startup symptom is fixed.

Hosted preferences prove rendered data inputs and native view updates; they do not substitute for exhaustive accessibility or scroll-offset testing. Date notifications were delivered deterministically; physical sleep/wake, travel and real iCloud delivery remain unverified. Startup/restoration, lifecycle warnings (including existing state-update warnings), iOS touch targets, recovery storage and distribution gates stay separate. Synthetic fake-device teardown warnings remain visible in logs and are not attributed to product corruption.

AT-005 is **resolved within the focused local freshness/date/navigation coverage above**. Both platforms remain NOT READY; later batches remain unstarted. No commits, pushes, deployments, schema changes, real cloud operations or later-batch work.
