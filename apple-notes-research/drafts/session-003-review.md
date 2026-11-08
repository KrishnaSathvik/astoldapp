# Review of sessions 001–002

Status: COMPLETE
Owner: reviewer
Scope: existing repository records only; no external sources re-fetched, no application or personal data access, no session-003 research artifacts audited.

Baseline counts agree: 23 findings (4 observed host/tooling, 7 static-supported, 12 documented), 7 evidence records, 12 sources, 2 runs. All 12 behavioral categories are blocked; no functional experiment is recorded as executed. Static interfaces, resource tokens and framework paths are appropriately distinguished from runtime mechanisms. The current handoff correctly excludes UI, containers, database access and Apple Events.

## Concrete corrections

1. **Evidence timestamps:** E-006 and E-007 currently reuse E-004's `2026-10-24T00:39:00.778606+00:00`. Their retained raw files instead declare `timestamp_utc` values `2026-10-24T00:38:33.011130+00:00` and `2026-10-24T00:38:33.021304+00:00`. Correct the register and use both timestamp keys in any future import. `record_second_batch.py` currently ignores `timestamp_utc`.
2. **Run status:** R-001 uses `PARTIAL`, which is outside the runs convention (`COMPLETE`, `BLOCKED`, `IN_PROGRESS`). Use `IN_PROGRESS` with the existing limitation. The validator does not currently check run status, so its success did not detect this.
3. **Stale front matter and probes:** README still says first batch; docs 04/11 still state the custom parser awaits an otool cross-check before their corrective session-002 appendices; F-003's next probe likewise requests a completed check. Replace these with the scoped result: dependency paths only were independently checked, while versions/weak-load flags/runtime use were not. Keep historical statements explicitly labeled if retained.
4. **Research sequencing:** The top-level next-actions list in docs/12 still prioritizes account isolation and UI experiments. Move those to a clearly blocked future section and place authorized static/documentation actions first. Preserve the user's personal-account restriction; this is not a request to re-ask for permission.
5. **Provenance labels:** E-006/E-007 and F-010/F-011 use the Notes binary as their target/scope although they concern REA/Node. Name the actual tool/package and retain the Notes session association separately. E-006/E-007's generic NIB limitation and otool version text should become tool-specific. This improves auditability without changing findings.

## Script rerun hazards

- `record_first_batch.py` unconditionally replaces canonical registers, docs, coverage and handoff; rerunning destroys later work and restores obsolete isolation uncertainty. Archive as historical or refuse if later sessions exist.
- `record_second_batch.py` rewrites old evidence timestamps and its `add()` truncates each document at the session-002 marker, discarding all later appendices. It also replaces the current handoff. Do not rerun it to apply the above fixes; edit the narrowly affected records instead or add explicit historical-script guards.
- `capture_bundle_resources.py` overwrites the retained session-002 raw file at a fixed path on rerun. Preserve existing evidence and require a fresh session/output path for new captures.

## Limits and prerequisites

The twelve documentation claims are traceable to named Apple URLs and section locators, but this bounded audit did not independently re-fetch those pages. Audio's language omission remains a documentation-list statement, not a measured rejection or code-switching result. Device-language, hardware, account and actual enabled UI prerequisites remain untested. None should be promoted to installed behavioral findings. No contradictory runtime evidence exists because runtime research remains blocked.
