# Phase B1 — Design System Foundation

2026-11-12. Branch `feat/astold-unified-mac-ios`, on top of the uncommitted Phase A work (all Phase A
files preserved; nothing committed, pushed, or published). Direction: **Monochrome + Purposeful
Accents** (locked 2026-11-08). Built on [`CUSHN_DESIGN_REFERENCE.md`](./CUSHN_DESIGN_REFERENCE.md) and
[`LOCAL_AUDIT.md`](./LOCAL_AUDIT.md); neither audit was repeated. `cushn-ios` was read, not modified.

**Scope held:** tokens, roles, and small foundational styles only. No screen was redesigned. Two
token corrections change pixels on existing screens, both deliberately and both small (§7). App Lock,
recording, persistence, sync, migration, and the editor data model were not touched.

---

## 0. Environment and the Mac automation blocker

| Check | Result |
|---|---|
| Branch | `feat/astold-unified-mac-ios` |
| Working tree | 229 changed/untracked paths before B1, all Phase A; preserved |
| `automationmode-writer` process | **Not running.** `ps` shows no `automationmode-writer`, `xcodebuild`, `XCTRunner`, or `SecurityAgent` dialog process. Only the long-lived system `distnoted` agent for `_securityagent` (14 days) |
| Stalled test process to terminate | None found, so nothing was killed |
| Mac UI tests in B1 | **Not run**, by instruction. No authorization was requested; no security setting changed |
| Owner's Debug As Told (Mac) | Not running at the time of the build (`pgrep` empty) |

The blocker therefore looks cleared on the process side. Whether macOS will prompt again on the next
`AsToldMacUI` run is unknown until that run; it stays on the release checklist.

---

## 1. Changed source files

| File | Change |
|---|---|
| `Resources/Assets.xcassets/` | **New** `SurfaceSubtle`, `Destructive`, `ControlDisabled`. `TextSecondary` Light `#707070 → #6B6B6B`. Increase Contrast variants added to `TextSecondary`, `TextTertiary`, `ControlDisabled`, `Separator`, `Border`, `IconCalendar`, `IconProfile`. **Removed** `Sidebar` (equal to `GroupedCanvas`, 0 readers) |
| `Core/DesignSystem/DSColor.swift` | Rewritten around roles; every value and contrast documented; accent policy in code; contradictory "graphite monochrome" comment on the icon tokens removed; `sidebar` removed; `textTertiary` marked legacy |
| `Core/DesignSystem/Typography.swift` | Role table for both platforms: `pageTitle`, `sectionLabel`, `supporting`, `action`, `textAction`, `code`, `timer`, `wordmark` added; unused `screenTitle` removed; `editorTitle` raised to `.title`; `dsScaledFont(size:relativeTo:maxSize:)` capped-scaling modifier |
| `Core/Editor/StructuredTextRendering.swift` | iOS `editorTitleFont()` `.title2 → .title1` semibold (rendering only) |
| `Core/DesignSystem/DSSpacing.swift` | Semantic aliases: `rowVertical`, `rowInternal`, `sectionTop`, `sectionLabelBottom` (current values codified) |
| `Core/DesignSystem/DSRadius.swift` | `control` 6 added; unused `xl` 24 removed |
| `Core/DesignSystem/DSMotion.swift` | Unused `spring` removed; `DSMotion.resolved(_:reduceMotion:)` and `dsAnimation(_:value:)` |
| `Core/DesignSystem/DSLayout.swift` | **New.** `touchTarget` 44, `headerGlyph` 36, `primaryButtonHeight` 50, `macControlHeight` 30, `macSidebarWidth` 270, `hairline` 0.5 |
| `Core/DesignSystem/DSButtonStyles.swift` | **New, not yet adopted.** `DSPrimaryButtonStyle`, `DSTextButtonStyle`, `DSIconButtonStyle`, `DSRowPressStyle` |
| `Core/DesignSystem/AppMark.swift` | Wordmark reads `Font.ds.wordmark` (same font) |
| `Mac/MacRootView.swift` | Sidebar `.frame(width: 270)` → `DSLayout.macSidebarWidth` (same value) |
| `Core/DesignSystem/DSInteraction.swift`, `SettingsSection.swift`, `Mac/MacTheme.swift` | Comment-only "Pending B2/B4/B6" notes where code contradicts the locked decisions |
| `Tests/YourlyTests/DesignSystemTokenTests.swift` | Extended: asset presence, geometry, Reduce Motion, title-over-heading, and WCAG contrast measured from the asset catalog in four appearances |
| `RULES.md` §4 | Calendar rule corrected (graphite, not sage); palette replaced; two-text-level rule; Increase Contrast rule; accent policy; sentence-case section labels; type, spacing, radius, motion rules updated |
| `docs/03-design-system.md` | §4.6 calendar accent, §5.2 palette, §6.2 type roles, §8 radius corrected |
| `README.md` §2 | Visual direction recorded as a locked decision; stale "sage" calendar line corrected |

