# Apple Notes — final research dossier

Status: COMPLETE
Scope: completed app-file and public-documentation investigation, with explicit blocked behavioral work. Not exhaustive reverse engineering.
Target: Notes 4.13 (3146.141.6), macOS 26.6.2 (25G83), arm64 host.
Finalized: 2026-10-24. Owner: coordinator.

The package establishes the installed app’s identity, declared interfaces, dependency paths and documented feature conditions. It does not establish runtime editor, storage, search or synchronization mechanisms. The user confirmed personal notes on this Mac; opening Notes, inspecting its store and testing against that account were excluded throughout.

## Findings by evidence strength

| Classification | Count | Meaning in this dossier |
|---|---:|---|
| Observed | 6 | Host/tool output only; no observed Notes workflow |
| Static-supported | 13 | Installed bundle metadata, resources, dependency paths and tool source |
| Documented | 20 | Apple-published behavior; 19 guide/support findings plus one older security-design finding |
| Inferred / unknown finding rows | 0 | Unknown mechanisms are retained as explicit questions and limitations, not invented findings |

There are 39 findings, 13 evidence records, 21 sources (20 Apple pages and one REA guide), and five research run records. Four bounded research runs completed; initial environment work is BLOCKED on excluded runtime prerequisites. No functional Notes experiment executed: 0/10 protocols run, and all 12 baseline behavioral categories remain BLOCKED. These denominators do not measure completeness of Apple Notes internals.

## Main results

1. **Installed identity is pinned.** F-001/F-002: macOS 26.6.2 (25G83), Notes 4.13 (3146.141.6), x86_64/arm64e app slices. Repeated executable hashes agree across retained captures. F-015 records minimum OS metadata for this build only.
2. **Static boundaries are mapped.** F-003/F-009: all 107 dependency paths in each slice agree with direct developer otool. F-004 maps five extension types. The map establishes linkage/containment, not executed responsibilities.
3. **Editor interfaces are distinct from storage.** F-006/F-008: scripting HTML/plaintext interfaces and editor-resource names exist. Neither proves canonical serialization, TextKit version or active editor implementation.
4. **Portability has documented limits.** F-D2-05/F-D4-03 and F-007/F-013 support Markdown import/export availability as documentation plus installed declarations; unsupported ENEX features/attachments can be omitted. No lossless Markdown/PDF round trip was demonstrated.
5. **Feature conditions matter.** F-D3-01–04 cover locking, tags, attachments and Math Results. Scanned documents are allowed by the locking guide while attached PDF/document files are excluded. F-D2-06’s audio device-language list is not recognition-accuracy evidence. F-D4-02’s sent-copy password boundary does not imply unencrypted transport.
6. **Tool discovery works; deeper readiness is limited.** F-017 confirms REA 6.7.0 help/schema under an explicit Node/PATH-only launch. F-018/F-019 retain a signature-operation timeout and explain why an outer 15-second limit cannot identify a stalled subprocess stage. No native provider or MCP analysis session was verified.

## Report map

- [Environment](00-environment.md) and [feature inventory](01-feature-inventory.md)
- [Static architecture](04-architecture.md) and [document/type map](13-document-type-map.md)
- [Feature prerequisites](14-feature-prerequisites.md), [evidence crosswalk](15-evidence-crosswalk.md), [keyboard/transfer constraints](16-keyboard-and-transfer.md)
- [UI](02-ui-atlas.md), [workflows](03-workflows.md), [editor](05-editor.md), [storage](06-storage.md), [search](07-search.md), [sync](08-sync-collaboration.md), [integrations](09-integrations.md), [performance](10-performance.md)
- [Evidence review](11-evidence-review.md), [canonical findings](../registers/findings.json), [source URLs](../registers/sources.json)

## Contradictions and uncertainties

No runtime contradiction was tested. The import/export guide’s introduction is narrower than its Markdown sections; use the specific sections rather than treating the introduction as exhaustive. The older Platform Security page and macOS26 locking guide differ in attachment-list specificity; do not silently merge them. The 2024 passphrase design in F-D5-01 is not proof of current login-password encryption internals.

The early `codesign` entitlement warning remains unresolved. No invalid-signing, missing-entitlement or weakened-protection conclusion follows. Earlier CLI timeouts and later successful discovery are both retained; their cause is not established. Framework names, resource names and type declarations cannot establish CRDT/OT, server implementation, actual index technology or the disk schema.

## Independent design options — not claims about Apple

| Future decision | Evidence-informed option | Tradeoff / required proof |
|---|---|---|
| Import/export contract | Specify supported content and report conversion losses explicitly | More conversion validation; grounded in documented ENEX omissions, not observed Markdown loss |
| Feature availability | Model account/hardware prerequisites separately from content | More cases to test; documentation already exposes meaningful conditions |
| Editor and persistence selection | Defer architectural imitation until controlled traces exist | Avoids choosing a stack from names, at the cost of requiring isolated research |

These are research-derived options, not As Told implementation changes or requirements. No code, product rules or locked decisions were modified. No observed UX friction has been fabricated to justify redesign.

## What remains blocked

| Work | Concrete blocker | Next probe only if separately resumed |
|---|---|---|
| UI, typing, paste, persistence, search, accessibility, performance | Personal Notes account; UI/store work excluded | Separate isolated account, then EXP-01/02 before other protocols |
| Store schema and write paths | No isolated consistent snapshot | Synthetic corpus and read-only backup after baseline behavior |
| Sync/collaboration | No isolated devices/accounts/designated collaborator | EXP-07/08 with explicit test endpoints |
| Signature diagnostic/native analysis | No completed result/verified provider; UI-baseline gate blocks deeper tracing | Isolate tool readiness first; no installation or protection changes presumed |

The current scoped work is finished. These blockers are not pending permission requests to inspect this personal account. Protocols remain in `experiments/` for a distinct future environment.

## Delivery and verification

The final ZIP contains reports, canonical registers, raw evidence, protocols, historical drafts and a SHA-256 file manifest. Structural validation, manifest verification and archive integrity checks are recorded in VALIDATION.md. They establish package consistency, not the truth of every claim. No Notes launch, screenshots, personal-store access, invitations, imports/exports, installs, configuration changes, pushes or external uploads were performed.
