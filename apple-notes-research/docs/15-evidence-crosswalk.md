# Documentation and installed-artifact crosswalk

Status: COMPLETE
Scope: synthesis of recorded evidence through session-004; not a behavioral survey.
Owner: coordinator.

The following separates what Apple documents from what the installed bundle supports. Agreement between two columns strengthens a feature-availability hypothesis but does not replace a functional test. Every behavioral test remains blocked because this Mac account contains personal notes.

| Research question | Documented behavior | Installed static evidence | Still unknown |
|---|---|---|---|
| Can notes move through Markdown? | Import/export commands are documented (F-D2-05). | Menu tokens and Markdown type declaration (F-007/F-013). | Formatting, tables, links, attachments and metadata preserved in a round trip. |
| Is HTML the stored note format? | Importing HTML is documented (F-D2-05). | Scripting body is declared HTML; a separate plaintext property is read-only (F-006). | Canonical disk representation. Neither proves an HTML-based editor or store. |
| What editor technology runs? | Rich styles, tables, lists and note links are documented (F-D2-01–04). | NotesEditor dependency and ICMTK2NoteEditorController resource (F-003/F-008). | Active implementation, TextKit version, attribute model and conversion boundaries. |
| How does search work? | Bodies and attachments are searchable; Top Hits considers title and recent edits (F-SS-02). | CoreSpotlight dependency and indexing extension declaration (F-003/F-004). | In-app index technology, matching rules, ranking weights and indexing delay. |
| What are the portability boundaries? | Local On My Mac notes do not appear on other devices; account capabilities differ (F-SS-06/F-D3-03). | Multiple handler/type declarations (F-012/F-013). | Migration fidelity and actual data layout across account types. |
| Can every note be locked? | Published content and account exclusions apply (F-D3-01). | Scripting exposes a password-protected property (F-006). | Encryption mechanism, attachment protection and lock-state behavior on this build. |
| What voice behavior is available? | Recording/transcription and hardware/device-language prerequisites are documented (F-D2-06). | Record-audio action token (F-007). | Recognition quality, code-switching, insertion behavior and service architecture. |
| Are app links callable? | Links to notes are documented (F-D2-04). | notes/applenotes schemes and open-note scripting command (F-014/F-006). | URL grammar, target identity, permissions and failure behavior. |
| What synchronizes changes? | Same-account iCloud prerequisites and collaboration distinctions (F-SS-04/F-SS-05). | CloudKit dependency and sharing declarations (F-003/F-004). | Sync engine, conflict policy, CRDT/OT use and server-side implementation. |

## Additional documented interaction and transfer boundaries

F-D4-01 records list/editor/search focus shortcuts. Keyboard commands do not establish VoiceOver labels or reading order. F-D4-02 distinguishes copies from live sharing, including the documented loss of password protection for the sent content of a viewed locked note. F-D4-03 records omission of unsupported ENEX content during import. No transfer was attempted.

## Information gained without personal-data access

The evidence is sufficient to scope later tests, identify declared integration surfaces, and distinguish account-dependent features. It is insufficient to reproduce Apple’s editor, storage or synchronization architecture. The source and evidence registers retain locators for every row; no inferred implementation is added here.

## Behavior tests reserved for a separate environment

An isolated account would enable the highest-information sequence: create/edit/normal-quit/reopen; Markdown and rich-text round trips; controlled title/body/attachment search; then account-specific attachment and locking tests. Multi-device sync and collaboration additionally require explicitly designated test endpoints. No action on this personal Notes account is pending.
