# Phase B2 — Shared Component Refinement

**Date:** 2026-11-12 · **Branch:** `feat/astold-unified-mac-ios` (HEAD `e0de210`, nothing committed or
staged) · **Direction:** Monochrome + Purposeful Accents (B1, `PHASE_B1_DESIGN_FOUNDATION.md`)

B2 puts the B1 styles to work. It replaces hand-rolled controls with one shared component per role and
migrates a representative set of real call sites. It does **not** redesign any screen. All Phase A and
B1 work is preserved.

No App Lock, recording, sync, persistence or migration code changed. The editor model is untouched,
and there are no new features. The one new launch flag (`-openNewFolder`) is DEBUG-only and exists so
the New Folder cover can be screenshotted.

---

## 1. Components standardized

| Role | Component | Standard |
|---|---|---|
| Section label | **`DSSectionHeader`** (new; replaces `LibrarySectionHeader`) | Sentence case, `Font.ds.sectionLabel` (iOS 15 / Mac 11, follows Dynamic Type), `textPrimary`, never an accent, `.isHeader`. Spacing `.list` (16 above, 8 below), `.sidebar` (Mac: 8 / 2), `.none`. Draws only the label; accessories sit beside it in the caller's stack. |
| Feedback banner | **`DSFeedbackBanner`** (new); `UndoBanner` and `SaveFailureBanner` are now thin wrappers | `surfaceSubtle` well, hairline `border`, radius 12, `supporting` text in `textPrimary`, action in `DSTextButtonStyle`. A failure adds a neutral `exclamationmark.circle`, so it doesn't rely on colour. A floating banner (Undo) gets a 6 % shadow; an inline one (Retry) gets none. At accessibility sizes the action stacks under the sentence. No accent and no destructive red: neither action destroys anything. |
| Sheet header | **`DSSheetHeader`** (new) | Cancel (`DSTextButtonStyle(weight: .header)`, body regular) leading. Title centred in `noteTitle` as a heading, inset 88 pt so it never runs under Cancel. Optional checkmark confirm in `DSIconButtonStyle` tinted Compose slate, `controlDisabled` when disabled. Both actions 44 × 44. Presentation (cover vs sheet) stays with the caller. |
| Primary action | `DSPrimaryButtonStyle` (B1) | Press is now a 0.98 scale (Welcome's reasoning: fading a filled button makes it look off), dimmed to 0.9 instead under Reduce Motion. **Disabled is now an outline**, because B2 measured `controlDisabled` on the old grey fill at 2.8:1. |
| Text action | `DSTextButtonStyle` (B1) | New `weight` parameter: `.strip` (`textAction`, the default) or `.header` (body regular for sheet Cancel). Destructive role → `destructive`; disabled → `controlDisabled`; 44 × 44 minimum on iPhone. |
| Icon action | `DSIconButtonStyle` (B1) | Unchanged. Adopted on Home and in sheet headers. |
| Row press | `DSRowPressStyle` (B1) | Unchanged. Adopted on library note and folder rows. |
| Settings | `SettingsSectionHeader`, **`SettingsRow`** (new, from Profile's private row), `SettingsSeparator` | Header text is `DSSectionHeader` (sentence case); the filled tile stays until B4. The row is at least **44 pt** (it was 36). The separator is the `separator` role at `DSLayout.hairline`, so Increase Contrast strengthens it (it was `textTertiary` at 12 % opacity). |
| Motion | `dsAnimation` (B1) | The Home Undo banner's animation now goes through Reduce Motion. |

### Conventions defined, not yet applied to every screen (B2.4)

- **Settings sections:** `SettingsSectionHeader`, then chromeless `SettingsRow`s separated by
  `SettingsSeparator`, then an optional footnote. No card, no row tiles. Values use `preview` in
  `textSecondary`. A control needs a real label, not `Toggle("")` with hidden labels; that fix is for
  the Lock row in B4.
- **Sheets:** `DSSheetHeader`, then 24 pt, then a `DSSectionHeader(.none)` label above its field.
  Cancel only dismisses. The confirm glyph is slate and disabled until the form is valid. Converting
  New Folder and Move from full-screen covers to native sheets is deferred, as instructed.
- **Dialogs:** destructive confirmations stay system `alert` / `confirmationDialog`, with the
  consequence in the message and `role: .destructive` on the button. The existing Delete Folder and
  Discard dialogs already comply, so nothing changed.

## 2. Source files changed in B2

| File | Change |
|---|---|
| `Core/DesignSystem/DSInteraction.swift` | `LibrarySectionHeader` → `DSSectionHeader` |
| `Core/DesignSystem/UndoBanner.swift` | Adds `DSFeedbackBanner`; `UndoBanner` wraps it |
| `Core/DesignSystem/SaveFailureBanner.swift` | Wraps `DSFeedbackBanner` (identifier `retry-note-save` kept) |
| `Core/DesignSystem/DSSheetHeader.swift` | **New** |
| `Core/DesignSystem/DSButtonStyles.swift` | Primary: scale press, Reduce Motion, outlined disabled state. Text: `weight` parameter |
| `Core/DesignSystem/SettingsSection.swift` | Sentence-case header, new `SettingsRow`, separator token |
| `Core/DesignSystem/NewFolderSheet.swift` | `DSSheetHeader`; "Name" label → `DSSectionHeader` |
| `Core/Sync/ICloudSyncSettings.swift` | Sync-choice sheet → `DSSheetHeader` and `DSSectionHeader` (UI only; sync logic untouched) |
| `Features/Home/HomeView.swift` | Header controls → `DSIconButtonStyle`; Undo animation → `dsAnimation`; DEBUG `-openNewFolder` hook |
| `Features/Library/LibraryNotesList.swift` | Neutral Folders / Notes headers; Done, Select All and Delete → `DSTextButtonStyle`; note and folder rows → `DSRowPressStyle` |
| `Features/Library/MoveToProjectSheet.swift` | `DSSheetHeader`; Folders → `DSSectionHeader` |
| `Features/Profile/ProfileView.swift` | Private row → shared `SettingsRow` |
| `Features/Welcome/WelcomeView.swift` | Continue → `DSPrimaryButtonStyle`; private `FilledPress` removed |
| `Mac/MacSidebarView.swift` | Folders / Notes → `DSSectionHeader(.sidebar)`, neutral; New Folder controls slate |
| `Mac/MacTheme.swift` | Adds `MacTint.compose` |
| `Mac/MacWorkspaceView.swift` | Empty-workspace New Folder card slate |
| `App/DebugSupport.swift` | DEBUG-only `-openNewFolder` |
| `RULES.md` §4, `docs/03-design-system.md` §4.10, §16 | Component rule and inventory |
| `Tests/YourlyTests/ComponentStandardsTests.swift` | **New**, 8 tests (§5) |
| `Tests/YourlyTests/ComponentRenderEvidence.swift` | **New**; renders components to PNG, runs only when `B2_RENDER_PHASE` is set |

## 3. Migration call sites

| Component | Call sites now using it |
|---|---|
| `DSSectionHeader` | iPhone library Folders and Notes · Move to Folder "Folders" · New Folder "Name" · iCloud sync-choice sections · every Settings header (iPhone and Mac, via `SettingsSectionHeader`) · Mac sidebar Folders and Notes |
| `DSFeedbackBanner` | All 8 existing banner uses through `UndoBanner` and `SaveFailureBanner`: Home (3), Calendar, Editor, Move sheet, Recently Deleted, Mac root (3) |
| `DSSheetHeader` | New Folder · Move to Folder · iCloud sync choice |
| `DSPrimaryButtonStyle` | Welcome Continue (the app's only filled button) |
| `DSTextButtonStyle` | Library Done · Select All · Delete (destructive) · banner Undo / Retry · sheet Cancel ×3 |
| `DSIconButtonStyle` | Home Profile, Calendar, New Folder, New Note, Voice · sheet confirm ×2 |
| `DSRowPressStyle` | Library folder rows · library note rows |
| `SettingsRow` | All 7 iPhone Settings rows |

Before B2 the four B1 styles had no callers. Each now has real ones, and every `LibrarySectionHeader`
use has been migrated; the type no longer exists.

## 4. Before and after

**Full screens** (`evidence/b2/screens/{before,after,compare}/`). Captured on dedicated simulators:
`AsTold-B1-Baseline` (iPhone 17 Pro Max, "max") and the new **`AsTold-B2-SE`** (iPhone SE 3rd
generation, "se"). Each has Home, Settings, New Folder and Welcome in Light and Dark, plus Home and
Settings at AX5. All data comes from `-seedLibraryHome` demo seeds. `compare/` holds side-by-side
pairs.

**Components** (`evidence/b2/components/{before,after}/`), rendered by `ComponentRenderEvidence` in
Light, Dark and AX5: section headers, Undo and save-failure banners, and the Settings header in both
phases. After B2 only: the sheet header (enabled, disabled, no confirm), every button role (enabled,
disabled, destructive), and a Settings group. The banners can't be reached by launch flag, so they
were rendered this way.

| Surface | What changed visibly |
|---|---|
| Home | FOLDERS / NOTES in tracked sage and slate capitals → **Folders / Notes** in neutral sentence case. Header glyphs are in the same positions and keep their function accents |
| Home, AX5 | Section labels were a **fixed 15 pt** at AX5, so the largest text sizes had tiny headers. They now scale with everything else |
| Settings | Section titles in sentence case; rows 44 pt tall (+8 each); hairlines use the separator token |
| New Folder | "NAME" in sage capitals → "Name" in neutral; header looks the same; disabled confirm is `controlDisabled` |
| Welcome | Continue is 50 pt tall with a 12-pt radius (was 54 / 18); colours and press feel are unchanged |
| Undo banner | Surface card with a 12 % shadow and Undo in the accent → flat `surfaceSubtle`, 6 % shadow, neutral **Undo** |
| Save-failure banner | Plain `callout` text and a **system-blue** Retry on an invisible band → an inset well with a neutral glyph and a neutral **Retry** |
| Mac sidebar | Same header change as iPhone (11 pt, sentence case, neutral); the New Folder "+", empty-state row and empty-workspace card are slate. Built and unit-tested, **not screenshotted** (§5) |

**Unaffected controls, measured:** a pixel diff of Home before and after (both devices, both themes;
threshold 24/255) changes in exactly two horizontal bands, the Folders and Notes labels. The header
glyph row, note rows and search field are pixel-identical. The only other difference is a 5-pt strip
at the home indicator in one Dark capture. Settings changes throughout by design (row height).

## 5. Tests and builds

| Run | Result | Log |
|---|---|---|
| iOS unit: `DesignSystemTokenTests` + `ComponentStandardsTests` + `ComponentRenderEvidence` | **24 tests in 3 suites passed**; no warnings in touched files | `evidence/b2/ios-unit-focused.log` |
| iOS UI: Home accessibility audit, Home touch targets, Home touch targets at the largest text size, Settings accessibility audit | **4 / 4 passed** | `ios-ui-focused.log` |
| iOS UI: library sections, minimal folder + New Folder, create / delete / move failure → Retry | **5 / 5 passed** | `ios-ui-focused-2.log` |
| iOS UI: `testRenameFailureRetainsTheOriginalNameUntilRetry` | **Failed 3 times on `AsTold-FinalAudit-SE`; passed on the fresh `AsTold-B2-SE`** with identical code | `ios-ui-focused-2.log`, `ios-ui-rename-rerun-{1,2}.log`, `ios-ui-rename-fresh-sim.log` |
| macOS `AsToldMac` Debug build | **Succeeded**; no warnings in touched files | `mac-build.log` |
| macOS unit: `MacDesignStateTests` + `MacNavigationTests` | **16 tests in 2 suites passed** (in-memory store under XCTest; no UI automation) | `mac-unit-focused.log` |

**The rename failure is not a B2 regression.** At failure the folder was named "LearningStudy": the
test's ⌘A inside the system Rename alert didn't select the existing text on that simulator, so
"Study" was appended. I bisected by reverting the only B2 change on that path (the folder row's
button style); the test still failed. The same code passed on a fresh simulator. The alert and its
text field are untouched. Treat `AsTold-FinalAudit-SE` as having stale keyboard state.

**Not run:** the full suites (as instructed), Mac UI tests, and Mac screenshots. The Mac
`automationmode-writer` gate is still open: no automation process was running and none was started.
VoiceOver was checked at source level, not on a device. The owner's Mac Debug app wasn't running, so
there was nothing to relaunch.

The component contract tests (`ComponentStandardsTests`):

- Text actions ("OK", "Undo", "Retry") are at least 44 × 44 at the smallest type size, in both weights.
- The icon action is 44 × 44; the primary is at least 50 tall.
- The sheet header, Undo banner and `SettingsRow` are at least 44 tall.
- `DSSectionHeader` grows more than 1.5× at AX5.
- The save-failure banner more than doubles in height at AX5, wrapping rather than truncating.

## 6. Contrast and accessibility

- **Headers:** `textPrimary` on every ground (17.9:1 or better). Accents no longer touch any label.
  Every migrated header is now a VoiceOver heading; the library's labels weren't headings before.
- **Banners:** `textPrimary` on `surfaceSubtle` is 19.3:1 in Light and 17.9:1 in Dark. The banner
  boundary is faint by design: `border` on `surfaceSubtle` is 1.14:1 in Light and 1.36:1 in Dark, and
  the well on the canvas is 1.09:1. It isn't needed to find the control (WCAG 1.4.11 applies to the
  action, which is 19:1), and under Increase Contrast the border rises to 3.17:1 and 4.18:1.
- **Disabled primary:** the B1 grey fill would have left the label at **2.8:1 (Light) / 2.9:1
  (Dark)**. It's now an outline on the canvas, where `controlDisabled` is already tested at 3:1 or
  better. Nothing uses a disabled primary yet; this sets the standard before anything does.
- **Destructive:** only the selection-bar Delete (and existing system dialogs) uses `destructive`.
  Undo and Retry are neutral.
- **Targets:** every migrated iPhone control is 44 pt. The library Done button and the sheet confirms
  were 36 pt glyph frames inside larger padding and are now explicit 44 pt targets. Settings rows
  went from 36 to 44.
- **Dynamic Type:** section labels follow Dynamic Type for the first time. The banner reflows at AX
  sizes. The Home glyph row keeps its existing `xxLarge` cap.
- **Pressed, disabled, selected:** pressed states can't be rendered outside a touch, so they were
  checked at source level. Rows tint only the background (`surfaceSubtle`). Text actions go to 0.6
  opacity. The primary scales. Disabled and destructive states appear in `components/after/buttons-*`.
  Library selection still uses the `checkmark.circle.fill` glyph plus `.isSelected`, unchanged.
- **Behaviour kept:** swipe actions, context menus, selection mode, accessibility identifiers
  (`retry-note-save`, `new-folder-create`, `icloud-sync-confirm`, `library-select-done`,
  `library-more`, `library-new-project`) and labels are all unchanged. Undo gained the identifier
  `undo-banner-action`.

## 7. Duplicate patterns that remain

| Pattern | Where | Belongs to |
|---|---|---|
| `.buttonStyle(.plain)` with hand-built frames (37 uses) | Folder page, Search, Calendar day list and grid, Theme, Privacy, Settings navigation rows, Move destinations, Lock screen, Mac sidebar rows, Mac writing toolbar | B3 (Library, Folder, Search), B4 (Settings), B5 (Calendar), B6 (Mac); Lock screen left alone (App Lock is out of scope) |
| Voice capsule buttons | `VoiceCapsule.swift` | B3 voice batch, carefully; no recording-state logic was touched here |
| Mac-only styles that overlap `DSIconButtonStyle` | `MacQuietButtonStyle`, `MacToolbarButtonStyle`, `MacTintedButtonStyle`, `MacAddButton` (tinted plate) | B6 |
| Filled `IconTile` in Settings headers and Mac pinned rows | `SettingsSection.swift`, `MacSidebarView.swift` | B4 / B6 (accent policy: no decorative tiles) |
| Accent on **text** | Mac `MacSidebarStartRow` draws "New Folder" in slate | B6 |
| Accent on rows and decorative glyphs | Move destination glyphs (sage / slate), New Folder field's sage folder, `MacTint.folder` on Mac folder rows | B6 |
| `textTertiary` (36 uses), including the chevrons on folder and Settings rows | Across screens | Per-screen triage, B3–B6 |
| `.animation(DSMotion…)` not yet routed through Reduce Motion | 12 call sites | Each with its screen |
| `ConflictCopyNotice` and Recently Deleted `.borderless` buttons | `ICloudSyncSettings.swift`, `RecentlyDeletedNotes.swift` | B4 |
| Lock row `Toggle("")` with hidden labels | `ProfileView.swift` | B4 (UI only; no App Lock behaviour change) |
| Profile avatar plate on Home | `HomeView.swift` | B3 |

## 8. B3: the screen work that follows

B3 is the iPhone library and editor, using only the components above.

1. **Library rows:** folder row, note row, folder page and search results all on `DSRowPressStyle`,
   with a neutral folder glyph and a `caption` count in `textSecondary`. Chevron off `textTertiary`.
2. **Folder page and Search:** the toolbar compose button on `DSIconButtonStyle`; empty states in
   one voice.
3. **Home header:** decide the Profile avatar plate under the accent policy.
4. **Editor chrome:** banners and sheet headers already use the shared components. Review the
   28-pt title from B1 against real notes.
5. **Voice entry points** (capsule, Quick Voice), visual only, keeping the recording state machine
   untouched.
6. Route each touched `.animation` call through `dsAnimation`.

The owner's open decision from B1 (keep the 28-pt iPhone title) is due for review in B3.
