# Phase B7 — Final Design, Accessibility and Regression Verification

**Date:** 2026-11-24 · **Branch:** `feat/astold-unified-mac-ios` (HEAD `e0de210`, nothing committed or
staged) · **Builds on:** Phase A, B1–B6

B7 verifies B1–B6 together, repairs the defects it confirmed, and states what is finished and what
still needs hardware. It is not a redesign. No screen layout, navigation, App Lock, recording, sync or
persistence behaviour changed.

**Owner decisions applied:**
- the native blue Mac sidebar selection is kept;
- no Mac XCUITest on the everyday desktop;
- the two-panel Mac layout and fixed 270-pt sidebar are kept;
- confirmed defects come before speculation;
- no repeat of earlier screenshot audits.

All Phase A and B1–B6 work in the tree is preserved.

---

## 1. B1–B6 cross-platform acceptance summary

| Phase | Scope | Status after B7 | B7 regression evidence |
|---|---|---|---|
| B1 Design foundation | Roles, tokens, contrast, accent policy | **Accepted.** `textTertiary` now has **no readers** in app code (§2.2) | Full iOS unit suite, full Mac unit suite |
| B2 Components | Shared section header, buttons, row styles | **Accepted** | Full suites; `NavigationUITests`, `WritingHelpUITests` |
| B3 Library and editor (iPhone) | Rows, editor page, title, toolbar | **Accepted** | `StructuredEditorUITests`, `EmptyDraftHomeUITests` (now green), `DraftLifecycleUITests` |
| B4 Voice, Settings, App Lock, sheets | Capsule, recovery, Settings, lock, folder sheets | **Accepted.** One test fixture corrected for the 667-pt SE (§4.3) | `B4SurfacesUITests` 15/15 after the fix; voice recovery 3/3; voice retry 9/9; failed-save 3/3 |
| B5 Calendar and editor accessibility | AX calendar, wrapping title, selected toolbar, 48-pt sheet header | **Accepted.** B5's open item (list markers at AX5) is **fixed** (§2.1) | `B5SurfacesUITests` 7/7; `CalendarEditorAccessibilityTests` |
| B6 macOS | Accent policy, ink, focus, title rules | **Accepted.** B6's paste-caret caveat was **confirmed and fixed** (§2.3); Return-to-body **verified** through the real field | Full Mac unit suite 436/436; new hosted title tests |

**Cross-platform consistency** (from B5/B6 evidence; not recaptured):
- **Selected toolbar control:** the same inverted `accent` plate with an `onAccent` semibold glyph on
  both platforms. Measured 16.44:1 / 15.12:1 on iPhone and 17.93:1 / 19.26:1 on Mac (Light / Dark).
- **Section labels:** one `DSSectionHeader` role on both platforms.
- **Title hierarchy:** title > H1 > body on both. iPhone `editorTitle` is 28 semibold; Mac
  `pageTitle` is 26 bold, which is the Mac's own scale.
- **Mac sidebar selection:** stays native system blue (owner decision). It is AppKit's source-list
  highlight, and B7 does not change it.

## 2. Accessibility defects fixed

### 2.1 iPhone list markers at AX5 (B5 §7.1) — fixed

**Defect:** at Accessibility XXXL on a 375-pt iPhone:
- the number touched its words ("1.Anchorage");
- the checklist ring overlapped its words ("TestFlight").

Evidence: `evidence/b5/screens/before/se-ax5-light-editor-long-title-return.png`.

**Root cause:** the list gutter was a fixed **28 pt**, but every marker is drawn in the line's own
Dynamic Type font. At AX5 the ring is ~56 pt wide and "1." ~45 pt, yet the words still started at 28.

**Fix (rendering only; the source string and plain-text model are untouched).** In
`Core/Editor/StructuredTextRendering.swift`, `StructuredTextStyle.listIndent(for:numbers:)` measures
the gutter:
- the widest marker the note draws: the ring, the bullet, or the note's widest number ("10.",
  "100.");
