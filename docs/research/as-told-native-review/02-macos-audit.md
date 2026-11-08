# macOS audit

STATIC source review; no current native runtime pass. File paths are repository-relative.

## Navigation and ownership

`AsToldMacApp` owns one ModelContainer, SyncController, ThemeStore and AppLockModel. The main WindowGroup and Codable `MacWindowTarget` group share data but instantiate independent `MacRootView`/`MacNavigation` state. Default main size is 1180×760; secondary 980×700; root minimum is 640×420.

`MacRootView` has a two-column NavigationSplitView. `MacSidebarView` lists folders and standalone notes, with search near its foot and Calendar/Settings destinations. Folder selection yields `.folder(id)` and `MacFolderView` in the workspace, not nested sidebar notes. Opening a member yields `.note(id,parent:.folder(id))`; Back restores the folder and its last-opened note selection. Calendar similarly retains its day. Context menus and explicit double-click behavior can open another window. Keep this direction.

MacNavigationTests cover folder/note/Back, search clearing/result routing, move/delete, per-window state and calendar return. MacNewNoteControlUITests cover new note/voice controls, menus and folder flows. These are source coverage, not passing results from this review.

Search replaces the workspace only for a nonblank query. Clearing search restores the prior destination; selecting a result clears the query and opens the note where it lives. This intentionally does not retain a search-result Back stack. Whether that needs improvement is a user-flow question, not proof the implementation is broken. The folder/history state is in memory; Codable window target alone does not prove full restoration of search, caret, selection or calendar state after relaunch.

## Editor and transfer

`MacNoteEditorView` first acquires a `MacEditorClaims` token. Another window showing the same note offers Show Window. The owning editor maintains titleText/bodyText buffers, loads from Note on appearance, holds sync, registers MacBodyEditorActions, debounces 400 ms, commits table cells on flush and releases sync/claims after teardown. Workspace `.id(note.id)` prevents reusing one note's buffer for another.

`MacBodyTextView` / MacStructuredTextRendering adapt shared MarkupDocument/DocumentAction to NSTextView and NSLayoutManager. Code/table card presenters, shared layouts and read-only table reader already exist. Format commands and writing controls apply source edits, not a second rich-text database. Undo uses inverse edits and source selection restoration. Copy prefers internal source plus public plain/HTML representations; MacRichPasteImport accepts internal flavor, HTML, RTF/RTFD lists, declared Markdown, then plain fallback. `MacNoteShare` supplies NoteSharePayload to NSSharingServicePicker.

Existing suites: MacStructuredEditorTests, MacEditorParityTests, MacDesignStateTests, MacNotePersistenceTests; shared voice/sync/migration suites also compile for Mac. The test named `createEditSaveAndReopenPreservesContent` uses one in-memory context and fetch: it does **not** prove app quit or disk reopen. Add a true temporary disk-container reopen test where needed.

## Findings

**F02 — P0 content-integrity defect, statically established.** `Mac/MacNoteEditorView.swift:294` persist computes `titleText.trimmingCharacters(in:.whitespacesAndNewlines)` and stores it. A title `"  Alaska  "` becomes `"Alaska"`; even opening/leaving such a title from iOS triggers the difference guard and rewrites it. `Core/Persistence/TitleNormalization.swift` explicitly separates storedTitle (nonempty text exact) from normalizedTitle (trimmed display); iOS EditorModel tests enforce exact preservation. This is deterministic source evidence, not a native reproduction. First bounded fix: use the established storage contract; no schema/editor rewrite.

**F01 — P0 save risk, same suppression as iOS.** persist mutates Note before `try? store.save`. After failure, buffers equal the model, so the subsequent equality guard can skip an explicit retry even though the context may remain dirty. Automatic context saving is not a demonstrated recovery guarantee. Also, the Mac app's scene inactive/background handler locks the app but does not explicitly flush editor buffers; the editor flushes on disappear. Normal quit within the debounce or with a live cell is a test priority, not asserted loss. Preserve the current single-writer design while resolving failed-save acknowledgement.

**F04 — P1 calendar state/freshness issue.** `MacCalendarPane` in MacWorkspaceView keeps `@State noteCounts` and `dayNotes`; it fetches on appearance, on month change (counts only), and explicit day selection (rows). It does not query notes reactively. A new/delete/restore in another window can leave membership/count snapshots stale while this pane remains visible. Month arrows change calendarMonth but not calendarDay; the day panel can continue showing the prior month's day below a new month with no selected cell. The full day heading makes that state discoverable, but it is inconsistent with iOS. Recommend an explicit month-selection policy and reactive invalidation after a synthetic reproduction.

**F07 — keyboard/focus investigation.** Native commands already provide Cmd-N, Shift-Cmd-R voice, Shift-Cmd-N folder, Shift-Cmd-F search, Shift-Cmd-L calendar and Cmd-comma settings. Folder/editor Back and format commands exist. Search List supports arrows/Return and mouse result opening. Calendar day results are Buttons in a ScrollView, not a selection List. Verify Tab/Shift-Tab traversal and Return, body/title focus after navigation, and command routing across two windows. Do not change shortcuts merely to match Apple Notes.

**F08 — scaling/accessibility unknowns.** Several Mac queries fetch all live notes and perform visibility/filtering/parsing on the main actor; calendar split allocates two expanding halves, with 84-point maximum week rows. At 640×420 with six weeks, content may become cramped. No measured truncation, latency, contrast or VoiceOver failure is established. Run minimum-window, large-text and long-note checks before proposing pagination or layout replacement.

**F09 — claim handoff risk, currently mitigated.** MacEditorClaims prevents ordinary simultaneous text buffers and its token checks prevent an unrelated release. Its liveness test uses visible/miniaturized windows; claims made before a window is known remain live. Unit coverage includes competing claims, owner release and closed windows. Hide/minimize/close, rapid navigation and a failed final save are not proven by those tests. Teardown has both outer release and inner final-save callbacks: verify ordering, especially when another window waits. Do not remove the claim mechanism to enable concurrent editing.

## Other areas

Voice uses the shared capture/retention engine, with MacVoiceAnchor and MacEditorRegistry delivering to the currently open editor or original model after navigation. A deleted target can yield a new note so words survive. Real input-disconnect/sleep handling differs from iPhone audio-session interruption; losing Mac focus is not inherently a recording interruption. Release relay availability is deliberately gated. See shared delivery risk.

Settings, app lock, one-note sharing and Recently Deleted already exist. Native app menus, context menus and source-preserving paste should stay. Theme uses shared semantic colors with Mac-specific presentation. Real clipboard destination fidelity, VoiceOver reading order, full keyboard access, light/dark contrast and resize stability remain required validation.
