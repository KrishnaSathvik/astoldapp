# Final source audit — session 005

Status: COMPLETE for three high-risk documentation checks; runtime remains UNRESEARCHED.

Date: 2026-10-24. Read canonical findings; independently reopened official sources with web.run. No UI, Notes store, personal content or state changes. All three claims are supported with the qualifications below.

| Claim | Audit and recommended precision |
|---|---|
| F-D3-01 / [S-D3-01](https://support.apple.com/en-gb/guide/notes/not28c5f5468/4.13/mac/26) | Supported, but explicitly distinguish **scanned documents**, which the page allows in locked notes, from attached PDF/document files, which it excludes. Add that unupgraded iCloud accounts cannot lock notes. The minimum other-device OS applies specifically to login-password locking. |
| F-D2-06 / [S-D2-06](https://support.apple.com/en-gb/guide/notes/apdb5106e334/4.13/mac/26) | Supported. It is a **device-language availability list** for transcription. It does not establish speech-language accuracy, code-switching behavior, or a universal inability to recognize Hindi/Telugu speech. The Apple Intelligence language footnote describes a different capability. |
| F-D4-02 / [S-D4-02](https://support.apple.com/en-gb/guide/notes/apd87126fb6a/4.13/mac/26) | Supported. The sent content can be viewed without the note password; this does not establish unencrypted transport, lack of recipient-device encryption, or removal of the source note lock. The direct URL first returned a cache miss; the descriptive URL successfully redirected to the canonical page. |

Recommended replacement for F-D3-01 claim:

Apple documents locking for upgraded iCloud and On My Mac notes. Login-password locking of iCloud notes requires two-factor authentication and iCloud Keychain, with iOS16/macOS13 or later on other viewing devices. Quick Notes, shared/tagged notes and notes with audio, video, PDF or document files cannot be locked; scanned documents are among the explicitly allowed attachments.

No corrective expansion is needed for F-D2-06 or F-D4-02 if their existing scope and limitations remain visible. All three user-guide sources are version-specific 4.13/mac/26 pages, not runtime observations.

## Additional documented security context

Proposed S-D5-01/F-D5-01 use [Apple Platform Security](https://support.apple.com/en-ca/guide/security/sec1782bcab1/web), published 2024-12-19. It describes passphrase secure notes with PBKDF2/SHA-256 key derivation and AES-GCM encryption. Keep this older published design separate from installed implementation and login-password key handling. Do not turn its mention of Core Data/CloudKit into runtime proof.

One documentation discrepancy deserves preservation: this older security page lists supported attachment categories without explicitly listing scanned documents; the macOS26 locking guide does list them. Prefer the version-specific user guide for eligibility and retain a future synthetic eligibility probe rather than silently merging lists.

No local contradictions were tested. No E-IDs or experiment completions proposed. Coordinator should apply the precise F-D3-01 wording and decide whether to merge the single new documented-security finding.
