# Phase B6 — macOS Design Refinement

**Date:** 2026-11-24 · **Branch:** `feat/astold-unified-mac-ios` (HEAD `e0de210`, nothing committed or
staged) · **Builds on:** B1 tokens, B2 components, B3–B5 iPhone screens

B6 brings the native Mac app into line with the B1–B5 design system: accent policy, type roles, ink
levels, selected states and focus. It keeps the Mac's own desktop idiom:
- two panels and the fixed 270-pt sidebar;
- 30-pt controls (not iPhone's 44);
- native lists, menus, alerts and switches.

**Untouched:**
- App Lock, the voice state machine, sync, persistence and migrations;
- the structured-text model and body rendering (`MacStructuredTextStyler`);
- navigation (Back, Open in New Window, folder destinations);
- keyboard shortcuts;
- calendar queries and the AT-015 scrolling layout;
- Mac Release voice availability.

Earlier Phase A and B1–B5 work in the tree is preserved as found.

---

## 0. How the Mac was captured, and the XCUITest incident

**First attempt: an XCUITest capture driver.** One test method ran (Settings, Light) before I stopped.
- macOS automation **was** authorized; the Light pass captured.
- XCUITest's interruption handler then queried the accessibility trees of **other open apps** (Google
  Chrome and Willow), whose windows overlapped the test window.
- **Chrome crashed during that query.** Its crash report
  (`~/Library/Logs/DiagnosticReports/Google Chrome-2026-11-24-161338.ips`) faults inside
  `XCTAutomationSupport -[XCTElementQueryProcessor fetchMatchesForQuery:…]`. Chrome relaunched by itself.
- Xcode also attached a **full-screen recording** and UI snapshots to the result bundle. Those can show
  other apps, so the bundle was deleted unopened. None of it is in this repo.
- So I ran **no further XCUITest** in B6, and I removed the driver I had written.
- Excerpt of the one run: `evidence/b6/xcuitest-probe-excerpt.log`.

**Replacement: a non-invasive path, used for every shot in this report.**
- Each state is a separate launch of a scratch Debug build through LaunchServices
  (`open -n … -inMemoryStore -seedLibrary …`).
- It is driven only by DEBUG launch flags:
  - existing: `-openFolder`, `-openNote`, `-openPlace`, `-openSearch`, `-editorCaret`, `-pinnedNow`,
    `-appTheme`, `-macVoice*`;
  - new: `-windowSize`, `-seedLongTitle`.
- Each shot is `screencapture -l <windowID>`, which captures **only that process's window**. Nothing
  queries or captures another app.
- Scripts: `evidence/b6/tools/`.

**Data and environment:**
- **Synthetic data only.** Every launch uses an in-memory store.
- The Debug app's defaults domain held a real display name, so every launch overrides it with
  `-profileName Avery` (argument domain, read-only; the stored value is not written).
- The owner's As Told was **not running** at any point (`pgrep` checked before each shot).

**Limits of this path (no clicks):**
- hover, pressed and keyboard-focus states are verified in source, not captured;
- dialogs (New Folder, Delete Folder) are not captured;
- multi-window states are not captured.

---

## 1. Baseline findings

**Baseline:** 58 shots of the unchanged UI.
- Light and Dark, at 1180 × 788 and 640 × 452.
- States: empty library, folder, empty folder, editor (short and long title), toolbar selected states,
  Calendar, the AT-015 fixture, Search (results and empty), Settings, and voice (Quick Voice recording
  and paused, in-note, failure).
- **Recapture:** the first baseline came out as inactive windows (macOS kept the background launch
  from taking focus) and the after set as active ones. So I recaptured the baseline, and later 9 after
  shots, until **all 116 are active windows**. The inactive first pass was discarded.

