# Unified macOS + iOS — Product Direction & Implementation Status

> **Status:** Direction locked 2026-10-08. Implementation in progress on
> `feat/astold-unified-mac-ios` starting at commit `4dd0085`.
> **Authority:** This document supersedes older “iPhone only / no folders / Pro-only iCloud”
> product fences where they conflict. Privacy, verbatim voice, and data-integrity contracts in
> `RULES.md` §2–§3 and §5 still win.

## 1. Baseline (M0)

| Item | Value |
|---|---|
| Starting commit | `4dd0085` (matches `origin/main`) |
| Local dirty state at audit | Untracked `AGENTS.md` only |
| Toolchain | Xcode 26.3 / Swift 6.2.4 / XcodeGen 2.45.4 |
| iOS target | `Yourly` · bundle `com.astold.app` · iOS 26 |
| Baseline unit tests | **1369 passed** (`YourlyTests` on iPhone 17 simulator) |
| Branch | `feat/astold-unified-mac-ios` |

### What already ships (iOS)

- SwiftData `Note` + `NoteSchemaV1` (`@Attribute(.unique)` on `id`)
- Structured editor (UIKit `UITextView`), rich paste, code, tables, links
- Quick Voice + in-note voice, pause/resume, recovery, structure commands
- App Attest → Fly transcription relay
- Search, Calendar, Theme, Privacy lock, one-note Share
- Home / All Notes chronological library (no projects yet)

### Critical engineering risks

1. **SwiftData + CloudKit:** unique UUID on `Note.id` conflicts with SwiftData’s automatic CloudKit
   sync constraints. Must migrate / prove architecture before enabling sync (M5).
2. **App Attest on Mac:** unsupported. Mac voice needs an alternative abuse-prevention design that
   does **not** embed a shared secret in the binary (M4). Keep iPhone App Attest intact.
3. **App Store identity:** prefer adding a native Mac target to the existing As Told record
   (Apple ID `6804007726`) via universal purchase. **Decided 2026-10-09:** one record, and the Mac
   target builds as `com.astold.app` (changed locally from the provisional `com.astold.app.macos`).
   App Store Connect changes still need explicit owner approval.

## 2. Updated product decisions (2026-10-08)

These intentionally update older V1 / V2-roadmap fences:

| Topic | New decision |
|---|---|
| Platforms | Native **macOS + iOS** (not Catalyst, not iPad-first) |
| Capability parity | Same core features on both |
| Organization | **Folders** (flat; stored as `Project`) + standalone **Notes**. On Mac a folder opens in the workspace (2026-10-17) |
| Navigation | One library — not Home / Recent / All Notes duplication |
| Design | Shared monochrome Premium Minimal system |
| Account | None required; no As Told login |
| Sync | Optional user-enabled private iCloud |
| Voice | Primary on both platforms |
| Export/restore | **Out of the first release** (2026-10-16). No full-library export, import, custom backup file, or manual restore UI. One-note Share stays. One-note Markdown/text may be added if it stays small. iCloud is device recovery, not a deletion history |
| Subscription | No Pro/paywall without a separate product decision |

**Preserved without change:** verbatim voice contract (“Preserve the words. Format the speech.”),
API key server-side only, no note/transcript logging, autosave, empty-draft discard, note > chrome.

## 3. Module structure

```
Models/                 Shared SwiftData models + schema versions
Core/                   Platform-agnostic persistence, structured text, design tokens
  Persistence/
  Editor/               (UIKit styler / rich paste excluded from Mac; card layouts shared via PlatformFont)
  DesignSystem/
Mac/                    Native macOS UI (two-panel)
App/ + Features/        iOS UI
transcription-service/  Shared relay (Mac auth strategy in M4)
```

### Mac layout rule

**Two panels only:** Sidebar (Folders + standalone Notes, Calendar/Settings pinned at the foot) +
Workspace. No icon rail. No permanent third notes column.
An empty Mac library shows the centered welcome actions alone. Starting a note or creating
a folder reveals the 270 pt sidebar, with no collapse toggle or draggable divider. Its canvas
color matches the workspace in light and dark mode (owner direction, 2026-11-04). Both columns share one content top edge; the window toolbar
has no horizontal separator across the workspace.
Compact Mac pages adapt headers before compressing their titles: actions move below the title when needed.
The calendar retains a month above a scrolling day list when height permits; in short windows the
month and day list scroll together, preserving the minimum week height and access to every note
(Batch 4, owner-authorized 2026-11-04; focused native/visual verification completed 2026-11-05 in `research/as-told-final-audit/BATCH_4.md`).

Mac navigation redesign (owner direction 2026-10-17; iOS unchanged):

