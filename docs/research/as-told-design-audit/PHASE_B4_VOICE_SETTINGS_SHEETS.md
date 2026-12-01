# Phase B4 — Voice, Settings, App Lock and Folder Sheets

**Date:** 2026-11-24 · **Branch:** `feat/astold-unified-mac-ios` (HEAD `e0de210`, nothing committed or
staged) · **Builds on:** B1 tokens, B2 components, B3 library and editor

B4 refines the iPhone surfaces outside the Library, Editor and Calendar:
- the voice capsule and recovery sheet;
- Settings and its sub-pages;
- the lock screen's presentation;
- the New Folder and Move to Folder sheets.

**Untouched:**
- the voice and App Lock state machines;
- recording, transcription, retention and recovery logic;
- authentication, recovery authorization, the wrong-code throttle and the lock window;
- persistence, sync, migration and the note model;
- Library, Editor and Calendar layout;
- the multiline title.

Earlier uncommitted work in the tree (for example `VoiceCaptureModel.swift`) is preserved as found; B4
didn't edit it.

---

## 1. Problems found in the rendered UI (baseline first)

**Baseline:** 139 screenshots of the pre-B4 build, taken before any view edit:
- **Devices:** `AsTold-B1-Baseline` (iPhone 17 Pro Max, `max`) and `AsTold-B2-SE` (iPhone SE 3rd
  generation, `se`).
- **Sets:** Light, Dark and AX5.

| # | Problem | Evidence | Severity |
|---|---|---|---|
| S1 | **Filled accent tiles beside every Settings section label**: terracotta, slate, sage. The accent policy forbids decorative and Settings tiles (RULES.md §4) | `before/*-settings-top` | Policy violation |
| S2 | **The iCloud Sync switch sat a line below its own label.** `HStack(alignment: .firstTextBaseline)` aligned the label with a control that has no baseline | `before/max-light-settings-top` | Visible misalignment |
| S3 | **The Lock switch had no accessible name** (`Toggle("")` + `labelsHidden()`). VoiceOver read "switch, off" | source, B2 §7 | Accessibility |
| S4 | **Section rhythm drifted:** 48 pt above a label, then 8 pt more around every hairline, so rows in a section floated apart | `before/*-settings-*` | Inconsistency |
| S5 | Legacy tertiary grey (2.5:1) on the profile caption, every chevron, the Theme "off" ring and the Privacy link glyphs; `.plain` rows; hand-built 12 %-tertiary hairlines | source and captures | Contrast fail |
| S6 | **At AX5, "Use device settings" wrapped one word per line beside "Theme"** | `before/max-ax5-light-settings-top` | Large-text layout |
| S7 | Restore, the iCloud actions and the conflict-copy actions were `.borderless` buttons in the system tint, under 44 pt | source | Component drift, targets |
| L1 | **On iPhone SE the code-entry screen overflowed.** The feather ran under the status bar and "Forgot your code?" was clipped off the bottom | `before/se-*-lock-code*` | Small-screen layout bug |
| L2 | **"That code doesn't match." looked exactly like the prompt**: the same grey and the same size, with nothing else to say the state had changed | `before/*-lock-code-wrong` | State not distinguishable |
| L3 | The Unlock action was a bare `.plain` label with no guaranteed target. Digits were a fixed `.system(size: 32)`, and the delete key's disabled glyph was tertiary | source | Targets, type rule |
| V1 | **The voice panels never followed Dynamic Type.** Every capsule text was a fixed `.system(size: 13–15)`, so at AX5 the consent and failure copy stayed at 13 pt among AX5 text | `before/max-ax5-*-voice-*` | Accessibility, type rule |
| V2 | **Paused vs recording was carried only by a dimmer dot and a flattened waveform.** There was no word, and the timer looked live | `before/*-voice-paused`, `*-innote-paused` | State distinction |
| V3 | The recovered-recording sheet had a fixed 260-pt detent with no large-text path, quiet text buttons for both actions, and no heading | `before/*-voice-recovered` | Accessibility, hierarchy |
| V4 | Delete Recording (it permanently removes audio) had no destructive role anywhere | source | Semantics |
| F1 | **New Folder and Move to Folder were full-screen covers** for a one-field form and a short list | `before/*-folder-*` | Owner-approved change |
| F2 | Decorative accents: sage folder glyphs, a slate tray, a slate checkmark, a sage glyph in the New Folder field | `before/*-folder-move`, `*-folder-new-*` | Policy violation |
| F3 | Move's selected state was a glyph alone. "No folders yet" was in primary ink | source | Weak state, hierarchy |

