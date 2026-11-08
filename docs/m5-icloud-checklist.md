# M5.3 — iCloud sync device checklist (owner, hands-on)

> Locally signed Debug builds on your iPhone and Mac, against the CloudKit **Development** environment
> only. Nothing is distributed, and the production schema is not touched. Mark each line ✅ / ❌ and
> send back the ❌ lines with what you saw.

## 0. Setup (Mac + iPhone Simulator first, decided 2026-10-12)

The agreement is accepted, both apps are provisioned, and the iCloud entitlements are on (`c171330`).
Your physical iPhone is **not** used yet: its App Store library would migrate to the new data format (V3),
which App Store 1.2.0 cannot open.

1. **Simulator** (iPhone 17 Pro Max, already running As Told Debug): open the Simulator's **Settings
   app → Sign in to your iPhone**, and sign in with the **same Apple Account** as this Mac. Wait until
   iCloud shows as on.
2. **Mac**: the As Told Debug app is running. It uses the Mac's iCloud account and its own Debug library
   (your earlier test notes), not anything from your iPhone.
3. Write two or three test notes on each side **before** turning sync on.

The Simulator shares the Mac's network, so "offline" below means: **turn sync off on that device**,
edit, then turn it back on. To sync, that is the same as being offline.

## 1. Opt-in and first sync

- [ ] With sync off, Settings → iCloud is only the switch. No second list of where notes live.
- [ ] Turning it on asks first, full screen ("Sync with iCloud?"). It says there is no As Told account: sync uses the Apple Account already signed in to iCloud, and an unsigned device signs in from Settings. Cancel leaves it off.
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

- [ ] Turn sync off in the Simulator, write two notes and edit one. Turn sync back on: they arrive on the Mac.
- [ ] Turn sync off in the Simulator. Edit the **same** note differently on both devices. Turn it back
      on. **Both versions exist on both devices** (one is a copy). Nothing is lost.
- [ ] Keep a note open on the Mac while you edit it on the iPhone. Keep typing on the Mac, then close
      the note. Both versions are kept, and the text under your cursor never jumped.

## 4. Deletion

- [ ] Delete a note on the iPhone. It disappears from the Mac.
- [ ] Undo straight after deleting. It comes back on both.
- [ ] Delete a note on one device while the other is offline and edits it. When both are online, the
      **edit wins**, and the note is back on both.

## 5. Account safety

- [ ] Turn sync off. Every note is still there. Turn it back on: it resumes, with no duplicates.
- [ ] Sign out of iCloud in the **Simulator** (Settings), not on your Mac. As Told in the Simulator says
      iCloud is signed out, and every note is still there. Sign back in: sync resumes.
- [ ] (Optional, with a second Apple Account) Sign in with a different account. As Told pauses, says a
      different account is signed in, and uploads nothing until you choose "Sync With This Account…".

## 6. Reliability

- [ ] Turn sync off in the Simulator, edit a note, turn sync on, then immediately quit the app (swipe it
      away). Reopen it: the edit still syncs.
- [ ] A long note (several thousand words) syncs intact.

## Known limits (not M5.3 failures)

- Conflict copies are labeled "Another version from another device", in the list and in the open note,
  with Keep Both and Delete This Copy. Keep Both clears the marker on both devices and does not change
  the words.
- Deleting the server record waits 30 days after a deletion (the same window as Recently Deleted).
  Nothing visible depends on the server delete itself. A deleted note can be restored from Settings
  until then.
- Production CloudKit and distributed builds are a deferred release gate.
- Automatic background sync needs a remote push. The Simulator cannot register for that
  (Apple's CKSyncEngine sample). It stays a physical-iPhone check, and only after a V3 migration
  and rollback procedure — App Store 1.2.0 cannot open a library this build has migrated.
- Foreground sync (`syncNow` / bringing the app forward) is what the Mac and Simulator can prove.

## Recorded 2026-10-16, before the checklist above

The Simulator's Apple Account store is empty, so none of the Mac↔Simulator lines are checked.
What did run, on isolated libraries only:

- Mac unit suite: 282 passed, 1 skipped (the local-relay test; no relay was running). Includes the
  real-microphone pause/resume test and the CloudKit Development integration test (throwaway zone,
  deleted afterwards): upload, a second library's download, a real change-tag conflict copy,
  relaunch, and turning sync off without deleting notes. 8 seconds. That is foreground sync.
- iOS unit suite: 1,419 passed.
- Mac UI: 6 passed, including New Note, New Voice Note, and Keep Both on a seeded conflict copy.
- iOS UI: 95 passed, including Keep Both on a seeded conflict copy.
- Conflict copies: Keep Both clears the marker and leaves the words. The seeded UI libraries are
  in-memory, not iCloud.

