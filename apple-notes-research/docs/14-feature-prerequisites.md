# Feature prerequisites

Status: COMPLETE
Scope: four-page documentation survey and cross-feature matrix only. Local behavior remains untested.

Accessed 2026-10-23 with web.run; each URL specifies guide 4.13 / macOS 26. Prior source register was read to avoid duplicate sources. No UI lease, personal Notes access, store inspection, account changes or experiments occurred.

| Finding | Published condition or behavior | Source |
|---|---|---|
| F-D3-01 | Apple documents locking for upgraded iCloud and On My Mac notes. Using the Mac login password for iCloud notes requires two-factor authentication and iCloud Keychain; other devices need iOS 16 or macOS 13 or later. Quick Notes, shared or tagged notes, and notes with audio, video, PDF or document files cannot be locked; scanned documents are explicitly allowed. | [S-D3-01: Lock your notes on Mac](https://support.apple.com/en-gb/guide/notes/not28c5f5468/4.13/mac/26) |
| F-D3-02 | Apple documents single-word tags allowing hyphens and underscores, all/any selected-tag filtering, and tag renaming across notes and Smart Folders. Participants may need to add a shared-note tag to their own tags; converting it to plain text affects all participants. | [S-D3-02: Use tags in Notes on Mac](https://support.apple.com/en-gb/guide/notes/apdc88ed7f1d/4.13/mac/26) |
| F-D3-03 | Apple documents map and webpage previews for upgraded iCloud or On My Mac notes. Exchange notes cannot attach files, map locations or webpage previews. Inserting photos/scans from iPhone or iPad requires macOS 10.14 or later with iOS 12 or later or iPadOS 13 or later. | [S-D3-03: Add photos, PDFs and more in Notes on Mac](https://support.apple.com/en-gb/guide/notes/not95edd2813/4.13/mac/26) |
| F-D3-04 | Apple documents Math Results for upgraded iCloud or On My Mac notes. Variables use Latin-alphabet names and must precede their use. Results can be suggested, inserted automatically or disabled; specified numeral systems and mathematical symbols determine input support. | [S-D3-04: Solve maths in Notes on Mac](https://support.apple.com/en-gb/guide/notes/apda85974595/4.13/mac/26) |

## Cross-feature prerequisites matrix

All rows describe documentation, not confirmed feature availability on this Mac.

| Feature | Account/content condition | Device/configuration condition | References |
|---|---|---|---|
| Note locking | iCloud/On My Mac; content exclusions above | Login-password iCloud mode has authentication/keychain prerequisites | F-D3-01 / S-D3-01 |
| Tag organization | Shared tags have participant-specific adoption behavior | No extra hardware condition established in this page | F-D3-02 / S-D3-02 |
| Rich attachment previews | Account-specific restrictions above | Cross-device capture has OS requirements | F-D3-03 / S-D3-03 |
| Math Results | Upgraded iCloud/On My Mac | Input notation matters; configurable result mode | F-D3-04 / S-D3-04 |
| Audio transcription | Provider-specific availability remains untested | M1 or later; published device-language list | F-D2-06 / [S-D2-06](https://support.apple.com/en-gb/guide/notes/apdb5106e334/4.13/mac/26) |
| Local-only account | On My Mac content remains local | Other devices/iCloud.com do not expose those local notes | F-SS-06 / [S-SS-06](https://support.apple.com/en-gb/guide/notes/not85d6f7b58/4.13/mac/26) |

The absence of a prerequisite from one page does not establish unrestricted availability. These sources do not establish a maximum attachment byte size, on-disk encryption details, cryptographic algorithms, or backend architecture. Do not label those unknowns as missing product capabilities. No local contradictions were tested. Smart Folder mechanics already have S-SS-03; the new tags page adds rename/participant interactions without replacing that source.

Next: after safe isolation, verify lock eligibility on synthetic attachments, record account-specific attachment behavior, and test tag renaming against Smart Folder membership. Until then, keep tests blocked by personal-account isolation rather than opening personal content.

These documentation findings are merged into the canonical registers. No local evidence or completed experiments are claimed by this source survey.
