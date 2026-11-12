# Batch 6: Touch Targets and State-Update Warnings (AT-010, AT-011)

2026-11-11. **AT-011 is resolved in focused coverage. AT-010 is reproduced, root-caused by captured stacks on both platforms, and fixed.** Nothing was committed or pushed. All changes are uncommitted on top of `87a91a5`, alongside the App Lock and LA-001 repairs.

## Starting point

The working tree already held an unreported earlier attempt at this batch, dated 2026-11-08 23:47 to 2026-11-09 08:49. It touched the Home header, the calendar month arrows, the voice capsule, both editor bridges and `NavigationUITests`. No report or evidence for it existed. This batch treated that code as unverified. It was measured against a clean `87a91a5` worktree, kept where the evidence supports it, and corrected where it does not.

The baseline was a detached worktree of `87a91a5` in a scratch directory, with its Xcode project generated from the unchanged `project.yml`. The working tree's `NavigationUITests.swift` was copied in so both trees run the same measurements. The worktree and its temporary probes have been removed.

Devices: the audit iPhone SE (3rd generation) simulator at 375 points, and the audit iPhone 17 Pro Max at 440 points. macOS hosted tests ran on this Mac. None of the owner's own app instances were running, so none was touched.

## AT-011: touch targets

### Reproduced

The baseline `testHomeAccessibilityAudit` fails with **"Hit area is too small"**, as in the original audit. The measurement tests report the following accessible frames on the SE:

| Control | Before | After, SE 375 | After, Pro Max 440 |
|---|---|---|---|
| Profile | 40 × 40 | 44 × 44 | 44 × 44 |
| Calendar | 20 × 18.5 | 44 × 44 | 44 × 44 |
| New Folder | 28 × 20 | 44 × 44 | 44 × 44 |
| New note | 21.5 × 21.5 | 44 × 44 | 44 × 44 |
| New voice note | 15 × 21.5 | 44 × 44 | 44 × 44 |
| Previous and Next month | 12.5 × 16.5 | 44 × 44 | 44 × 44 |
| Pause and Resume | 32 × 32 | 44 × 44 | 44 × 44 |
| Done (stop) | 32 × 32 | 44 × 44 | 44 × 44 |
| Discard Recording | 44 × 44 | 44 × 44 | 44 × 44 |
| Delete Recording (failure panel) | 111.5 × **17** | 135.5 × 44 | 135.3 × 44 |
| Retry (failure panel) | 60.5 × **36** | 60.5 × 44 | 60.3 × 44 |
| Home row at Accessibility XXXL | **New Folder overlaps a neighbour by 10 points** | 44 × 44 each, no overlap | 44 × 44 each, no overlap |

The plain button style gives a button only the hit area of its drawn glyph. That is why the Home icons measured smaller than their 36-point frames.

### Root cause

- **Home:** plain-style buttons with no `contentShape`, so the hit area was the glyph alone. At the largest text sizes, five glyphs that grow with Dynamic Type collided.
- **Calendar:** bare chevron buttons with no frame.
- **Voice capsule:** 32-point Pause and Done frames. The text actions (Retry, Delete Recording, Cancel, Continue, OK) applied their 36-point minimum height *outside* a plain button, so only the text was tappable.

### Source changes

- `Features/Home/HomeView.swift:188-245`. Each control gets an invisible 44-point frame with `contentShape(Rectangle())` around its unchanged glyph. Row spacing goes from 24 to 16 points, with -2/-4/-2 edge padding, so every glyph is drawn exactly where it was. The row is capped at `.xxLarge` Dynamic Type so five fixed targets cannot collide.
- `Features/Calendar/CalendarPage.swift:115-135`. `monthArrow` wraps each chevron in a 44-point target. Negative vertical padding keeps the header height. The right arrow's target reaches 16 points past the page margin, while its glyph stays on the margin.
- `Features/Voice/VoiceCapsule.swift` (all iOS only; macOS values leave its layout unchanged):
  - Pause and Done get 44-point targets. Each gives back 12 points of layout, so each still occupies its original 32 points, and the extra area falls only in the 10-point gaps. Pause gets −8 leading, which covers the non-interactive waveform, and −4 trailing. Done gets −6 on each side. Pause's 4 points and Done's 6 points fill the gap between them exactly, and Done stops 4 points short of Discard's own 44-point target. Pause's target is built with the same uneven padding, so its glyph does not move.
  - `capsuleButton` moves the styling inside the button label. It adds a 44 × 44 minimum target, with −4 vertical padding to keep the 36-point layout. The minimum **width** is new in this batch: a short title such as "OK" is about 44 points drawn, and could otherwise fall under 44.
