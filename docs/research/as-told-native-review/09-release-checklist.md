# Native release checks after M3

M1 remains verified. Focused M2/M3 evidence does not waive the release gates.

| Check | Current evidence / remaining work |
|---|---|
| Durable saved baseline; injected failure → retry → independent disk reopen | Passed on iOS and Mac. M2/M3 evidence records exact selections. |
| Actual error-banner Retry interaction — Mac | Passed in production XCUITest with Debug-only in-memory failure injection; exact title survives navigation/reopen. |
| Actual error-banner Retry interaction — iOS | **Open.** Hosted persistence retry passes; no iOS XCUITest button click is claimed. |
| Active table-cell commit — Mac | Passed hosted native delivery, injected inactive scene phase, navigation, and real window-close/handoff routes, then disk reopen. Actual OS suspension/termination remains separate validation. |
| Active table-cell commit — iOS background/navigation | **Open.** Typed/transcript native navigation is covered, but this specific active-cell/OS-background combination is not yet certified. |
| Completed / inserted / persisted transcript distinction | Implemented and tested. Completion announcement does not claim insertion or persistence. |
| Duplicate/stale transcript callbacks; current ownership; newer edits; no retranscription for save retry | Passed focused fake-service tests on both platforms, plus native editor/handoff checks. |
| Successful-transcription audio cleanup and existing cancellation/consent/recovery | Preserved; focused suites pass. No new audio retention exception. |
| Transcript survival after crash, force quit, OS termination or restart while save is failing | **Not implemented or demonstrated. Product-contract decision required.** See the separate pending-text recovery proposal; failed words currently survive only in memory. |
| M4 timestamps | Separate; no no-op timestamp changes in M3. |
| M5 calendar | Correctness/freshness/selection investigation precedes appearance work. Untouched in M3. |
| Broader native diagnostics/accessibility and full release matrix | Remain open under M6/release validation. |

Evidence: [M2](evidence/m2/status.md), [M3](evidence/m3/status.md), [restart decision](evidence/m3/restart-recovery-decision.md).
