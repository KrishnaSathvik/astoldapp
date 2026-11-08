# Session 003: static CLI startup trace

Status: COMPLETE for this bounded source inspection. Operational readiness remains BLOCKED by previously recorded timeouts; exact cause UNKNOWN.

Material new result: the inspected direct-analysis path defers provider configuration parsing and binary-session creation until command execution. The doctor registration likewise puts doctor imports inside its command callback. Missing Ghidra therefore is not established as a prerequisite failure for help merely because doctor also timed out.

## Proposed evidence

**E-REA3-01:** `evidence/session-003/rea-startup-static.json`. Installed dispatcher and CLI source excerpts, exact line ranges, file SHA-256 hashes and UTC timestamp. Reproduce from workspace using `python3 drafts/session-003-rea/inspect.py`. Script reads JavaScript as text, never evaluates it; rerunning replaces this owned evidence file. No actual environment values or home configuration were read.

## Proposed findings

- **F-REA3-01 — static-supported; E-REA3-01.** The ordinary dispatcher imports the CLI modules, normalizes/validates arguments, checks `cliConfigurationError(process.env)`, creates the CLI, then calls `.serve`. The inspected `cliConfigurationError` checks only REA_LOG_LEVEL syntax. It does not itself validate native-provider installations. This does not establish that other imported initialization is side-effect-free.
- **F-REA3-02 — static-supported; E-REA3-01.** The bundle invokes `init_cli()` at top level. `createCli` snapshots the supplied environment, constructs a direct-analysis facade and logger, creates the CLI object, registers commands, decorates output/default handling, and returns it. Thus registration occurs before help is served. This is control-flow evidence, not execution timing.
- **F-REA3-03 — static-supported; E-REA3-01.** `createDirectAnalysis` stores `parseConfig` in a callback and puts binary-session imports inside async callbacks. The inspected facade construction does not invoke these callbacks. The doctor command stores imports of Doctor and doctorRuntime inside its `run` callback. Registering that command is distinct from executing its readiness checks.
- **F-REA3-04 — unknown; E-REA3-01.** No concrete failing prerequisite or stall is identified. The evidence narrows the startup model but does not localize the previous timeout. It does not establish whether execution reached imports, argument validation, registration, help formatting or a command callback. Imported module initializers and third-party CLI internals were not exhaustively audited.

## Interpretation and next probe

Do not recommend installing Ghidra or changing configuration as a demonstrated fix for the help timeout. No causal link to the separately observed `/usr/bin/otool` timeout is established. A future diagnostic could add phase markers to a reviewed private dispatcher copy to distinguish module import, CLI creation and `.serve`; that would require separate execution review because imported code can have side effects. No such copy was made or executed here.

Scope: no network, JavaScript execution/import, REA command, process enumeration, Notes access, home configuration/environment inspection, installation or configuration change. Stop here: further static expansion without a measured phase would have diminishing diagnostic value.
