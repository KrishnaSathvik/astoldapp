# Assignment and return format

Coordinator provides: session ID, target version/hash, bounded question, role, input evidence, output paths, priority, stopping condition and UI lease if needed.

Worker returns a Markdown draft plus JSON/CSV rows matching register schemas. Include the raw path and exact source locator for each assertion. Mark incomplete work and blockers. Coordinator imports rows and replaces temporary IDs in the merged docs. A UI lease covers one experiment batch and records fixture state, owner and release time in handoffs/LATEST.md. Never wait on a worker while another worker silently changes its test state.