- `Tests/YourlyUITests/NavigationUITests.swift:266-347`. The measurement tests from the earlier attempt are kept unchanged. `assertTouchTargets` requires 44 × 44 or more, fully on screen, and no overlap with a neighbouring control of 0.5 points or more, and attaches a screenshot. The tests are `testHomeTouchTargets`, `testHomeTouchTargetsAtTheLargestAccessibilityText`, `testCalendarTouchTargetsAndAudit` (which adds the `.hitRegion` audit), `testVoiceCapsuleTouchTargetsWhileRecordingAndPaused` (`.hitRegion` audit, and a tap must still reach Resume), and `testVoiceFailureActionsTouchTargets`.

### Corrections to the earlier attempt

1. **The voice capsule moved its controls.** The earlier −5/−5 insets made each 44-point target occupy 34 points of layout instead of 32. The row grew by 4 points, the waveform shrank, and Pause and Done moved. Measured on the baseline and the corrected build, the Pause glyph sat 2 points left of the baseline. The insets above restore the exact layout.
2. **The text actions had no minimum width.** That is now added.

### Visual preservation, measured

Screenshots are attached by the tests in [`evidence/batch-6/screenshots/`](evidence/batch-6/screenshots/). Pixel differences against the baseline on the same SE simulator, counting channel differences over 16:

| Region | Differing pixels |
|---|---|
| Home header row, default text | **0** of 82,500 |
| Voice capsule controls, Pause to Discard, after the correction | **0** |
| Voice failure panel, whole screen | 124, all in the status-bar clock |
| Home header row, Accessibility XXXL | Differs, as intended: the baseline glyphs overlap (`before-se-375-home-ax-xxxl.png`); the capped row does not |

Icon colours, the navigation structure and the screen layout are unchanged.

### Not measured on screen

- **Voice consent (Cancel, Continue), "no speech" (Cancel, Record Again) and non-retryable "OK".** No debug launch path reaches these panels. They share `capsuleButton`, so the 44 × 44 minimum applies by construction, but their rendered frames are not measured.
- **Mac.** Mac controls are deliberately left at desktop sizes (FINAL_AUDIT AT-011). Mac capsule metrics are unchanged.
- **Physical-device touch, VoiceOver reading order and focus return.** These remain manual checks.

## AT-010: "Modifying state during view update"

### Reproduced on the baseline