---

## 2. Color roles

Values from the asset catalog (source of truth). Contrast is WCAG 2.x, computed from sRGB hex and
re-measured on every test run by `DesignSystemTokenTests` from the resolved `UIColor`s.

### Grounds and lines

| Role | Light | Dark | Increase Contrast L / D | Use |
|---|---|---|---|---|
| `canvas` | `#FFFFFF` | `#000000` | — | Writing ground. True black kept in Dark |
| `groupedCanvas` | `#FFFFFF` | `#000000` | — | List ground; kept separate from `canvas` by role |
| `surface` | `#FFFFFF` | `#171717` | — | Grouped period surface, cards |
| `surfaceSubtle` **new** | `#F5F5F5` | `#171717` | — | Banners, wells, pressed rows |
| `selection` | `#EDEDED` | `#2A2A2A` | — | Selected row / control fill |
| `separator` | `#E6E6E6` | `#303030` | `#8A8A8A` / `#7A7A7A` | Row hairlines |
| `border` | `#E6E6E6` | `#303030` | `#8A8A8A` / `#7A7A7A` | Surface/control outlines |

### Text, ink, states

| Role | Light | Dark | Increase Contrast L / D | Rule |
|---|---|---|---|---|
| `textPrimary` | `#000000` | `#FFFFFF` | — | Content, titles |
| `textSecondary` | **`#6B6B6B`** (was `#707070`) | `#A3A3A3` | `#3C3C3C` / `#D0D0D0` | **All** readable supporting text |
| `textTertiary` | `#A3A3A3` | `#707070` | `#5A5A5A` / `#B0B0B0` | **Legacy**, no new text (39 call sites to triage) |
| `controlDisabled` **new** | `#8E8E8E` | `#707070` | `#666666` / `#8A8A8A` | Disabled glyphs/labels, with `.disabled` |
| `destructive` **new** | `#B3261E` | `#FF6B60` | — | Delete / Remove text and glyphs |
| `accent` | `#171717` | `#F5F5F5` | — | Graphite: toggles, selection, primary fill |
| `onAccent` | `#FAFAFA` | `#171717` | — | On an `accent` fill |
| `link` | `#404040` | `#C4C4C4` | — | Links |
| `calendarAccent` | `#171717` | `#F5F5F5` | — | Calendar state (graphite since M2) |

### Function accents — glyph only

| Accent | Control | Light | Dark | Increase Contrast Light |
|---|---|---|---|---|
| Sage `iconCalendar` | Calendar | `#4E8A76` | `#86BCA9` | `#3D6E5E` |
| Slate `iconCompose` | New Note, New Folder | `#314D63` | `#8AA9BE` | — |
| Terracotta `iconProfile` | Profile / Settings | `#BE6E52` | `#D99C84` | `#9A5239` |
| Violet `iconVoice` | Voice | `#6B5E93` | `#A99BD1` | — |

**Accent policy (now in `RULES.md` §4):** an accent may colour a control's glyph when the colour
identifies that control's function. It may not colour text, note or folder rows, backgrounds, section
labels, or decorative/Settings tiles. Selection and toggles are graphite. Code syntax colours
(`codeSurface`, `codeKeyword`, `codeString`, `codeComment`, `codeNumber`, `codeType`) are a separate
semantic group, unchanged.

### Contradictions removed

