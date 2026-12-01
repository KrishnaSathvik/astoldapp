import Foundation

/// The one place a transcription failure becomes words.
///
/// Two surfaces now show these: the in-note `RecordingPanel` and the Home `QuickVoiceCaptureView`.
/// They are different presentations of the same capture (`docs/10-voice-v2.md` §1), so the sentences
/// live here rather than being written twice — a second copy is a second thing to keep in step, and
/// its first divergence is one screen telling the user their recording is safe while the other does
/// not. See `docs/04-voice-transcription.md` §12.
enum VoiceErrorCopy {

    /// Only the monthly allowance gets a title. It is the one failure that is not about *this*
    /// recording, and reading it as "something went wrong" would be the wrong thing to believe.
    static func title(for error: TranscriptionError) -> String? {
        if case .monthlyLimitReached = error { return "Voice will be back soon" }
        return nil
    }

    /// The sentence that stops "Couldn't transcribe" from reading as *your words are gone*.
    ///
    /// Shown under the failure's own message whenever the recording was actually kept, and never
    /// otherwise: a promise about audio that has already been deleted would be worse than saying
    /// nothing (`docs/10-voice-v2.md` §13). Plain and physical on purpose — *on this iPhone*, not
    /// "cached" or "queued", because nothing about a retained recording is on its way anywhere.
    /// Names the device the audio is physically on — the same sentence on each platform.
    #if os(macOS)
    static let retainedNotice = "Your recording is still on this Mac."
    #else
    static let retainedNotice = "Your recording is still on this iPhone."
    #endif

    /// The one management affordance a retained recording has. Named for what it does, not "Discard":
    /// the user is deleting audio, and the word should say so.
    static let deleteRecordingLabel = "Delete Recording"

    /// What a capture says when the recorder stopped and nobody asked it to.
    ///
    /// The sentence exists because the alternative is silence: the app used to finalize whatever the
    /// encoder had managed to write, transcribe it, and hand back a note — indistinguishable from a
    /// recording the user ended themselves, and shorter than the thought they had just spoken. That
    /// is the silent partial capture `docs/10-voice-v2.md` §14 forbids by requiring the app to *say
    /// what happened*.
    ///
    /// Says *stopped*, not "failed": from where the user is standing the microphone closed while
    /// they were still talking, and which layer of AVFoundation gave up is not information they can
    /// use. It deliberately does not apologise or explain — the next line tells them their words are
    /// still here, and that is the fact that matters.
    static let unexpectedStopMessage = "Recording stopped unexpectedly."

    /// The second half of it: what is on this iPhone is real, and it is only part of what was said.
    ///
    /// Split from `retainedNotice` even though both are about audio that survived, because they are
    /// answering different questions. That one reassures after a failure to *send*. This one has to
    /// set an expectation before the user reads a transcript — that what comes back stops where the
    /// recording stopped, not where they did.
    static let unexpectedStopNotice = "What you said before it stopped is still here."

    /// Sending what survived. Not "Retry": nothing was tried, so there is nothing to try again.
    static let transcribeCapturedLabel = "Transcribe"

    /// What the recovery surface says when a recording has outlived the screen it failed on — after
    /// Back, or after the app was closed and reopened (`docs/10-voice-v2.md` §13).
    ///
    /// Past tense and plainly ours: *we saved it*. The user did not ask for this and may not remember
    /// the failure, so the sentence has to explain its own existence before it asks for a decision.
    static let recoveryTitle = "We saved a recording that couldn't be transcribed."

    /// The same sentence for a recording the app was closed in the middle of — it was not a failed
    /// transcription, so it must not say so (A1, 2026-11-11).
    static let interruptedRecoveryTitle = "We saved a recording from when As Told last closed."

    static func recoveryTitle(for origin: RetainedVoiceRecording.Origin) -> String {
        origin == .interrupted ? interruptedRecoveryTitle : recoveryTitle
    }

    /// The control that sends a recovered recording. "Retry" only where something was tried.
    static func recoverySendLabel(for origin: RetainedVoiceRecording.Origin) -> String {
        origin == .interrupted ? transcribeCapturedLabel : retryLabel
    }

