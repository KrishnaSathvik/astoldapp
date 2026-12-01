# Phase B5 — Calendar and Editor Accessibility

**Date:** 2026-11-24 · **Branch:** `feat/astold-unified-mac-ios` (HEAD `e0de210`, nothing committed or
staged) · **Builds on:** B1 tokens, B2 components, B3 library and editor, B4 voice/settings/sheets

B5 fixes the last two known iPhone accessibility layout failures:
- **AT-016:** the Calendar at the largest text size;
- **the single-line editor title**, approved for B5 after B3 §7.

It also checks the writing toolbar's selected state, and raises the shared sheet header's controls to
48 pt as the owner decided after B4.

**Untouched:**
- recording, App Lock, persistence, iCloud sync and migration logic;
- the plain-text note model;
- body formatting, save ordering, undo semantics and synchronization;
- calendar navigation, selection, the single-scroll architecture and the month/day queries;
- sheet navigation and folder data operations.

Earlier uncommitted work in the tree is preserved as found. `git diff` totals on the touched files
include B3/B4 edits, so §2 describes the B5 edits rather than quoting line counts.

---

## 1. Root causes

**Baseline:**
- 96 screenshots, captured before any B5 edit.
- SE (375 pt) and Pro Max (440 pt), in Light, Dark, and AX5 (Accessibility XXXL, Light).
- Synthetic seeds; the clock pinned to 18 Nov 2026 (16 Sep 2026 for the long month).

| # | Problem (seen in the baseline) | Root cause |
|---|---|---|
| C1 | **Month name hyphenated:** "No-vember", "Sep-tember" at AX5 on both phones (`before/se-ax5-light-cal-month`, `before/se-ax5-light-cal-september`) | The `largeTitle` month shared one `HStack` line with two 44-pt arrows. At AX5 the remaining width was narrower than the word, so the text engine broke it mid-word |
| C2 | **Day numbers collapsed to "…"** from day 10 onward at AX5; on Pro Max even 1–9 crowded (`before/max-ax5-light-cal-month`) | `Text` in `.body` (53 pt at AX5) inside a **fixed 36 × 36** frame (`MonthGrid.dayCell`). The circle never grew; the text could not fit, so it truncated |
| C3 | Header and arrows competing at AX5 | Same `HStack` as C1. The arrows kept their targets and the title paid for it |
| C4 | Weekday initials in legacy `textTertiary` (2.5:1) | Never triaged in B3 |
| C5 | Day-list rows had no press feedback, unlike Home/Library/Search | `.buttonStyle(.plain)` |
| E1 | **Long titles scrolled sideways inside a one-line field.** At default size the field showed "om the long winter drive through the park"; at AX5 only "ough the park" (`before/*-editor-long-title-keyboard`) | `NotePageHeaderView.titleField` was a `UITextField`. B3's interim `adjustsFontSizeToFitWidth` (floor = body size) shrank, then truncated or scrolled |
| T1 | **The toolbar's selected plate was effectively invisible:** `#EDEDED` on the `#F5F5F5` bar (**1.07:1**) in Light; `#2A2A2A` on `#1F1F1F` (**1.15:1**) in Dark (`before/*-toolbar-bullet`, `-heading`) | `selection` is a row-press fill, too close to the bar's material to mark a state (WCAG 1.4.11 asks 3:1). `Aa` also never exposed `.isSelected` |
| S1 | Sheet header Cancel rendered **42.2 pt** at the medium detent (B4 §8) | 44-pt design × iOS 26's ~96 % medium-detent scale |

**Localized month labels.** With `-AppleLocale te_IN` / `hi_IN` the month is still drawn in English
("September 2026"). The app ships only an English localization, so the formatter resolves English.
The captures show the label the app actually renders; there is no translated month name today.

## 2. Exact source changes

