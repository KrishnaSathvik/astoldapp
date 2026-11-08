# Batch 4 — Mac compact layout

2026-11-05. **Batch 4 verified. AT-013, AT-014 and AT-015 are resolved in focused Mac coverage.** Six prepared methods passed normally; four calendar methods passed again after strengthening empty-day visibility. Rendered screenshots were inspected separately from assertions. Both platforms remain NOT READY for release.

## Changes and decisions

- **AT-013 — `Mac/MacLibraryComponents.swift`:** `MacPageHeader` uses `ViewThatFits`. The ordinary horizontal header retains its icon; when its natural width does not fit, the normal-size title/subtitle occupy the full width and actions move below them. The compact version omits the decorative icon. Long names may wrap without a two-line truncation limit; actions keep their intrinsic size. Folder and month headings share this behavior.
- **AT-014 — `Mac/MacSidebarView.swift`:** replace the list's bottom safe-area overlay with a vertical stack containing a clipped native List and a separate pinned-controls region. The pinned region has an opaque canvas background and top separator. List selection, context menus, folder Retry, Search, Calendar and Settings actions remain intact. Root navigation and the fixed 270-point sidebar are unchanged.
- **AT-015 — `Mac/MacWorkspaceView.swift`:** measure the adapted header before assigning calendar space. Reserve 44 points per calendar week plus 32 for weekday labels/spacing. If the month plus a 160-point day region cannot fit, scroll the entire month/day page. Otherwise retain the month above an independently scrolling day-note list, giving the month at least its required height. This is a compact-height exception to the old equal-halves implementation, not a third panel or a new calendar feature. Day headings wrap at their normal size; counts retain intrinsic width. Stable calendar-note identifiers support native tests.
- **`Mac/MacDebugSeed.swift`:** DEBUG fixture, additionally requiring `-inMemoryStore`, supplies five folders, a long folder label, one folder member on the previous day and eleven standalone notes on the pinned day. It does not write a production library or contact cloud services.
- **`Tests/AsToldMacUITests/MacNewNoteControlUITests.swift`:** append six focused test methods for ordinary folder/month screenshots, long-folder/sidebar interaction, February 2026 (4 weeks), November 2026 (5), May 2027 (6), and September 2026 (longer month name). Each uses both appearances and 640×452 / 1180×788 windows. Calendar checks cover date geometry, an empty selected day, eleven selected-day notes, last-note reachability, native opening and Back/selection. Sidebar checks cover last-row selection and pinned controls.

The shared MonthGrid, MonthMath, calendar queries, note membership, month/day navigation, persistence and editor code were not changed. The compact scrolling choice follows the owner's Batch 4 authorization; no new product confirmation is required. `docs/11-unified-mac-ios.md` records it.

## Verification results

Only the six prepared `MacCompactLayoutUITests` methods were selected. Existing products were reused when current; harness corrections required rebuilding. No full unit/UI suites or unrelated journeys were rerun.

| Run / log | Normal exit | Executed result |
|---|---:|---|
| `before.log` | 65 | Harness actor-isolation compile error; zero methods. |
| `before2.log`, `before-auth.log` | 65 each | Authentication prevented runner initialization; zero methods. |
| `build.log` | 65 | Unsupported harness `lastMatch`; zero methods. |
| `build2.log` | 0 | Build for testing succeeded; zero methods. |
| `resume.log` | 65 | Six selected: one passed, five failed the zero-window startup precondition. Eight ordinary folder/calendar captures obtained. |
| `native2.log` | 65 | Two selected, two failed: SwiftUI replaced a child scroll identifier; sidebar helper measured Outline content instead of its visible ScrollView. |
| `native3.log` | none | Interrupted before normal completion. Calendar reported a geometry assertion failure; sidebar unfinished. Not a pass. |
| `final.log` | **0** | **Six selected, six passed, zero failed.** 64 named screenshots. |
| `empty-visible.log` | **0** | **Four calendar methods repeated, four passed, zero failed.** 48 named screenshots with visible empty-day messages. |

