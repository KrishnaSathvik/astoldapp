# REA readiness research

Status: COMPLETE — bounded public-documentation survey only.
Access date: 2026-10-23. Owner: REA documentation worker.
Local REA/provider installation and permissions: UNKNOWN to this worker; coordinator must establish them separately. No installs, configuration changes, Notes UI access or REA execution performed.

## Proposed source rows

| Temporary ID | Source / section | Version scope and limitation |
|---|---|---|
| S-REA-01 | [Official README](https://github.com/morluto/rea), Quick start / What you can analyze | Moving main; identity and orientation only |
| S-REA-02 | [Release 6.7.0](https://github.com/morluto/rea/releases/tag/rea-agents-6.7.0), release heading / Highlights | Released 2026-10-18; commit prefix 27dc42d; latest endpoint resolved here on access date |
| S-REA-03 | [Installation](https://raw.githubusercontent.com/morluto/rea/rea-agents-6.7.0/docs/installation.md), Start setup / Check readiness for your task / Ghidra | Release-tagged documentation; not proof of host readiness |
| S-REA-04 | [Apple inventory projection](https://raw.githubusercontent.com/morluto/rea/rea-agents-6.7.0/docs/apple-application-analysis.md), introductory scope / macOS bundle anatomy | Release-tagged documentation; not Notes evidence |
| S-REA-05 | [Native investigation](https://raw.githubusercontent.com/morluto/rea/rea-agents-6.7.0/docs/native-investigation.md), Start with a function / Native desktop observation / Native call observation | Release-tagged documentation; target-specific support remains untested |
| S-REA-06 | [Desktop applications](https://github.com/morluto/rea/blob/main/docs/desktop-applications.md), Desktop installation directories | Moving main; recheck installed-version schema before use |

All sources accessed 2026-10-23. Main-branch sources are deliberately not represented as released-version guarantees. GitHub's commits API could not be accessed through the web tool; the release tag and displayed commit prefix provide the version anchor instead.

## Proposed findings

- **F-REA-01 — documented; S-REA-01, S-REA-02.** The official project is morluto/rea, with rea.tools and the rea-agents npm package identified by its README. The latest release endpoint resolved to 6.7.0. This says nothing about the local installation.
- **F-REA-02 — documented; S-REA-03.** Setup uses `npx rea-agents setup`, previews agent configuration/workflow changes, and requires approval before applying them. `rea setup --client codex --skill=false --dry-run` is a documented planning option for an existing CLI. `rea doctor --client codex --json` checks registration; `rea doctor --provider ghidra --json` checks that provider. Doctor is read-only, but configuration readiness does not prove a live MCP connection. Discover `tools/list`, then `binary_session` with `{}` for per-operation availability. Ghidra support requires an existing 12.1.x installation, its declared full 64-bit JDK, and a matching host decompiler; documented verification used 12.1.4/JDK 21. Setup does not install Ghidra or Java.
- **F-REA-03 — documented; S-REA-04.** Apple inventory projection reports paths, hashes, formats and bundle layout without executing the app. Framework-family hints and bridge pairs are hypotheses; they do not establish loaded frameworks, Swift/Objective-C usage or executed calls. Plist semantics and signatures require separate inspections. Partial inventory cannot establish absence.
- **F-REA-04 — documented; S-REA-05.** Native providers support function inventory, assembly and pseudocode. Static function/reference output does not prove execution. Native UI capture selects an existing PID/window; screenshots require macOS 14+ ScreenCaptureKit and appropriate Screen Recording/Accessibility access. AX actions can alter app data; failure can follow a completed action. REA does not launch the selected app for this UI workflow. Native call observation instead launches an owned process under LLDB and requires debugging permission; hardened targets without get-task-allow cannot be debugged. Do not assume Notes is eligible or alter its protections. These are distinct capabilities with distinct preconditions.
- **F-REA-05 — documented; S-REA-06.** The current main-branch desktop inspection guide describes bounded directory/header inspection without a native provider or active binary session. It does not execute the target. Availability in the installed release must be confirmed before choosing this operation.

## Next bounded probes (recommendations, not findings)

1. Coordinator records any existing CLI version and available MCP schemas without fetching packages. If absent, mark REA unavailable and continue ordinary read-only bundle work.
2. If installed, use the release-matching doctor/schema guidance above; retain sanitized readiness evidence and distinguish missing engine, missing registration and disconnected session.
3. Select a provider-free inventory operation only after schema verification. Defer UI to the coordinator's lease and safe synthetic workspace; defer decompilation until a provider is actually verified.

The proposed rows are ready for coordinator deduplication/import; this worker did not modify shared registers or dossier documents.