**Checked and found right, so left alone:**
- the capsule's 44-pt touch geometry;
- the transcribing state;
- the permission-denied and stopped-unexpectedly copy;
- the About page;
- the Privacy page text;
- the Theme page structure.

## 2. Changes and files

| File | Change | Issue |
|---|---|---|
| `Core/DesignSystem/SettingsSection.swift` | `SettingsSectionHeader` is now `DSSectionHeader` alone: no tile, and the section kind's symbol and tint are removed (`IconTile` stays for the Mac sidebar, B6). `SettingsRow` moves the value under the label at accessibility sizes. New shared `SettingsChevron` (`textSecondary`, hidden from VoiceOver) | S1 S5 S6 |
| `Features/Profile/ProfileView.swift` | The Lock row is a real labelled `Toggle` with a graphite tint and id `settings-app-lock`; its binding is unchanged. One section rhythm: 32 above the label, 8 below, rows touching their hairlines. Rows use `DSRowPressStyle`. The caption and name prompt use `textSecondary`. "Rate As Told" gets an external-link glyph | S3 S4 S5 |
| `Core/Sync/ICloudSyncSettings.swift` | The iCloud switch is a labelled `Toggle` (fixes the offset). Its actions and the conflict-copy actions use `DSTextButtonStyle`; Delete This Copy is destructive. Sync logic is untouched | S2 S7 |
| `Core/Persistence/RecentlyDeletedNotes.swift` | Heading trait on "Recently Deleted"; rows with hairlines; Restore uses `DSTextButtonStyle` and is labelled "Restore *name*". Restore logic is untouched | S7 |
| `Features/Profile/ThemeView.swift`, `PrivacyView.swift` | `DSRowPressStyle`, `SettingsSeparator`, `SettingsChevron`; the off ring is `textSecondary`; Theme rows carry `.isSelected` | S5 |
| `Features/AppLock/LockView.swift` | **Presentation only.** The code pad picks the largest layout that fits (`ViewThatFits`: full mark → feather → no mark, scrolling). Errors and waits show a neutral `exclamationmark.circle` in primary ink with tabular digits, announced once. Keys draw `controlDisabled` while a wait disables them. Digits use `dsScaledFont(32 → 40)`. Cancel uses `DSTextButtonStyle(.header)`. "Forgot your code?" moves into the pad's layout. Unlock uses `DSPrimaryButtonStyle` and the device-auth screen scrolls at AX sizes. Every call to `unlock(withPasscode:)`, `recoverChosenCode()`, `enable…` and `onUnlock` is unchanged | L1 L2 L3 |
| `Features/Voice/VoiceCapsule.swift` | All text uses `dsScaledFont`: the same 15/13/14 design sizes at default and on Mac, growing on iPhone up to caps that fit the panel (timer 20, title 28, text 26). **Paused** is written in place of the waveform, and the paused timer dims. Panel actions restack vertically when large text squeezes them. The panel is 340 pt wide at AX sizes. Headings carry `.isHeader`. Delete Recording has `role: .destructive` (white ink kept, see §7). No recording, timer or transcription code changed | V1 V2 V4 |
| `Features/Voice/RecoveredRecordingView.swift` | Heading in `noteTitle`. The send action uses `DSPrimaryButtonStyle`; Delete Recording uses `DSTextButtonStyle` with the destructive role; Not Now is a text action. The pair restacks at large text. Content scrolls only when it must. The failure state shows the shared error title | V3 V4 |
| `Features/Home/HomeView.swift` | New Folder uses `.sheet`, not a cover. The recovery detent is 280 pt by default, medium above Large, and large at AX sizes | F1 V3 |
| `Features/Library/LibraryNotesList.swift` | Move to Folder uses `.sheet`, not a cover | F1 |
| `Core/DesignSystem/NewFolderSheet.swift` | Medium and large detents (large only at AX sizes), a visible grabber, a `groupedCanvas` background, and `interactiveDismissDisabled` once a name is typed. The field glyph is a neutral `folder`. Validation, focus and `onCreate` are unchanged | F1 F2 |
| `Features/Library/MoveToProjectSheet.swift` | Medium and large detents (large at AX), neutral `tray` and `folder` glyphs, a graphite checkmark plus `.isSelected`, `DSRowPressStyle`, 48-pt rows (§7), names wrap to 2 lines, and the empty text is `textSecondary`. `FolderMutations` move and Retry are unchanged | F1 F2 F3 |
| `App/DebugSupport.swift` | DEBUG-only `-voiceFakeConsent` (the stand-in reports sending audio off device, so the **real** consent store asks) and `-voiceFakeNoSpeech` (the stand-in transcription reports no speech). These are screenshot and test hooks; no state is faked | — |
| `RULES.md` §4, `docs/03-design-system.md` §4.11–4.12 | Records the short-form sheet rule, the Settings presentation and the lock-pad presentation | — |
| `Tests/YourlyUITests/B4SurfacesUITests.swift` | **New**, 15 tests (§6) | — |
| `Tests/YourlyUITests/B4EvidenceCaptureUITests.swift` | **New.** The screenshot driver, skipped unless `B4_CAPTURE_DIR` is set | — |
| `Tests/YourlyTests/VoiceSettingsStandardsTests.swift` | **New**, 4 tests | — |

