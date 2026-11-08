# Final delivery review

Status: COMPLETE
Owner: independent reviewer
Scope: retained workspace records only. No external fetch, app launch, UI, account, container or personal-note access. Review began against session-004 baseline and concluded against the session-005 consolidated reports. Package hashing/archive checks remain the coordinator’s final delivery step.

## Verified baseline

- 37 findings: 19 documented, 12 static-supported, 6 observed host/tool findings. The observed count does not represent functional Notes behavior.
- 12 evidence records, 20 sources (19 Apple and one REA), 4 research runs; 12 blocked baseline behavioral categories and no functional experiment completed.
- All 13 retained raw evidence JSON files parse. All 12 evidence register timestamps match their raw `timestamp` or `timestamp_utc`; prior E-006/E-007 errors are fixed.
- Findings/runs have traceable register references. Explicit individual IDs in current report documents resolve; compact ID ranges need human interpretation.
- Captured script hashes in E-004 and E-008 resolve to byte-matching originals in `scripts/captured-versions/`. The guarded current capture scripts intentionally differ.
- Sample raw comparison supports the document type tables, HTML/plaintext scripting declarations, password-protected property, open-note command and rich-text pasteboard type description. These remain declarations, not observed execution or storage mechanisms.
- Source access dates are coherent with session timestamps and timezone boundaries: sessions 001–003 are October 23 local / October 24 UTC; session 004 is October 24 local and UTC. Sources remain primary URLs with section locators; this reviewer did not independently re-fetch their content.

## Concrete final-delivery corrections

1. `MANIFEST.json` is the original template inventory: 33 original entries mismatch the current payload and later files are absent. Preserve it explicitly as an original-template manifest if useful, then generate a fresh manifest over the final payload, excluding itself and the archive. Verify archive member hashes/CRC after creation. Do not call the old manifest a current integrity check.
2. R-001 remains IN_PROGRESS at baseline. Close it BLOCKED with the personal-account and unverified UI/provider limitations; do not mark the whole P0 gate completed merely to pass validation.
3. `evidence/README.md` still says no evidence captured. Replace that template statement with the current evidence convention and clarify that retained evidence contains app/tool outputs, not personal Notes data.
4. E-011 mentions companion `rea-signature-help.json` only in coverage text. Include its full relative path explicitly in its locator/coverage so the companion's association with the evidence record is unambiguous.
5. Final status/manifest checks must run after all writer agents finish and before archive creation. Avoid adding this review's final changes after hashing; otherwise refresh manifest/archive.

## Validator gaps relevant to closure

The baseline validator checks register IDs, basic links, allowed classifications, raw file existence and document status labels. It does not parse raw evidence, compare timestamps, validate manifest hashes, reject final IN_PROGRESS runs, inspect experiment document statuses, or validate coverage evidence IDs. Coordinator was notified and is improving the final-state checks. Its success is structural evidence only, not source authentication, research completeness or a guarantee of every claim's truth.

## Claims that must remain bounded

Keep dependency verification scoped to 107 path lists per slice, excluding load flags/version values/runtime execution. UTI export declarations are type definitions rather than proof of user export support. REA help/schema success verifies one launch configuration; the failed signature operation is not invalid-signature proof. Missing listed languages in documentation are not measured recognition failures. Source prerequisites do not establish enabled settings on this Mac. No meaningful runtime contradiction test was possible because those experiments are blocked.

## Final consolidated review — 2026-10-24

Reviewed reports 00–16, README and handoff after consolidation. Final totals agree with registers: 39 findings (20 documented, 13 static-supported, 6 observed host/tooling), 13 evidence records, 21 sources, 5 runs (4 COMPLETE, R-001 BLOCKED). All canonical raw JSON parses and timestamps match. Ten functional protocols and twelve behavioral categories remain blocked; no Notes runtime success is claimed.

The refined locking claim distinguishes scanned documents from attached PDF/document files. The new security finding is explicitly older published passphrase design, not a claim about current login-password internals. F-019 appropriately limits the timeout interpretation and byte-snapshot signature scope. Current reports preserve the personal-data boundary and separate design options from Apple implementation claims.

The enhanced validator now checks final run and experiment statuses, coverage evidence IDs, raw JSON/timestamps, companion paths and manifest coverage/hashes. A final-mode invocation during this audit reported only expected manifest mismatches because coordinator final hashing had not yet occurred. This review does not certify a finished ZIP or a passing final checksum run; those remain coordinator delivery checks, to be recorded in VALIDATION.md.

Two minor final prose corrections were sent to the coordinator: doc13’s “Further work in current scope” should become optional future work, and doc14’s stale proposal/merge sentence should reflect already merged canonical records. No substantive runtime overstatement found. The remaining source limitation is unchanged: this reviewer audited provenance and claim boundaries; the documentation worker performed the primary-source rechecks.

No additional experiment, evidence row, finding row or source row proposed by this audit. No personal Notes access or user action is needed to close this scoped delivery.
