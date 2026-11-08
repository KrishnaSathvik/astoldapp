# Synthetic corpus specification

Create in the isolated test account only. Prefix all names REA-NOTES-TEST and use stable fixture IDs. Record actual created IDs, timestamps and account scope; the descriptions below are a plan, not created notes.

| ID | Fixture | Purpose |
| --- | --- | --- |
| N01 | Title: Atlas Cedar; body: ordinary alpha text | Title/body search baseline |
| N02 | Title: Ordinary; body: Atlas Cedar | Compare title versus body matches |
| N03 | Duplicate title Atlas Cedar; distinct body marker N03 | Duplicate identity and result selection |
| N04 | café / cafe; naïve; 東京; emoji; composed/decomposed characters | Unicode and normalization |
| N05 | Heading, bold, italic, inline links, multiline text | Rich editor and persistence |
| N06 | Nested lists and checked/unchecked items where supported | Editing and undo |
| N07 | Small table with unique cell markers | Table/clipboard persistence |
| N08 | Synthetic image containing TEST-OCR-731 and a generated text PDF | Attachment content and search |
| N09 | Links to N01 and external example.com, where supported | Internal/external link behavior |
| N10 | Disposable note moved between two test folders | Organization and metadata |
| N11 | Synthetic locked note with known test credential | Available lock/unlock behavior |
| N12 | Long deterministic text note with recorded byte/character count | Large-document behavior |

Generate attachments locally without personal data and hash them. Record bytes, dimensions/pages, text and file type. Do not assume OCR availability or indexing guarantees. Start bulk workloads at 10 notes; expand to 100 only if useful and harmless. Do not flood iCloud with thousands of fixtures by default. Keep corpus generation separate from performance timing.

Do not delete fixtures until evidence is retained and the coordinator records cleanup. Cleanup only exact fixture identities in the designated test environment.
