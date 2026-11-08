# Static architecture and unknown runtime edges

Status: COMPLETE
Scope: bounded static component/dependency map; internal runtime architecture is not recovered.
Target: Notes 4.13 (3146.141.6), macOS 26.6.2 (25G83).
Owner: coordinator. Finalized 2026-10-24.

F-003/F-009, E-002/E-004/E-005: the main executable contains 107 dylib-family load paths in each x86_64 and arm64e slice. Direct developer otool independently matches all paths from the custom parser. Paths include AppKit, SwiftUI, CoreData, CloudKit, CoreSpotlight, NotesEditor, NotesShared and NotesUI. This does not prove which framework executes a feature.

F-004/E-002: five nested extension plists declare Intents, Spotlight indexing, sharing, Quick Look preview and WidgetKit extension points. F-006/E-004: a separate scripting dictionary declares account/folder/note/attachment objects. F-008 records an ICMTK2NoteEditorController resource name without establishing active TextKit behavior.

```mermaid
flowchart LR
  A[Notes executable] -->|static load commands| B[AppKit / SwiftUI / system frameworks]
  A -->|static load commands| C[NotesEditor / NotesShared / NotesUI]
  D[Notes app bundle] -->|contains declared extensions| E[Intents / Spotlight / Share / Quick Look / WidgetKit]
  D -->|contains| F[Scripting dictionary and UI resources]
```

Every edge above is static containment or a load-command reference. No runtime call edges have been observed. External frameworks and dyld shared-cache implementation were not analyzed. Symbols/names cannot establish Core Data persistence, in-app indexing, SwiftUI predominance, CRDT/OT or server internals.

The UI-baseline gate blocks deeper decompilation. Three future vertical traces remain: edit→persist, query→result, attachment→reopen. Each needs synthetic UI steps and an isolated consistent store, not additional guesses from linkage. Signature diagnostics and native-provider readiness have separate unresolved dispositions in the environment report.

