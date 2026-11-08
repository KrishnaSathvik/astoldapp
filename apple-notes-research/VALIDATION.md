# Final validation record

Status: COMPLETE
Date: 2026-10-24. Scope: research-package consistency only, not Notes behavior.

## Executed validator checks

`python3 scripts/check_validator.py` passed five checks in temporary copies, without modifying canonical evidence:

1. Valid package accepted.
2. An unresolved IN_PROGRESS run rejected in final mode.
3. A raw/register timestamp mismatch rejected.
4. A missing companion evidence file rejected.
5. A deliberately changed payload file rejected by its manifest hash.

These are five package-validator checks, not five product tests. No Notes functional protocol executed.

## Final structural and archive verification

The delivery is generated with:

`python3 scripts/package_dossier.py ../Apple_Notes_Research_Dossier_2026-10-24.zip`

The script refreshes MANIFEST.json, then runs `python3 scripts/validate_pack.py --final` before creating the archive. It verifies ZIP CRCs, exact member coverage and every payload SHA-256 against the embedded manifest; it writes a separate archive SHA-256 sidecar only after those checks succeed. It refuses to overwrite an existing delivery and performs no upload.

Final scope: 17 reports, 39 findings, 13 evidence records, 21 sources and five research runs. Reports and all ten functional protocols have final COMPLETE/BLOCKED dispositions; twelve baseline behavior categories are BLOCKED. Raw JSON/timestamp integrity, canonical references and companion evidence paths were checked. The independent final reviewer verified classification and scope; packaging checks belong to the coordinator.

MANIFEST.json excludes itself; its content is separately checked against the ZIP. The original blank-template manifest is retained under handoffs/original-template-manifest.json. Cached bytecode and .DS_Store files are excluded from payload coverage. Captured-source filenames matching hashes were checked earlier; retained collector snapshots remain audit-only source history.

## Limits

Validation does not prove every source assertion true, recover Apple internals, verify runtime functionality or establish publication authenticity. No Notes UI/store/content was accessed. The completed delivery contains explicitly blocked behavior experiments and unresolved signature/provider questions, not fabricated outcomes.
