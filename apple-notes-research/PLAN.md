# Research plan and gates

## P0 — Environment and capability verification

Record host and target versions, app path/hash, hardware architecture, test-account isolation, account type, feature availability, native UI tools, REA version and provider availability. Verify operation schemas against the installed release. Inspect the app without modifying it. Establish synthetic evidence paths and a session ID.

Gate: environment record complete enough to reproduce; unavailable capabilities named. Do not block public-source research on native tools.

## P1 — Product and UI survey

Inventory every visible menu, toolbar action, preference, view and integration. Record feature variants by account/hardware/configuration. Walk core flows with screenshots and structured observations. Measure layout with display resolution, scale factor, window dimensions and locale recorded. Use logical points and pixels distinctly. Cover light/dark, narrow/wide, focus, selection, empty, populated, error and disabled states where available. Add newly discovered features to the matrix.

Gate: all discovered features have owners and dispositions; baseline create/edit/search/organize flows recorded before deeper tracing.

## P2 — Structural architecture

Inventory bundle components, resources, plists, entitlements, Mach-O dependencies and helper candidates. Inspect selected functions with a supported native provider if available. Distinguish static dependency edges from runtime observations. Note dependencies outside the bundle and dyld shared-cache gaps. Select three high-value vertical traces: edit-to-persist, query-to-result, attachment-to-reopen.

Gate: architecture map includes edge evidence and unknowns; no claim rests on naming alone.

## P3 — Controlled feature experiments

Run editor, persistence, search and attachment protocols. Use fresh/repeatable fixtures and pre/post state. Verify plain text, formatting, tables, checklists, links and attachments; repeat after relaunch. Test title/body matching, duplicates, Unicode, ranking and indexing delay. Map storage changes to operations only when isolated observations support it.

Gate: each trace has UI steps, raw evidence, findings and unresolved boundaries. Unsupported steps are blocked explicitly.

## P4 — Advanced behavior

Run sync/offline/collaboration only with designated isolated accounts/devices. Test serialization of operations and observable conflict outcomes, without claiming a synchronization algorithm from UI alone. Explore available import/export, Quick Note, system search, share extensions, accessibility and version-dependent features. Run non-destructive performance tests; normal quit/reopen first. Forced termination is outside the default scope.

Gate: advanced features have results or concrete blockers. No invented performance numbers or simulated iCloud evidence.

## P5 — Synthesis and review

Merge role outputs, audit evidence links, reconcile contradictions, calculate coverage by explicit denominator, and produce docs/12-findings-and-options.md. Keep our architectural options in a separate section. Review confidence and scope; ensure static evidence is not presented as runtime proof. Run validator with --final. Final state may contain BLOCKED items with reasons; disclose counts and major gaps.

## Scheduling

First session: P0 plus inventory and one complete create/edit/reopen flow if native access allows. Next sessions: P1/P2, then P3, then available P4 and P5. These are work batches, not fixed time promises. After two unproductive probes for the same question, document the failed approaches and choose a higher-value probe or leave it unknown.

## Priorities

P0: create/edit/autosave/reopen, folder/list/editor navigation, search, attachments, evidence quality.
P1: rich editing, organization, keyboard/undo/accessibility, storage and components.
P2: multi-device sync, collaboration, rare integrations and deep native details requiring additional access.

## Definition of done

Every feature has a status and reason; every finding links to retained evidence/source; all diagrams label uncertain edges; core flows include repeatable experiment records; performance results name workload and repetitions; proposed improvements cite observed friction rather than personal preference alone; limitations and next experiments are prominent. No percentage implying all internals were recovered.

## Final disposition

Current app-file/public-documentation deliverable is COMPLETE with declared gaps. This does not mean all original behavioral gates were passed.

| Phase | Disposition |
|---|---|
| P0 | Identity and available capabilities recorded; runtime/isolation prerequisites BLOCKED |
| P1 | Documented/static inventory delivered; actual UI/behavior survey BLOCKED |
| P2 | Bounded static architecture delivered; deep tracing/provider analysis BLOCKED |
| P3 | All controlled experiments BLOCKED by personal-account boundary |
| P4 | Runtime integrations/performance/sync/collaboration BLOCKED; documentation delivered |
| P5 | Consolidated reports, evidence review and final validation completed with gaps |

No request to inspect the personal account is pending. Future experimental work requires a separate safe environment. Exact proof and archive checks are recorded in VALIDATION.md.