The last two rows are six distinct tests plus four repeats, not ten distinct tests. Exact temporary result-bundle paths and observed exits are in [command-results.json](evidence/batch-4/command-results.json); persisted [six-method summary](evidence/batch-4/final-summary.json) and [four-method summary](evidence/batch-4/empty-visible-summary.json) remain available if temporary bundles expire.

Harness corrections preserve semantic checks: establish the main window once through native Command-N only after recording/asserting the zero-window condition; locate the actual enclosing ScrollView; require the final sidebar row entirely inside its visible viewport. Calendar rows have 12-point horizontal hover padding outside the reading column, so the helper measures their content width while still requiring the entire row height inside the viewport. It then clicks the real control and checks the editor body. Calendar frame reads are cached without removing geometry assertions. Empty-day checks now reveal the message, require it hittable and capture it visibly, rather than merely finding it in the accessibility tree.

**Limitation:** the zero-window startup symptom is not diagnosed or fixed by this layout verification. The explicit Command-N precondition does not prove normal launch/restoration. Runtime state-update warnings remain visible and belong to AT-010 investigation; passing layout tests do not waive them.

## Visual and interaction evidence

[Visual inspection record](evidence/batch-4/VISUAL_REVIEW.md) and [screenshot index](evidence/batch-4/SCREENSHOT_INDEX.md) distinguish opened images from merely captured attachments. [Window-frame records](evidence/batch-4/final-window-frames.json) show all 64 successful-run captures at actual 640×452 or 1180×788 points (PNGs use 2× display scale).

- **AT-013 resolved:** ordinary Learning and November headings, the long folder title, and February/September/May headings remain readable in both appearances and sizes. Compact actions move below the title at normal text size. The long folder heading wraps without losing words.
- **AT-014 resolved:** inspected final-row images show the full row/preview above the opaque pinned boundary. Native interaction opens the final row and exercises Search, Calendar and Settings at both sizes/appearances. Partially visible other rows clip normally at the viewport boundary; they do not draw behind pinned controls.
- **AT-015 resolved:** four-, five- and six-week grids retain spacing and end before the day section. At compact height the complete page scrolls, so the header can leave the viewport while revealing the last date/day message or final note. At typical height the month remains above a separate scrolling note region. Empty messages and eleven-note days are usable; the final note opens and Back preserves day 15 and its eleven-note membership. Native checks cover every date's geometry and actual selection of the final date, day 15, month arrows and Today; this is not exhaustive clicking of every date or keyboard-only coverage.

Original November 4 before images remain unchanged: [folder light](evidence/screenshots/mac-light-folder-640.png), [folder dark](evidence/screenshots/mac-dark-folder-640.png), [calendar light](evidence/screenshots/mac-light-calendar-640.png), [calendar dark](evidence/screenshots/mac-dark-calendar-640.png). Typical counterparts are in the same directory. No fresh original-binary capture is claimed.

**Chronology correction:** the November 4 statement that no UI methods/screenshots had executed was correct at that time. The later compact-view observations are supported by November 5 `resume` (eight ordinary captures) and `native2` (intermediate long-folder/sidebar captures), not by the blocked November 4 runs. The completed `final` and `empty-visible` runs now supply the acceptance evidence. An undated claim of captured views alongside “no screenshots” has been replaced by this explicit chronology.

## Preservation and remaining scope

[source-verification.json](evidence/batch-4/source-verification.json), starting copies and incremental patches compare against the starting local Batch 3 tree, not HEAD: exactly the five Swift files listed above changed. No additional production layout defect required a code change during resumed verification; corrections were in the focused harness. M1/M2/M3, Batch 1 save behavior and Batch 2/3 persistence/editor repairs are preserved. `git diff --check` passes.

Calendar freshness/date-boundary work (AT-005 / Batch 5) is **not started**. iOS touch targets, accessibility, lifecycle warnings, restart recovery, normal window restoration, real iCloud and distribution/device gates remain separate. Both platforms remain NOT READY. No commits, pushes, deployments, cloud changes, iOS edits or unrelated screen captures.