| File | Change |
|---|---|
| `Features/Calendar/MonthGrid.swift` | **iPhone (compact) grid only; Mac (`fillsSpace`) is unchanged.** New `Metrics`: circle 36 → up to 44, day text capped at 28 (`dsScaledFont(17, .body, max 28)`), weekday text capped at 28, column gap 8 → 2 at accessibility sizes. The circle is `@ScaledMetric(relativeTo: .body)`, clamped 36…44. Day numbers `lineLimit(1)`. `accessibilityShowsLargeContentViewer` shows the number at full size on long-press. Weekday initials `textTertiary` → **`textSecondary`** (both platforms). VoiceOver labels, values and traits are unchanged |
| `Features/Calendar/CalendarPage.swift` | `monthHeader`: the original `HStack` below accessibility sizes (identical layout). At accessibility sizes, a `VStack`: the month title gets the full width, and the arrows sit on their own line beneath it (−12-pt leading offset so the glyph sits on the margin; 44-pt targets). Month title gains `.isHeader`. Day-list rows use **`DSRowPressStyle`**. `step`, `select`, the query and the single `ScrollView` are untouched |
| `Features/Editor/NotePageView.swift` | **`NoteTitleTextView`**: a non-scrolling `UITextView` (zero insets and padding, `editorTitleFont`, `adjustsFontForContentSizeCategory`, `returnKeyType = .done`), with its own `textSecondary` placeholder label. Same `Title` identifier, plus `accessibilityLabel = "Title"`. **`NoteTitleRules`**: line breaks → one space; Return detection. `NotePageHeaderView` holds the new view under the same `titleField` name and measures its wrapped height. `NotePageView.titleDidChange()` re-lays the page; `revealTitleCaret()` scrolls the body (the page's only scroller) so the title's caret stays inside the page bounds, which already end at the keyboard |
| `Features/Editor/BodyTextView.swift` | The title has its own delegate, **`Coordinator.TitleEditing`**, so none of the body's structure handling touches a title. Contract kept: the model follows every keystroke; two-way focus; `titleEditingEnded` on the way out (tidy once); **Return → `textView.becomeFirstResponder()`, nothing inserted**; a pasted line break becomes a space, applied via `UITextInput.replace` (one ordinary undo step). `isEnabled` → `isEditable`/`isSelectable`. The smart-dash refresh in `apply(_:to:)` handles the title view exactly as it handled the field |
| `Features/Editor/WritingToolbar.swift` | Selected control: `accent` plate, `onAccent` glyph at semibold (was `selection` plate, primary glyph, medium). `Aa` gains `.isSelected` when a heading style is on |
| `Core/DesignSystem/DSLayout.swift` | `sheetHeaderTarget = 48` |
| `Core/DesignSystem/DSSheetHeader.swift` | On iOS, Cancel and the confirm glyph's labels get a minimum frame of 48 × 48, inside the button style so the hit area grows. Mac unchanged. Title, layout, actions and presentation unchanged |
| `RULES.md` §4, `docs/03-design-system.md` §4.6 Header, §4.7 Title, Style menu | The B5 rules: AX calendar header and grid, wrapping title and its Return/newline contract, toolbar selected state, 48-pt sheet header |
| Tests | **New:** `CalendarEditorAccessibilityTests` (9), `B5SurfacesUITests` (7), `B5EvidenceCaptureUITests` (capture driver, skipped unless `B5_CAPTURE_DIR`). **Updated:** `LibraryEditorStandardsTests` (shrink-to-fit test → wraps-at-full-size test; placeholder test reads the label); `BlockGeometryTests` (delegate → `co.titleEditing`); `app.textFields["Title"]` → `app.textViews["Title"]` in 4 UI test files (8 references) |

## 3. Before and after

Evidence: `evidence/b5/screens/{before,after,compare}/` — 96 + 96 + 96 PNGs (quantized to 256 colours,
17 MB). Naming is `<device>[-ax5]-<appearance>-<state>.png`.

| State | Before | After |
|---|---|---|
| Calendar, AX5, SE / Pro Max (`*-ax5-light-cal-month`) | "No-vember", days 10+ as "…" | "November / 2026" whole; arrows on their own line; all 30 days legible at 28 pt in 44-pt circles |
| Long English month, AX5 (`*-ax5-light-cal-september`) | "Sep-tember" | "September" whole |
| Calendar at default size (`se-light-cal-month`, `max-light-cal-month`) | — | **Identical layout.** Weekday initials one step darker |
| Selected date, month transitions (`*-cal-selected`, `-next-month`, `-previous-month`, `-daylist`) | — | Selected fill and today's ring unchanged at default; both scale at AX5 |
| Localized (`*-cal-telugu`, `*-cal-hindi`) | English "September 2026" | Same: no app localization (§1) |
| Editor, short title (`*-editor-short`) | — | Unchanged |
| Long title, keyboard open (`*-editor-long-title-keyboard`) | One line scrolled sideways, start hidden | Wraps at 28 pt; body begins below it; at AX5 the line being typed stays above the keyboard |
| Return on the title (`*-editor-long-title-return`) | Caret moves to the body | Same; title unchanged |
| Toolbar selected (`*-toolbar-heading`, `*-toolbar-bullet`) | Plate at 1.07:1 / 1.15:1 | Inverted plate, **16.44:1 Light / 15.12:1 Dark** against the bar, semibold glyph, `.isSelected` |
| Sheets (`*-sheet-new-folder`, `*-sheet-move`) | Cancel 42.2 pt rendered at medium | ≥ 46 pt rendered (§4) |

**Capture notes:**
- The first after-pass exposed a mistake in my own change. `ViewThatFits` had stacked the arrows at the
  **default** size on the SE, because "November 2026" cannot sit on one line beside them there. I
  replaced it with an explicit accessibility-size switch so default layouts match the baseline
  exactly, then recaptured the Calendar and title states (24 shots, all passed).
- The capture driver first tapped the title's centre, which (natively) put the caret mid-title. It
  now taps past the end of the last line; those shots were recaptured too.

## 4. Rendered hit-target measurements

All measured by XCUITest on iOS 26 (`AsTold-B3-UI`, iPhone 17 Pro, 402 pt):

| Control | Rendered frame (pt) | Note |
|---|---|---|
| Move to Folder · Cancel, **medium detent** | **50.6 × 46.1** | was 42.2 tall (B4). Medium scale ≈ 0.96 × 48 |
| New Folder · Cancel (keyboard up → large detent) | 52.7 × 48.0 | |
| New Folder · Create (checkmark) | 48.0 × 48.0 | |
| Calendar AX5 · Previous / Next month | 44 × 44 each, on their own line below the title | title frame 297 × 141.7; no intersection |
| Calendar AX5 · every day 1–30 | ≥ 44 wide, inside the screen | asserted per day |
| Calendar default · arrows / day cells | unchanged; `testCalendarTouchTargetsAndAudit` passes | |
| Writing toolbar controls | 44 × 44 (unchanged) | |

The iCloud choice is still a **full-screen cover** (B4), where the 48-pt header renders at 48. Its
sheet path is Mac-only, and the Mac header is unchanged.

## 5. Title focus and Return-key behaviour

| Behaviour | Contract | Verified by |
|---|---|---|
| Wrapping | Title wraps at the 28-pt `editorTitle` role at every length and text size; never shrinks or truncates; body starts below its last line | `editorTitleWrapsAtItsFullSize`, `theBodyStartsBelowAWrappedTitle`, UI `testALongTitleWrapsAndReturnMovesToTheBody` (height > 1.8 × one line) |
| Return | Inserts nothing; caret moves to the body (same as the old field's Done); writing toolbar appears | unit `returnInTheTitleMovesToTheBodyWithoutANewline`; UI (value byte-identical before/after Return, Style button appears) |
| Line breaks in input | Paste/dictation line breaks (`\n`, `\r\n`, U+2028/9) become one space, as one undo-able edit | `lineBreaksInATitleBecomeSpaces`, `pastedLineBreaksArriveAsSpaces` |
| Stored titles | A title that already contains a line break is shown and **not rewritten** by opening the note. Whitespace-only titles are still tidied only on leaving the field | `anExistingLineBreakIsNotRewrittenByShowingIt`; `endTitleEditing` untouched |
| Caret and selection | Native `UITextView` tap-to-place and selection; while typing in the title, the field's text is never reassigned (the B3 rule is kept) | UI: text lands exactly where the caret was (`"Yellowstone notes" + tail`) |
| Keyboard | Typing line stays above the keyboard at AX5 (title ends y 539, keyboard top 583) | `testALongTitleAtTheLargestTextStaysAboveTheKeyboard` |
| Focus | Two-way `titleFocused`; toolbar hidden while the title has the keyboard; leaving the title tidies once | `focusAndPlaceholderFollowTheTitle`, `testStyleControlIsAbsentWhileTheTitleHasTheCaret`, `TerminalBlockUITests` (title focus beside a code card, no gap) |
| Navigation | Back, calendar-origin return, draft lifecycle unchanged | `CalendarDayNotesUITests` (4), `DraftLifecycleUITests`, `EditorChromeUITests` (2) |
| VoiceOver | Same identifier `Title` and spoken label "Title". It is now a text view rather than a text field, so VoiceOver announces the text-area role | Identifier and label are unit-tested. `app.textViews.firstMatch` still resolves to the body in every existing test. **Not checked with VoiceOver on a device** (§7) |

## 6. Tests and results

| Run | Result | Log (`evidence/b5/`) |
|---|---|---|
| iOS unit, 9 suites: `CalendarEditorAccessibilityTests` (new), `LibraryEditorStandardsTests`, `BlockGeometryTests`, `VoiceSettingsStandardsTests`, `ComponentStandardsTests`, `DesignSystemTokenTests`, `BlockStyleTests`, `CodeBlockTests`, `StructuredTextViewAccessibilityTests` | **95 / 95 passed** (`CalendarEditorAccessibilityTests` re-run on the final tree: 9 / 9) | `ios-unit-focused.log`, `ios-ui-final-calendar.log` |
| iOS UI, focused set 1: `B5SurfacesUITests` (7), `StructuredEditorUITests` (14), `TerminalBlockUITests` (2), `DraftLifecycleUITests`, `WritingHelpUITests` title test, 4 B4 folder-sheet tests, 2 navigation calendar tests, `EmptyDraftHomeUITests` (2) | 31 passed, **2 failed: `EmptyDraftHomeUITests`, both pre-existing**. They fail identically ("seeded note row missing") on the unchanged pre-B5 build | `ios-ui-focused-1.log`, `ios-ui-emptydraft-baseline.log` |
| iOS UI, focused set 2: `CalendarDayNotesUITests` (4), table/title tests (2), `EditorChromeUITests` (2) | **8 / 8 passed** | `ios-ui-focused-2.log` |
| iOS UI, after the header revision: `B5SurfacesUITests` (7), `CalendarDayNotesUITests` (4), `testCalendarPagePushesAndPops`, `testCalendarTouchTargetsAndAudit` | **13 / 13 passed** | `ios-ui-final-calendar.log` |
| Screenshot capture, before / after / recapture | 48 / 48, 48 / 48, 24 / 24 + 2 / 2 runs passed | `capture5.sh`, `run-set5.sh` |
| Mac Debug build (`AsToldMac`) | **Succeeded**, no warnings in touched files. The owner's Mac app was not running, so there was nothing to relaunch | `mac-build.log` |

Full suites were not run.

## 7. Remaining accessibility concerns

1. **Body list markers crowd their text at AX5 on the SE** ("1Anchorage"; a checklist ring overlapping
   "TestFlight"). Identical in the baseline (`before/se-ax5-light-editor-long-title-return`). It is body
   formatting, which B5 was told not to alter. Recommended as its own item.
2. **VoiceOver on a device** has not been run for the title text view, the stacked calendar header or
   the Large Content Viewer on day cells. The automated checks cover identifiers, labels, traits and
   reading of the selected state; the spoken role and swipe order need a real VoiceOver pass.
3. **Day numbers cap at 28 pt** (1.65 × default) so seven columns fit 375 pt. The Large Content Viewer
   gives the full size on long-press. A reader who needs more than 28 pt in the grid still has the
   day heading and day list below at full Dynamic Type. That is the documented trade-off, not a
   truncation.
4. **The title's top scrolls under the navigation bar** at AX5 while its last line is being typed
   (`after/se-ax5-light-editor-long-title-keyboard`). That is the intended result of keeping the caret
   visible; the whole title is reachable by scrolling.
5. **No translated month names**, because the app has no non-English localization. When one is added, the
   AX header gives the month the full width, but very long localized names should be re-captured.
6. **`EmptyDraftHomeUITests` fails on the unchanged tree** (seeded Home row not found). It predates B5
   and is unrelated to the Calendar or editor; it should be triaged with the Home test fixtures.

## 8. Implications for B6 and B7

**B6 (macOS):**
- **Shared changes that reach the Mac:**
  - Calendar weekday initials are now `textSecondary` on the Mac too (only that).
  - The Mac grid keeps its own font and sizing paths (`fillsSpace`).
  - `DSSheetHeader` is unchanged on Mac.
  - B4's Settings header change still needs its visual check.
- The **toolbar selected-plate decision** (inverted `accent`) should be mirrored wherever the Mac draws
  a selected style control, so both platforms read the same.
- The Mac title is a separate field (`MacNoteEditorView`); check whether it has the same long-title
  limitation before B7.

**B7 (final verification):**
- A device VoiceOver pass on the title, the AX calendar header and day cells, and the toolbar.
- The uncaptured voice states carried from B4.
- AX sizes between Large and AX5 (AX1–AX3), where the header switches and the circle grows.
- A real-device check that the medium-detent scale gives ≥ 44 pt on hardware, not only in the simulator.

B5 stops here. B6 has not been started; nothing has been committed, pushed, deployed or published.