- plus a gap of max(6 pt, ¼ of the body size);
- never less than 28 pt.

**One value for every list line in a note.** A list's words keep one edge from item 9 to item 10.
The styler, the caret's typing attributes (`BodyTextView.syncTypingAttributes`) and the drawn markers
all use the same value.

**Checkbox target.** The hit width (`checkboxLine(in:at:)`) is now never narrower than the gutter, so
the whole visible ring ticks. Before, only its first 44 pt did.

**Behaviour by size:**

| Text size | Gutter |
|---|---|
| Default | **28 pt, unchanged** (unit-tested; `se-light-*` captures match the earlier layout) |
| AX5, 375-pt phone | ~71 pt; ~85 pt when the note has two-digit numbers |

**Trade-off:** the words have ~250 pt at AX5. A long word can hyphenate, for example "screen-shots"
in `se-ax5-light-lists-structured-demo-end.png`. That is ordinary system wrapping, not truncation.

**Scope:**
- No nesting exists in the model, so there was no nested case to verify.
- No new formatting features.
- iPhone only. The Mac body has no Dynamic Type and keeps 28 pt.
- **Known Mac limit (not changed):** at the Mac's fixed size, a number of three or more digits
  ("100.") would crowd its words. That is a low-severity follow-up.

**Verified by:**

| Check | Result |
|---|---|
| `B7ListGutterTests` (new, 9 tests): ring, bullet and numbers 1/9/10/12/99/100 clear their words by ≥ 6 pt at 7 sizes (Large → AX5); default stays 28; the gap scales; one gutter per note; wrapped lines hang on the same edge; paragraphs unindented; source unchanged | **Pass** |
| `testAtTheLargestTextTheWholeRingTicks` (UI, AX5, SE): a tap 52 pt in, past the old 44-pt limit, ticks the item | **Pass** |
| `testAtTheLargestTextNumberingContinuesPastNine` (UI, AX5, SE): typing `9. Nine`⏎`Ten`⏎⏎`After` → `9. Nine\n10. Ten\nAfter` | **Pass** |

The ring test was not separately shown to fail on the pre-fix build.

**Docs updated:** `docs/03-design-system.md` (structure rendering, checkbox) and `RULES.md`
("List content is body text").

### 2.2 Remaining low-contrast text — fixed

| Site | Was | Now | Why |
|---|---|---|---|
| `MacBodyTextView` → `MacStructuredTextStyler.secondaryColor` (a table's pipes and an empty code block's fences while editing) | `textTertiary`, 2.52:1 | `textSecondary` via `MacBodyTextView.sourceMarkerInk` | Readable source; matches iPhone (B3) |
| `HomeTimeline.SectionHeader` date | `textTertiary` | `textSecondary` | Readable date. **The view is unreferenced (dead code, B3 §7)**; migrated for consistency, removal left to a cleanup pass |

**Result:** `textTertiary` now has no readers. It is defined in `DSColor` and kept as a legacy token.

**Kept distinct:**
- disabled controls use `controlDisabled` (B6);
- checked checklist words use `textSecondary`;
- list markers were already `textSecondary` on both platforms.

**Contrast** (`MacB7StandardsTests.sourceMarkerInkIsReadableOnThePage`): ≥ 4.5:1 against the page in
**Aqua, Dark Aqua, and both Increase Contrast appearances**. A further test checks that pipes take the
marker ink while words keep the primary ink. On iPhone, Increase Contrast comes from the token's IC
variants (B1).

### 2.3 Mac title: paste caret (B6 §3 caveat) — confirmed, then fixed

**Confirmed (§3):**
- Title `Trip: end`, caret after `Trip: `, paste `A⏎B `.
- The caret landed at **13** (the end of the title). It should be at **10**.

**Cause:** the normalizing `onChange` reassigns `titleText`. SwiftUI then rewrites the field, which
drops the selection at the end.

**Fix:**
- `NoteTitleRules.applyEdit` also returns `caret`: the end of the normalized insertion, from the same
  prefix/suffix diff.