| Was | Now |
|---|---|
| `DSColor.swift`: icon tokens "graphite monochrome; colour no longer distinguishes controls" — while the assets were tinted | Comment states the accent policy and the actual hues |
| `RULES.md` §4 Calendar and `docs/03` §4.6: `calendarAccent` is sage `#457968` | Graphite since M2; sage on the glyph only |
| `RULES.md` §4 / `docs/03` §5.2: `groupedCanvas #F2F2F7`, `accent #314D63`, warm `#F8F7F3` canvas, system-red destructive | Current asset values; `destructive` token |
| `Sidebar` asset and `Color.ds.sidebar` identical to `groupedCanvas`, unused | Removed |
| `DSRadius.xl`, `DSMotion.spring`, `Font.ds.screenTitle` documented but unused | Removed |
| `MacTint.folder` sage vs iPhone New Folder slate | **Flagged, not changed** (Mac visual change belongs to B6) |

---

## 3. Contrast measurements

Text needs 4.5:1; glyphs and boundaries 3:1 (WCAG 1.4.3, 1.4.11). **Bold** marks a value below its floor.

| Foreground | L canvas | L surfaceSubtle | L selection | D canvas | D surface | D selection | HC L canvas | HC D canvas |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| textPrimary | 21.00 | 19.26 | 17.94 | 21.00 | 17.93 | 14.35 | — | — |
| textSecondary (B1) | 5.33 | 4.89 | 4.55 | 8.33 | 7.11 | 5.69 | 11.03 | 13.62 |
| textSecondary (before, `#707070`) | 4.95 | 4.54 | **4.23** | | | | | |
| textTertiary (legacy) | **2.52** | **2.31** | **2.15** | 4.24 | 3.62 | 2.90 | 6.90 | 9.68 |
| controlDisabled (exempt) | 3.28 | 3.01 | 2.80 | 4.24 | 3.62 | 2.90 | 5.74 | 6.08 |
| link | 10.37 | 9.51 | 8.86 | 12.04 | 10.28 | 8.23 | | |
| destructive | 6.54 | 6.00 | 5.58 | 7.52 | 6.42 | 5.14 | | |
| accent (graphite) | 17.93 | 16.44 | 15.31 | 19.26 | 16.44 | 13.17 | | |
| sage glyph | 4.02 | 3.69 | 3.44 | 9.78 | 8.35 | 6.68 | 5.85 | 9.78 |
| slate glyph | 8.85 | 8.12 | 7.56 | 8.50 | 7.26 | 5.81 | | |
| terracotta glyph | 3.79 | 3.48 | 3.24 | 9.04 | 7.72 | 6.18 | 5.77 | 9.04 |
| violet glyph | 5.76 | 5.28 | 4.92 | 8.30 | 7.08 | 5.67 | | |
| separator (boundary) | 1.25 | | | 1.59 | | | 3.45 | 4.89 |

Also: `onAccent` on `accent` 17.18 / 16.44; canvas text on the Mac slate pill 8.85 / 8.50; every
code syntax colour ≥ 4.99 on `codeSurface` in both themes.

**Findings beyond the earlier audit**

1. `textSecondary` failed AA on the light **selection** fill (4.23) and the light **code surface**
   (4.46). `#6B6B6B` is the smallest change that clears every light ground (4.55 worst case), and it
   still sits 3.94:1 away from primary ink, so the two levels stay distinct.
2. The Increase Contrast disabled value first drafted (`#B0B0B0` dark) was only 2.17:1 from enabled
   white ink — it would have looked enabled. Shipped `#8A8A8A` (3.45:1) instead; the test now guards it.
3. Default separators are 1.25 / 1.59 — decorative hairlines, acceptable because rows are separated by
   position and spacing too. Under Increase Contrast they become real boundaries (≥ 3:1).

**Not established by these numbers:** VoiceOver correctness, focus order, text over translucent bars,
and anything that depends on a screen actually using the right role. Those are B3–B7 checks.

---

## 4. Typography

One role table, both platforms. Every role is a text style, so iPhone follows Dynamic Type and Mac
follows its own scale. Measured system sizes: iOS largeTitle 34, title 28, title2 22, title3 20,
body 17, subheadline 15, caption 12; macOS largeTitle 26, title3 15, body 13, subheadline 11, caption 10.

