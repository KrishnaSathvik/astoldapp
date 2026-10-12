# M4 — Local Mac voice checklist (owner, hands-on)

> Closes M4 (`docs/11-unified-mac-ios.md` §4). Local only: Debug Mac build, loopback relay, real
> microphone. Nothing is deployed. Mark each line ✅ / ❌ and send back the ❌ lines with what you saw.

## Setup (once)

```sh
cd transcription-service
npm run local:mac              # fake transcripts, $0 — for flow checks (sections 1–6)
npm run local:mac -- --real    # real OpenAI transcription — for section 7
```

- The relay listens on `127.0.0.1:8787` only and caps itself at 30 minutes of audio per day.
- `--real` uses `OPENAI_API_KEY` from `transcription-service/.env`. Before using it, set a **hard monthly
  limit** on that key in the OpenAI dashboard. A separate development key is better than the production one.
- The Debug app already points at the relay (`transcribeBaseURL` in its sandbox defaults). Run it from
  Xcode with the **AsToldMac** scheme.
- The first recording asks for microphone access. Allow it.

## 1. Quick Voice

- [ ] ⇧⌘R (or the header mic) opens the Listening sheet. The timer runs and the waveform moves when you speak.
- [ ] Space pauses and resumes. Paused time does not count.
- [ ] Return finishes. A new note appears containing the transcript, with no invented title.
- [ ] Escape cancels. No note is created and nothing is left behind.
- [ ] With a project selected, the new note goes into **that** project. With no project selected, it is a standalone note.
- [ ] Silence only, then Done → no empty note.

## 2. In-note voice

- [ ] Click into the middle of a paragraph, then press ⌥⌘R (or the toolbar mic). The transcript lands at the caret.
- [ ] Without clicking into the body first, the transcript is appended at the end.
- [ ] One ⌘Z removes the whole transcript, and nothing else.
- [ ] Title and body cannot be edited while recording.
- [ ] Spoken structure commands behave as they do on iPhone (e.g. "new paragraph").

## 3. Switching notes while recording

- [ ] Start in-note voice in note A, switch to note B, then press Done. The transcript lands in **A**, and B is untouched.
- [ ] Do the same, but reopen A before the transcript arrives. A shows the transcript, and no text is lost or duplicated.

## 4. Failure, retry, recovery

- [ ] Stop the relay (Ctrl-C), record, press Done. You see the error with **Retry** / **Delete Recording**, and "Your recording is still on this Mac."
- [ ] Start the relay again and press Retry. The transcript arrives.
- [ ] Repeat the failure, then quit the app. On relaunch it offers the recording once. Retry creates a new note.
- [ ] Delete Recording removes it. It is not offered again on the next launch.
- [ ] Unplug or switch the microphone mid-recording (or sleep the Mac). The recording finishes and is kept, not discarded.

## 5. Temporary audio cleanup

After each test above, check:

```sh
ls ~/Library/Containers/com.astold.app/Data/tmp/ | grep rec-
```

- [ ] After a success or Cancel, no `rec-*.m4a` is left.
- [ ] After a failure, exactly one file is left, the retained recording. It is gone after Retry succeeds or after Delete Recording.

## 6. Keyboard and VoiceOver

- [ ] Every control works from the keyboard alone (Tab, Space, Return, Escape).
- [ ] With VoiceOver on (⌘F5), the state changes are announced: Listening, Paused, Transcribing, done, or the error.
- [ ] Every voice control has a spoken label.

## 7. Real transcription (`--real`)

Speak naturally for 20–60 seconds each:

- [ ] English
- [ ] Telugu
- [ ] Hindi
- [ ] Telugu ↔ English mixed
- [ ] Hindi ↔ English mixed

For each one: the words are yours, and nothing is translated, summarized, or rephrased. Punctuation,
capitalization, and paragraph breaks may be added (`RULES.md` §2).

## Known limits (not M4 failures)

- Development-signed builds cannot get an Apple-signed `AppTransaction`. That check is a deferred
  release gate (`docs/11-unified-mac-ios.md` §4).
- iPhone voice still uses the live production relay with App Attest. That path is unchanged and is not part of this checklist.
