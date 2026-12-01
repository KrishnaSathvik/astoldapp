# Cushn Design Reference for As Told

2026-11-08. Read-only comparison of the current `cushn-ios` code with the current As Told code. No application source, token, asset, or test changed in either project, and no test suite ran. Nothing here is approved for implementation.

**Companion report:** [`LOCAL_AUDIT.md`](./LOCAL_AUDIT.md). Its correctness and privacy repairs come first.

**Evidence labels**

| Label | Meaning |
|---|---|
| **[Observed]** | Read directly in source, asset JSON, or an existing screenshot |
| **[Verified]** | Measured or calculated during this audit (contrast ratios, source counts) |
| **[Inferred]** | Reasoned conclusion, not directly proven |
| **[Proposed]** | Recommendation for As Told. Not implemented or approved |

**Projects inspected [Verified]:** `/Users/krishnasathvikmantripragada/iOS apps/cushn-ios` on `main` at `7f9c622`, clean tree, 45 Swift files, 7,210 lines, iOS 18 minimum, iPhone only. As Told is the sibling folder `as told`, on `feat/astold-unified-mac-ios`.

**Limits.** Cushn's tests were not run, so any statement about Cushn's accessibility is about code and existing test files. No VoiceOver session was performed on either app. No new screenshots were taken. Existing Cushn screenshots span several build dates: `m59-promax.png` shows neutral section headings and a `…` button, while `m59-promax-dark.png` shows gold headings without it. Where a screenshot and the code differ, the code wins. **Cushn has no Mac target, so every Mac recommendation is derived from As Told's own rules and platform conventions, not from Cushn.**

---

## 1. Executive design findings