- The Mac title binds `selection: $titleSelection` (`TextField(_:text:selection:axis:)`, macOS 15+;
  deployment target 26).
- The selection is set **only** when the value was rewritten. Ordinary typing keeps its native caret,
  which is tested.

The stored title, save path and autosave timing are unchanged.

## 3. Interaction checks completed

**Mac method:** hosted unit tests in the AsToldMac test host drive the **real** `MacNoteEditorView`
title field and its field editor, in the test host's own window:
- no XCUITest;
- no accessibility queries of other apps;
- paste through a private, uniquely named `NSPasteboard`, so the owner's clipboard was never touched.

| Check | Platform | Method | Result |
|---|---|---|---|
| Title Return at the end → body focused, title unchanged, nothing inserted | Mac | Hosted, real field (`insertNewline:`) | **Pass** |
| Title Return mid-title → same | Mac | Hosted | **Pass** |
| Paste with a line break at the end → one space, caret after the paste | Mac | Hosted, private pasteboard | **Pass** |
| Paste with a line break mid-title → caret after the paste | Mac | Hosted | **Failed (caret 13), fixed → Pass** |
| Ordinary typing mid-title keeps the caret | Mac | Hosted | **Pass** |
| List ring tick across the full ring at AX5 | iPhone sim (SE) | XCUITest in the simulator | **Pass** |
| Numbered-list continuation 9 → 10 and list exit at AX5 | iPhone sim (SE) | XCUITest | **Pass** |
| Lock code keys reachable at AX5 on a 667-pt screen | iPhone sim (SE) | XCUITest (fixture fixed, §4.3) | **Pass** |
| New Folder / Delete Folder dialogs; sidebar selection and keyboard navigation; Back; search result opening; compact Calendar scroll-to-last-note; Open in New Window; open-elsewhere; hover / pressed / focus; style chooser | Mac | — | **Pending (§6).** All need real input, which needs UI automation or a person. The existing hosted tests (`MacNavigationTests`, `MacNotePersistenceTests` window handoff, the Batch 4/5 calendar tests) pass inside the full Mac suite, but they are not rendered-interaction proof |

## 4. Tests and builds (exact results)

Simulator: `AsTold-B2-SE` (iPhone SE 3rd gen, 375 × 667, iOS 26). Mac: this Mac, unit tests only.
Logs are in `evidence/b7/`.

### 4.1 Milestone runs (each run once)

| Run | Result | Log |
|---|---|---|
| **Full iOS unit suite** (`YourlyTests`, SE simulator, microphone granted) | **1,616 / 1,616 passed**, 225 suites | `ios-unit-full.log` |
| **Full Mac unit suite** (`AsToldMacTests`) | **436 / 436 passed**, 84 suites. The first full Mac run on this tree: Phase A's three attempts hung on a pending automation authorization | `mac-unit-full.log` |
| Unsigned **Release**, iOS Simulator | **Succeeded**. Only warnings in B7-touched files: the two pre-existing `measure` warnings in `BodyTextView.swift` (B3) | `ios-release.log` |
| Unsigned **Release**, macOS | **Succeeded** | `mac-release.log` |
| Mac Debug into the default DerivedData | **Succeeded**. The owner's As Told was not running, so there was nothing to relaunch | — |

### 4.2 Targeted iOS UI regression (one pass, 90 tests)

Suites:
- `B7ListGutterUITests`;
- `StructuredEditorUITests`;
- `EmptyDraftHomeUITests`;
- `DraftLifecycleUITests`;
- `FailedSaveRecoveryUITests`;
- `VoiceTerminationRecoveryUITests` (real recorder);
- `VoiceRetryUITests`;
- `B5SurfacesUITests`;
- `B4SurfacesUITests` (includes lock isolation and code entry);
- `NavigationUITests` (calendar, folders, Settings);
- `WritingHelpUITests`.

**Result: 86 passed, 4 failed** (`ios-ui-regression.log`). Triage:

