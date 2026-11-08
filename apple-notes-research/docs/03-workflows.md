# Core workflows

Status: BLOCKED
Scope: documented workflow baseline exists; installed reproduction cannot run on the personal account.
Target: Notes 4.13 (3146.141.6), macOS 26.6.2 (25G83).
Owner: coordinator. Finalized 2026-10-24.

F-SS-01/S-SS-01 documents first-line titles and automatic saving. F-D4-01/S-D4-01 documents keyboard focus movement: Command-N creates a note, Option-Command-F searches, Return edits the selected note, and Command-Return returns to the list. Keyboard-layout and editing-context restrictions apply; see docs/16.

No create/edit/reopen flow was reproduced. There is no measured autosave interval, fsync guarantee, focus-recovery result or observed selection behavior. Documentation does not establish these.

Next probe: EXP-01 on synthetic N01 in a separate account—record initial state and timestamps; create/edit; move focus; quit normally; reopen and compare exact marker and formatting. Pair with EXP-02 navigation before deeper tracing. No forced crashes or personal-data tests.