1. **[Observed] Cushn's cohesion comes from a small vocabulary used everywhere, more than from any particular values.** Its screens name a role (`CushnFont.rowTitle`, `CushnColor.secondaryText`), and the same 44-pt, 20-pt-margin, flat-row rules recur on every tab.
2. **[Verified] The two apps are closer in token values than expected.** Both are San Francisco on white or near-black, with 20-pt margins and 12-pt row padding. As Told's gap is **adoption and accessibility behaviour**, not its palette or scale.
3. **[Verified] As Told's largest typography gap is on Mac:** 50 fixed `.system(size:)` calls against 4 uses of its type tokens, across 10 distinct sizes. Cushn has 15 raw font calls in the whole app, nearly all scaled or justified.
4. **[Verified] Cushn solved three things As Told has not:** text contrast (two text levels, both AA; As Told's third level is 2.52:1), Reduce Motion (0 references in As Told), and accessibility-size layout (27 `isAccessibilitySize` branches against 0).
5. **[Proposed] Recommended direction: B, Monochrome + Purposeful Accents,** disciplined by Cushn's rule that an accent never carries text it cannot support. As Told's identity stays in its neutral writing surfaces, the feather and serif wordmark, and its note-row hierarchy.
6. **Cushn is a reference, not a flawless standard.** [Verified] It has only 5 spacing tokens, 178 lines of literal geometry, and no radius or motion tokens. Its gold toggle is 1.63:1 on white unless Increase Contrast is on. As Told is ahead on token breadth.

---

## 2. Cushn's current design architecture

**[Observed]** The whole system is small and concentrated:

| Layer | Location | Role |
|---|---|---|
| Color, spacing, type | `Cushn/DesignSystem/Tokens.swift` (176 lines) | `ColorToken`, `CushnTokens`, `CushnColor`, `CushnSpacing`, `CushnFont`, title modifiers |
| Brand layer | `Cushn/DesignSystem/CushnBrandTheme.swift` | Four logo treatments, `CushnPrimaryButtonStyle`, `CushnMark` |
| Shared components | `Cushn/DesignSystem/Components/` | `MonthHeader` (also `CushnTextButton`, `SettingsLogoButton`, `MonthPickerSheet`), `PaymentRowView` (also `RowPressStyle`, list modifiers), `StatusCircle`, `PaymentIcon` |
| Stated intent | `design/DESIGN_SYSTEM.md`, `design/BRAND.md` | "Lightweight native utility, quiet confidence and list-first density" |

**How color is built [Observed].** Colors are defined in code, not the asset catalog, through `ColorToken` (`Tokens.swift:4-22`). Each token holds light and dark values plus optional **Increase Contrast** variants, resolved through `UIColor` traits. The catalog holds only `AccentColor` (#111111 / #F7F7F7) and `LaunchBackground`.

As Told's asset-catalog approach is equally valid and also supports high-contrast appearances, so this mechanism should not be copied.

**Discipline [Verified].** 93 `CushnFont` uses against 15 other `.font` calls. Most exceptions are scaled by design, such as `StatusCircle.swift:14` using a `@ScaledMetric`.

---

## 3. Typography analysis

### Cushn roles [Observed, `Tokens.swift:128-176`]

| Role | Definition | Default size | Uses [Verified] | Used for |
|---|---|---:|---:|---|
| `cushnHeroAmount()` | Scaled 40, capped 64, bold, tabular | 40 | | The one large figure |
| `cushnScreenTitle()` | Scaled 31, capped 56, bold | 31 | | Month title |
| `headline` | `.title` bold | 28 | 1 | Onboarding |
| `sectionTitle` | `.title3` semibold | 20 | 8 | Section headings |
| `metric` | `.headline` | 17 | 4 | Figures under a label |
| `rowTitle`, `rowAmount` | `.body` medium | 17 | 7, 1 | What a list is scanned by |
| `body` | `.body` | 17 | 12 | |
| `action` | `.body` medium | 17 | 2 | Text buttons |
| `groupTitle` | `.subheadline` semibold | 15 | 8 | Headings inside forms and sheets |
| `supporting`, `supportingEmphasis` | `.subheadline`, medium | 15 | 20, 5 | Supporting labels |
| `secondary` | `.footnote` | 13 | 23 | Dates and captions |
| `glyph` | `.footnote` semibold | 13 | 7 | Small icon-button glyphs |

### What creates Cushn's hierarchy

- **[Observed] San Francisco only**, no tracking, no uppercase. Hierarchy comes from size and weight.
- **[Observed] Title sizes are capped.** `ScaledTitleFont` (`Tokens.swift:152-166`) uses `@ScaledMetric` with a `min()`, so a title grows with Dynamic Type but cannot overflow a phone. This is its most transferable typography idea.
- **[Observed] Tabular figures on numbers:** 22 `monospacedDigit` uses, including the year stepper and counts.
- **[Observed] Row truncation adapts:** name `lineLimit` 2, or 4 at accessibility sizes (`PaymentRowView.swift:71`).
- **[Observed] Wrapping is planned.** `ViewThatFits` moves the month title onto its own line before anything truncates (`MonthHeader.swift:23-40`).
- **[Observed] iPhone size differences are handled through text size and layout, not per-device font tables.** Calendar spacing adapts through `CalendarGrid.weekSpacing` (6 to 24 pt).

### As Told today [Verified]

| Area | State |
|---|---|
| iOS tokens (`Typography.swift:7-24`) | largeTitle bold, title bold (unused), title3 semibold, body semibold, body, title2 semibold, subheadline, caption semibold, caption |
| iOS adoption | 67 `.font(.ds.*)` uses against 19 fixed sizes in `Features/`, 13 of them in `VoiceCapsule.swift` |
| Mac adoption | 4 `.font(.ds.*)` uses against 50 fixed sizes |
| Size histogram, Mac + Features | 8, 10, 11 (×8), 12 (×12), 13 (×23), 14 (×4), 15 (×8), 16, 17, 18, 20, 22, 26 (×4), 32 |
| `@ScaledMetric` | 0 |
| `isAccessibilitySize` | 0 |
| `monospacedDigit` | 2 |

**Real collisions [Observed]:** editor title and first heading are both title2 semibold (`StructuredTextRendering.swift:70,91`). Page titles have three sizes for one role: 26, 22, and largeTitle.

---

## 4. Palette and semantic color analysis

### Cushn roles [Observed, `Tokens.swift:24-49`; contrast Verified]

| Token | Light | Dark | Role | Contrast L / D |
|---|---|---|---|---|
| `canvas` | #FFFFFF | #111111 | Main ground; dark is deliberately not pure black | |
| `surface` | #F5F5F5 | #1B1B1B | Strips, cells, sheet backgrounds, Settings ground | |
| `primaryText` | #111111 | #F7F7F7 | Content; also the *selected* fill | |
| `secondaryText` | #6E6E6E | #A0A0A0 | The **only** second text level | 5.10 / 7.22 |
| `hairline` | #EAEAEA | #2D2D2D | Separators | |
| `track` | #D4D4D4 | #3C3C3C | Unfilled bars | |
| `openCircle` | #8E8E8E | #707070 | Unconfirmed status ring | 3.28 / 3.81 |
| `mutedMark` | #7A7A7A | #8A8A8A | Skipped marks | |
| `attention` | #8A5A00 | #D9A441 | Past due, always with text | 5.93 / 8.40 |
| `heading` | #8A6100 | #F4C542 | Section headings | 5.54 / 11.61 |
| `destructive` | #B3261E | #FF6B60 | Remove actions | 6.54 / 6.77 |
| `brandGold` | #F4C542 | #F4C542 | **Fill only, never text** | 1.63 on white |
| `dayLoad*` | green, amber, red | | Calendar dots by count | |

**Increase Contrast variants exist** for secondary text (#3C3C3C / #D0D0D0), hairline, track, open circle, muted mark, heading, and gold.

### What is worth learning

- **[Observed] Selection is ink, not color.** A selected month or day is a `primaryText` fill with `canvas` text, and today is a stroked ring (`MonthHeader.swift:239-246`, `CalendarTabView.swift:177-183`). As Told's calendar already does the same.
- **[Observed] Color limitations are written beside the token.** `brandGold` says "A fill behind or beside ink, never text."
- **[Observed] Status never relies on color.** `StatusCircle` uses three different shapes.
- **[Observed] Hardcoded colors are rare:** `Color(hex: 0x111111)` for ink on gold (`HomeView.swift:125`), the brand palette, and the fallback icon pairs.

### As Told today [Verified from colorsets]

| Token | Light | Dark | Contrast L / D | Issue |
|---|---|---|---|---|
| canvas, groupedCanvas, sidebar | #FFFFFF | #000000 | | Three identical grounds; `sidebar` unused |
| surface | #FFFFFF | #171717 | | In light, equals canvas |
| separator, border | #E6E6E6 | #303030 | | Identical pair |
| selection | #EDEDED | #2A2A2A | | |
| textPrimary | #000000 | #FFFFFF | 21 / 21 | |
| textSecondary | #707070 | #A3A3A3 | 4.95 / 8.33 | Sound |
| **textTertiary** | #A3A3A3 | #707070 | **2.52 / 4.24** | 39 references, many real text |
| accent, calendarAccent | #171717 | #F5F5F5 | | Graphite |
| link | #404040 | #C4C4C4 | 10.37 / 12.04 | |
| sage `iconCalendar` | #4E8A76 | #86BCA9 | **4.02** / 9.78 | Fails as text in light |
| slate `iconCompose` | #314D63 | #8AA9BE | 8.85 / 8.50 | |
| terracotta `iconProfile` | #BE6E52 | #D99C84 | **3.79** / 9.04 | Fails as text in light |
| violet `iconVoice` | #6B5E93 | #A99BD1 | 5.76 / 8.30 | |

All four tints clear 3:1 for icons on canvas. Sage and terracotta do not reach 4.5:1 for small text. **No `destructive` token exists**, and there are no high-contrast variants.

---

## 5. Spacing and geometry measurements

| Measure | Cushn [Observed] | As Told [Observed] |
|---|---|---|
| Spacing tokens | `inset` 20, `rowVertical` 12, `touchTarget` 44, `iconSize` 32, `group` 28 | 4, 8, 12, 16, 20, 24, 32, 40, 48, 64; `screenH` 20; `readingColumn` 800 |
| Literal geometry | 178 lines [Verified] | 162 lines in 34 files |
| Most common literal stacks | 0, 2, 4, 6, 8, 10, 12 | Mixed |
| Screen margin | 20 | 20 in editor; 16 or 20 in lists; 40 on Mac pages |
| Row vertical padding | 12 (5 compact) | 12 |
| Row internals | 12 icon gap, 2 title-to-subtitle | 4 title-to-preview |
| Section spacing | `listSectionSpacing(4)` Home; 16 detail sheet; group 28, +4 or +16 on Overview | 16 before label, 8 after |
| Touch target | 44 token, used everywhere | No token; Home 36 and 40, voice 32 |
| Radii | 12 (cells, strips), 14 (primary button, prompt), 16, 18 (onboarding); no token | 8, 12, 18, 24 tokens; literals 6, 7, 10, 28 |
| Primary button | 50 min height, 24 horizontal, radius 14, 0.85 opacity pressed | Mac pill height 30; iOS Continue button separate |
| Calendar | Circle 38 scaled to 46 max; week gap 6 to 24; grid share 0.56 | Day size 36 or scaled; dots 4.5 |
| Detents | `.height(440)`, `.height(640)`, `.medium`, content-measured; `.large` at accessibility sizes | One detent use; 5 full-screen covers |

**Deliberate in Cushn [Observed]:** 20-pt inset, 44-pt targets, flat rows, section insets, and accessibility-size detents. These have comments explaining why.

**One-off or drift in Cushn [Inferred]:** radii 12, 14, 16, and 18 for similar surfaces; spacing arithmetic such as `group + 16`; a fixed `.height(640)` detent chosen specifically for one sheet.

**Scroll and keyboard [Observed]:** `scrollDismissesKeyboard(.interactively)` and `.scrollBounceBehavior(.basedOnSize)` on the editor; opaque backing behind sticky headers (`HomeView.swift:372`).

---

## 6. Reusable component inventory

"Adaptable" means the underlying pattern, after confirming its implementation. No Cushn file should be copied.

| Component | Source | Design properties | Adaptable to As Told? |
|---|---|---|---|
| `ColorToken` | `Tokens.swift:4` | Light, dark, optional high contrast | **Idea only.** Use asset high-contrast appearances |
| `ScaledTitleFont` | `Tokens.swift:152` | Scales and caps | **Yes.** Page and month titles, voice capsule |
| `CushnTextButton` | `MonthHeader.swift:109` | Text with whole 44-pt target | **Yes**, as a quiet text action |
| Icon button recipe | `HomeView.swift:140-147` | Glyph, 44 min frame, `contentShape` | **Yes.** Direct fix pattern for AT-011 |
| `CushnPrimaryButtonStyle` | `CushnBrandTheme.swift:82` | Min 50, radius 14, pressed opacity, width modes | **Yes** for iOS; drop brand colors |
| `RowPressStyle` | `PaymentRowView.swift:100` | Tints background only, text keeps full opacity | **Yes.** Suits note rows |
| `cushnListRow`, `cushnSectionHeaderInsets` | `PaymentRowView.swift:107-120` | Shared insets, flat rows, full-width separators | **Yes**, as shared list modifiers |
| `SectionHeader` | `HomeView.swift:308` | Title, count, menu, add, one VoiceOver heading with actions | **Partly.** VoiceOver structure yes; drag and reorder no |
| `MonthHeader` | `MonthHeader.swift:10` | `ViewThatFits`, scroll vs pinned switch | **Pattern only.** As Told has no month-first Home |
| `MonthPickerSheet` | `MonthHeader.swift:159` | 3-column grid, detents, adjustable action | **Not needed.** Not a current feature |
| `PaymentRowView` | `Components/` | Row, trailing status, accessibility-size restack | **Restack idea only.** Note rows have protected rules |
| `StatusCircle` | `Components/` | Shape carries state; symbol replace; haptic | **Yes** for checklist-state principle only |
| `PaymentIcon`, fallback palette | `Components/`, `Tokens.swift:53` | Brand art or colored tiles | **No.** Decorative color for a finance list |
| `ReviewStrip`, `CoachMark` | `ReviewViews.swift`, `CoachMark.swift` | Surface well, radius 12, 44-pt dismiss | **Strip layout yes** for banners; first-use coaching no |
| Empty state | `HomeView.swift:390` | Mark plus one sentence | **Yes**; As Told is already close |
| Form headers | `SettingsView.swift:138` | Semantic `groupTitle`, `textCase(nil)` | **Yes**, without gold |
| Destructive flow | `PaymentDetailSheet.swift:79-99` | `Label` with destructive token, alert | **Yes** |
| Editor sheet | `PaymentEditorView.swift:5-24,148` | Content-height detent; discard protection | **Yes** for short forms such as New Folder |
| Toggles | `SettingsView.swift:72` | Native, gold tint | **Native yes**, graphite tint |

---

## 7. Layout and navigation observations

**[Observed] Cushn:**

- A three-tab `TabView` with Settings as a sheet from the logo. Each tab owns its `NavigationStack`.
- A custom header in the safe area with a hidden navigation bar, shared so titles match across tabs.
- At accessibility sizes or in landscape, `monthHeaderScrolls` moves the header into the list and uses the toolbar for actions (`RootView.swift:17`).
- Everything is a sheet from a list. Pending routes wait for open sheets so unsaved typing is never interrupted (`HomeView.swift:88-99`).

**As Told must not inherit this structure.** Its iOS library is one stacked destination with a five-control header, and its Mac app is two fixed panels. **[Proposed]** Keep both. The transferable ideas are the switch from pinned to scrolling header at large text, and never presenting over unsaved work.

---

## 8. Interaction and accessibility observations

| Behaviour | Cushn | As Told |
|---|---|---|
| Reduce Motion | **Implemented** across animations, and through `.identity` for symbol transitions [Observed] | **0 references** [Verified] |
| Animation values | Mostly easeInOut 0.2, 0.25; literals, no token | `DSMotion` 0.16, 0.25, spring (unused) |
| Haptics | `.selection` on status change only [Observed] | Voice phase changes only |
| Row press | Background tint only | Native or none |
| Disabled | Secondary color plus `.disabled` | Tertiary at 2.52:1 on some controls |
| Destructive | Alert with a specific consequence: "Remove from December onward? November and earlier months stay…" | Mix of alert and `confirmationDialog` |
| Dialog choice | Comment: on iOS 26 a dialog popover "has no Cancel and cuts off this text at large sizes" (`PaymentDetailSheet.swift:90`). **Not independently verified** | `confirmationDialog` for Delete Folder (`LibraryNotesList.swift:96`) |
| Unsaved sheet | `interactiveDismissDisabled(hasChanges)` with Discard | 0 uses; covers avoid it |
| Errors | One global "Couldn't save" alert | Banners, by design |
| Announcements | `AccessibilityNotification` for coach marks | Not measured |
| VoiceOver grouping | `.ignore` row labels; independent status action; custom Move Up/Down | Strong note-row speech; hints 33 uses |
| Adjustable | Month title flick | Not used |
| Accessibility-size layout | 27 branches; removes icons, restacks, changes detents | 0 branches |
| Audits in test code | `performAccessibilityAudit` in 5 places. **Not run here** | One Home audit, currently failing (AT-011) |
| Mac hover, focus | N/A | `onHover` 10, `keyboardShortcut` 15, `focusEffect` 1; focus-ring token unused |

**Cushn weaknesses in its own largest-text screenshots [Observed, `m59-se-largest-text.png`]:** "Subscrip-tions" breaks mid-word, and rows pass under the tab bar. These are the normal limits of AX5, and show that the pattern is not perfect.

---

## 9. Cushn versus As Told comparison

| Area | Cushn | As Told | Proposed direction |
|---|---|---|---|
| Typography | 12 roles plus 2 capped titles, near-total adoption | 10 roles; iOS adopts them, Mac does not | **Adapt:** one role table for both platforms; add capped scaling |
| Colors | Near-neutral, one gold, text-safe roles | Neutral, four tints, unsafe third text level | **Preserve identity;** fix text roles; no gold |
| Spacing | 5 semantic tokens | 10-step scale, no semantic aliases | **Consolidate:** keep the scale, add touch target and row aliases |
| Layout | Tabs, month header, sheets | Single iOS stack; 2-panel Mac | **Keep As Told's;** borrow scroll-at-large-text |
| Buttons | Four recipes | Variants per screen, 36 to 40 pt targets | **Standardize** on four roles |
| Lists | Flat, separators, `RowPressStyle` | Flat, protected title rule | **Adapt** press and insets only |
| Navigation | Tabs plus sheets | Stack; Mac Back link | **Preserve** |
| Sheets | Content-height, Cancel/confirm | Full-screen covers for small tasks | **Refine** short forms, with owner approval |
| Dark mode | #111111 canvas, per-role values | #000000, hand-picked | **Keep true black;** add a usable surface step |
| Accessibility | High-contrast values, Reduce Motion, AX layouts | Good labels, but contrast, target, and motion gaps | **Repair** |

---

## 10. Three design directions

| Criterion | A. Quiet Monochrome | B. Monochrome + Purposeful Accents | C. Editorial Minimalism |
|---|---|---|---|
| Usability | Good; relies on symbol and position | **Best:** adds fast recognition of five header controls | Good reading; adds no function |
| Platform consistency | Strong | **Strong** if the accent map is shared | Harder on Mac at 13-pt chrome |
| Accessibility | Simplest | Good **if accents stay off small text** | Depends on type sizes |
| Existing rules | Conflicts with `RULES.md:667-672,912-915` | **Matches** RULES; Mac use needs narrowing | **Serif conflicts with `RULES.md:636`**, which forbids it as a UI font |
| Cost | Moderate: remove tints | **Lowest:** assets exist; narrowing plus text fixes | Highest: new hierarchy, rule change |
| Cohesion | High but flatter | **High**, after narrowing Mac | High but risks reading as a brand exercise |
| Cushn's support | Largely Cushn minus gold | Same structure: neutral base, restrained accent | Not supported; Cushn is SF-only |

### Recommendation [Proposed]: B, with C's restraint in the writing surface

The evidence supports B independently of the planning-chat preference:

- It requires no rule change on iPhone and the assets already exist.
- Cushn shows a neutral app can use one disciplined accent without looking decorated. Four muted tints need stricter limits than one, so the rule below is tighter than Cushn's.
- A would discard a working recognition aid. C needs a locked rule reversed for no functional gain, though its better title hierarchy can be taken without serif.

**The rule:** *An accent may color a control's glyph when the color identifies that control's function. It may not color text, content, rows, tiles, or section labels.*

---

## 11. Recommended As Told design system

Origin key: **C** directly from Cushn, **AT** already in As Told, **N** new recommendation. All values are [Proposed]. **Do not create these tokens until a design batch is approved.**

### Semantic color

| Role | Light | Dark | Origin | Rule |
|---|---|---|---|---|
| `canvas`, `groupedCanvas` | #FFFFFF | #000000 | AT | Unchanged. Merge or delete `sidebar` |
| `surface` | #FFFFFF | #171717 | AT | Elevated |
| `surfaceSubtle` | #F5F5F5 | #171717 | C light, AT dark | Banners, wells, pressed rows |
| `separator` | #E6E6E6 | #303030 | AT | Remove duplicate `border` after an audit of its uses |
| `selection` | #EDEDED | #2A2A2A | AT | |
| `textPrimary` | #000000 | #FFFFFF | AT | |
| `textSecondary` | #707070 | #A3A3A3 | AT | All readable supporting text |
| High-contrast secondary | #3C3C3C | #D0D0D0 | C | Via asset catalog |
| `controlDisabled` | #8E8E8E | #707070 | C values | **Replaces text use of tertiary.** 3.28:1, 4.24:1 on black |
| `accent` | #171717 | #F5F5F5 | AT | Toggles, selected state |
| `link` | #404040 | #C4C4C4 | AT | |
| `destructive` | #B3261E | #FF6B60 | C | Missing today |
| Sage / Calendar | #4E8A76 | #86BCA9 | AT | Glyph only |
| Slate / Compose | #314D63 | #8AA9BE | AT | Glyph only. New Note, New Folder |
| Terracotta / Profile | #BE6E52 | #D99C84 | AT | Glyph only |
| Violet / Voice | #6B5E93 | #A99BD1 | AT | Glyph only |

**`textTertiary`:** triage all 39 references. Readable text moves to `textSecondary`, and disabled or decorative use moves to `controlDisabled`. Placeholders should be checked against the system placeholder treatment at implementation. Two text levels follow Cushn, and avoid inserting an in-between grey that would flatten hierarchy.

**Calendar selection remains graphite** (AT, matches Cushn's ink selection). Sage stays on the Calendar control. Update `RULES.md:676-684`.

### Typography

| Role | iOS | Mac | Origin |
|---|---|---|---|
| Page title | `.largeTitle` bold | `.largeTitle` bold (26 today) | AT, unify 26, 22, largeTitle |
| Month title | `.title` bold, capped scaling | Same as page title | Cap from C |
| Editor title | `.title` semibold | Matching role | N, resolves heading collision; AT size family |
| Editor heading | title2 semibold (unchanged) | Matching role | AT |
| Editor body | `.body` | Current reading size | AT |
| Group or day heading | `.title3` semibold | `.headline` | AT |
| Section label | `.subheadline` semibold | `.subheadline` semibold | C mechanism, N |
| Note title | `.body` semibold | `.body` semibold | AT |
| Titleless excerpt | `.body`, secondary | Mac equivalent | **AT, protected** |
| Preview, supporting | `.subheadline` | `.subheadline` | AT |
| Caption, date | `.caption` | `.caption` | AT |
| Timer, counts | `monospacedDigit` | Same | C |

macOS text styles have their own sizes, so "same role" does not mean the same point size. [Inferred] Default macOS styles should sit close to today's 13-pt chrome, but each must be confirmed by rendering. Fixed sizes remaining after this work should be limited to symbol sizing inside a known frame.

**Section labels:** four variants become one component. I recommend sentence case over tracked capitals, following Cushn. This changes a visible, previously approved look, so it is an owner decision. If capitals stay, they should still use one semantic size and a text-safe color.

### Spacing, margins, width

| Token | Value | Origin |
|---|---|---|
| Existing 4-pt scale | 4 to 64 | AT |
| `screenH` | 20, applied to all iOS lists | AT |
| `rowVertical` | 12 | AT, C |
| `touchTarget` | 44 | C |
| `group` | 28 | C |
| Mac page padding | 40 | AT |
| Mac max page / reading column | 880 / 800 | AT |
| Mac sidebar | 270 fixed | **AT, protected** |

### Radius

| Token | Value | Origin | Replaces |
|---|---|---|---|
| `control` | 6 | AT literal | Mac 6, 7 |
| `small` | 8 | AT | 10 after review |
| `medium` | 12 | AT, C | Banners, wells, primary button |
| `large` | 18 | AT | Sheets, large surfaces |
| Capsule | Shape | AT | Voice capsule (literal 28) |

Remove `xl` if still unused.

### Icons and hit areas

| Use | Visible | Hit area | Origin |
|---|---|---|---|
| iOS header glyph | `.title3` medium, 36 | **44** | C recipe. With 16 gaps, the present 60-pt pitch is unchanged |
| iOS profile avatar | 40 | **44** | C recipe |
| Voice capsule buttons | 32 | **44** (within the capsule's layout) | C recipe |
| Mac toolbar | Current | Platform-sized, with hover and focus | AT |

**The iOS hit-area work belongs to Batch 6, not the design track.**

### Headers, rows, buttons

- **Page header:** one iOS and one Mac component. `MacPageHeader` exists; **[Proposed]** remove its tinted tile by default.
- **Note rows:** `NoteRow` rules unchanged: no card per note, no invented title. Add background-only press feedback and align Mac's two row types.
- **Folder rows:** neutral icon, primary name, secondary count.

| Button role | Treatment | Origin |
|---|---|---|
| Primary | Graphite fill, min 50, radius 12 | C structure, AT color |
| Text action | `.subheadline` medium, primary, 44 target | C |
| Icon action | Glyph with accent only if a listed control; 44 | C, AT |
| Destructive | `destructive` text with role, specific alert | C |

### Sheets, banners, states, motion

- **Short forms** (New Folder, Move): native sheet, content-height or medium detent, Cancel and Create in the toolbar, large at accessibility sizes. Today's full-screen form is a documented choice, so this needs approval.
- **Discard protection** only where something unsaved can be lost.
- **Destructive confirmations:** alert, with the consequence stated.
- **Banners:** one component, `surfaceSubtle`, radius 12, callout or subheadline text, 44-pt action. Unifies `SaveFailureBanner` and `UndoBanner`. The heavy Undo shadow should go.
- **States:** pressed is background tint, selected is `selection` or ink fill, disabled is `controlDisabled` plus `.disabled`, focus uses `DSInteraction.focusRingWidth` or the native ring.
- **Motion:** keep `fast` and `standard`. Add one Reduce Motion helper and use it everywhere. Remove the unused spring if nothing adopts it.
- **Responsive:** apply `ViewThatFits` and accessibility-size restacking to the header, capsule, and calendar; large detents at accessibility sizes.

---

## 12. Screen-by-screen recommendations

Priority: **H** high, **M** medium, **L** low. All [Proposed].

### iOS

| Screen | Recommendation | Priority |
|---|---|---|
| Welcome | Keep feather, serif wordmark, and copy. Adopt primary button structure | L |
| Library/Home | 44-pt targets (Batch 6). Section labels neutral. Row press. Header wraps or scrolls at large text | **H** |
| Folders | Neutral folder icons; same insets as Notes; `Move` as a sheet | M |
| Search | Secondary metadata, shared rows, one empty state | M |
| Note editor | Raise title above heading. Date line off tertiary. No new chrome; no Save or Done | **H** |
| Writing toolbar | Keep the single contextual island. Confirm 44-pt targets; violet stays only on voice | M |
| Calendar | Weekday labels off tertiary. Localized month format (AT-012). Consider Cushn's adaptive week spacing. No new iOS Today control (Batch 5 decision) | M |
| Voice | Replace 13 fixed fonts with capped scaled roles; 44-pt targets; tabular timer; Reduce Motion for waveform. **Do not touch capture logic** | **H** |
| Settings | Fix iCloud toggle alignment by replacing `Toggle("")` + `labelsHidden`. Unify section labels. Decide whether filled tiles remain | **H** |
| App Lock | Visual pass only after the bypass repair. Disabled states off tertiary | M, after repair |
| Sheets and dialogs | Native sheet pattern; alert with stated consequence | M |
| Empty states | One sentence and existing action. "No standalone notes" could be secondary | L |

### macOS

| Surface | Recommendation | Priority |
|---|---|---|
| 270-pt sidebar | **Keep fixed.** Section labels semantic and neutral; folder and note icons neutral | **H** |
| Two-panel workspace | **Keep.** Remove tinted page-header tiles by default | M |
| Notes and folders | Merge the two note-row excerpts (11 and 13 pt) | M |
| Editor | Same title-over-heading change, retaining the reading column | **H** |
| Calendar | Rerun the compact matrix after any change (LA-006) | M |
| Search | Shared row and empty state | M |
| Voice UI | Violet on voice control only; fixed sizes to roles. Release voice remains off until AT-009 is decided | L |
| Settings | Match iOS section-label decision; align tiles decision | M |
| Compact and expanded | Preserve Batch 4's layouts at 640×452 and 1180×788 | **H** |
| Keyboard, hover, focus | Apply focus treatment consistently, retain 15 shortcuts, and remove color-only hover states | M |

### Mac tint decisions for the visual phase

Per the owner's direction, these are for review, not bulk change.

| Current use | Location | Default proposal |
|---|---|---|
| Calendar and Settings pinned glyphs | `MacSidebarView.swift:134,139` | **Keep** |
| Voice and New Note glyphs | `:86,93`, `MacWritingToolbar.swift:85` | **Keep** |
| New Folder control is sage on Mac, slate on iPhone | `MacSidebarView.swift:64`, `HomeView.swift:204` | **Align to slate** |
| "Folders" and "Notes" labels (11-pt text) | `MacSidebarView.swift:63,83` | **Neutral** |
| Folder and note row icons | `:226,426` | **Neutral** |
| Start-row text in sage or slate | `:71,105` | **Neutral text;** glyph may stay |
| Page-header tiles | `MacWorkspaceView.swift:243`, `MacFolderView.swift:73` | **Neutral or removed** |
| Settings section tiles | `SettingsSection.swift:48-55` (also iOS) | **Owner decision** |
| Empty-workspace cards | `MacWorkspaceView.swift:108-116` | Keep glyph; neutral hover border |
| Back link and folder New Note | `MacBackLink` and `MacTintedButtonStyle` in `MacTheme.swift` | Neutral back link; New Note may stay slate |

---

## 13. iOS and macOS differences

| Aspect | iOS | macOS |
|---|---|---|
| Shared | Roles, palette, accent rule, radii, copy, note-row hierarchy | Same |
| Text scale | Dynamic Type, including accessibility sizes | System styles; window-based layout |
| Hit area | 44 pt | Platform control sizes with hover and focus |
| Primary structure | Single stack, sheets | Fixed sidebar and workspace; alerts and windows |
| Actions | Header glyphs, contextual toolbar | Sidebar headers, toolbar, menus, shortcuts |
| Feedback | Selective haptics | Hover, focus |
| Motion | Reduce Motion | Reduce Motion |

---

## 14. Proposed implementation batches

These follow correctness work in the owner's sequence: Protect, App Lock and voice, Batch 6, Mac lifecycle and save recovery, verification. **None has been started.**

| Batch | Scope | Acceptance criteria |
|---|---|---|
| **DS-0 Decisions and docs** | Section-label case, Settings tiles, `surfaceSubtle`, short-form sheets. Update RULES, `docs/03`, `docs/11`, `DSColor.swift:44-45` together | Docs agree; `README.md` §2 notes locked changes; no app behaviour changed |
| **DS-1 Color roles** | `destructive`, `surfaceSubtle`, `controlDisabled`, high-contrast values; triage `textTertiary`; remove tints from text | No text below 4.5:1 in either theme (large text 3:1); four tints appear only on listed controls; screenshot review in both themes |
| **DS-2 Type roles** | Role table across platforms; Mac fixed sizes to roles; capped scaling; editor title above heading | Mac fixed sizes limited to justified glyph cases; no truncation at 640×452; editor title visibly larger than H1; stored text unchanged |
| **DS-3 Components** | Section label, icon, text and primary buttons, row press, banner | Each role has one implementation; four header variants gone; both banners share one component |
| **DS-4 iOS screens** | Section 12 list | iPhone SE and Max, light and dark; targeted UI tests; accessibility audit passes for changed screens; AX5 has no clipped primary action |
| **DS-5 Mac screens** | Section 12 list, tint review | 640×452 and 1180×788, both themes; 270 sidebar and two panels unchanged; Batch 4 layouts preserved; ⌘ shortcuts unchanged |
| **DS-6 Motion and accessibility** | Reduce Motion, focus, AX layouts, Increase Contrast | All animations honor Reduce Motion; manual VoiceOver and keyboard pass recorded on real devices |

**Rules for every batch:** vertical slices, focused regression tests, full baseline at DS-6. No schema, sync, voice-capture, App Lock, or navigation-architecture edits.

---

## 15. Risks, trade-offs, and protected decisions

### Protected: do not change without owner approval

- Two Mac panels with a fixed 270-pt sidebar; no third panel, no floating New Note.
- Plain canonical text; no bold or italic, no unsupported rich text; no Save or Done in the editor.
- A note row's title rule; no card per note.
- Serif only in the wordmark (`RULES.md:636`).
- The verbatim voice contract, App Lock, persistence, sync, migrations, and all Batch 1 to 5 fixes.
- Batch 5's calendar policy, including no new iOS Today control.

### Do not transfer from Cushn

Golden yellow and gold section headings; random launch themes; colored fallback tiles and brand logos; month-first header and tabs; hero amounts and charts; coach marks; colored calendar dots; drag-to-reorder sections; logo-as-Settings.

### Risks

| Risk | Mitigation |
|---|---|
| Design work disturbs recently repaired editor or Mac layouts | Sequence after correctness; test each slice; Mac compact matrix |
| Editor title change affects text layout | Rendering-only change, regression around caret and undo |
| Mac semantic styles render differently than today | Render and compare before replacing in bulk |
| Removing tints reduces orientation on Mac | Review in place; the table above is a default, not a mandate |
| Moving covers to sheets exposes swipe-dismiss | Add discard protection or keep the cover |
| `RULES.md` and code disagree in the interim | DS-0 first |

### Decisions that need the owner

1. Section labels: sentence case (recommended) or tracked capitals.
2. Settings tiles: neutral, tinted glyph, or keep filled.
3. New Folder and Move: native sheets (recommended) or full-screen.
4. Whether `RULES.md` should formally adopt the accent rule in section 10.
