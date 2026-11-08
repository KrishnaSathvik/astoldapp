# Environment and capabilities

Status: COMPLETE
Scope: read-only identity and capability assessment, with untested capabilities explicitly listed.
Target: Notes 4.13 (3146.141.6), macOS 26.6.2 (25G83).
Owner: coordinator. Finalized 2026-10-24.

## Identified target

F-001/F-002, E-001: host reports macOS 26.6.2 build 25G83, arm64. The installed target is `/System/Applications/Notes.app`, identifier `com.apple.Notes`, version 4.13, build 3146.141.6. `file` reports x86_64 and arm64e executable slices. Executable SHA-256:

`d95c11101f67217d37df1fa084791493b5470ddc437872c503d88ecff8cb7637`

Repeated captures E-004/E-008 match that hash. F-015/E-008 records minimum OS metadata 26.6 for this bundle, not all Notes 4.13 builds.

## Capability disposition

| Capability | Verified result | Limits |
|---|---|---|
| Static bundle/plist/XML/NIB token inspection | Captured and hashed | Tokens are not decoded UI or runtime proof |
| Dylib path inventory | 107 paths per slice match direct developer otool (F-009) | Versions, load flags and runtime use unverified |
| Node | Package-free launch succeeds (F-010) | Minimal environment only |
| REA CLI | 6.7.0 help and signature schema/help succeed (F-017) | Does not establish analysis/provider/MCP readiness |
| Signature inspection | Direct codesign diagnostic retained; REA operation timed out (F-018) | Security conclusion unresolved; see final readiness disposition |
| Native provider | No working provider verified | PATH absence is not proof no installation exists |
| Native UI | node_repl exposed; computer-use package/permissions not tested | UI intentionally excluded |
| Isolated store/devices/collaborator | Not established | No behavior/sync/collaboration tests |

The user confirmed this account contains personal notes. Account type, locale, display scale, theme and Notes settings were not inspected. No Notes launch, UI call, screenshot, user-container/store read, Apple Event or mutation occurred. No tool installation or configuration change was made.

## Reproducibility and gaps

Retained raw records include argv, timestamps, scope and failures. Direct developer otool works; early dispatcher timeouts are historical, not a claim that all tool launches fail. Successful REA discovery used explicit `/opt/homebrew/bin/node` and a PATH-only environment; causation for earlier timeouts is unknown. Exact CPU model, display geometry and runtime account configuration matter only to future behavioral/performance work, which is blocked.


## Final signature disposition

F-019/E-013 shows several sequential subprocess stages and 60-second internal deadlines. The outer 15-second timeout cannot identify a failed stage. The tool also limits signature conclusions to a byte snapshot; trust validation and filesystem signing context are outside that result. The warning remains unresolved, not a Notes security finding. See drafts/final-rea/readiness.md.
