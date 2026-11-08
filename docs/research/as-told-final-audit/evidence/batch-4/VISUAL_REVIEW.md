# Batch 4 visual review — 2026-11-05

## Inspected after captures from `as-told-batch4-resume.xcresult`

The `testFolderAndCalendarWindowEvidence` method passed. Its logged outer window frames are exactly 640×452 and 1180×788. PNGs are at 2× display scale. All eight named folder/calendar images under `screenshots/after-*` were opened and inspected, not merely attached.

- Light and dark, 640×452 folder: “Learning” and “New Note” are complete and readable. Actions sit below the title. Notes stay within the workspace. The sidebar's partly visible scrolling row ends at the divider above Search; no text shows behind Search, Calendar or Settings.
- Light and dark, 640×452 calendar: “November 2026,” its subtitle, arrows and Today are readable. All five week rows are separated. The separator appears below the final week rather than crossing days 29/30. Day notes are below the fold and require scrolling; the screenshot alone does not establish their reachability.
- Light and dark, 1180×788: ordinary folder and calendar headers use the horizontal arrangement; titles and actions remain readable. Calendar grid and selected-day section are distinct. The sidebar's three ordinary standalone notes are visible above pinned controls.

## Inspected intermediate captures from `as-told-batch4-native2.xcresult`

- `native2-light-sidebar-last-row-640.png`: the final synthetic note, “Layout note 01,” including its preview, fits above the pinned divider. The long workspace folder name wraps at the normal size and is fully readable; New Note remains identifiable.
- `native2-dark-long-folder-640.png`: the same long heading is fully readable in dark mode; a partly visible sidebar note is clipped at the boundary and does not draw into pinned controls.

These observations do not erase the intermediate run's failed assertions. Its calendar test used an identifier replaced by SwiftUI; its sidebar helper compared against the Outline content frame rather than its enclosing ScrollView viewport. Later successful native interaction evidence is required to close those checks.

Original defect images remain in `../screenshots/mac-{light,dark}-{folder,calendar}-{640,1180}.png`. They are historical before images from November 4; the resumed after captures are from November 5, so day labels/counts can differ. No new original-binary capture has been claimed.

## Completed six-method run: `as-told-batch4-final.xcresult`

Six methods passed, normal exit 0. Inspected the following additional image groups directly:

- `final-{light,dark}-{2026-02,2027-05}-grid-{640,1180}.png`: 4- and 6-week grids preserve row spacing; the day section follows the complete grid. At minimum height the sixth week reaches the bottom edge initially and is reached by scrolling; it is not painted over the day section. At typical height the complete grid remains above the separate notes viewport.
- `final-{light,dark}-2026-09-grid-{640,1180}.png`: September's full month/year and all actions remain readable at minimum width.
- `final-{light,dark}-sidebar-last-row-{640,1180}.png`: final row and preview fully above the pinned divider, with clear Search/Calendar/Settings controls. Native tests subsequently click the final row and assert the editor body.
- `final-{light,dark}-long-folder-1180.png`: the complete long heading uses the available width and moves New Note below it without shrinking text.
- `final-{light,dark}-2027-05-last-note-{640,1180}.png`: the final calendar note and its preview are fully visible after scrolling. At compact height the page scrolls; at typical height the month stays visible while the day-note viewport scrolls. Partly visible rows at a viewport edge are clipped normally. Native tests open the final note and return with the selected day preserved.

All frames logged by this successful run are the requested 640×452 or 1180×788. The empty-day follow-up additionally requires the message to be fully visible before capture, rather than relying only on its existence in the AX tree.

## Strengthened empty-day follow-up

`as-told-batch4-empty-visible.xcresult`: four selected calendar methods, four passes, normal exit 0. Opened `empty-visible-{light,dark}-{2026-02,2026-11,2026-09,2027-05}-empty-day-640.png`: all eight compact images show the complete empty-day message below a distinct separator after the final week. At five/six weeks the header has scrolled partly or entirely above the viewport; this is the intended single-page scroll, not heading compression or overlap. Opened typical-size `empty-visible-light-2026-02-empty-day-1180.png` and `empty-visible-dark-2027-05-empty-day-1180.png`: full grids and empty-day regions remain separate and readable. Also inspected `final-{light,dark}-2026-11-last-note-640.png`, confirming the final note and preview fit fully in the compact viewport.

Native assertions and actual final-note opening/Back pass in both sizes and appearances for all four calendar fixtures. These observations close the three scoped layout defects; they do not certify calendar freshness, arbitrary locales, keyboard-only navigation or normal window restoration.