| Platform | Run | Warnings |
|---|---|---|
| macOS | `MacEditorTitleLifecycleTests` and `MacSaveDurabilityTests` | **24**, all in `openEditLeaveAndReopen()`, in bursts of three |
| iOS, SE | 2 × `VoiceRetryUITests`, 2 × `CalendarDayNotesUITests` (the audit's emitters) | **4**, one per test, each as a note opens in the editor |

The two `MacSaveDurabilityTests` cases that warned in the original audit did not warn on this baseline. The warning is not timing-stable in those cases. The new probe showed the same code path.

### Stacks

Temporary probes were added only in the scratch baseline ([patch](evidence/batch-6/at010-probe.patch)). Each records the call stack whenever a state write happens while the bridge is applying a SwiftUI-driven update.

**macOS: 24 probe hits, matching the 24 warnings.** [Stacks](evidence/batch-6/at010-mac-probe-stacks.txt):

```
MacBodyTextView.Coordinator.textViewDidChangeSelection  → onSelectionChange → styleTick &+= 1 (@State)
NSNotificationCenter postNotificationName
-[NSTextView setSelectedRanges:affinity:stillSelecting:]
-[NSLayoutManager textStorage:edited:…] / -[NSTextStorage endEditing]
-[NSTextView replaceCharactersInRange:withString:]
MacBodyTextView.updateNSView(_:context:)                 ← tv.string = text
SwiftUI PlatformViewRepresentableAdaptor.updateViewProvider
SwiftUICore PlatformViewChild.updateValue                 ← inside a view update
```

**iOS: one hit per editor opening, matching the 4 warnings.** [Stacks](evidence/batch-6/at010-ios-probe-stacks.txt):

```
BodyTextView.Coordinator.textViewDidChangeSelection      → parent.selectedRange = … (binding)
-[UITextView textInputDidChangeSelection:]
-[UITextInputController setSelectedTextRange:]
-[UITextView setSelectedRange:] / -[UITextView setAttributedText:] / -[UITextView setText:]
BodyTextView.makeUIView(context:)                         ← tv.text = text
SwiftUI PlatformViewRepresentableAdaptor.makeViewProvider
SwiftUICore PlatformViewChild.updateValue                 ← inside a view update
```

UI-test app output does not reach the xcodebuild log, so the iOS probe writes its stacks to a host file. A first iOS probe that printed to the console showed 0 hits for that reason, and was not counted.

### Root causes

- **macOS:** assigning `tv.string` in `updateNSView` makes AppKit post a selection change synchronously. The editor's `onSelectionChange` then increments `styleTick`, an `@State`, during SwiftUI's update.
- **iOS:** assigning `tv.text` in `makeUIView` makes UIKit move the caret to the end and call the delegate synchronously. The coordinator then writes the `selectedRange` binding during SwiftUI's update.

### Fix

Both fixes are synchronous guards on the one write each stack shows. There is no asynchronous dispatch and no suppression of diagnostics.

- `Mac/MacBodyTextView.swift:132-138, 203, 361`. `isApplyingExternalText` is set only while `updateNSView` applies text SwiftUI already holds. During that window, `onSelectionChange` is not called. Caret escape, typing attributes and `syncBindings` still run, and `syncBindings` writes nothing because the text already matches. The editor's style state still refreshes, because `bodyText` itself changed.
- `Features/Editor/BodyTextView.swift:116-120, 281, 627-629, 809, 828`. `isConfiguring` is set only while `makeUIView` gives the new view its first text. `publishSelection` skips the binding write during that window. All caret-escape logic still runs. `textViewDidBeginEditing` now also publishes the selection, so the binding is current before any keystroke.
- `Features/Editor/EditorView.swift:199`. When the editor model is created, `bodySelection` is seeded to the end of the note, which is where UIKit places the caret. The skipped write therefore carried a value the editor already holds. Before focus, insertion uses the note's end (`appendsToEnd: !bodyFocused`). From focus onward, the live caret is published.

**Causal A/B on macOS.** The baseline plus only the guard, with no other change, still produced the same 24 in-update selection notifications. They yielded **0 warnings**, and the test passed ([log](evidence/batch-6/ab-mac-guard-only.log)).

### After the fix

| Platform | Run | Warnings |
|---|---|---|
| macOS | The same lifecycle suites inside a 10-suite selection | **0** (baseline 24) |
| iOS, SE | The same 4 emitters inside the 55-test UI selection, plus later voice, chrome and library runs | **0** (baseline 4) |
| iOS, Pro Max | Touch-target selection | 0 |

## Tests run

All focused. No full suite was run.

| Run | Result |
|---|---|
| iOS UI, SE: `NavigationUITests` (23, including 4 App Lock and 5 touch-target tests), `CalendarDayNotesUITests` 4, `VoiceRetryUITests` 9, `DraftLifecycleUITests` 1, `StructuredEditorUITests` 14, `NavigationHandoffUITests` 4 | **54 of 55.** The one failure is pre-existing; see Regressions |
| iOS units, SE: StructuredCaret, LinkCaretHardening, ShareLatestEdit, StructuredEditorUndo, EditorModel, TableCellInteraction, CodeInPlaceEditing, ChecklistAccessibility | **74 of 74** |
| iOS UI, Pro Max: Home audit and the 5 touch-target tests | **6 of 6** |
| iOS UI, SE, final capsule code: 2 voice touch-target tests and `VoiceRetryUITests` | **11 of 11** |
| iOS UI, Pro Max, final capsule code: 2 voice touch-target tests | **2 of 2** |
| iOS UI, SE: `EditorChromeUITests` 2, `LibraryUITests` 5 | **7 of 7** |
| macOS, final code: MacEditorTitleLifecycle, MacSaveDurability, MacNotePersistence, MacEditorTitlePersistence, MacEditorParity, and five Mac voice suites | **51 of 51**, 0 warnings |

The Home and editor code did not change after the 55-test run. Only the capsule insets changed later, and they were rerun as above.

Logs are in [`evidence/batch-6/`](evidence/batch-6/), trimmed to results and with local paths removed.

### Coverage against the requested checks

| Check | Covered by |
|---|---|
| Home accessibility audit | `testHomeAccessibilityAudit`, passing on SE and Pro Max |
| Voice-control touch targets | Capsule and failure-panel measurements plus `.hitRegion` audit |
| Small and large iPhone | SE 375 and Pro Max 440 |
| Dynamic Type | Accessibility XXXL measurements, Home and Calendar |
| Typing and cursor | `StructuredEditorUITests`, caret and link unit suites |
| Keyboard appearance and dismissal | `StructuredEditorUITests`, `EditorChromeUITests`, the App Lock "takes no keyboard" test |
| Note switching and navigation | `NavigationHandoffUITests`, `CalendarDayNotesUITests`, `NavigationUITests` |
| App Lock | The 4 lock UI tests in `NavigationUITests` |
| Voice | `VoiceRetryUITests` and the Mac voice suites |

## Regressions

- **Found and fixed:** the earlier attempt's 2-point capsule shift, described above.
- **Pre-existing and out of scope:** `StructuredEditorUITests.testUndoingAMultiLineConversionTakesOneStep` fails identically on the **baseline** (2 of 2 isolated runs) and on this tree (2 of 2). It is a 5-second timeout waiting for the value after Undo. It appears in the Batch 1 red log and is not covered by any batch report. It is recorded here and not fixed.
- **Ruled out:** no text, caret, undo or ownership change. The editor unit suites pass 74 of 74, and Mac editor parity and persistence pass.

## Remaining limitations

1. The voice consent, "no speech" and "OK" panels are covered by shared code but not measured on screen.
2. **iPhone Calendar at Accessibility XXXL is broken on its own** (new observation, not caused here). The month title hyphenates ("No-vember") and day numbers collapse to "…" ([screenshot](evidence/batch-6/screenshots/se-375-calendar-ax-xxxl.png)). The arrows pass. This needs a layout fix outside this batch's scope, best done with the design pass.
3. The Home header deliberately stops growing at `.xxLarge`. Its labels stay available to VoiceOver and Large Content Viewer is not added. Whether that cap is acceptable is a design decision to confirm.
4. Physical-device touch, VoiceOver order and announcements, and Mac VoiceOver are not verified.
5. AT-010 is verified only for the reproducible emitters. Other "state during update" sources could exist in paths these tests do not exercise.
6. No full suites and no Release builds were run in this batch.

## Final state

- **AT-011: resolved in focused coverage.** The Home audit and `.hitRegion` audits pass, and every measured control is at least 44 × 44 with no overlap on both phone sizes.
- **AT-010: resolved for every reproduced source.** Stack-backed root causes on both platforms, an A/B-verified fix, and 0 warnings in the runs that produced 28.

Batch 7 was not started.