    /// Leaving the disclosure on the recovery surface without deciding. Not "Cancel": the recording is
    /// kept, and offered again next launch.
    static let notNowLabel = "Not Now"

    /// The disclosure, in one place, so the capsule, the Mac panel and the recovery surfaces say the
    /// same thing.
    static let consentMessage = "To turn your recording into text, As Told sends it to OpenAI. Nothing else from your notes is sent."

    /// The one thing a recovered recording may have to warn about, said **before** the retry rather
    /// than discovered after it.
    ///
    /// A recording captured inside a note was aimed at a caret in an editing session that no longer
    /// exists, and the note may have been edited since. Guessing that offset would drop a transcript
    /// into the middle of a sentence, so the transcript becomes a new note instead — and the user is
    /// told so while they can still decide. Quick Voice always makes a new note, so saying it there
    /// would be noise.
    static func recoveryNotice(for origin: RetainedVoiceRecording.Origin) -> String? {
        origin == .quickVoice ? nil : "This recording will be saved as a new note."
    }

    /// What VoiceOver is told when a capture fails, or `nil` when it is told nothing.
    ///
    /// Spoken only where the recording survived, and it is the survival that earns the announcement:
    /// a reader who cannot see the screen has no other way to learn that four minutes of speech still
    /// exist. What is said is the failure and then that fact, in that order, because the reassurance
    /// only means something once you know what it is reassuring you about (`docs/10-voice-v2.md` §6).
    static func announcement(for error: TranscriptionError) -> String? {
        guard error.isRetryableVoiceFailure else { return nil }
        return "\(message(for: error)) \(retainedNotice)"
    }

    static func message(for error: TranscriptionError) -> String {
        switch error {
        case .offline: return "A connection is needed to transcribe this recording."
        // The reassurance that used to be pinned to this one error is now `retainedNotice`, shown
        // under every failure that actually kept the audio — and under none that did not.
        case .timedOut: return "The transcription service isn't responding."
        case .noSpeech: return "No speech was detected."
        case .rateLimited: return "Too many requests. Try again in a moment."
        case .requestTooLarge: return "That recording is too large to send."
        case .recordingTooLong(let maxSeconds): return lengthLimitMessage(maxSeconds: maxSeconds)
        case .monthlyLimitReached(let resetsAt): return allowanceMessage(resetsAt: resetsAt)
        case .setupRequired(.appStoreRequired):
            return "Voice needs the App Store version of As Told, signed in to the App Store."
        case .setupRequired(.tooManyMacs(let code)):
            let help = code.map { " or contact support with code \($0)" } ?? " or contact support"
            return "Voice is already set up on the most Macs this Apple Account can use. "
                + "Choose Forget This Mac on one you no longer use\(help)."
        default: return "Couldn't transcribe that recording."
        }
    }

    /// The date comes from the relay and is rendered in the reader's own time zone — the app never
    /// works out when the month turns over. Without one, the sentence simply stops early rather than
    /// guessing a date (`docs/04-voice-transcription.md` §12).
    static func allowanceMessage(resetsAt: Date?) -> String {
        let used = "You've used this month's included voice transcription."
        guard let resetsAt else { return "\(used) You can keep writing normally." }
        let day = resetsAt.formatted(.dateTime.month(.wide).day())
        return "\(used) You can keep writing normally, and voice will be available again on \(day)."
    }

    /// "Recordings can be up to 5 minutes." — stated in the relay's units, not a hard-coded number,
    /// so changing the server limit changes the copy with it.
    static func lengthLimitMessage(maxSeconds: Int) -> String {
        let minutes = maxSeconds / 60
        guard minutes >= 1, maxSeconds % 60 == 0 else {
            return "Recordings can be up to \(maxSeconds) seconds."
        }
        return "Recordings can be up to \(minutes) minute\(minutes == 1 ? "" : "s")."
    }

    /// The two labels are two different verbs, and Phase 2B made the difference load-bearing.
    ///
    /// **Retry** sends the recording that is still on the iPhone. **Try Again** opens the microphone,
    /// because the failure it belongs to — no speech — deleted its audio, and there is nothing left to
    /// send a second time.
    static let retryLabel = "Retry"
    static let recordAgainLabel = "Try Again"
}
