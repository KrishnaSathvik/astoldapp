# Storage and protection

Status: BLOCKED
Scope: personal stores are excluded; published security design is contextual documentation only.
Target: Notes 4.13 (3146.141.6), macOS 26.6.2 (25G83).
Owner: coordinator. Finalized 2026-10-24.

No Notes database, container, account file, SQLite schema or WAL was inspected or copied. No persistence snapshot exists. CoreData linkage (F-003), scripting HTML (F-006), archive and rich-text UTIs (F-013) describe different surfaces; none establishes canonical serialization, transactions or schema.

F-SS-06 documents local On My Mac notes. F-D3-01 documents lock eligibility for upgraded iCloud/On My Mac, including permitted scanned documents versus excluded attached PDFs/document files. It also records login-password prerequisites.

F-D5-01/S-D5-01 is explicitly older documentation: Apple's 2024-12-19 Platform Security page describes passphrase secure notes using PBKDF2/SHA-256 and AES-GCM. This is not verification of Notes 4.13, login-password key handling or private-server implementation. The older page's attachment examples differ in specificity from the macOS26 user guide; prefer the version-specific guide for eligibility and test separately.

Next probe: after isolation and the create/edit baseline, identify only the synthetic store and take a consistent read-only backup or verified quiescent copy including relevant WAL state. Hash it; compare one controlled operation at a time. No live SQLite writes or broad personal-store copies. Encryption internals and actual lock behavior remain unknown.