| # | Finding | Where (`before/…`) | Kind |
|---|---|---|---|
| M1 | Folder rows had **sage** filled folder glyphs and note rows **slate** doc glyphs | `*-folder-1180` | Accent policy: rows |
| M2 | Page headers (Folder, Calendar) carried a **tinted tile** repeating the sidebar glyph | `*-folder-*`, `*-calendar-*` | Accent policy: decorative tile |
| M3 | Calendar / Settings at the sidebar foot sat in **tinted tiles**, **filled** in the accent when selected | every shot | Accent policy: tile/background |
| M4 | Sidebar "+" controls sat on **tinted plates** (slate, violet) at rest | every shot | Accent policy: background |
| M5 | "New Folder" / "New Note" start rows drew their **text in slate**; the back link `‹ Learning` was slate text on a slate capsule | source; `*-toolbar-*` | Accent on text |
| M6 | Empty folder's New Note was a **filled slate pill**; start cards had tinted tiles and a tinted hover border | `*-empty-folder-1180`, `*-empty-library-*` | Accent policy |
| M7 | **Selected toolbar plate nearly invisible:** `selection` on the page = **1.17:1** Light, **1.46:1** Dark | `*-toolbar-bullet-*` | Same failure B5 fixed on iPhone |
| M8 | **iCloud Sync switch sat straight after its label**, not trailing like Lock | `*-settings-*` | Misalignment (Mac twin of B4 S2) |
| M9 | Legacy `textTertiary` (2.52:1) on readable text: editor date, list dates, folder labels, day count, search glyph, Settings chevron, toolbar chevron/shortcuts, table caption, open-elsewhere glyph | source | Contrast |
| M10 | **Search used its own column** (736 pt, 16-pt inset) and a 13-pt "2 Results" line, so its left edge jumped versus Folder/Calendar/Settings | `*-search-*` | Hierarchy, consistency |
| M11 | Settings had 12 pt of extra space under each section label, on top of the 32-pt section gap | `*-settings-*` | Rhythm |
| M12 | Custom controls (`.plain` / bespoke styles) drew **no keyboard focus indicator**; disabled states used tertiary ink | source | Focus, states |
| M13 | Folder/day rows gave **no press feedback** | source | States |

**Checked and found right, so kept:**

| Area | Result |
|---|---|
| **Mac title** | **Already wraps** (`TextField(axis: .vertical)`) at both sizes; no iPhone-style truncation (`*-editor-long-title-*`). But it lacked the iPhone's title rules (§3) |
| AT-013 / AT-014 / AT-015 compact layouts | Intact |
| Voice capsule | Fine on Mac; the B4 "Paused" label shows |
| Weekday initials | Already `textSecondary` (B5) |
| Two-panel layout and sidebar width | Unchanged |

**Native behaviour noted, not changed:** in an **active** window the selected sidebar row is the
**system accent (blue)**. That is AppKit's source-list highlight, not ours, and `.tint` does not reach
it. Replacing it means custom selection drawing in the native `List`, which would lose native
behaviour. **It is an owner decision for B7** (see §8).

## 2. Changed screens and components

