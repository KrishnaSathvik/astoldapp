# Final REA signature disposition

Status: COMPLETE for bounded static tool diagnosis; signature diagnostic remains BLOCKED/UNKNOWN. No additional runtime probe was justified.

## Retained evidence

Proposed **E-REA5-01**: `evidence/session-005/rea-signature-path.json`; installed package source excerpts with line numbers and SHA-256 hashes. Both ordinary source modules and shipped CLI bundle chunks were inspected. Reproducer `drafts/final-rea/inspect.py` reads text only and refuses to overwrite evidence.

## Proposed findings

- **F-REA5-01 — static-supported; E-REA5-01.** Signature inspection uses a digest-verified Mach-O snapshot, then sequential display, designated-requirement and entitlement captures. The command runner first resolves tools via `/usr/bin/xcrun --find`, samples the resolved executable hash, then launches the resolved command. Each native command has a 60,000 ms internal timeout. The earlier outer 15-second deadline is shorter than even one such internal deadline; its expiration does not identify which stage stalled or prove REA would never return.
- **F-REA5-02 — static-supported; E-REA5-01.** The installed Darwin process-ownership support includes a Swift compiler preparation path whose default launcher is `/usr/bin/xcrun`. This is an additional possible prerequisite in owned subprocess handling. Static presence does not prove that the prior signature attempt reached or waited in this path.
- **F-REA5-03 — unknown; E-REA5-01 and coordinator's existing signature timeout/warning evidence.** No returned REA analysis resolves the earlier invalid-entitlements-blob diagnostic. Possible wait stages include module/session initialization, snapshot/identity work, ownership preparation, tool resolution and codesign execution. There is no phase trace selecting among them. The evidence does not establish invalid signing, missing entitlements, relaxed protections or a Notes defect.
- **F-REA5-04 — static-supported; E-REA5-01.** Even a successful REA signature report explicitly limits itself to a byte snapshot; filesystem-bound signing context and trust validation are not examined. It would not alone settle overall platform trust or validate all bundle resources.

## Final disposition and next probe

Keep the earlier warning verbatim in its existing evidence and label its meaning unresolved. Preserve the 15-second timeout as a tool result, not a product finding. Do not alter/re-sign Notes or weaken protections. No unchanged signature retry, provider launch, package install or configuration change was performed.

The concrete gap is lack of phase-specific execution evidence and a completed signature result. If this is investigated later, first use a reviewed bounded diagnostic that isolates xcrun/tool readiness from the Notes target, then decide whether a longer supervised signature operation is warranted. Simply increasing the timeout would not establish the original cause. Finalize the present dossier with this gap; other static bundle evidence remains valid within its own scope.

Scope: two targeted static inspections (signature/runner path, then process-ownership prerequisite path). No Notes UI, user store, process enumeration, network, JavaScript execution or new native command run.
