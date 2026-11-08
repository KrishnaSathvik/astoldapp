# Session 004: explicit Node, minimal-environment help

Status: COMPLETE for one authorized help probe. Provider and MCP readiness remain UNRESEARCHED by this probe.

The command `/opt/homebrew/bin/node /opt/homebrew/lib/node_modules/rea-agents/scripts/rea.mjs --help` exited 0 in **2.355 seconds**, with no stderr. Its environment contained only PATH (`/opt/homebrew/bin:/usr/bin:/bin`), and stdin was closed. The help header reports REA 6.7.0. Timestamp: 2026-10-24T06:27:37Z.

**Proposed E-REA4-01:** `evidence/session-004/rea-help-minimal.json` retains the exact command, timestamps, timeout (12 seconds), package version, dispatcher hash, full stdout/stderr, exit status and limitations. Reproducer: `drafts/session-004-rea/probe.py`; exclusive file creation prevents accidental reruns from overwriting evidence.

**Proposed F-REA4-01 — observed; E-REA4-01:** The installed CLI successfully renders help through the explicit Node executable under the recorded minimal environment. This replaces a blanket claim that REA cannot run with a narrower result: prior launch configurations timed out, while this one succeeded. Different executable resolution, environment, timing and cache state remain possible explanations; causation is not established.

**Proposed F-REA4-02 — observed; E-REA4-01:** Help advertises command discovery and a `--schema` flag for command JSON Schema. It lists Apple inventory projection, compiled Interface Builder decoding, dylib resolution, native UI observation and native-call observation among commands. Advertised commands are not verified operational capabilities. This probe did not retrieve a command schema or invoke any analysis, doctor, provider or MCP operation.

Preflight: dispatcher source was reread; `--help` takes the ordinary CLI branch, which imports CLI modules and registers commands before serving arguments. Prior static inspection found doctor and direct-analysis execution deferred to callbacks. Third-party/import initialization was not exhaustively audited. The invocation requested no mutations and captured only public CLI help; no personal Notes, app UI, account/store contents or inherited environment values were inspected.

Next useful step: inspect one command's schema under the successful launch configuration if separately authorized, then select a strictly bundle-only operation. No additional runtime probes were attempted in this assignment.