| Failure | Classification | Follow-up |
|---|---|---|
| `B4SurfacesUITests.testCodeEntryAtTheLargestTextKeepsEveryKeyReachable` | **Test fixture.** On the 667-pt SE the "0" key's centre is on screen but its frame ends at y 678, so `isHittable` was true and the test never scrolled. The lock screen does scroll. The loop now scrolls until the whole key is on screen. No App Lock code changed | **Passed** in isolation (`ios-ui-rerun.log`) |
| `StructuredEditorUITests.testPastedPlainTextWithLeadingMarkersArrivesCharacterForCharacter` | **Intermittent** (order-dependent in the simulator) | **Passed** in isolation |
| `StructuredEditorUITests.testPastingPlainTextFromAnotherAppIsInsertedVerbatim` | **Intermittent, cause not established.** Passed 1 of 3 iterations (`ios-ui-paste3.log`). A one-off probe of the same flow pasted the exact text. B7 changed no paste code, and for a note without list lines the gutter resolves to the old 28 pt. **There is no pre-B7 baseline on this simulator** (B1–B6 are uncommitted, so a clean pre-B7 build can't be made). Not attributed to B7, and not claimed as pre-existing | Owner awareness. Watch on device |
| `StructuredEditorUITests.testUndoingAMultiLineConversionTakesOneStep` (AT-017) | **Known open (§4.4)** | — |

### 4.3 Focused runs during repairs

| Run | Result | Log |
|---|---|---|
| iOS unit: `B7ListGutterTests` (new), `StructuredCaretTests`, `StructuredLayoutTests`, `ChecklistCircleTests`, `BlockGeometryTests`, `CalendarEditorAccessibilityTests`, `LibraryEditorStandardsTests` | **52 / 52 passed** | `ios-unit-focused.log` |
| iOS UI: `B7ListGutterUITests` (AX5) | **2 / 2 passed** | `ios-ui-b7-lists.log` |
| Mac unit: `MacB7StandardsTests` (new), `MacB7TitleInteractionTests` (new, hosted), `MacB6StandardsTests` | **16 / 16 passed** after the fix (first run: 1 failure, the confirmed paste-caret defect) | `mac-unit-b7.log` |
| iOS UI: `EmptyDraftHomeUITests` after the fixture fix | **2 / 2 passed** | `ios-ui-triage.log` |

### 4.4 Known test failures (B7.3)

**`EmptyDraftHomeUITests` — fixed as a test-fixture defect.**
- Since folders arrived, `-seedSampleNotes` files "Alaska trip idea" under Learning, so it is no
  longer a Home row.
- The app is right; the test was looking in the wrong place.
- The test now anchors on "Random thoughts at night", which has no folder. A leaked draft row would
  still land above it and fail both the frame and blank-row checks.
- 2/2 pass, and both pass in the regression set.

**AT-017 (multi-line Undo) — not fixed; diagnosis unchanged.**
- **Simulator results:** the UI test passed **1 of 5** runs this session (1/1 in the first triage run,
  then 0/3 with `-test-iterations 3`, then 0/1 in the regression set). Every failure is at the
  **undo-restore** step, never at the conversion. That matches Phase A: the undo stack is right and
  the first hardware ⌘Z after an edit-menu session does not reach it.
- **Second input path tried:** a variant that selects with a hardware ⌘A instead of the edit menu. In
  the simulator ⌘A selected nothing (only the last line converted), so it measured the harness, not
  the app. The variant was **removed**, and the original test is unchanged.
- **Status:** AT-017 is **not** claimed fixed. Verifying it needs a real device: a hardware keyboard
  ⌘Z, shake-to-undo and three-finger undo.

## 5. Screenshot references (changed or previously unverified states only)

`evidence/b7/screens/`, 16 PNGs, SE 375 pt:

| File | State |
|---|---|
| `se-ax5-light-lists-structured-demo-end.png` / `se-ax5-dark-…` | **After** for the B5 defect. Same fixture as `evidence/b5/screens/before/se-ax5-light-editor-long-title-return.png`: the ring clears "Finish screenshots", and the words hang on one edge |
| `se-ax5-{light,dark}-lists-gutter-top.png` | AX5: an unticked and a ticked ring, a 5-line wrapped checklist item, a bullet |
| `se-ax5-{light,dark}-lists-gutter-numbers.png` | AX5: numbers 1–5 in a note that also holds 10–12 (shared gutter) |
| `se-ax5-{light,dark}-lists-gutter-typing.png` | AX5: keyboard up, "13." continued by Return, caret on the gutter edge |
| `se-light-lists-*.png` | Default size: unchanged 28-pt gutter (control) |
| `se-ax5-*-lists-structured-demo.png` | Upper part of the same note (body text and heading at AX5) |

**Not captured:**
- **Mac:** the table-source capture didn't reach the table (the caret flag matched nothing and the
  table was below the fold), so the two shots were **deleted**. The colour change is covered by the
  contrast test in four appearances.
