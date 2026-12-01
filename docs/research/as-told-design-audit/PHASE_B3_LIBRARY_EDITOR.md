# Phase B3 — iPhone Library and Editor

**Date:** 2026-11-12 · **Branch:** `feat/astold-unified-mac-ios` (HEAD `e0de210`, nothing committed or
staged) · **Builds on:** B1 tokens, B2 components

B3 refines the two screens people use most: the iPhone library (Home, the folder page, search) and the
note editor. Navigation, sorting, filtering, the plain-text model, structured text, save order, undo,
voice, sync and App Lock are untouched.

The Library is refined for scanning and the Editor for writing. **They are deliberately not made
identical:** the editor keeps its open page, larger title and generous line spacing.

---

## 1. Visual issues found (baseline first, then edits)

The baseline was captured before any B3 edit: 50 screenshots, plus 4 search shots re-taken after a
launch-flag mistake (§5).

| # | Issue | Evidence | Severity |
|---|---|---|---|
| L1 | **Note rows started 4 pt left of everything else.** Section labels and folder rows sat at the 20-pt margin; note text and its hairlines sat at 16 | `before/max-home-folders-*`, `se-home-folders-*` | Visible misalignment on every Home |
| L2 | **The selected state was carried by a glyph alone.** A selected row looked like an unselected one apart from its filled circle | `before/*-selected-*` | Weak state signal |
| L3 | **Empty states were drawn in primary ink at body size**, so "No folders yet" read like a folder name | `before/*-empty-*` | Hierarchy |
| L4 | **Search promoted an untitled note's first line to a semibold title.** This breaks RULES.md §1 ("a body never masquerades as a title"), which Home already enforces | `SearchResultRow` source | Rule violation |
| L5 | **Search dates were in the legacy tertiary grey (2.52:1)** and used a hard-coded English `MMMM d, yyyy` | `before/*-search-*` | Contrast fail, locale |
| L6 | Search results sat on a 16-pt inset; folder-page rows used plain buttons that dimmed the text on press | source | Inconsistency |
| L7 | The folder-row chevron and the "Another version from another device" label used tertiary grey | source | Contrast fail (the label is text) |
| E1 | **The editor's date was `.footnote`, not a design-system role, in tertiary grey at 2.52:1** | `before/*-editor-*` (barely visible) | Contrast fail |
| E2 | **The `Title` and `Start writing…` placeholders used tertiary grey**, very faint, especially in Dark | `before/*-editor-new-*` | Contrast fail |
| E3 | **The title truncated at the largest text size** ("Yellowstone n…") | `before/max-editor-ax5` | Accessibility |
| E4 | **The editor's mic was graphite; Home's is Voice violet.** One function, two identities, against the B1 accent policy | `before/*-editor-*` vs Home | Inconsistency |
| E5 | The toolbar's selected plate was a 14 % alpha of the accent, and its glyphs were a fixed 16 pt that never followed Dynamic Type | source | Token drift |
| E6 | Visible fences and table pipes were tertiary, though docs/03 §4.7 says every marker is `TextSecondary`. Table hairlines were 35 % tertiary, so Increase Contrast couldn't strengthen them | source | Spec drift |
| E7 | Four editor animations ignored Reduce Motion | source | Accessibility |
| E8 | Writing Help had its own capitalised, tertiary section header, a competing header style | source | Inconsistency |

**Checked and found right, so left alone:**
- **Title hierarchy:** the 28-pt title clearly outranks the 22-pt first heading in every capture. It is
  **kept**; the evidence doesn't support another change.
- **Body spacing and insets:** 20-pt margins, Dynamic Type line heights and section spacing above
  headings.
- **Table and code cards.**
- **Long-note scrolling and the toolbar clearance** above the keyboard.
- **Keyboard behaviour:** interactive dismissal (`keyboardDismissMode = .interactive`), opening
  existing notes for reading, and opening new notes with the keyboard.
- **The Back, date and Share header.**

## 2. Changes and files