- Folders are destinations. Selecting one shows its notes in the workspace (`MacFolderView`); a
  note opens in the same workspace with a `Folder / Note` breadcrumb and Back (⌘[). Folder notes
  are never nested in the sidebar.
- New Note and New Voice Note live on the Notes header in the sidebar (owner, 2026-10-18). They
  are not repeated on the window toolbar or on a folder's page header. ⌘N still starts a typed note
  in the open folder; ⇧⌘R still starts a voice note there. Search is a field at the foot of the
  sidebar, above Calendar; results replace the workspace and clearing the field returns to it.
  Share sits on the note, at the end of its date line, not in the window toolbar. No avatar, no Select Notes
  ellipsis — multi-select and context menus. The Notes section does not collapse. The start cards
  (“Write it. Say it. Keep it.”) show only while the library has no notes, the first open after
  download. A library that already has notes opens the newest note.
- Open in New Window (context menu, or double-click in the sidebar) opens a folder or note in an
  independent window. Only one window edits a note at a time (`MacEditorClaims`); another window
  showing it offers Show Window until the first lets go.
- Settings: the iPhone's, section for section (changed 2026-10-19, owner): optional name at the top (stays on this Mac; no account), Appearance › Theme, Lock, iCloud, About. Forget This Mac moved to the app menu (As Told › Forget This Mac for Voice…).

## 4. Milestone status

| Milestone | Gate | Status |
|---|---|---|
| M0 Audit + baseline | Existing app understood; tests green | **Done** |
| M1 Shared foundation + native Mac | Mac create/edit/save/reopen note | **Done** (build + Mac persistence tests) |
| M2 Unified UI/UX | Shared tokens + redesigned iPhone library | **Done** (`0ba25e0`) |
| M3 Projects + editor parity | Same structured note on both | **Done** (M3.1–M3.5 approved; `ce591e5`) |
| M4 Voice parity + Mac relay security | Mac voice works **locally** against the real microphone and a loopback relay | **Done locally (owner-reported 2026-10-12)** — M4.0–M4.2 built; the owner ran the Debug Mac app with the real microphone against `npm run local:mac -- --real` and reports voice works. Item-by-item results for `docs/m4-local-voice-checklist.md` were not recorded; anything found later goes to M8. Apple-signed `AppTransaction` stays a deferred release gate |
| M5 Optional iCloud sync | Optional sync, safe migration, notes + projects on both, offline edits, conflicts and deletions — no silent data loss. Tested from locally installed, development-signed builds against the CloudKit **development** environment only | **Active** — M5.0–M5.2 built. Development profiles carry `iCloud.com.astold.app` (`c171330`); the Program License Agreement block is closed. One-Mac CloudKit Development integration test passed 2026-10-12 in a throwaway zone. Conflict copies are labeled, and Keep Both syncs the cleared marker. Still open: owner checklist `docs/m5-icloud-checklist.md` (Mac + Simulator; physical iPhone deferred) and the rest of M5.4 |
| M6 Feature completion and reliability | Mac privacy lock, one-note sharing, 30-day Recently Deleted (local and CloudKit tombstone; no schema change), Settings parity. Not a backup system. M5 cross-device checklist is still open and is tested with the rest | **Active** (started 2026-10-16; full regression at the end) |
| M7 Complete UI/UX quality pass | One app-wide design + usability pass on the *finished* feature set, both platforms, both themes (see below) | Pending (after M6) |
| M8 Owner-led local QA | The owner tests both locally installed apps from a checklist; confirmed bugs are fixed and regressions rerun until the owner approves. Automated tests alone never declare release-ready | Pending |
| Release | Signed distribution builds, Apple-signed Mac `AppTransaction` gate, App Store + iCloud capability recheck, reviewed production relay deploy, release-only checks, submission | **Owner approval only** — never started automatically |

**Development order (2026-10-12):** both apps are built and tested locally before any distribution.
Until the owner approves both apps, do not upload to TestFlight, change App Store Connect, request
the In-App Purchase key, enable production Mac voice, deploy either Fly relay, push the branch, or
submit. Release preparation already written (`docs/m4.2-release-prep.md`, `HARDENING-ROLLOUT.md`, the
`Beta` configuration) is kept as-is for the Release phase.

**Deferred release gates.** These are verified only in the Release phase and do not block M4–M8:

1. Apple-signed `AppTransaction` from a distributed Mac build; set `MAC_APP_IDENTITIES` from that
   evidence (`docs/m4.2-release-prep.md` §2 step 4). Development-signed builds get no transaction.
2. App Store Server API In-App Purchase key provisioned by the owner (§3 of the same doc).
3. Live relay hardening: proxy-range probes on a staging app, then the reviewed production deploy
   (`transcription-service/HARDENING-ROLLOUT.md`).
4. CloudKit schema promoted from development to production, and sync rechecked on distributed builds.

**Sequencing rule (2026-10-09):** finish core functionality first (M4–M6), then polish once (M7).
Screens are not redesigned while their features are still changing; M4–M6 fix functional and
correctness problems and leave visual refinement to M7. M7 covers the Mac workspace, iPhone library,
editor, voice, calendar, search, settings, light/dark parity, interactions (hover, animation, focus,
selection, drag and drop), empty and error states, and accessibility, reviewed from real screenshots
of both apps in both themes. The release bar: one premium As Told product on iPhone and Mac — no
basic-looking screens, no dead controls, no inconsistent themes, no unfinished interactions.

## 5. Feature matrix (current → target)

| Capability | iOS now | Mac M1 | Target both |
|---|---|---|---|
| Local notes CRUD | ✅ | ✅ (build + tests) | ✅ |
| Two-panel Mac shell | n/a | ✅ | ✅ |
| Structured editor | ✅ | ✅ AppKit NSTextView (shared DocumentAction) | ✅ AppKit/UIKit shared semantics |
| Projects | ✅ | ✅ Sidebar folders | ✅ |
| Search | ✅ | ✅ | ✅ |
| Calendar | ✅ | ✅ | ✅ |
| Quick Voice | ✅ | ✅ Debug, local relay (M4.2) | ✅ + Mac auth |
| In-note voice | ✅ | ✅ Debug, local relay (M4.2) | ✅ |
| Optional iCloud | Built, opt-in, Development entitlements on (`c171330`) | Built, opt-in, Development entitlements on | ✅ opt-in |
| Export/restore library | Share one note | Share one note | Out of the first release. One-note Share on both. One-note Markdown/text only if small |
| Privacy lock | ✅ | ✅ opt-in, same state machine | ✅ |

## 6. Approval stop-points

Stop and ask before changing:

- Production bundle IDs / App Store Connect records
- Live transcription relay auth or deployment
- Schema migrations that touch production libraries
- Introducing accounts, subscriptions, or mandatory login
- Weakening privacy / verbatim contracts
