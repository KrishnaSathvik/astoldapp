# Session 002: bounded REA startup diagnosis

Status: COMPLETE for two diagnostic probes; operational REA readiness remains BLOCKED by earlier timeouts.
Captured: 2026-10-24 UTC / 2026-10-23 America/Chicago.

## Result

Basic Node startup works. The installed REA dispatcher loads a broad CLI module before serving ordinary CLI arguments, including help. This identifies a plausible shared startup area for the reported help/doctor delays, but does not identify the failing dependency or prove that module loading caused either timeout. No REA runtime command was retried.

## Proposed evidence rows

| Temporary ID | Raw path | Operation and limits |
|---|---|---|
| E-REA2-01 | evidence/session-002/rea-package-static.json | Read five selected installed-package files; retain hashes, metadata, dispatcher text, import specifiers and selected command-name lines. No package evaluation. Full CLI bundle was read for counting/hashing but only selected facts retained. |
| E-REA2-02 | evidence/session-002/rea-node-baseline.json | Explicit Node executable, no package imports, minimal PATH-only environment, five-second subprocess timeout. Exit 0 in 0.073 seconds; no stderr. |

Reproduce with `python3 drafts/session-002-rea/probe.py` from the research workspace. The script overwrites only its two owned evidence files; copy them first if preserving this exact capture is necessary.

## Proposed findings

- **F-REA2-01 — static-supported; E-REA2-01.** The installed package declares version 6.7.0, `scripts/rea.mjs` as its executable, and Node compatibility `^22.19.0 || ^24.11.0 || >=26.0.0`. Package metadata is not a successful runtime readiness check.
- **F-REA2-02 — observed; E-REA2-02.** `/opt/homebrew/bin/node` executed a package-free diagnostic successfully, reporting v26.12.0 / arm64 / darwin. This rules out a universal failure of this executable to start under the recorded minimal environment. It does not test the inherited CLI environment or REA.
- **F-REA2-03 — static-supported; E-REA2-01.** The dispatcher imports `dist/cli-runtime/cli.js` before normal CLI argument validation and serving. This file is 1,944,088 bytes and contains 90 static import statements. The dispatcher handles MCP mode on a separate branch. These are static implementation facts, not measured import cost.
- **F-REA2-04 — inferred; E-REA2-01, E-REA2-02 plus coordinator's earlier timeout evidence.** Shared REA CLI initialization is a candidate explanation for both prior timeouts. Alternatives include inherited Node options, configuration validation, command registration work, filesystem latency or dependency initialization. A provider-only explanation is not established by a help timeout. Falsification/next probe: an explicitly reviewed, isolated import-timing diagnostic or inspection of CLI initialization; avoid repeating the unchanged help and doctor calls. No particular root cause has been proved.

## Boundaries

No Notes UI, process enumeration, container/database reads, app launch, provider launch, installation or configuration change. No live MCP schema availability established. Package command strings are not a substitute for a live `tools/list`/session readiness result. Stop after these two probes; continue static Notes bundle research independently.