| Role | Style | iPhone | Mac | Notes |
|---|---|---:|---:|---|
| `pageTitle` (`homeTitle` alias) | largeTitle bold | 34 | 26 | Mac `.largeTitle` equals today's literal 26 page headers |
| `groupTitle` | title3 semibold | 20 | 15 | |
| `sectionLabel` **new** | subheadline semibold | 15 | 11 | Equals today's 15 / 11 labels, minus tracking and caps |
| `noteTitle` | body semibold | 17 | 13 | |
| `noteBody` | body | 17 | 13 | Protected titleless-row rule unchanged |
| `preview` / `supporting` | subheadline | 15 | 11 | |
| `editorTitle` | **title semibold** | **28** | (title field 26 bold) | Was title2 22 = the H1 |
| `editorBody` | body | 17 | 13 | |
| `dateLabel` | caption semibold | 12 | 10 | |
| `caption` | caption | 12 | 10 | |
| `action` **new** | body semibold | 17 | 13 | Primary button |
| `textAction` **new** | subheadline semibold | 15 | 11 | Quiet text action |
| `code` **new** | body monospaced | 17 | 13 | |
| `timer` **new** | body, tabular digits | 17 | 13 | |
| `wordmark` **new** | largeTitle serif | 34 | 26 | The only serif |

**Note title vs first heading.** iPhone was title2 22 semibold for both. The title is now `.title1`
28 semibold over a 22-pt heading over 17-pt body (6 pt and 5 pt steps). Mac already had a 26-bold
title over a 17-pt heading. The change is in the `UITextField` font only: stored text, rich-text
behaviour, undo, and caret logic are untouched, and the field sizes itself from the font
(`NotePageView.fittingHeight`). `DesignSystemTokenTests.editorTitleIsLargerThanTheFirstHeading`
pins it.

**Capped scaling.** `dsScaledFont(size:relativeTo:maxSize:weight:design:)` follows Dynamic Type but
stops at a cap (Cushn's `ScaledTitleFont` idea, re-implemented). Intended for glyphs inside fixed
frames (voice capsule, header controls) and display titles. Not yet adopted.

**Mac fixed sizes.** 76 `.font(.system(size:))` calls remain in feature code. B1 adds the roles they
map to; migrating them is screen work (B6). Where the role equals today's literal (26 → `pageTitle`,
13 → `body`, 11 → `sectionLabel`/`supporting`), migration is pixel-identical; 12, 14, 20, and 22 have
no exact Mac style and need a per-site decision.

---

## 5. Geometry

| Token | Value | Origin | Note |
|---|---:|---|---|
| `DSSpacing.s1…s16` | 4, 8, 12, 16, 20, 24, 32, 40, 48, 64 | As Told | Unchanged |
| `screenH` | 20 | As Told = Cushn `inset` | iPhone margin |
| `rowVertical` | 12 | Both | |
| `rowInternal` | 4 | As Told | Title → preview |
| `sectionTop` / `sectionLabelBottom` | 16 / 8 | As Told | Codifies today's `LibrarySectionHeader` |
| `readingColumn` | 800 | As Told | Mac page column 880 via `MacPage` (40 gutters) |
| `DSLayout.touchTarget` | 44 | Cushn | Every iPhone control's hit area |
| `DSLayout.headerGlyph` | 36 | As Told | Visible plate inside the 44 |
| `DSLayout.primaryButtonHeight` | 50 | Cushn | iPhone |
| `DSLayout.macControlHeight` | 30 | As Told | Mac pill and icon hit area |
| `DSLayout.macSidebarWidth` | **270** | As Told, protected | Now the one definition `MacRootView` reads |
| `DSLayout.hairline` / `DSInteraction.borderWidth` | 0.5 / 1 | As Told | Row separators / surface outlines |
| `DSRadius.control` | 6 | As Told literal | Mac controls (replaces 6, 7) |
| `DSRadius.small` / `medium` / `large` | 8 / 12 / 18 | As Told | Cushn's 12 = `medium`; its 14 and 16 deliberately not added |
| Capsule | shape | As Told | Voice capsule, back link |

**Not copied from Cushn:** its `group` 28 (off As Told's scale and not needed by the current Home
rhythm), its 14 / 16 / 18 radius spread, fixed sheet detent heights, the month header and tab layout.

---

## 6. Component standards

Implemented as styles where marked; the rest is the spec B2 builds to.