## 3. Tokens and components reused

- **Tokens:**
  - Ink: `textSecondary` (replacing every tertiary use in scope), `controlDisabled`, `accent` (graphite
    toggles and checkmarks), `separator` through `SettingsSeparator`.
  - Type: `Font.ds.noteTitle`, `preview`, `editorBody`, `caption`.
  - Geometry: `DSSpacing.*`, `DSLayout.touchTarget`, `sectionLabelBottom`.
- **Components:**
  - `DSSectionHeader` (Settings headers).
  - `DSPrimaryButtonStyle`: Unlock, the recovery send action, and OK.
  - `DSTextButtonStyle`: Restore, iCloud actions, Keep Both, Delete This Copy, the lock Cancel,
    Delete Recording and Not Now.
  - `DSRowPressStyle` (every Settings navigation row, Theme rows, Move rows), `SettingsRow`,
    `SettingsSeparator`, `DSSheetHeader` (unchanged), `dsScaledFont`.
- **New shared pieces:** only `SettingsChevron`, which replaces two private copies. **No new tokens,
  colours or font sizes.**
- **Specialised controls kept, with reasons:**
  - **Capsule buttons** stay bespoke: white on the always-dark capsule, which no shared style
    draws.
  - **Passcode keys** stay `.plain`: a fixed 76-pt key grid is the iOS idiom.
  - **The Settings switches** are the system switch.

**Accent policy:**
- The only accent left in B4's scope is on **functional glyphs**: the violet mic on Home and in the
  editor toolbar (unchanged, verified in captures) and the slate sheet confirm.
- Every ordinary text, row, tile and destination glyph is neutral.

## 4. Before and after

Shots are in `evidence/b4/screens/{before,after,compare}/` and are named
`<device>[-ax5]-<appearance>-<state>.png`. They are synthetic seeds only, with `-resetStore` and the
DEBUG stand-in recorder and transcription.

