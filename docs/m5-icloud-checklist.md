# M5.3 — iCloud sync device checklist (owner, hands-on)

> Locally signed Debug builds on your iPhone and Mac, against the CloudKit **Development** environment
> only. Nothing is distributed, and the production schema is not touched. Mark each line ✅ / ❌ and
> send back the ❌ lines with what you saw.

## 0. Unblock (once)

1. **You:** accept the updated Program License Agreement at developer.apple.com → Account. Xcode cannot
   create provisioning profiles until you do (`PLA Update available`).
2. **Agent:** build with `-allowProvisioningUpdates`. That adds iCloud + Push to the `com.astold.app` App
   ID and registers `iCloud.com.astold.app`. Then the agent switches `ICLOUD_SYNC_SUFFIX=.iCloud` and
   `ICLOUD_SYNC_CONDITION=ICLOUD_SYNC` in `project.yml`.
3. Install the Debug build on the iPhone (Xcode → `Yourly` scheme → your device) and run the Mac app
   (`AsToldMac` scheme). Both devices must be signed in to the **same** Apple Account in iCloud.

**Before turning sync on, keep a copy of your real notes.** Export is M6, so for now Settings shows
nothing to export. Start with a few test notes on each device.

## 1. Opt-in and first sync

- [ ] With sync off, Settings → iCloud Sync says "Notes are stored on this device only."
- [ ] Turning it on asks first ("Sync with iCloud?"). Cancel leaves it off.
- [ ] Turn it on (Mac first, then iPhone). Notes written on each device beforehand now appear on both,
      with no duplicates. Projects and project membership match on both.
- [ ] Status moves from "Syncing…" to "Synced with iCloud · now".

## 2. Everyday editing

- [ ] Write a note on iPhone. It appears on the Mac within a minute (or after you bring the Mac app forward).
- [ ] Edit it on the Mac. The iPhone shows the edit, and title, body, checklists, code and tables are intact.
- [ ] Move a note between projects on one device. The other device follows.
- [ ] Rename a project, and create one, on either device.
- [ ] Delete a project. Its notes become standalone notes on both devices, and none are lost.

## 3. Offline and conflicts

- [ ] Turn on Airplane Mode on the iPhone, write two notes and edit one. Status shows "N changes waiting
      to sync". Turn Airplane Mode off: they arrive on the Mac.
- [ ] Put the iPhone offline. Edit the **same** note differently on both devices. Bring the iPhone back
      online. **Both versions exist on both devices** (one is a copy). Nothing is lost.
- [ ] Keep a note open on the Mac while you edit it on the iPhone. Keep typing on the Mac, then close
      the note. Both versions are kept, and the text under your cursor never jumped.

## 4. Deletion

- [ ] Delete a note on the iPhone. It disappears from the Mac.
- [ ] Undo straight after deleting. It comes back on both.
- [ ] Delete a note on one device while the other is offline and edits it. When both are online, the
      **edit wins**, and the note is back on both.

## 5. Account safety

- [ ] Turn sync off. Every note is still there. Turn it back on: it resumes, with no duplicates.
- [ ] Sign out of iCloud on the Mac (System Settings). As Told says iCloud is signed out, and every note
      is still on the Mac. Sign back in: sync resumes.
- [ ] (Optional, with a second Apple Account) Sign in with a different account. As Told pauses, says a
      different account is signed in, and uploads nothing until you choose "Sync With This Account…".

## 6. Reliability

- [ ] Force-quit the iPhone app right after editing a note offline. Reopen it online: the edit syncs.
- [ ] A long note (several thousand words) syncs intact.

## Known limits (not M5.3 failures)

- Conflict copies are plain notes for now. A clear "another version" label and Keep / Delete actions
  come in M5.4.
- Deleting the server record waits 24 hours after a deletion (the safety window). Nothing visible
  depends on it.
- Production CloudKit and distributed builds are a deferred release gate.
