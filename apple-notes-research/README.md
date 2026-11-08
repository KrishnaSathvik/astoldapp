# Apple Notes research dossier

Status: COMPLETE — app-file/public-documentation scope, with behavioral work explicitly blocked.
Finalized 2026-10-24 for Notes 4.13 (3146.141.6), macOS 26.6.2 (25G83).

Start with [the final dossier](docs/12-findings-and-options.md). It separates 39 findings into documented behavior, static evidence and observed host/tool output. There are no observed Notes workflows: this account contains personal notes, so the app/UI/store remained untouched.

- [Evidence crosswalk](docs/15-evidence-crosswalk.md): what is supported and what remains unknown.
- [Type map](docs/13-document-type-map.md), [feature prerequisites](docs/14-feature-prerequisites.md), [keyboard and transfer](docs/16-keyboard-and-transfer.md).
- [Canonical registers](registers/README.md), raw evidence in evidence/session-001 through session-005, [review](docs/11-evidence-review.md).
- [Validation record](VALIDATION.md), current MANIFEST.json, [final handoff](handoffs/LATEST.md).

The 17 reports are completed within their stated scope or explicitly BLOCKED. All ten functional protocols remain unexecuted, covering 12 baseline behavior categories. Native architecture, persistence schema, search/index algorithms, sync internals and performance are not recovered.

Historical prompts and drafts remain for provenance. They are not authorization to open personal Notes. Archived source snapshots are audit material, not directly runnable from relocated paths. Existing capture outputs must not be overwritten; a new investigation needs a new session/output path.

Run `python3 scripts/validate_pack.py --final` to verify the distributed package. This checks structure and checksums, not factual truth. No replacement application, As Told changes, uploads or publications are included.