| Component | Standard | State |
|---|---|---|
| **Primary action** | `accent` fill, `onAccent` label in `action`; iPhone min 50 tall, 24 sides, radius 12; Mac 30 tall, 16 sides, radius 6; pressed 0.85 opacity; disabled → `selection` fill + `controlDisabled` label | `DSPrimaryButtonStyle` |
| **Text action** | `textAction`, `textPrimary`; `destructive` when the button's role is destructive; iPhone 44 × 44 minimum; pressed 0.6 | `DSTextButtonStyle` |
| **Icon button** | Neutral glyph unless it is one of the four function controls; iPhone 44 hit area, `title3` medium glyph; Mac 30 hit area with `selection` hover plate (radius 6); caller supplies the VoiceOver label | `DSIconButtonStyle` |
| **Row press** | Background `surfaceSubtle` only while pressed; text keeps full contrast; rows flat | `DSRowPressStyle` |
| **Section header** | `sectionLabel`, sentence case, `textPrimary`, no accent, `.isHeader`; 16 above, 8 below | Spec (B2 replaces `LibrarySectionHeader`, `SettingsSectionHeader`) |
| **Note and folder rows** | Protected `NoteRow` rules unchanged; folder icon neutral, name `noteTitle`. ~~count `caption` `textSecondary`~~ — withdrawn in B3: a count on Home is a statistic, which RULES.md §1 forbids | Spec |
| **Feedback banner** | One component for Save failure and Undo: `surfaceSubtle`, radius 12, `supporting` text, `DSTextButtonStyle` action, no heavy shadow; transition through `dsAnimation` | Spec |
| **Settings rows** | Neutral glyph, no filled tile; `body` label, `textSecondary` value; native `Toggle` with a real label (not `Toggle("")` + `labelsHidden`), graphite tint | Spec |
| **Sheets** | Short forms (New Folder, Move) as content-sized native sheets, Cancel / confirm in the toolbar, `.large` at accessibility sizes, discard protection only when something can be lost | Spec (decided 2026-11-08) |
| **Dialogs** | Destructive confirmations are alerts that state the consequence; destructive button uses `role: .destructive` | Spec |

---

## 7. Compatibility decisions

| Decision | Why |
|---|---|
| Every existing accessor kept except three with zero readers (`sidebar`, `DSRadius.xl`, `DSMotion.spring`) and `Font.ds.screenTitle` (zero readers) | Screens keep compiling and rendering unchanged |
| `textTertiary` kept with its default value, marked legacy, given Increase Contrast variants | Changing it globally would restyle 39 call sites at once; screen-by-screen triage is B3–B6 |
| `homeTitle` kept as an alias of `pageTitle` | One live caller (`CalendarPage`) |
| `LibrarySectionHeader`, `SettingsSectionHeader`, `IconTile`, `MacTint` unchanged, with Pending notes | Their visible change belongs to B2/B4/B6 |
| New button styles are unadopted | B1 defines; B2 migrates |
| **Visible change 1:** `textSecondary` light `#707070 → #6B6B6B` | Accessibility fix; ~2 % darker, every secondary label in Light |
| **Visible change 2:** iPhone editor title 22 → 28 pt | Explicitly requested in B1.2 |
| **Visible only under Increase Contrast:** grey text, separators, borders, light sage and terracotta | Accessibility |

---

## 8. Tests and builds

Commands used scratch DerivedData under the session scratchpad. Full suites were not rerun, by
instruction. Logs: `evidence/b1/`.

| Run | Destination | Result |
|---|---|---|
| Focused iOS tests: `DesignSystemTokenTests`, `BlockGeometryTests`, `StructuredLayoutTests`, `StructuredTextViewAccessibilityTests`, `ChecklistHitTargetTests`, `ChecklistCircleTests` | iPhone SE simulator (iOS 26.3) | **61 tests in 6 suites passed**, TEST SUCCEEDED (`evidence/b1/ios-focused.log`) |
| `DesignSystemTokenTests` rerun after isolating the trait helpers to the main actor (removed 2 Swift 6 warnings) | iPhone SE simulator | **15 tests passed** (parameterized over 4 appearances), 0 warnings from design-system or test files (`evidence/b1/ios-tokens-rerun.log`) |
| `AsToldMac` Debug build | macOS | **BUILD SUCCEEDED**, no warnings from design-system files (`evidence/b1/mac-build.log`) |
| Mac unit / UI tests | — | **Not run** (Mac automation authorization; owner instance policy) |

