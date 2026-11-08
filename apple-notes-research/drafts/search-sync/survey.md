# Public-source survey

Status: COMPLETE (bounded documentation survey only). Installed behavior: UNRESEARCHED.
Access date: 2026-10-23. Role: search-sync. No Notes UI, accounts, stores or personal content accessed. No experiments completed.

Six Apple primary sources were consulted. The unversioned guide URLs can change and are not evidence of the installed build. The accounts source explicitly addresses macOS 26. All findings below are **documented**, not observed.

| Temporary finding | Documented behavior | Source |
|---|---|---|
| F-SS-01 | First line supplies the title; edits save automatically. | [Create and edit notes](https://support.apple.com/guide/notes/create-and-edit-notes-not9474646a9/mac), Create a new note / Edit a note |
| F-SS-02 | Search covers note bodies, attachment filenames, PDFs, handwriting, image content and scanned text. Results can be account scoped; Top Hits considers title matches and recent edits. | [Search your notes](https://support.apple.com/guide/notes/search-your-notes-not18ab658ed/mac), How search works / Search all notes |
| F-SS-03 | Smart Folders reference notes rather than contain them; rules support any/all matching. Deleting one leaves referenced notes intact. | [Use Smart Folders](https://support.apple.com/guide/notes/use-smart-folders-apd58edc7964/mac), Create / Delete a Smart Folder |
| F-SS-04 | Sending a copy is static; collaboration uses iCloud notes or folders. Shared folders share newly added notes with participants. Locked notes cannot be collaboratively shared. | [Share notes and collaborate](https://support.apple.com/guide/notes/share-notes-and-collaborate-apd4e6e2c9a6/mac), Share a copy / Collaborate |
| F-SS-05 | Cross-device iCloud Notes access requires the same Apple Account and Notes enabled per device. | [Set up iCloud for Notes](https://support.apple.com/guide/icloud/set-up-notes-mm8685520792/icloud), introduction / Set up on your Mac |
| F-SS-06 | On My Mac notes are local and unavailable through other devices or iCloud.com; non-iCloud providers can have fewer features. | [Add or remove accounts, macOS 26](https://support.apple.com/en-gb/guide/notes/not85d6f7b58/4.13/mac/26), introduction / Add the On My Mac account |

No local contradiction was tested. Do not infer storage transactions, search index technology, sync transport, latency guarantees, CRDT or OT from these pages. Autosave does not establish persistence timing or durability after a crash.

Next probes: (1) in an isolated synthetic account, create/edit/normal-quit/reopen with timestamps; (2) title/body/attachment search fixtures with deliberate edits and repeated queries; (3) only after designated test devices/accounts exist, offline edit/reconnect and collaboration. No current test-device availability conclusion is claimed by this worker.

Raw local evidence: none. Sources are public web pages accessed using web.run; no E-IDs proposed. Source and finding rows are supplied in proposed-registers.json for coordinator review and canonical-ID assignment.
