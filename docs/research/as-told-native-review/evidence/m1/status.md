# M1 title preservation — verified evidence

Date: 2026-10-30. Status: **VERIFIED** for the bounded M1 contract. This is not release certification; M2/M3 remain release gates.

## Root cause and correction

MacNoteEditorContent.persist trimmed title text before its dirty check. An untouched whitespace-bearing title could therefore be rewritten and updatedAt advanced. The correction compares raw editor text first: unchanged text preserves the original optional stored title, including legacy empty/whitespace-only values; a deliberate edit uses the existing shared storedTitle helper. Nonempty intended text is exact, changed whitespace-only text becomes nil, and normalized row display remains read-only.

Production code changed only in `Mac/MacNoteEditorView.swift`. Regression additions are in `Tests/AsToldMacTests/MacNotePersistenceTests.swift` and `Tests/AsToldMacUITests/MacNewNoteControlUITests.swift`. No iOS behavior, body format, model/migration, sync algorithm, calendar or voice change is part of M1. `.verified` source snapshots and `verified-manifest.json` capture the tested M1 boundary before M2; `.patch` files are incremental to the preexisting local work.

## Executed tests and scenarios (distinct evidence)

- `verification-retry-4.txt`: the exact focused command from `check-3.txt` passed, exit 0: **6 Swift Testing tests in 2 suites**. Includes all **29** title scenarios across four production-persistence tests, plus two existing store tests. Every title scenario uses an isolated temporary disk store with context autosave disabled, reopens a fresh container, and validates local sync-record encoding. No cloud engine or account operation runs.
- `lifecycle-3.txt`: final combined unit/hosted run passed, exit 0: **7 tests in 3 suites**. The additional lifecycle test runs **two synthetic editor sequences**, starting with `"   "` and `"  Alaska  "`. A real NSWindow hosts MacNoteEditorView; native body/title controls receive edits; removing/reopening the view exercises its actual appearance/disappearance callbacks without direct calls to its persistence helper. It checks untouched title/updatedAt, body-only preservation, exact deliberate title text including repeated spaces/emoji, unchanged reopen timestamp, and a separate disk-container read.
- `navigation-6.txt`: **1 XCTest UI test passed**, exit 0. An explicitly in-memory seeded library opens Learning → note, types a title with leading/trailing spaces, uses the actual Back control, reopens, edits the body, leaves/reopens, and leaves/reopens untouched once more. Exact title/body assertions pass. This UI test proves production navigation, not disk durability or exact timestamps; those are covered separately above.

29 persistence scenarios: 9 untouched title cases; 9 body-only cases; 10 deliberate edits; 1 forced metadata save. Corpus includes nil/empty/whitespace-only, leading/trailing/repeated spaces, Telugu, Hindi and emoji. The two hosted sequences and one UI sequence are separate from that count.

## Toolchain and test-harness findings

The user resolved license acceptance. No terms were accepted by the agent. `verification-retry-2.txt` then failed with an Xcode framework-symbol mismatch (exit 70). Xcode's recommended `xcodebuild -runFirstLaunch` failed inside the sandbox (exit 75); an approved outside-sandbox run installed its components successfully (exit 0). `verification-retry-3.txt` was blocked by sandbox signing/test-service access; the approved exact retry passed.

Historical failed/preliminary evidence is retained:

- `check-3.txt` and `verification-retry-1.txt`: old license block (exit 69).
- `lifecycle-1.txt` / `lifecycle-2.txt`: assertions passed, but cleanup unlinked SQLite files while SwiftUI retained a connection. The final harness leaves its synthetic temporary stores until the test host exits; the final run has no SQLite unlink warnings.
- `navigation-1.txt` / `navigation-2.txt`: the direct-open launch did not expose a window. The final setup opens through the folder normally, with the existing New Note command as a fallback if a window is missing.
- `navigation-baseline.txt` / `navigation-3.txt` / `navigation-4.txt`: stale child accessibility identifiers. Failure snapshots confirm the folder/editor were present, but the outer mac-workspace identifier replaced child identifiers. The new smoke uses native placeholders, labels and actual note buttons. Existing unrelated UI tests were not rewritten. See the two `navigation-*-hierarchy.txt` extracts.
- `navigation-5.txt`: keyboard double-space period substitution changed the input before persistence. The final keyboard fixture uses single leading/trailing spaces; repeated-space persistence remains covered by native insertion and disk tests. This is not evidence that the title persistence helper rewrote text.

SwiftUI state-during-update and XCTest display-coordinate warnings appeared in hosted/UI runs despite passing assertions. Their cause is not established here; broader accessibility/input/lifecycle investigation belongs in M6. No required M1 runtime check remains blocked.

## Remaining gates

M2 must reproduce save failures, retain a durable baseline independent of the mutable Note, preserve pending edits and retry safely across navigation/claim handoffs. M1 deliberately retains the old suppressed-error behavior. M3 separately distinguishes inserted, persisted and recoverable transcripts across editor close/restart. M2 has subsequently been implemented and tested as documented in [M2 evidence](../m2/status.md); the M1 source snapshots retain the original milestone boundary. Neither release gate is waived. M5 remains correctness-first.

No commit, push, deployment or cloud-environment change was made.
