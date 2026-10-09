# M4.1 screenshots — Mac voice

Real captures of the Debug `AsToldMac` app window, not mockups. Each was taken with
`-inMemoryStore -seedStructuredDemo -seedProjects -appTheme <light|dark>`, so the theme is pinned and
the real note store is never touched.

**The microphone is simulated** (`-macVoiceSimulatedMic`): synthetic levels and a placeholder file. That
lets the recording states be captured without a live microphone permission prompt. **Transcription is
the on-device fake.** No Mac build can reach a relay yet (M4.2). Everything else on screen is the real
shared voice engine and the real Mac UI.

| File | State | Extra launch args |
|------|-------|-------------------|
| `mac-quick-voice-listening-{light,dark}.png` | Quick Voice sheet from the header mic: Listening, timer, live waveform, Cancel / Pause / Done | `-macVoiceAutoStart quick` |
| `mac-quick-voice-paused-{light,dark}.png` | Same capture paused: the word "Paused", flat waveform, frozen timer, Resume | `… -macVoiceAutoPause` |
| `mac-note-voice-listening-{light,dark}.png` | In-note voice: the panel takes the writing toolbar's place above the note; title and body are read-only while it records | `-macVoiceAutoStart note` |
| `mac-note-voice-retry-{light,dark}.png` | A retryable failure: the recording is kept ("still on this Mac"), Delete Recording / Retry | `… -macVoiceAutoDone -macVoiceFailure retryable` |

Known visual item: in Dark, the Quick Voice sheet's edge is subtle. `SurfaceElevated` is only slightly
lighter than the canvas behind it.
