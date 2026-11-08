# Final evidence review

Status: COMPLETE
Scope: traceability, classification and bounded source verification; not a behavioral pass report.

39 findings: 6 observed host/tooling, 13 static-supported and 20 documented. Thirteen evidence records, 21 sources, five research runs. Zero functional Notes experiments executed. Every baseline behavior category and experiment has a concrete blocked disposition.

## Checks and corrections

- Canonical IDs and references were checked; raw JSON parses, timestamps match retained capture fields and companion evidence is explicitly linked.
- E-006/E-007 timestamp and tool-target labels were corrected. Source snapshots preserve original collector hashes where capture scripts were sealed.
- Initial P0 run is BLOCKED, not falsely complete. Final validator rejects unresolved run/experiment/doc statuses, broken evidence links, timestamp mismatches and manifest inconsistencies.
- Dependency paths were independently checked with developer otool. Runtime use, version/flag semantics and interface behavior remain unverified.
- Three high-risk Apple claims were reopened: lock exclusions, audio device-language limits, and sending a viewed locked-note copy. The scanned-document distinction was corrected. See drafts/final-sources/audit.md.
- Final tool-source review did not resolve the signature warning. No specific failing stage or security defect was asserted.
- Historical assembly/capture scripts are sealed to prevent overwriting later evidence. Final file hashes supersede the original blank-template manifest, which is retained as historical material.

## Scope limits and reviewer independence

Documentation workers consulted the cited Apple pages; final source review independently reopened the three highest-risk claims, not every page. The evidence reviewer checked records and source/claim distinctions without accessing Notes or personal data. Full review notes remain in drafts/final-review.md. No local behavior, performance, screen-reader usability or server internals were tested.

COMPLETE here means the scoped report review is finished with disclosed gaps. BLOCKED reports are intentionally retained. Final validator success is a structural check, not a truth certificate. See VALIDATION.md for exact commands and package integrity outcomes.