| Surface | Before | After | Pair |
|---|---|---|---|
| Settings | Filled tiles; iCloud switch a line below its label; 48-pt gaps | Plain sentence-case labels; aligned switches; even 44-pt rows on hairlines | `compare/max-light-settings-top.png` |
| Settings, AX5 | "Use / device / settings" stacked beside the label | Value under the label | `compare/max-ax5-light-settings-top.png` |
| Recently Deleted | System-tint Restore, no hairlines | Neutral 44-pt Restore, rows with hairlines | `compare/max-light-settings-deleted.png` |
| Code entry, SE | Feather under the status bar; Forgot clipped | Fits: mark, prompt, keys, Forgot | `compare/se-light-lock-code.png` |
| Wrong code / wait | Grey text like the prompt | Glyph plus primary ink; keys dimmed during the wait | `compare/se-light-lock-code-wrong.png`, `-countdown.png` |
| Code entry, AX5 | — | Mark drops to the feather; every key and Forgot reachable | `compare/max-ax5-light-lock-code.png` |
| Capsule, paused | Faint dot, flat dots | "00:05 Paused", timer dimmed | `compare/se-light-voice-paused.png` |
| Voice panels, AX5 | 13-pt copy among AX5 text | Copy scales (capped), buttons fit | `compare/max-ax5-light-voice-failure.png`, `-consent.png` |
| Recovered | Two quiet text links in a 260-pt sheet | Heading, destructive Delete Recording, primary Retry | `compare/max-light-voice-recovered.png` |
| New Folder | Full-screen cover, sage glyph | Native sheet with grabber, neutral glyph; rises to large with the keyboard | `compare/max-light-folder-new-empty.png` |
| Move to Folder | Full-screen cover, sage/slate glyphs, slate checkmark | Medium-detent sheet over the library, neutral glyphs, graphite checkmark | `compare/max-light-folder-move.png` |

## 5. Screenshot notes

- **The device-authentication lock screen can't be captured as ours.** On the simulator, launch
  immediately shows the system "Enter iPhone Passcode" prompt over it, before and after. The layout
  is verified in source and by `NavigationUITests` (LA-002); a device capture is still open.
- **The stopped-unexpectedly state** needs a recorder that ends by itself. It uses the same
  `expanded` panel as permission denied, which was captured.
- **Recovered-recording consent** (an interrupted recording, never disclosed) wasn't reachable by
  flag. It shares `pair()` and the type roles with the captured offer.
- **One Move-failure capture** (Pro Max, AX5, baseline) missed its wait. The after set and the Retry
  behaviour test both cover the state.
- **The baseline New Folder frame** shows the simulator's first-run keyboard tutorial, which is iOS's
  and not ours.
- **Settings was re-captured** after the last two fixes (name prompt contrast, AX5 row stacking).
- **Totals:** 139 before, 140 after and 139 compare pairs. The PNGs are palette-quantized (256
  colours) to keep the folder at 27 MB.

## 6. Focused tests and results

| Run | Result | Log |
|---|---|---|
| iOS unit, 8 suites: `VoiceSettingsStandardsTests` (new), `ComponentStandardsTests`, `DesignSystemTokenTests`, `AppLockStateTests`, `QuickVoiceTests`, `VoiceCaptureModelTests`, `VoicePauseResumeTests`, `VoiceAnnouncementTests` | **79 passed** | `evidence/b4/ios-unit-focused.log` |
| iOS UI on `AsTold-B3-UI` (iPhone 17 Pro), 40 tests: `B4SurfacesUITests` (15); `VoiceRetryUITests` (9); `VoiceTerminationRecoveryUITests` (3); lock isolation ×4 (LA-002, relock, cover hidden behind the lock, open note hidden); Settings push/pop, About/Privacy, Settings audit, Theme picker, Keep Both; voice capsule and failure touch targets; minimal folder + New Folder; folder create, delete and move failure → Retry | **39 passed, 1 failed** | `ios-ui-focused.log` |
| ↳ `VoiceTerminationRecoveryUITests` rerun | **3 / 3 passed.** The one failure was "the real recorder did not start — is microphone access granted on this simulator?". It is an environment precondition; nothing was changed in code | `ios-ui-termination-rerun.log` |
| macOS `AsToldMac` Debug build (shared Settings, iCloud, voice and New Folder files) | **Succeeded**; no warnings in touched files | `mac-build.log` |

`B4SurfacesUITests` covers:
- **Settings:**
  - Both switches have real names and span the row.
  - The App Lock switch still operates.
  - The Settings AX5 hit-region and description audit passes.
  - Restore is a full on-screen target and works.
- **Lock:**
  - Code-pad keys are full targets on screen.
  - A wrong code says so, and the right code still unlocks.
  - At AX5 every key is reachable and the code unlocks.
  - A wait disables the keys and states its length.