| File | Change | Issue |
|---|---|---|
| `Features/Library/LibraryNotesList.swift` | One shared `rowInsets` (20-pt margin) for folder and note rows; `selection` fill behind selected rows plus `.isSelected` on folders; neutral empty text; chevron `textSecondary`, hidden from VoiceOver; DEBUG `-openLibrarySelection` | L1 L2 L3 L7 |
| `Core/DesignSystem/DSInteraction.swift` | `ProjectsEmptyState` → `textSecondary` | L3 |
| `Features/Home/NoteRow.swift` | Conflict label → `textSecondary` | L7 |
| `Features/Search/SearchResultRow.swift` | Uses `NoteRowContent` (no promoted title; titleless excerpt at body size, two lines); date `textSecondary` in the reader's locale | L4 L5 |
| `Features/Search/SearchResultsView.swift` | `DSRowPressStyle`; 20-pt margin; empty text `textSecondary` | L6 |
| `Features/Library/FolderNotesPage.swift` | `DSRowPressStyle`; library row insets; empty text `textSecondary` | L6 L3 |
| `Features/Editor/EditorView.swift` | Date → `Font.ds.caption` / `textSecondary`; four animations → `dsAnimation` | E1 E7 |
| `Features/Editor/NotePageView.swift` | Placeholders → `textSecondary`; title shrinks to fit, never below body size | E2 E3 |
| `Features/Editor/WritingToolbar.swift` | Mic → `iconVoice`; selected plate → `selection`; glyphs `dsScaledFont(16 → max 22)` in 44-pt targets | E4 E5 |
| `Features/Editor/BodyTextView.swift` | Visible fences and pipes → `textSecondary` | E6 |
| `Features/Editor/TableCardPresenter.swift` | Grid hairline → `separator` | E6 |
| `Features/Editor/WritingHelpSheet.swift` | Section label → `DSSectionHeader` | E8 |
| `App/DebugSupport.swift` | DEBUG-only `-openLibrarySelection` (screenshot hook) | — |
| `RULES.md` §4, `docs/03-design-system.md` (note header) | Editor date treatment updated | E1 |
| `PHASE_B1_DESIGN_FOUNDATION.md` §6 | Withdrew the proposed folder note count (see §8) | — |
| `Tests/YourlyTests/LibraryEditorStandardsTests.swift` | **New**, 5 tests | — |

## 3. Tokens and components reused

- **Tokens:**
  - Ink: `textSecondary` (8 former tertiary or primary uses), `selection` (selected rows and the
    toolbar plate), `separator`, `iconVoice`.
  - Type: `Font.ds.caption`.
  - Geometry: `DSSpacing.screenH`, `DSLayout.touchTarget`, `dsScaledFont`.
  - Motion: `dsAnimation`.
- **Components:** `DSRowPressStyle` (folder page, search), `DSSectionHeader` (Writing Help),
  `NoteRowContent` (now shared by Home and Search).
- **No new tokens, font sizes or colours.** The one literal is `WritingToolbar.glyphCap = 22`, a cap
  that keeps the glyph inside a fixed 44-pt target; it is documented and tested.
- **Specialised controls kept, with reasons:**
  - **Writing toolbar buttons don't use `DSIconButtonStyle`.** The Style control is a `Menu`, whose
    label a button style can't reach, and every bar control needs a selected plate the shared style
    doesn't have. Geometry and tokens are the shared ones.
  - **The editor's header buttons** are system toolbar items; the system supplies their targets.

## 4. Before and after

| Surface | Before | After |
|---|---|---|
| Library | Note rows 4 pt left of labels and folders | One 20-pt edge for labels, folders, notes and hairlines (`compare/max-home-folders-dark.png`) |
| Selected | Filled circle only | Filled circle, **neutral selection fill** and `.isSelected` on folders and notes (`compare/max-selected-light.png`) |
| Empty | Primary ink | Secondary ink, same size and position |
| Search | Faint date in an English-only format; untitled first line promoted | Readable date in the reader's locale; Home's title rule (`compare/se-search-light.png`). An untitled result isn't in the seed, so that case is covered by a unit test |
| Editor header | Barely visible date | Quiet, readable `caption` date |
| Empty note | Faint `Title` / `Start writing…` | Readable but plainly lighter than text (`compare/max-editor-new-dark.png`) |
| Toolbar | Graphite mic | Voice-violet mic, matching Home (`compare/max-editor-long-light.png`) |
| Editor at AX5 | "Yellowstone n…" | "Yellowstone no…": **only partly fixed** (§7) |
| Tables and code | — | Same appearance; the grid now strengthens under Increase Contrast |

## 5. Screenshots

`evidence/b3/screens/{before,after,compare}/` holds 50 pairs, all captured with synthetic seeds and
`-resetStore`:
- **Devices:** `AsTold-B1-Baseline` (iPhone 17 Pro Max, `max`) and `AsTold-B2-SE` (iPhone SE 3rd
  generation, `se`).
- **States, Light and Dark:** Home with folders, Home with many notes, selected, empty, folder page,
  search, structured editor, code, table, long note with keyboard, and new note with keyboard.
- **At AX5:** Home with folders, the editor, and the long note.

Notes on the capture:
- The search baseline was re-shot because the script first passed the wrong flag (`-presetSearch`;
  the real one is `-searchQuery`).
- Three Pro Max after-shots were re-taken on an idle machine. The first capture ran beside the UI
  tests and caught the keyboard before it rose. A brightness check of the keyboard area now matches
  the baseline for every keyboard state.

## 6. Tests and results

