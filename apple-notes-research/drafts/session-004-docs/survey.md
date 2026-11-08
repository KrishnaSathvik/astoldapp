# Session 004 — keyboard workflows and transfer constraints

Status: COMPLETE for bounded public-source review; installed behavior UNRESEARCHED.

Accessed 2026-10-24 using web.run. Shared source register checked first. Three new sources, two with Notes4.13/mac26 URLs; no UI, store, personal note or account access.

| Finding | Documented behavior | Source |
|---|---|---|
| F-D4-01 | Apple documents Command-N for a note, Option-Command-F for global search, Return to edit the selected note at its end, and Command-Return back to the list. Tab cycles sidebar/list/search only outside editing. Option-Return inserts a cell paragraph; shortcuts can vary with keyboard language/layout. | [S-D4-01](https://support.apple.com/en-gb/guide/notes/apd46c25187e/4.13/mac/26) |
| F-D4-02 | Apple documents sending copies through other apps rather than live updates. AirDrop sends formatted content into recipient Notes; Mail/Messages insert formatted content into messages. Sending a viewed locked note produces content viewable without its password. | [S-D4-02](https://support.apple.com/en-gb/guide/notes/apd87126fb6a/4.13/mac/26) |
| F-D4-03 | Apple states unsupported ENEX attachments or features are omitted during import. Markdown-to-rich-text import is documented for macOS26/iOS26/iPadOS26 and later. | [S-D4-03](https://support.apple.com/en-us/102223) |

## Fidelity boundaries

[S-D2-05](https://support.apple.com/en-gb/guide/notes/not201900c07/4.13/mac/26) documents PDF/Markdown export, but the reviewed page does not establish full-fidelity round trips or enumerate Markdown loss. [S-D2-03](https://support.apple.com/en-gb/guide/notes/apd0a136b9cc/4.13/mac/26) already documents named-style removal on table-cell paste; that is paste behavior, not proof of export loss. F-D4-03 supplies a directly documented import-loss case.

The search surfaced a first-page-only PDF caveat in an iPhone guide. It was not promoted to a Mac finding: platform equivalence is unverified. No Notes-specific Mac VoiceOver guide was established by two bounded searches. This is a research gap, not evidence of missing accessibility support; keyboard shortcuts alone do not prove screen-reader usability.

Next isolated probes: keyboard focus recovery between list/editor/search; synthetic ENEX import accounting; PDF/Markdown round trips with multi-page attachments and rich formatting. VoiceOver labels, reading order and announcements require an isolated interactive test. No new E-IDs or completed experiments.
