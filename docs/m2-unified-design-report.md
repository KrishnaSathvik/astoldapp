# M2 — Unified macOS + iOS UI/UX Redesign

**Status:** Complete (local; not pushed)  
**Branch:** `feat/astold-unified-mac-ios`  
**Prior commit (M0/M1):** `5c32934` — `feat(macos): establish native As Told app foundation`  
**M2 changes:** uncommitted working tree (ready for review / commit on request)

---

## Objective met

Both apps share one monochrome, spacious, native As Told identity:

- **Mac:** two panels only (sidebar ≈280pt + workspace). No icon rail, no middle note column.
- **iPhone:** Projects + Notes library; Calendar / Settings at the bottom; Search / New Note / Quick Voice in the header chrome.
- **Projects:** honest empty state only (no fake Create Project, no invented persistence).
- **Voice:** iPhone Quick Voice + in-note voice preserved; Mac mic control visible but clearly unavailable until M4.
- **iCloud Sync:** Settings entry labeled **Coming later** (no fake toggle).

---

## Screenshots

Real captures under [`docs/m2-screenshots/`](./m2-screenshots/). Index: [`docs/m2-screenshots/README.md`](./m2-screenshots/README.md).

Inspect these before approving M3 — architecture can pass tests and still look ordinary; this milestone is the visual gate.

---

## Automated test results

| Suite | Result | Notes |
|-------|--------|-------|
| AsToldMac unit tests | **4 / 4 passed** | Baseline was 2; added `MacDesignStateTests` (workspace selection + sidebar visibility) |
| Yourly unit tests | **1373 / 1373 passed** | Matches prior baseline; includes new `DesignSystemTokenTests` |
| YourlyUITests (Library + Navigation + Handoff) | **23 / 23 passed** | LibraryUITests, NavigationUITests, NavigationHandoffUITests |

Manual checks exercised during capture:

- Note create / edit / save / reopen (Mac persistence tests + screenshot seed notes)
- Light / dark theme switching on both platforms
- Mac window resize (narrow capture)
- No insecure Mac transcription path introduced

---

## Accessibility findings

**Strengths**

- Semantic tokens (`Color.ds.*`) drive light/dark; contrast is high monochrome (black/white/gray).
- Mac surfaces expose identifiers: `mac-sidebar`, `mac-workspace`, `mac-calendar`, `mac-search`, `mac-settings`, `mac-note-editor`, footer `mac-footer-calendar` / `mac-footer-settings`.
- Mac mic control: `accessibilityHint("Unavailable until Mac voice security ships")` when disabled.
- iOS library: `library-list`, per-note `library-note-<uuid>`, empty-notes identifier; Calendar / Settings bottom bar labels.

**Gaps / follow-ups (non-blocking for M2)**

- Dynamic Type stress-testing on the new library cards was not exhaustively measured.
- Mac search field focus ring relies on system defaults; no custom high-contrast focus chrome beyond `DSInteraction`.
- Voice recording panel received design-token polish only where safe; full Voice UI a11y audit remains tied to M4 on Mac.

---

## Files changed (M2)

**Shared design system**

- `Core/DesignSystem/DSColor.swift` — semantic palette wiring
- `Core/DesignSystem/DSInteraction.swift` *(new)* — selection / hover / focus / motion helpers
- `Resources/Assets.xcassets/*` — monochrome light/dark colorsets; new `Sidebar`, `Border`, `SelectionFill`
- `Tests/YourlyTests/DesignSystemTokenTests.swift` *(new)*

**Library (iOS)**

- `Features/Home/HomeView.swift` — Projects + Notes library root
- `Features/Library/LibraryNotesList.swift` *(new)*
- `Features/Library/LibraryBottomBar.swift` *(new)*
- Calendar / Search / Profile (Settings) surface polish

**Mac**

- `Mac/MacSidebarView.swift`, `MacRootView.swift`, `MacWorkspaceView.swift`, `MacNoteEditorView.swift`, `AsToldMacApp.swift`
- Menu shortcuts: New Note (⌘N), Search (⌘⇧F), Calendar (⌘⇧L), Settings (⌘,)
- `Tests/AsToldMacTests/MacDesignStateTests.swift` *(new)*

**Tests / project**

- `Tests/YourlyUITests/NavigationUITests.swift` (+ handoff / table presentation label updates)
- `project.yml` — Mac design-state test membership

**Docs / captures**

- `docs/m2-screenshots/*`
- this report

Untracked and **not** part of M2: `AGENTS.md` (pre-existing; leave unstaged).

---

## Known issues

1. **Projects are placeholders** — expandable project folders and real nesting wait for M3.
2. **Mac Quick Voice** — control is present and disabled with honest copy; no transcription until M4 (App Attest / secure path).
3. **iCloud Sync** — Settings shows “Coming later”; no toggle that pretends to work (M5).
4. **Editor engine** — visual chrome / spacing only; formatting engine unchanged by design.
5. **iOS library dark capture** — required a clean reinstall + pre-grant of microphone TCC so a stuck system prompt did not overlay the library (product behavior unchanged).

---

## M3 dependencies

M3 (Projects + editor parity) should build on this UI without redesigning navigation:

1. **Project model + persistence** (SwiftData) — replace empty Projects state; nest notes under expandable folders in the existing sidebar/list components.
2. **No third column on Mac** — project expansion stays inside the left sidebar.
3. **Editor parity gaps** — Mac contextual formatting vs iOS `EditorView` richness (headings, lists, checklists, paste, links, code, tables) as specified; still do not rewrite storage.
4. **Create Project** — only expose controls once persistence works.
5. **Keep note semantics** — standalone NOTES list remains for unassigned notes; no chat metaphor.

Out of scope until later milestones: Mac secure voice (M4), CloudKit / `@Attribute(.unique)` migration risk (M5), release packaging (M6).

---

## Milestone status

| Milestone | Status |
|-----------|--------|
| M0 — Repository audit | Complete (`5c32934`) |
| M1 — Native Mac foundation | Complete (`5c32934`) |
| M2 — Unified UI/UX redesign | **Complete (awaiting visual approval + optional commit)** |
| M3 — Projects + editor parity | Pending |
| M4 — Full voice parity | Pending |
| M5 — iCloud synchronization | Pending |
| M6 — Testing and release | Pending |

No push. No deployment. No schema / CloudKit work in this milestone.
