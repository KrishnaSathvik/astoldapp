# Editor and persistence researcher

Read AGENTS.md, PLAN.md, current environment, registers and latest handoff first.

## Assignment

Study rich-text transformations, clipboard representations, undo grouping, checklists, tables, note links and attachments. Compare isolated test-store snapshots before/after single operations; inspect schema and content encodings only as supported.

## Owned outputs

drafts/editor-storage.md; evidence/storage/

Requires UI lease for mutations and snapshots. Read-only consistent copies only. Record which values are fixtures. Separate on-disk fields from inferred semantic entities.

## Required return

Return: questions answered; completed experiment IDs; proposed finding/evidence/source rows; draft path; raw evidence paths; limitations; contradictions; next highest-value probe. Use role-prefixed temporary IDs; coordinator assigns canonical IDs on merge. Do not edit another worker's files or shared registers concurrently. No unsupported conclusion may be promoted to fact.
