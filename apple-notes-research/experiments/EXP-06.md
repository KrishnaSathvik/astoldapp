# EXP-06: Storage deltas

Status: BLOCKED

## Preconditions

Isolated test store; read-only tooling; consistent snapshot procedure

## Procedure

Take baseline snapshot; mutate exactly one fixture field; take post snapshot; compare relevant schema/rows and attachment metadata; repeat one operation to test mapping.

## Capture

Snapshot method/hash; schema; selected deltas; relation to fixture IDs; unexplained changes.

## Interpretation limits

Never query unrelated personal rows. Concurrent background writes are confounders; SQL fields do not automatically establish domain semantics.

## Final run disposition

Status: BLOCKED. No procedure steps executed; no run evidence or results fabricated.
Session/target/owner: sessions 001–005; Notes 4.13 (3146.141.6); coordinator.
UI lease: none. Fixture initial/final state: corpus never created, no mutations, no cleanup needed.
Blocker: the user confirmed personal notes on this account; UI and store access are excluded. Sync/collaboration additionally require designated isolated devices/accounts and a test collaborator.
Next probe: establish a separate isolated environment, verify native UI capability, then execute this protocol after its prerequisites. No action on the personal account is pending.