| File | Change | Finding |
|---|---|---|
| `Mac/MacTheme.swift` | `MacTint` keeps only the four **function** accents (`calendar`, `compose`, `voice`, `settings`); `folder` and `note` removed. New `MacRowGlyph.ink` (`textSecondary`) for rows. New **`MacPlateButtonStyle`**: glyph in its function accent or neutral, neutral `selection` plate on hover, stronger on press, 2-pt `accent` focus ring, `controlDisabled` when disabled, hover animation through `dsAnimation` (off under Reduce Motion). `MacAddButton` uses it, with no resting plate. `MacBackLink` is neutral (`textSecondary` ink on the same style). `MacTintedButtonStyle` deleted. `MacActionCard`: function glyph only (no tile), neutral border and hover, focus ring, press = slight scale (dim under Reduce Motion) | M3 M4 M5 M6 M12 |
| `Mac/MacSidebarView.swift` | Folder rows `folder` and note rows `doc.text` in `MacRowGlyph` (outline glyphs, neutral). Start rows: slate glyph, **neutral text**, plate style. Pinned Calendar/Settings: **glyph only** in its function accent, neutral `selection` plate + semibold when selected, focus ring, `MacRowPressStyle`. Search field: `textSecondary` glyph/clear, `.body`, `DSRadius.control`, **2-pt `accent` focus ring** while focused. Pinned-area divider is a true `separator` hairline. Excerpt `Font.ds.preview` (11, unchanged size) | M1 M3 M5 M9 M12 |
| `Mac/MacLibraryComponents.swift` | `MacPageHeader` loses its tile and the `symbol`/`tint` parameters; title `Font.ds.pageTitle` (26 bold, identical), subtitle `.body` (13, identical). The AT-013 `ViewThatFits` fallback is unchanged. New **`MacRowPressStyle`** (press deepens the row plate; text never dims). `MacNoteListRow`: date and folder label → `textSecondary`. `MacQuietButtonStyle`: `controlDisabled`, `DSRadius.control`, focus ring, hover only when enabled | M2 M9 M12 M13 |
| `Mac/MacFolderView.swift` | Rows use `MacRowPressStyle`. Empty state: neutral glyph (no tile), `groupTitle` heading, wrapping body, New Note is **`DSPrimaryButtonStyle`** (graphite; identifier `mac-folder-empty-new-note`) | M6 M13 |
| `Mac/MacWorkspaceView.swift` | Start cards: compose glyph for New Note; heading trait on the tagline. Calendar header without tile; day heading `Font.ds.groupTitle` (15 semibold, identical); day count `textSecondary`; day rows `MacRowPressStyle`; divider `separator`. **Search:** `MacPageHeader("Search", "N Results")` in the shared `MacPage` column (same left edge as Folder/Calendar/Settings; `mac-search-count` kept on the subtitle); the list keeps its native selection (arrow keys + Return) and is inset to share that edge | M2 M9 M10 M13 |
| `Mac/MacWritingToolbar.swift` | **Selected = B5 treatment:** `accent` plate, `onAccent` semibold glyph. `Aa` adds `.isSelected` for Heading/Subheading. Its chevron is hierarchical `.secondary`, so it reads on either plate. The recording mic takes `onAccent` on the plate. `controlDisabled` for disabled. Focus ring. Chooser shortcuts `textSecondary`/`preview` | M7 M9 M12 |
| `Mac/MacNoteEditorView.swift` | Title role `Font.ds.pageTitle` (26 bold, identical). **Title rules** (§3). Date `textSecondary`. Open-elsewhere glyph `textSecondary`, hidden from VoiceOver | M9, §3 |
| `Mac/MacBodyTextView.swift` | `MacBodyEditorActions.focusBodyText()`: makes the body first responder, keeping its own selection. **No change to styling, structure or save paths** | §3 |
| `Mac/MacSettingsView.swift` | Profile name `pageTitle`; `.body` rows; shared **`SettingsChevron`** (Privacy gets the external-link glyph, as on iPhone); link rows `MacRowPressStyle`; label → rows `sectionLabelBottom` (8); rows 32 min + 4/4. About sheet heading trait | M9 M11 |
| `Core/Sync/ICloudSyncSettings.swift` | **Presentation only, macOS branch:** the Toggle's label fills the row, so the switch sits trailing, in line with Lock. The binding and sync logic are unchanged | M8 |
| `Mac/MacNoteShare.swift`, `Mac/MacTableReaderView.swift` | Disabled share glyph → `controlDisabled`; table caption → `textSecondary` | M9 |
| `Core/Persistence/TitleNormalization.swift`, `Features/Editor/NotePageView.swift` | `NoteTitleRules` **moved** unchanged from the iPhone file into shared Core, plus the Mac-only `applyEdit(from:to:)` | §3 |
| `Mac/MacDebugSeed.swift`, `Mac/MacRootView.swift`, `Mac/AsToldMacApp.swift` | **DEBUG-only screenshot hooks:** `-windowSize WxH` (sizes and fronts the first window; if the zero-window start left no window, performs File ▸ New Note, which only opens the main window). `-seedLongTitle` (in-memory store only) | — |
| `RULES.md` §4, `docs/03-design-system.md` §2 accents | B6 Mac rules recorded | — |
| `Tests/AsToldMacTests/MacB6StandardsTests.swift` | **New**, 9 tests (§6) | — |