---

## 9. Baseline screenshots

iPhone 17 Pro Max, iOS 26.3, on a **new, dedicated simulator** (`AsTold-B1-Baseline`) so that
`-resetStore` could not touch any existing simulator's data. Launched with `-hasCompletedWelcome YES
-resetStore` and the built-in demo seeds only (`-seedShowcaseNotes`, `-seedStructuredDemo
-openSeededNote`, `-openCalendar`, `-openTheme`). No private notes or recordings. Status bar pinned to 9:41.
These show the B1 state and are the "before" for B2 onward.

| Screen | Light | Dark |
|---|---|---|
| Home (library) | `evidence/b1/screenshots/home-light.png` | `home-dark.png` |
| Editor (structured demo) | `editor-light.png` | `editor-dark.png` |
| Calendar | `calendar-light.png` | `calendar-dark.png` |
| Theme setting | `theme-light.png` | `theme-dark.png` |

**Observed in the baselines**

- Editor: "Yellowstone notes" (title, 28) sits clearly above "Why winter feels different" (H1, 22),
  which is above "What to pack" (subheading, 17 semibold). The title/H1 collision is resolved.
- Home: the **FOLDERS** label is sage and **NOTES** is slate, in tracked capitals. That breaks the
  accent policy (accent on a section label). B2.1 fixes it; it was already like this before B1.
- Home header: five glyph controls with their function accents, as the policy allows.

**Mac screenshots were not taken.** That would mean launching app copies through automation, and
the Mac UI-automation path was off limits in this batch.

---

## 10. Unresolved design choices

0. **Home section-label tints** (sage FOLDERS, slate NOTES): B2.1 should make them neutral, as the decision says. Listed here because the change is visible.
1. **`textTertiary` triage outcomes** per call site (39): most become `textSecondary`; a few
   (placeholders, disabled states, the Settings hairline) need a look in place.
2. **Placeholder text.** System placeholder grey vs `textSecondary`. The title placeholder is set in
   `NotePageView`; decide in B3.
3. **`MacTint.folder`** (sage) — align to slate and make folder rows neutral (B6 default).
4. **Mac fixed sizes with no exact style** (12, 14, 20, 22) — nearest role or a justified exception.
5. **`groupedCanvas` equals `canvas`.** Kept as a role; whether the library should ever get its own
   ground again is open.
6. **Dark `surfaceSubtle` equals `surface`** (`#171717`). A banner on a dark grouped surface would not
   separate from it; B2 should check the banner placement before choosing a different dark step.
7. **Accent Increase Contrast for slate and violet** — not needed (both ≥ 5.76 in Light), not added.
8. **Mac focus treatment.** `DSInteraction.focusRingWidth` exists but `.plain` button styles don't draw
   the system ring; B6 must decide native ring vs token ring per control.

---

## 11. Proposed B2 migration plan (not started)

| Step | Work | Acceptance |
|---|---|---|
| B2.1 | `DSSectionHeader` replaces `LibrarySectionHeader` and `SettingsSectionHeader` (sentence case, neutral, no tile) | Four header variants become one; iPhone Home and Mac sidebar screenshots compared to `evidence/b1` |
| B2.2 | `DSBanner` unifies `SaveFailureBanner` and `UndoBanner` (no shadow, `surfaceSubtle`, text action) | Retry and Undo identifiers unchanged; UI tests that tap them still pass |
| B2.3 | Adopt `DSIconButtonStyle` for Home header controls and the voice capsule buttons | 44-pt targets; Home accessibility audit (AT-011) passes |
| B2.4 | Adopt `DSTextButtonStyle` / `DSPrimaryButtonStyle` for Welcome Continue, banners, short-form sheets | One implementation per role |
| B2.5 | Adopt `DSRowPressStyle` on note and folder rows | Text never dims on press; row VoiceOver unchanged |
| B2.6 | Short-form sheet component for New Folder (content-sized, toolbar actions, `.large` at AX sizes) | No unsaved-text loss on swipe |
| B2.7 | Route existing `.animation(DSMotion…)` calls through `dsAnimation` | 15 call sites; Reduce Motion on → no movement |

Each step: focused tests plus light/dark screenshots against the B1 baselines. `textTertiary` triage
rides along with the screen that owns each call site (B3–B6), not B2.