- **New Folder:**
  - The field stays above the keyboard at default and AX5.
  - Create stays disabled until a name is typed, then opens the folder.
  - A swipe keeps a typed name; Cancel closes without creating.
- **Move:**
  - Rows are full targets, and the current place is `.isSelected`.
  - The sheet passes the hit-region audit.
  - Cancel moves nothing.
- **Voice:**
  - At AX5 the failure and consent actions are reachable.
  - Consent Cancel sends nothing.
  - No-speech offers Try Again.
  - Paused says "Paused" and Resume still works.
  - At AX5 the recovered recording is reachable.

**Contrast:** no new colour pairs were introduced. Every text change moves to `textSecondary` or
`textPrimary`, already measured at ≥ 4.5:1 on every ground (`DesignSystemTokenTests`, passed above).
On the capsule, white at 0.72 (the paused ink) is above 9:1 on both capsule fills.

**Not run:** the full suites (as instructed), Mac UI tests, Mac screenshots, a live VoiceOver
session, and real devices.

## 7. Regressions found and resolved

| Found | Cause | Resolution |
|---|---|---|
| The Settings switches reported 28 pt tall | The 44-pt frame sat outside the control; the system reports the switch's own height | Moved the minimum height onto the label, inside the control. The element now spans the row (362 pt wide). The **touch target is still the system switch**: on iOS a tap on a Toggle's label doesn't flip it, as in Apple's Settings and as before B4. Verified, and the test no longer claims otherwise |
| Move rows measured 42.6–42.9 pt | At the medium detent iOS 26 draws the whole sheet at about 96 % (386 of 402 pt) | Rows are designed at 48 pt and now measure ≥ 46. The sheet header's Cancel is still 44-pt design and **draws at 42.2 pt** at medium; Apple's hit-region audit passes it. Noted in §8 |
| The lock detail couldn't be found by its identifier | The pad's existing outer `lock-code` identifier overrides inner ones | Removed the redundant inner identifier; the test finds the detail by its words |
| The first UI run failed 5 tests | 3 test-query mistakes, 2 real (the two rows above) | All fixed; the final run is above |

**Security behaviour:** no regressions found. The lock isolation, relock, cover-behind-lock and
open-note tests pass. The right code unlocks at default and AX5 sizes, and the wait disables entry.
`AppLockThrottle` is pinned by a unit test.

## 8. Deferred issues

1. **Device-authentication lock screen on a real device:** the simulator's system prompt hides it.
   Capture it on a device in B7.
2. **Sheet header actions at the medium detent draw at about 42 pt** because of the system's 96 %
   sheet scale (Apple's audit accepts this). Raising `DSSheetHeader` to 48 would also change the iCloud
   choice cover. That is an owner call; it wasn't done here.
3. **Switch touch area is the system switch only.** Making the whole row toggle would need a custom
   row control, which this phase didn't introduce.
4. **The toolbar's selected style plate (B3 follow-up)** wasn't verified: no B4 state shows a
   selected style. Carry it to B5's editor-title work.
5. **Mac:** `SettingsSectionHeader` is shared, so the **Mac Settings headers also lost their tiles**.
   This was intended, so the two can't drift, and it builds, but there's no Mac screenshot yet (B6).
   The capsule is shared too: on Mac its fonts render at the old design sizes (no Dynamic Type),
   but the new "Paused" label also appears there.
6. **Stopped-unexpectedly and recovered-consent states** weren't captured (§5).
7. **`HomeTimeline.swift` dead code (B3):** left alone, as directed.

## 9. Recommendations for B5

- **Multiline editor title** as its own change (owner-approved). It needs its own focus, return-key
  and cursor tests, plus an AX5 capture.
- **AT-016 Calendar large text:** reuse this phase's `ViewThatFits` and restacking pattern, and
  `DSRowPressStyle` for day rows.
- Decide deferred item 2 (`DSSheetHeader` at 48 pt) before B7, since every short-form sheet shares it.
- Reuse `B4EvidenceCaptureUITests` and `evidence/b4/capture.sh` as the capture harness, rather than
  ad-hoc launch flags.
