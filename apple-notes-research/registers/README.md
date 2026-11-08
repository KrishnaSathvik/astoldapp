# Register conventions

Evidence IDs E-0001; findings F-0001; primary sources S-0001; questions Q-0001; experiment runs R-0001. Workers use role-prefixed temporary IDs until coordinator merges them. Empty registers mean no findings yet. Preserve schema keys. evidence_ids/source_ids/finding_ids are arrays, not comma-separated text. raw_path is relative to the workspace. Evidence records require an existing retained raw file; tool summaries alone are not enough. Source records require a real URL, access date and section locator. Add a specific page rather than only a site's home page.

Classifications: observed, static-supported, documented, inferred, unknown. Inferences include alternatives and next_probe. Even an unknown finding needs evidence/source explaining the limitation. Statuses for runs: COMPLETE, BLOCKED, IN_PROGRESS. For features/docs: UNRESEARCHED, IN_PROGRESS, COMPLETE, BLOCKED, NOT_APPLICABLE. Completion may include unknown internals, but must not hide them.