| Run | Result | Log |
|---|---|---|
| iOS unit, 10 suites: `LibraryEditorStandardsTests` (new), `DesignSystemTokenTests`, `ComponentStandardsTests`, `BlockGeometryTests`, `BlockStyleTests`, `CodeBlockTests`, `EditorOriginTests`, `NoteGroupingTests`, `StructuredLayoutTests`, `StructuredTextViewAccessibilityTests` | **100 tests passed**. The only warnings in touched files are 2 pre-existing `measure` warnings in `BodyTextView.swift` (lines 226, 268), not on B3 lines | `evidence/b3/ios-unit-focused.log` |
| iOS UI, 20 tests on the fresh `AsTold-B3-UI` (iPhone 17 Pro): Home and editor accessibility audits; Home touch targets incl. largest text; new note opens with keyboard; existing note opens for reading; swipe to delete; editor chrome; library sections, standalone, empty; toolbar never covers the line (writing and reading); tables; list typing; Style menu; title focus beside a code card; folder navigation and New Folder | **19 passed; 1 failed under load** | `ios-ui-focused.log` |
| ↳ `testEditorChromeIsBackAndStyleOnly` rerun alone | **Passed 2 of 2.** The failure was an 8-s wait for the Style menu while the 50-shot capture was running in parallel | `ios-ui-chrome-rerun-{1,2}.log` |
| iOS UI: `WritingHelpUITests` (placeholders, toolbar, Style menu, Writing Help) + B3 unit tests, after the Writing Help header change | **11 / 11 UI passed; 5 / 5 unit passed** | `ios-ui-writinghelp.log` |
| macOS `AsToldMac` Debug build (shared design-system file touched) | **Succeeded** | `mac-build.log` |

No full suites were run. No Mac UI tests were run; that gate is still open. The old
`AsTold-FinalAudit-SE` simulator was not used.

## 7. Accessibility findings

- **Contrast fixed:**
  - The editor date, both placeholders, search dates, the conflict label and the folder chevron all
    moved from 2.52:1 to `textSecondary`: at least 4.5:1 on every ground in Light, Dark and Increase
    Contrast, already measured by `DesignSystemTokenTests`.
  - Visible markers and table hairlines now follow the semantic roles, so Increase Contrast reaches
    them.
- **Targets:**
  - Library rows keep their at-least-44-pt rows, and the touch-target UI tests pass at the default
    and largest sizes.
  - Toolbar targets stay a fixed 44 pt, and the glyphs now grow up to 22 pt.
- **Selected state:** carried by glyph, fill and the `.isSelected` trait, never by one signal alone.
- **Reduce Motion:** the editor's toolbar, tip and editing transitions now resolve to no animation
  when it is on (source; `dsAnimation` is unit-tested in B1).
- **Dynamic Type, title at AX5: partly fixed.** The title field is one line (a `UITextField`). It now
  shrinks to fit, but never below body size, so the title never becomes smaller than the writing. At
  AX5 the body is nearly as large as the title, so a title like "Yellowstone notes" still truncates,
  one letter later than before. A full fix means a multi-line title field. That changes title editing,
  return-key and focus behaviour, which B3 is told not to alter, so it is **left as an open item**
  (§9).
- **VoiceOver: checked in source only, no live session.**
  - Row labels are unchanged; `NoteRow` and `SearchResultRow` still speak the spoken-row text.
  - Folders gained `.isSelected` in selection mode.
  - The decorative chevron is hidden.
  - The Writing Help headings remain headings through `DSSectionHeader`.
  - The editor date keeps "Last edited …".
- **Keyboard and focus:** behaviour code is unchanged. The new-note, existing-note, title-focus and
  toolbar-clearance UI tests pass.

## 8. Intentional deviations from Cushn

| Cushn | As Told (kept) | Why |
|---|---|---|
| Dates on list rows (`.footnote` secondary) | **No dates on Home rows**; dates only in search | RULES.md §1: Home must not show creation times |
| Row name grows to 4 lines at accessibility sizes | **Always 2 lines** | RULES.md §1: one deterministic limit for every row |
| 2-pt title-to-subtitle gap | 4 pt | docs/03 §4.3, measured and kept |
| `ScaledTitleFont` caps titles | Title **shrinks to fit, floored at body size**, no hard cap | A cap would put the title below body text at AX sizes |
| Per-row metadata (counts, amounts) | **No folder note count** | A count on Home is a statistic (RULES.md §1). B1's proposal is withdrawn |
| One visual density everywhere | Editor more spacious than the library | The editor is for writing, the library for scanning (owner direction) |

## 9. Remaining work for B4–B6

- **The title truncates at AX5:** it needs a multi-line title field and its own focus and return-key
  review. Owner decision on scope.
- **The toolbar's selected plate** (`selection` on `.thinMaterial`) is token-correct, but no
  screenshot shows a selected style, so its visibility is unverified. Check in B4's voice and editor
  review.
- **`HomeTimeline.swift:140`** (tertiary date label) belongs to `PagedNotesList`, which nothing
  references. Confirm it is dead and remove it, or migrate it.
- **The editor's Back and Share** keep `accent` graphite: correct under the policy, listed only for
  completeness.
- **B4:** voice (capsule, Quick Voice, recovered recording), Settings (filled tiles, Lock toggle
  label, `ConflictCopyNotice` buttons, Recently Deleted), App Lock visuals, and New Folder and Move as
  native sheets (their destination glyph tints).
- **B5:** Calendar (day list rows on `DSRowPressStyle`, tertiary triage, the accessibility fix).
- **B6:** Mac (New Folder text in slate, `MacTint.folder` rows, Mac-only button styles, sidebar rows).
- **Remaining `textTertiary` uses** sit outside B3's screens, except the dead-code one above.
