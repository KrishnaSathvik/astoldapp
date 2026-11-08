# Document and type declaration map

Status: COMPLETE
Scope: bounded static metadata survey, session-003. Installed Notes 4.13 (3146.141.6).
Evidence: E-008, evidence/session-003/type-metadata.json. Findings F-012–F-015.

These tables describe the app bundle, not registered handlers or successful import/export operations. Exported UTI declarations define types; they do not mean a user-facing Export command exists for every type.

## Document handler declarations

| Declared name | Content types | Role | Handler rank |
|---|---|---|---|
| Notes Archive | com.apple.notes.archive | Editor | Owner |
| Notes AirDrop Document | com.apple.notes.airdrop.document | Viewer | Owner |
| Evernote Archive | com.evernote.enex | Viewer | Alternate |
| Plain text | public.text | Viewer | Alternate |
| HTML | public.html | Viewer | Alternate |
| Rich text file | public.rtf | Viewer | Alternate |
| Rich text format directory | com.apple.rtfd | Viewer | Alternate |
| Stickies Export | com.apple.stickies.appexport | Viewer | Default |
| Note | com.apple.notes.note | Editor | Owner |
| Generic | public.data, public.directory | Editor | Default |

The Generic entry also contains a lowercase `role: None` key alongside `CFBundleTypeRole: Editor`. Both are retained verbatim in the evidence; their effective interpretation was not investigated.

## Imported type declarations

| Identifier | Conforms to | Filename extension |
|---|---|---|
| com.apple.stickies.appexport | com.apple.package, public.composite-content | stickiesappexport |
| com.apple.paper | public.composite-content | Not declared |
| com.apple.paper.doc | public.composite-content | Not declared |
| com.evernote.enex | public.xml | enex |
| net.daringfireball.markdown | public.plain-text | md, markdown |

## Exported type declarations

| Identifier | Conforms to | Filename extension |
|---|---|---|
| com.apple.notes.textattachment | public.content | Not declared |
| com.apple.notes.inlinetextattachment.mention | com.apple.notes.inlinetextattachment | Not declared |
| com.apple.notes.inlinetextattachment.hashtag | com.apple.notes.inlinetextattachment | Not declared |
| com.apple.notes.inlinetextattachment.link | com.apple.notes.inlinetextattachment | Not declared |
| com.apple.notes.inlinetextattachment.calculateresult | com.apple.notes.inlinetextattachment | Not declared |
| com.apple.notes.inlinetextattachment.calculategraphexpression | com.apple.notes.inlinetextattachment | Not declared |
| com.apple.notes.inlinetextattachment | public.content | Not declared |
| com.apple.notes.archive | com.apple.package, public.composite-content | notesarchive |
| com.apple.notes.airdrop.document | public.content, public.data | notesairdropdocument |
| com.apple.notes.note | public.composite-content | Not declared |
| com.apple.notes.spotlightrecord | public.content, public.data | notesspotlightrecord |
| com.apple.notes.table | public.content | Not declared |
| com.apple.notes.todo | public.content | Not declared |
| com.apple.notes.gallery | public.content | Not declared |
| com.apple.notes.richtext | public.composite-content | Not declared |
| com.apple.notes.sketch | public.content | Not declared |
| com.apple.DocumentCamera.scan-archive | public.archive | appledocumentscanarchive |
| com.apple.paper.doc.pdf | com.apple.paper.doc | Not declared |
| com.apple.paper.doc.scan | com.apple.paper.doc | Not declared |

## Links and compatibility

F-014: `notes` and `applenotes` URL schemes are declared. No URL was opened or resolved; syntax, routing, authentication and sharing semantics remain unknown.

F-015: this bundle declares LSMinimumSystemVersion 26.6. This is metadata for this installed build, not a claim that every Notes 4.13 build requires 26.6.

## Interpretation and next probes

The Markdown imported type agrees with menu-resource tokens (F-007) and version-specific documentation (F-D2-05). None proves round-trip preservation of rich content. The scripting HTML body (F-006), Notes rich-text UTI and archive UTIs describe different interfaces; do not equate them with database schema or canonical serialization.

Optional future work: compare further format constraints and activation rules in a separately scoped study. Actual import/export, file association and deep-link tests remain blocked by the personal-account boundary.
