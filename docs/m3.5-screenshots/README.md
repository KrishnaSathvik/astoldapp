# M3.5 screenshots — Mac editor parity

Real captures of the Debug `AsToldMac` app (not mockups), taken with
`-inMemoryStore -seedStructuredDemo -seedProjects -appTheme <light|dark>` so the theme is pinned
explicitly and the real store is never touched. `-editorCaret <text>` focuses the body with the caret
at that text (DEBUG-only) to capture the editing state.

| File | State |
|------|-------|
| `mac-editor-reading-{light,dark}.png` | Top of the note; caret on prose. SQL block is a **reading card** (language label + Copy Code on top) |
| `mac-editor-code-editing-{light,dark}.png` | Caret **inside** the SQL block: canonical source shown as editable text under the header strip; toolbar shows "Code" |
| `mac-editor-tables-reading-{light,dark}.png` | Both tables as **reading cards** over hidden pipe source (3-column and 7-column) |
| `mac-narrow-projects-{light,dark}.png` | 900 pt window: 7-column table falls back to a **preview card** (3 columns) that opens the table reader |

`docs/m3-screenshots/mac-narrow-projects-light.png` was re-captured with the theme pinned. The old
file showed Dark because the app's persisted `appTheme` setting overrode the system appearance during
capture. A matching `mac-narrow-projects-dark.png` was added.
