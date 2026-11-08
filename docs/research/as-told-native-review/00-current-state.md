# As Told native review — current state

Review date: 2026-10-30 (America/Chicago). Investigation and planning only. Start with [implementation plan](07-implementation-plan.md), then [validation](08-validation-and-open-questions.md).

## Evidence boundary

**STATIC** means traced in the current local source, not a successful app run. **OBSERVED** means a tool or live browser result from this review. **RISK** means an identified failure path whose user-visible consequence needs reproduction. **PROPOSED** means future work. **HISTORICAL** means an existing report, not a result on this tree.

No native app tests executed successfully. Xcode 27.1 (27A9275) reports an unaccepted license; project listing, simulator enumeration and both targeted test attempts exit 69. See the exact commands and outputs in `evidence/check-1.txt` through `check-5.txt`. No real note store, cloud environment, microphone, account or production service was exercised. The reference website was inspected using its synthetic demo content.

## Local source of truth

- Branch: `feat/astold-unified-mac-ios`.
- HEAD: `8ad41c26f5585ade1e833f28038ade176055f474`.
- This is a dirty, implemented repository, not the specification-only repository described by the opening lines of AGENTS.md and CLAUDE.md.
- The audit uses working files, including untracked files. `evidence/initial-status.txt` records the status before report creation; `evidence/source-manifest.json` records SHA-256 hashes of 703 existing tracked/untracked files visible to Git (excluding this review and browser artifacts). This is a local evidence manifest, not a copy of personal app data.
- Modified work spans the app shells, editor adapters, calendar, voice presentation, persistence, sync, lock, settings, tokens, tests and specs. `LibraryBottomBar.swift` is staged for deletion. Untracked implementation includes `FolderNotesPage`, `DeletionRetention`, `RecentlyDeletedNotes`, `MacNavigation`, `MacEditorClaims`, `MacFolderView`, `MacSettingsView`, sharing/theme components and passcode support. These are part of the baseline, not features proposed here.
- All 17 research files `apple-notes-research/docs/00-environment.md` through `16-keyboard-and-transfer.md` are available and reviewed. No missing dossier files.
- No comparison with an As Told remote branch was needed to determine current behavior. No assertion that GitHub contains this work is made.

## Build configuration, inspected statically

`project.yml` owns generation; existing `Yourly.xcodeproj/project.pbxproj` and shared scheme files exist. The generated project includes the untracked Mac navigation/claims source files. No project regeneration was performed.

| Target/scheme | Current definition |
|---|---|
| `Yourly` | Native iPhone, iOS 26.0, bundle `com.astold.app`, portrait, no Catalyst or Designed for iPad/Mac; App + Features + Core + Models + Resources |
| `AsToldMac` | Native macOS 26.0, bundle `com.astold.app`, SwiftUI/AppKit; selected shared feature files plus Core/Models; UIKit editor, iPhone App Attest/config excluded |
| `YourlyTests`, `YourlyUITests` | iPhone unit/UI bundles; both included in Yourly scheme |
| `AsToldMacTests` | Mac suites plus selected shared voice/sync/migration suites |
| `AsToldMacUI` | Separate Mac UI scheme using `AsToldMacUITests` |
| `AsToldMacBeta` | Beta configuration for run/profile/analyze/archive; staging relay; not approval to distribute |

Configurations are Debug/Beta/Release. iCloud compilation and entitlement suffix are enabled in project configuration, but product sync remains opt-in. iOS App Attest and push use development in Debug and production in Release/Beta. Both platforms name `iCloud.com.astold.app`. Mac entitlements include sandbox, microphone, network client and user-selected read/write; Mac push remains development. Mac Release relay URL is empty; Beta names staging. Provisioning and executable entitlements were not verified by a build.

## Decisions that remain binding

`RULES.md` §0a supersedes older Home/All Notes, no-folder and Pro-sync fences. Preserve native apps, no account wall, flat Folders (stored as Project), local-first storage, optional private iCloud, one-note sharing, 30-day deleted-note recovery, verbatim voice and server-side API keys. No full-library import/export or backup system in this release.

The accepted Mac direction is implemented in `MacRootView` (`NavigationSplitView`), `MacNavigation.destination`, `MacWorkspaceView`, `MacFolderView` and `MacSidebarView`: **two panels; folders open their lists in the workspace; a note replaces that list with Back; Open in New Window is explicit**. No third column is recommended. Window targets are Codable and navigation is per-window. The first editor claims a note; subsequent windows show an ownership handoff instead of concurrent text buffers. System restoration and claim lifecycle need runtime checks.

## Documentation discrepancies

| Older claim | Current source / authority |
|---|---|
| AGENTS/CLAUDE: no application code; first ticket APP-001 | Both native apps and extensive tests exist. Do not restart implementation. |
| Roadmap introduction: no CloudKit; Pro work unbuilt | `Core/Sync` already implements opt-in CKSyncEngine; §0a and `docs/11-unified-mac-ios.md` win. |
| Architecture diagram and Home pagination describe an iPhone chronological browser | Unified library uses folders and standalone notes. Old timeline files still exist; presence does not establish active routing. |
| Voice V2 introduction: implementation not started | Its §2 and actual state machine include Quick Voice, pause/resume and recovery. |
| M3.3 report: no Mac cards or toolbar | M3.5 and current Mac presenters/format commands supersede this. |
| M4.1 report: Mac has no network entitlement | Current entitlement has outbound network and M4.2 relay wiring. Release availability remains gated. |
| Model comment/older §5: deletedAt only short undo state | §0a and `DeletionRetention` now require 30 days. |
| Historical toolchain/test counts | This host reports Xcode 27.1; no fresh passing native results. |

Owning documents consulted: AGENTS.md, CLAUDE.md, RULES.md; README decision map; architecture §§5, 7–13, 20–24; design reference/direction/accessibility sections; V2 roadmap; Voice V2 shipped-state inventory; unified Mac/iOS direction and milestones; Mac M3.3/M3.5/M4.1 reports; M5 sync design and checklist. This review does not amend their locked decisions.

## Deliverables

1. [iOS audit](01-ios-audit.md)
2. [Mac audit](02-macos-audit.md)
3. [Shared contracts](03-shared-core-and-data-contracts.md)
4. [Apple Notes crosswalk](04-apple-notes-crosswalk.md)
5. [Calendar reference review](05-calendar-reference-review.md)
6. [Decision matrix](06-decision-matrix.md)
7. [Implementation plan](07-implementation-plan.md)
8. [Validation and questions](08-validation-and-open-questions.md)