**Preserved, verified in the captures:**
- the fixed 270-pt sidebar and two panels;
- folder contents opening in the workspace;
- `‹ Learning` back navigation (same label and identifier `mac-back`, ⌘[);
- context-menu Open in New Window (code unchanged);
- every keyboard shortcut.

## 3. Mac editor title

**Shape:** it wraps natively at 26 bold within the reading column, at both window sizes and in both
appearances (`after/*-editor-long-title-{1180,640}`). **No rebuild was needed.** The iPhone B5 contract
is now applied on Mac through `NoteTitleRules.applyEdit`.

**How the rule works:**
- The Mac field reports whole values.
- The rule compares each value with the one before.
- It judges **only the inserted text**.

| Behaviour | Mac contract | Verified by |
|---|---|---|
| Return on its own (end or middle) | Inserts nothing; caret moves to the body (`focusBodyText`). The body keeps its own selection. Also `.onSubmit` | `returnAtTheEnd…`, `returnInTheMiddle…` |
| Pasted or dictated line breaks (`\n`, `\r\n`, U+2028/9) | Each becomes one space | `aPastedLineBreakBecomesOneSpace`, `replacingASelectionWithABreakIsNotAReturn` |
| A stored title that already holds a break | Shown as it is; typing elsewhere does not rewrite it; opening does not rewrite it (the load is a value change with no inserted break) | `aStoredLineBreakIsNotRewrittenByTypingElsewhere` |
| Ordinary typing, trailing space | Untouched (the 2026-08-20 trailing-space rule holds) | `ordinaryTypingIsUntouched` |
| Storage | Still `storedTitle` on save; plain text; autosave timing unchanged | unchanged code path |

**Caveat:**
- When a paste is normalized, SwiftUI receives a reassigned value. The caret may land at the end of
  the title, not just after the paste. Typing and Return are not affected.
- The Return-to-body **interaction** was not exercised by UI automation in B6 (§0); only the rule is
  unit-tested.
- Both are B7 checks.

## 4. Typography and color-token migrations

**Type roles.** Where a role equals the old literal on Mac, the migration is pixel-identical:

| Old literal | Role | Sites |
|---|---|---|
| 26 bold | `Font.ds.pageTitle` | page header, editor title, Settings name |
| 15 semibold | `Font.ds.groupTitle` | calendar day heading, empty-folder heading |
| 13 | `.body` | subtitles, Search empty line, Settings rows, Back link, Quiet button |
| 11 | `Font.ds.preview` | sidebar excerpt, folder label, shortcuts |

**Fixed sizes kept on purpose:** 12, 14, 20, 22. They have no exact Mac role (B1 §4): list dates,
row titles, card titles, the About and tagline headings. Changing them would resize text, which is
outside a refinement pass. They are listed for B7.

**Ink:**

| From | To | Contrast |
|---|---|---|
| `textTertiary` (2.52:1) on readable text | `textSecondary` | 5.33:1 Light / 8.33:1 Dark on canvas |
| `textTertiary` on disabled controls | `controlDisabled` | — |

**Accents:**
- `MacTint` is now function-glyph-only.
- `MacRowGlyph` is neutral.
- No accent remains on text, a row, a plate, a tile or a card border. The remaining accent glyphs are:
  - the folder "+" (slate);
  - the Notes mic (violet) and compose (slate);
  - the toolbar mic (violet);
  - Calendar (sage) and Settings (terracotta) at the sidebar foot;
  - the start cards' glyphs.

**Selected toolbar plate** (asset values): **17.93:1** Light / **19.26:1** Dark against the page, up
from 1.17 / 1.46.

**No new color tokens.**

## 5. Before and after

Evidence lives in `evidence/b6/screens/{before,after,compare}/`:
- 58 + 58 + 58 PNGs, palette-quantized, 13 MB;
- named `<appearance>-<state>-<width>.png`;
- `compare/` is before | after.

| State | Before | After | Pair |
|---|---|---|---|
| Sidebar + Folder | Sage folder glyphs, slate note glyphs, tinted "+" plates, tinted Calendar/Settings tiles, tile in header | Neutral outline glyphs; "+" glyph-only (plate on hover); Calendar/Settings glyph only; header is the title | `compare/light-folder-1180.png`, `dark-folder-640.png` |
| Editor, selected bullet / heading | Plate ~1.2:1 | Graphite plate, light semibold glyph | `compare/light-toolbar-bullet-1180.png`, `dark-toolbar-heading-1180.png` |
| Editor, long title | Wrapped | Wrapped (identical); rules added (§3) | `compare/light-editor-long-title-640.png` |
| Back link | Slate text on slate capsule | Neutral secondary ink, plate on hover | `compare/light-toolbar-bullet-1180.png` |
| Calendar | Tile + month; tertiary day count | Month title alone; readable count; same grid | `compare/light-calendar-1180.png`, `-640.png` |
| Search | Own 736-pt column, small "2 Results" | "Search" page title, shared column and left edge | `compare/dark-search-640.png`, `light-search-1180.png` |
| Search, no results | Small header | Same page title; message on the page edge | `compare/light-search-empty-1180.png` |
| Settings | iCloud switch beside its label; extra label gap | Switch trailing, in line with Lock; 8-pt label gap; Privacy external glyph | `compare/light-settings-1180.png` |
| Empty library | Tinted tiles on cards | Function glyphs on neutral cards | `compare/light-empty-library-1180.png` |
| Empty folder | Tile, slate pill | Neutral glyph, graphite primary button | `compare/dark-empty-folder-1180.png` |
| Voice (quick, paused, in-note, failure) | — | Capsule unchanged; recording mic in the toolbar on the graphite plate | `compare/*-voice-*` |

**Not captured** (§0: no UI automation):
- hover, pressed and focus states;
- the New Folder and Delete Folder alerts;
- the second-window and open-elsewhere states;
- the style chooser popover.

All are covered in source and listed for B7.

## 6. Focus, keyboard behaviour, accessibility

**Focus.** System controls keep the native focus ring: switches, the Theme picker, alert buttons and
the native lists. Custom controls draw a **2-pt `accent` ring** (`DSInteraction.focusRingWidth`) when
`isFocused`:
- `MacPlateButtonStyle` ("+", Back, start rows);
- `MacToolbarButtonStyle`;
- `MacQuietButtonStyle` (calendar arrows, Today, New Note);
- `MacActionCard`;
- pinned rows;
- the sidebar search plate.

These buttons only take focus when the person turns on **Keyboard navigation** in System Settings,
the macOS default.

**Unchanged:**
- shortcuts: ⌘N, ⇧⌘N, ⇧⌘R, ⌥⌘R, ⇧⌘F, ⇧⌘L, ⌘,, ⌘[;
- Format ⇧⌘ styles;
- Escape ends search;
- Return opens a search result;
- arrow keys in the sidebar and Search lists;
- Delete in the sidebar.

**New:** Return in the title moves to the body.

**VoiceOver (source level):**
- Labels and identifiers are unchanged.
- Decorative glyphs are hidden (start-row glyph, search glyph, pinned glyph, open-elsewhere glyph).
- `Aa` now reports `.isSelected`.
- Header traits are added: the empty-library tagline and the About heading.
- The page header keeps `.isHeader`. Pinned rows keep `.isSelected`.

**Other checks:**
- **Reduce Motion:** new hover animations use `dsAnimation`. Card presses dim instead of scaling.
- **Increase Contrast:** every new ink is a role with IC variants (`textSecondary`, `controlDisabled`,
  `separator`).
- **Text scaling:** the Mac has no Dynamic Type. Roles follow the system's Mac sizes.
- **44 pt:** iPhone's 44-pt sizing was **not** applied. Mac controls stay 24–32 pt per the Mac token.

## 7. Tests and builds

| Run | Result | Log (`evidence/b6/`) |
|---|---|---|
| Mac Debug build (`AsToldMac`), baseline and after, scratch DerivedData | **Succeeded**, no errors | `build-before-app.log`, `build-after-app.log` |
| Mac Debug build into default DerivedData (final tree) | **Succeeded**. The owner's app was not running, so there was nothing to relaunch | — |
| Mac unit, 6 suites: `MacB6StandardsTests` (new, 9 incl. rendered Light/Dark plate contrast), `MacDesignStateTests`, `MacNavigationTests`, `MacEditorParityTests`, `MacStructuredEditorTests`, `MacNotePersistenceTests` | **47 / 47 passed** | `mac-unit-focused.log` |
| iOS Debug build (shared `NoteTitleRules` move) | **Succeeded** | `ios-build.log` |
| iOS unit, 4 suites: `CalendarEditorAccessibilityTests`, `LibraryEditorStandardsTests`, `TitleNormalizationTests`, `DesignSystemTokenTests` | **34 / 34 passed** | `ios-unit-focused.log` |
| Mac UI tests (`AsToldMacUI`) | **Not run** after the Chrome crash (§0) | `xcuitest-probe-excerpt.log` |
| Screenshot capture | 58 before + 58 after, all active-window, 0 failures | `tools/` |

Full suites were not run.

**AT-015 compact check.** Fixture: `-seedCompactLayout`, November 2026, 640 × 452, both appearances
(`compare/*-at015-calendar-640.png`, `*-calendar-640.png`):
- the header is the same height without its tile;
- all five weeks end above the day divider;
- nothing overlaps;
- weekday initials and days are readable.

**Limits:** B6 did not change the calendar layout code: `MacCalendarLayout`'s measurement, the
compact whole-page scroll and `MonthGrid`. The scroll-to-last-note and click-through checks need the
Batch 4 UI tests, which were not rerun (§0).

## 8. Remaining risks and B7 acceptance checks

**Decisions for the owner:**
1. **Sidebar selection colour.** It is the system accent (blue) in an active window. Graphite would
   need custom selection drawing in the native source list. Keep native, or go monochrome?
2. **XCUITest on this Mac.** It can crash other running apps through its interruption handler. Before
   B7's Mac UI regression run, close Chrome and other heavy apps (or use a separate macOS user). Then
   rerun `MacNewNoteControlUITests`, `MacCompactLayoutUITests` and `MacFolderPersistenceUITests`.

**B7 acceptance checks (Mac):**
- **UI regressions:** the three suites above, after (2):
  - Back to Learning / Calendar;
  - search result open;
  - New Folder alert;
  - compact calendar scroll-to-last-note;
  - sidebar boundary;
  - title-then-body edit.
- **Title:** Return in the title focuses the body with no newline, in the real app. Paste caret
  position (§3 caveat).
- **Focus:** with Keyboard navigation on, Tab through the sidebar "+" controls, Back, toolbar, calendar
  arrows and pinned rows. Every focus ring must be visible in Light and Dark.
- **Not yet captured:** hover and pressed plates; New Folder and Delete Folder alerts; style chooser;
  Open in New Window and the open-elsewhere view.
- **VoiceOver on Mac:** pinned rows' selected state, `Aa` selected, the Search page heading, decorative
  glyphs silent.
- **Fixed sizes 12/14/20/22:** keep as documented exceptions or map them.
- **`MacStructuredTextStyler.secondaryColor`** is still `textTertiary`. It drives secondary ink inside
  the body. It was left alone as body rendering; review it with B7's list-marker work (the AX5
  numbered-list/checklist overlap from B5).
- **Cross-platform comparison:**
  - B5 iPhone and B6 Mac selected toolbar plates read the same;
  - section labels match;
  - the start of the iPhone title equals the Mac title role order (title > H1 > body).

B6 stops here. B7 has not been started; nothing has been committed, pushed, deployed or published.