- **Reduce Motion and Increase Contrast:** not recaptured. B7 changed no motion code, and the new inks
  are IC-varianted roles (tested).

## 6. Mac automation safety status

| Item | Status |
|---|---|
| Dedicated macOS test user | **Not available.** This Mac has one user account (the owner's). Creating one is a system change and was not done |
| Isolated environment (VM / separate machine) | **Not available** |
| Mac XCUITest | **Not run.** Isolation could not be established. The B6 Chrome crash path was not repeated |
| macOS privacy and automation permissions | **Unchanged** |
| What ran on the Mac | Unit and hosted tests only, inside the AsToldMac test host, plus Release/Debug builds. Hosted tests open their own test-host window, which does not query other apps |
| Window-only capture path (B6 tools) | Used once (§5), with `screencapture -l <windowID>` of a scratch in-memory copy with synthetic data. The owner's app was confirmed not running |
| **Pending Mac UI checks** | New Folder / Delete Folder alerts; sidebar keyboard navigation and VoiceOver order; Back; search result opening; compact Calendar scroll-to-last-note (Batch 4 UI tests); Open in New Window and open-elsewhere; hover / pressed / focus rings with Keyboard navigation on; style chooser popover; `MacNewNoteControlUITests`, `MacCompactLayoutUITests`, `MacFolderPersistenceUITests`, `MacQuitAndLaunchUITests` |

**To unblock:** a separate macOS user (or a VM) with no personal apps signed in, UI automation
authorized there only, and synthetic data.

## 7. Real-device checks: completed vs pending

**No physical iPhone or physical-device VoiceOver session was used in B7.** Simulator results are not
substituted for device results.

| Check | Status |
|---|---|
| iPhone multiline editor title with VoiceOver | **Pending (device)** |
| Calendar AX5 month header and day cells with VoiceOver | **Pending (device)** |
| Large Content Viewer on day cells | **Pending (device)** |
| Writing toolbar selected state with VoiceOver | **Pending (device)** |
| Voice consent and recovered-recording controls | **Pending (device).** Simulator UI passes (§4.2) |
| App Lock isolation, device authentication, code recovery | **Pending (device).** Simulator lock isolation and code entry pass; Face ID / Touch ID / passcode need hardware |
| Force-quit recording recovery with a real microphone | **Pending (device).** Simulator `VoiceTerminationRecoveryUITests` 3/3 with the real recorder |
| Medium-detent sheet controls ≥ 44 pt on hardware | **Pending (device).** Simulator measured 46.1 pt (B5) |
| AT-017 hardware ⌘Z / shake / three-finger undo | **Pending (device)** |
| List gutter at AX5 on a real 375-pt phone | **Pending (device).** Simulator verified |
| Mac keyboard navigation and VoiceOver order (sidebar, editor, search, toolbar, Settings) | **Pending (isolated Mac)** |

## 8. Remaining defects, ranked

| # | Severity | Defect | Platform | Status |
|---|---|---|---|---|
| 1 | **P1** | AT-017: the first hardware ⌘Z after an edit-menu session may not reach the undo stack (simulator: 4 of 5 runs fail) | iPhone | Open; device check required. Undo itself is correct |
| 2 | P2 | `testPastingPlainTextFromAnotherAppIsInsertedVerbatim` intermittent in the simulator; cause not established | iPhone | Open; not attributed |
| 3 | P2 | Mac rendered-interaction coverage (dialogs, keyboard focus, multi-window, calendar scroll) unverified since B6 | Mac | Blocked on isolation |
| 4 | P3 | At the Mac's fixed size, three-digit list numbers ("100.") crowd their words (the fixed 28-pt gutter) | Mac | Not changed; follow-up |
| 5 | P3 | AX5 list gutter (~71–85 pt) narrows the words to ~250 pt on SE; long words hyphenate | iPhone | Accepted trade-off |
| 6 | P3 | Fixed Mac sizes 12 / 14 / 20 / 22 kept as documented exceptions (B6 §4) | Mac | Documented |
| 7 | Cleanup | `PagedNotesList` / `HomeTimeline` are unreferenced | iPhone | Remove in a cleanup pass |

## 9. Release-blocking issues

**From the design milestone: none.** B1–B7 leave no open design or accessibility layout defect that
was confirmed in simulator or unit evidence.

**Still blocking release (outside the design scope, unchanged by B7; `FINAL_AUDIT.md` §10):**
- **AT-017** device verification.
- **Real-device verification:**
  - App Lock authentication;
  - force-quit recording recovery with a real microphone;
  - VoiceOver on the iPhone priority areas (§7).
- **Mac UI verification** in an isolated environment (§6).
- **Owner-controlled gates:**
  - AT-006/009 (pending-text recovery decision; signed distribution and relay);
  - real multi-device iCloud;
  - the real voice corpus.

## 10. Recommended final release-readiness actions

1. **Owner hardware session (iPhone):** work through §7 on one small and one large device.
   - VoiceOver on the title, Calendar AX5, toolbar and voice controls.
   - Hardware-keyboard ⌘Z, shake and three-finger undo (AT-017).
   - Face ID and code recovery.
   - Force-quit during a real recording.
2. **Isolated Mac session:** set up a separate macOS user or VM with no personal apps, authorize UI
   automation there only, then run the four Mac UI suites and the §6 pending checks.
3. **Decide AT-017:** if a real hardware ⌘Z undoes in one step, close it as a simulator-only harness
   issue. If not, trace edit-menu dismissal and key routing.
4. **Watch the plain-text paste flake on device.** If it ever reproduces by hand, that is a real
   defect.
5. **Then the release-readiness decision** (`FINAL_AUDIT.md` §10–§11), followed by the owner-gated
   Batch 7 items. No deploy, TestFlight or submission is started here.

## Files changed in B7

- **App:**
  - `Core/Editor/StructuredTextRendering.swift` (measured gutter);
  - `Features/Editor/BodyTextView.swift` (typing-attribute gutter; checkbox hit width);
  - `Core/Persistence/TitleNormalization.swift` (`applyEdit` caret);
  - `Mac/MacNoteEditorView.swift` (title selection binding);
  - `Mac/MacBodyTextView.swift` (`sourceMarkerInk`);
  - `Features/Home/HomeTimeline.swift` (date ink);
  - `App/DebugSupport.swift` (DEBUG-only `-seedListGutterDemo`).
- **Tests:**
  - new `Tests/YourlyTests/B7ListGutterTests.swift`, `Tests/YourlyUITests/B7ListGutterUITests.swift`
    (includes the capture driver, which is skipped unless `B7_CAPTURE_DIR` is set),
    `Tests/AsToldMacTests/MacB7StandardsTests.swift`;
  - fixture fixes in `EmptyDraftHomeUITests.swift` and `B4SurfacesUITests.swift`.
- **Docs:** `RULES.md` (list content), `docs/03-design-system.md` (structure rendering), this report,
  `FINAL_AUDIT.md`.
- **Project:** regenerated with XcodeGen (new test files only).

B7 stops here. Nothing has been committed, staged, pushed, deployed or published.
