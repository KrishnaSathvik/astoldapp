# Voice Recording Data-Safety Repair (LA-001)

2026-11-08. **LA-001 is reproduced and repaired in focused local tests.** The real recorder was exercised on iPhone Simulator only. Real iPhone and Mac microphones, phone calls, Siri and live relay transcription are **not verified**, and neither platform is release-ready. Nothing was committed or pushed.

All changes are uncommitted on top of `87a91a5`, alongside the App Lock work.

## Root cause

`AVAudioRecorderService.finish()` only called `stop()` inside `if recorder.isRecording`. `isRecording` is false while a recording is paused, so Done from pause skipped `stop()`, and the file was never closed.

Evidence from a real `AVAudioRecorder` on the simulator, before the fix:

| Measurement | Before | After |
|---|---|---|
| `isRecording` after `pause()` | `false` | `false` (AVFoundation behaviour) |
| 1.2 seconds recorded, paused, then finished | **28 bytes, no measurable duration** | **66,207 bytes, 1.23 seconds** |

The model then treated "cannot be measured" as "nothing was said", deleted the file and showed "no speech". The whole recording was lost.

The same skipped `stop()` applied to any recorder left paused underneath the app. Apple's audio session can leave a recorder in that state during a call or Siri, so the repair covers that path too. A real call has not been tested.

## Every path that can delete a recording

| Path | Rule after this repair |
|---|---|
| Cancel | Deletes, by the user's choice |
| Delete Recording, or dismissing a failure | Deletes, by the user's choice |
| Successful transcription | Deletes, after the words are delivered |
| Non-retryable failure (no speech, over a limit) | Deletes, because sending again cannot help |
| Leaving during a first recording, before the one-time disclosure is accepted | Deletes (existing `RULES.md` §3 exception: it cannot be sent or kept) |
| Finalized file that cannot be measured | **Changed:** deleted only if it is empty or under 1 recorded second. Otherwise kept |
| Retained recording past 24 hours | Deleted at the next launch or retry |
| Launch sweep | Deletes everything except the one retained recording inside its 24 hours. Runs once per launch on both platforms |
| Second retryable failure while an earlier recording is retained | Replaces the memory of the earlier one (existing one-recording rule). Its file goes at the next launch sweep |

Checked and ruled out: opening a second Mac window does not sweep a live recording, because the sweep is guarded by `MacLaunch.didRun`.

## Before and after

| Situation | Before | After |
|---|---|---|
| Done while paused | File never closed, recording deleted | Stopped, finalized, transcribed |
| Call or Siri pauses the recorder, then the capture ends | `stop()` skipped | Stopped and finalized |
| File cannot be measured, but over 1 recorded second and non-empty | Deleted as "no speech" | Kept. "Recording stopped unexpectedly", with Transcribe or Delete. Never sent unasked |
| Empty file, or an accidental tap under 1 second | Deleted | Deleted |
| Encoder never confirms it closed the file | Could end in deletion | 3-second limit still applies, then the rule above |
| The recorder refuses to resume | Capture kept showing as recording over a closed microphone | Reported as an unexpected stop, audio kept |
| A different capture succeeds or is cancelled | Forgot an earlier retained recording, so its audio was lost at the next launch | Forgets only its own |

Unchanged: the five-minute cap, the verbatim contract, one-time consent, the 24-hour retention, and all voice UI. No audio playback was added.

## Changed files

- `Core/Voice/AVAudioRecorderService.swift`: finalization now depends on the encoder's own report. A small `AudioFileWriter` seam makes it testable without a microphone. A failed resume is reported.
- `Features/Voice/VoiceCaptureModel.swift`: the unmeasured-audio rule, and forgetting only its own recording
- `Core/Voice/TranscriptionService.swift`: `VoiceLimits.minimumKeptRecording` (1 second)
- `RULES.md` §2 and §3
- `Tests/YourlyTests/VoiceRecorderLifecycleTests.swift`, compiled for both platforms

`project.yml` and the Xcode project are unchanged.

`RULES.md` §2 previously said an unmeasurable file is "refused locally rather than uploaded". It now says "never uploaded automatically", so the user can choose to send one that may hold words.

## Test results

Focused runs only, on the final code. No full suite was run.

| Run | Result |
|---|---|
| iOS voice unit and integration tests (29 suites) | **180 of 180 passed**, including 2 with the real recorder |
| iOS `VoiceRetryUITests` | **9 of 9 passed** |
| macOS voice tests (28 suites) | **155 passed, 3 skipped, 0 failed** of 158 |
| Release compile, iOS Simulator and macOS (unsigned) | Both succeeded |

Before the repair, the new iOS tests produced 11 issues across the real recorder, finalization and retention checks. The 3 macOS skips are the real-microphone tests, because the test host has no microphone access.

One new test, a resume the recorder refuses, passed before the repair at model level. The model already ended that case safely, so the fix and its failing test are at the recorder level.

## Coverage by required scenario

Fake recorder unless stated, run independently on iOS and macOS.

| Scenario | Status |
|---|---|
| Start → Done | Passing |
| Start → Pause → Done | Passing. **Also real recorder on simulator** |
| Start → Pause → Resume → Done | Passing. Mac real-recorder test skipped |
| Pause → background → foreground → Done | Passing. Finishes once on background, later Done does nothing |
| Lock → unlock while recording | Passing with a hosted surface using the iPhone window-hide or Mac lock modifier. **The full app under a real lock is unverified** |
| Permission denial | Passing (existing tests) |
| System interruption | Passing, including while paused. **A real call is unverified** |
| Recorder finalization failure | Passing, including an encoder that never confirms |
| Transcription failure | Passing, including after paused Done. Audio retained |
| Duplicate Done and lifecycle callbacks | Passing. Finalizes once, uploads once |
| Empty recording | Passing |
| Recovery after termination | Passing for a retained recording (existing launch-sweep and relaunch tests). See remaining risks |

## Real-device verification gaps

1. **iPhone:** record, pause, Done, and confirm the transcript arrives.
2. **iPhone:** pause, resume, Done, and confirm the transcript contains both halves.
3. **iPhone:** record, take a phone call or trigger Siri, and confirm the words before it are kept.
4. **iPhone:** pause, background the app, return, and confirm one transcript.
5. **iPhone with App Lock:** open Control Center while recording, unlock, and confirm the recording is still running.
6. **iPhone:** turn on airplane mode, pause, Done, and confirm Retry works and the words arrive after reconnecting.
7. **Mac, signed build:** repeat 1, 2 and 6 with the real microphone.
8. **Mac:** unplug the microphone or close the lid while paused, and confirm the audio is kept.
9. **Mac with App Lock:** switch away while recording, unlock, and confirm the recording is still running.

The simulator test used temporary microphone access on the private audit simulator, since revoked. Its input source is not established, and it may not behave like an iPhone. Each test file was deleted after its length was measured.

## Remaining risks

- **Process death during recording, finalization or upload loses that recording.** Audio is remembered only after a retryable failure or leaving a note mid-upload, so the next launch sweep treats it as abandoned. Protecting uploads in flight would change the recovery policy and needs a guard against offering a recording that is still being sent. This is the most important open item.
- **Quitting the Mac app while recording** falls under the same risk. It belongs with the planned Mac quit and launch work (LA-004).
- **An unmeasurable file the user sends** may be refused by the relay. If it returns `invalidResponse`, the recording stays retained for 24 hours.
- **A recording under 1 second that cannot be measured** is deleted. This is deliberate.
- **Only one recording can be retained.** A second retryable failure displaces the first.
