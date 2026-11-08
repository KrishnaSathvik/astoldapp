# Shared core and data contracts

## What owns the words

`Models/Note.swift` stores UUID identity, optional title, body String, createdAt, updatedAt, deletedAt, optional projectID and conflictOf. `Project` is a flat destination, not a nested relationship tree. `NoteSchema.swift` retains V1/V2 snapshots and V3 current schema with lightweight migrations. NoteStoreContainer explicitly sets `cloudKitDatabase: .none`: CloudKit is handled separately, not automatic SwiftData mirroring. Keep this architecture.

| Boundary | Current contract and implementation | Evidence / required validation |
|---|---|---|
| Canonical source | `Core/Editor/StructuredText.swift`: line markers, UTF-16 source/visible mapping, MarkupDocument and DocumentAction. Code/preformatted fences are literal; links and pipe tables remain in body. | StructuredText/Edit/Caret, TableInsideCode, LinkSpan tests. Preserve source across render/edit/reopen. |
| Presentation | UIKit StructuredTextRendering and AppKit MacStructuredTextRendering; native text views plus card overlays. | BlockGeometry, StructuredLayout, MacEditorParity. Rendering is not storage. |
| Import/paste | RichPasteHTML/Markdown → ImportedBlock values → RichPasteDocument canonical source; platform adapters negotiate clipboard. | RichPasteImport/LinkCode, PreformattedImport, MacStructuredEditor. Unsupported formatting may flatten; do not promise arbitrary rich-text fidelity. |
| Copy/share | StructuredTextExport emits readable plain text, HTML and private canonical clipboard flavor. NoteSharePayload creates a snapshot of one note. | ClipboardEncoding, StructuredTextExport, LinkCodeExport, NoteSharePayload, ShareLatestEdit. Public plain text is intentionally not canonical source. |
| Saving | SwiftDataNoteStore.save updates updatedAt then context.save; iOS model writes directly, Mac editor buffers then writes. | F01 error suppression, F02 title trimming, F03 no-op iOS timestamp. No new storage model is needed. |
| Delete/restore | Soft deletion; 4-second Undo UI; DeletionRetention 30 days; RecentlyDeletedNotes restore; launch purges expired rows. | NoteStoreDelete; sync tombstone handling. Restore currently suppresses errors. Retention boundary and old-client interaction need tests. |
| Dates | createdAt drives calendar membership, current local Calendar defines half-open day intervals; calendar additions avoid 24-hour arithmetic. | MonthDays, NoteCalendarQuery. Calendar membership can legitimately change when timezone changes; timestamps must not be rewritten. |
| Search | `noteMatches` searches normalized display title plus raw body using case/diacritic-insensitive substring matching; empty query gives no results. | NoteSearch, NoteSearchPerformance. Source URLs/markers can match even when visually hidden; decide if this matters using fixtures. No evidence supports semantic search or a replacement index. |

## Synchronization

`SyncController` owns opt-in state, account binding, CKSyncEngine and status. Local editing works without it. Ephemeral/test-host guards prevent ordinary tests from contacting iCloud. `SyncCoordinator` derives pending changes from library versus separate SyncMetadataStore bases/system fields, applies remote changes, tracks held note IDs and handles server errors. `SyncRecordCoding` maps records, format version and large body assets. `SyncMerge` is a pure three-way merge:

- Only remote content changed: apply remote content.
- Only local content changed: preserve it for upload.
- Both differ: preserve both using conflictOf; do not merge words heuristically.
- Edit versus deletion: retain the edit; project metadata uses field-wise resolution and timestamps.
- Editors hold incoming changes until final save/release; Mac claims enforce one editor for that set-based hold.

Soft deletion is sent before hard deletion, with a 30-day interval. Metadata survives removal of the local row until server acknowledgement. Existing SyncMergeTests/SyncTwoDeviceTests are synthetic algorithm/coordinator coverage, not two physical-device certification. NoteMigrationV2/V3Tests provide migration fixtures. CloudKitIntegrationTests exist but were not run: they involve an external environment. M5's owner checklist remains open.

Keep optional sync and conflict copies. Do not propose CRDT/OT, automatic SwiftData CloudKit, account sign-in or schema replacement from Apple framework names. Verify restore versus purge races, old 24-hour clients, deferred edits and failed final saves before declaring release readiness.

## Voice durability and word preservation

Shared `VoiceCaptureModel` is an explicit permission→recording/paused→finishing→consent→transcribing→success/error state machine. AVAudioRecorderService owns the recording; generation checks reject late cancelled results. RecordedDuration excludes pauses; retry is explicit and bounded by retained-recording lifetime. RetainedRecordingStore and launch sweep protect the single recoverable recording. RelayTranscriptionService handles service/empty-result errors; VoiceStructureParser and TranscriptInsertion preserve wording while applying accepted structure commands. iOS App Attest and Mac relay identity stay platform-specific; API credentials remain server-side.

**F10 — P0 risk: service success is not durable-note acknowledgement.** `VoiceCaptureModel.swift:603` invokes a nonthrowing onTranscript callback, then immediately releases audio. MacVoiceDelivery's direct-model and quick-note branches use `try? save`, while live-editor delivery returns success after insertion and relies on autosave. iOS insertion similarly reaches EditorModel.flush with suppressed errors. Thus a disk failure can be invisible to the capture state machine before audio cleanup. This is a concrete source-level failure boundary, not reproduced lost speech.

The remedy must not casually retain successful-transcription audio longer: RULES §2/§3 require immediate cleanup on transcription success and prohibit audio provenance on notes. First inject a save failure and prove the gap. Prefer passing local persistence outcome back to the presentation and preserving the transcript in the current draft with an explicit unsaved state. If an approved solution needs a durable recovery artifact or altered audio-retention semantics, surface that exact contract change before implementation. Do not log transcripts or silently upload audio again.

Existing VoiceCaptureModel, VoiceRecovery, VoiceRetention, VoiceDraftPersistence, MacVoice, VoicePauseResume, TranscriptInsertion and VoiceCommandCorpus tests should be extended at the persistence boundary rather than replacing the engine. Keep service recognition accuracy separate from insertion correctness; the English/Telugu/Hindi/code-switching benchmark is not proven by mock transcription.

## Proportional shared work

Reuse storedTitle, StructuredTextExport, MonthMath and NoteStore. Add a narrow save-result seam only where needed for error injection and dirty-state reporting. Share date/selection logic only after both platform policies are agreed. Share fixtures for mixed scripts, clipboard fidelity and reopen checks. No planned change requires a model migration; no new abstract document framework is justified.
