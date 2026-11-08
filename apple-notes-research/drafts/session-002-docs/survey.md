# Session 002 — version-specific documentation survey

Status: COMPLETE for this bounded six-page public documentation survey. Installed behavior: UNRESEARCHED.

Scope: official Apple Notes User Guide URLs for guide 4.13 / macOS Tahoe 26, accessed 2026-10-23 using web.run. Links were followed from the version-specific table of contents. No Notes UI, store, personal content, microphone, account settings or fixture mutations were accessed. These six pages are additional to session 001 sources.

| Finding | Documented behavior | Source |
|---|---|---|
| F-D2-01 | Apple documents font, size, colour, emphasis and highlighting controls. Paragraph styles and collapsible heading/subheading sections require iCloud or On My Mac notes. | [Format notes on Mac](https://support.apple.com/en-gb/guide/notes/apd1955d3b21/4.13/mac/26) (S-D2-01) |
| F-D2-02 | Apple documents bulleted, dashed and numbered lists; checklists require iCloud or On My Mac notes. Lists support indentation and soft returns; a setting can move completed checklist items to the bottom. | [Add lists in Notes on Mac](https://support.apple.com/en-gb/guide/notes/apd93c815aa0/4.13/mac/26) (S-D2-02) |
| F-D2-03 | Apple documents an initial two-by-two table, row/column manipulation and conversion between text and tables. Pasting into cells removes named paragraph styles, and some imported table formatting is unsupported. | [Add a table in Notes on Mac](https://support.apple.com/en-gb/guide/notes/apd0a136b9cc/4.13/mac/26) (S-D2-03) |
| F-D2-04 | Apple documents webpage, note and supported-app links. Note links may use a title that follows the target note; typing >> opens note selection. Linked notes may be unavailable on older operating-system versions. | [Add links in Notes on Mac](https://support.apple.com/en-gb/guide/notes/apde615d29c2/4.13/mac/26) (S-D2-04) |
| F-D2-05 | Apple documents TXT, RTF, RTFD, HTML and ENEX import; PDF and Markdown export; and a separate Markdown import command. Folder import can preserve source hierarchy. | [Import, export and print notes on Mac](https://support.apple.com/en-gb/guide/notes/not201900c07/4.13/mac/26) (S-D2-05) |
| F-D2-06 | Apple documents recording with pause/resume, continued note editing, and appending to recordings. Transcripts can be searched and copied. Transcription requires M1 or later and specified device languages; the listed languages exclude Telugu and Hindi. | [Record and transcribe audio in Notes on Mac](https://support.apple.com/en-gb/guide/notes/apdb5106e334/4.13/mac/26) (S-D2-06) |

## Limits and discrepancies

All six proposals are documented claims, not observations. Version-specific URLs improve applicability but do not establish behavior of an installed patch/build or account. No storage serialization, transcription service location, language accuracy, persistence latency or framework execution can be inferred.

The import/export page introduction mentions PDF, while dedicated lower sections explicitly document Markdown export and import. Use the dedicated sections for those claims; the introduction is not a complete capability inventory. No local contradiction is established.

The audio page lists English, Spanish, Portuguese, Italian, French, German, Japanese, Korean, Simplified Chinese and Traditional Chinese device languages. Absence of Telugu/Hindi from that published list does not prove how unsupported-language speech or code-switching behaves in the installed app.

## Next probes

1. Once an isolated test user/corpus is established, verify rich-text and table round trips through normal quit/reopen.
2. Test synthetic Markdown import/export fidelity, including linked notes and attachments; do not export personal notes.
3. Verify audio availability under recorded hardware/language configuration using synthetic spoken content.

No experiment IDs completed, E-IDs proposed or raw local evidence generated. Proposed register rows are in proposed-registers.json; coordinator assigns canonical IDs and merges. Locked-note documentation remains outside this six-page batch.
