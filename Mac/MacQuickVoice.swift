import SwiftUI

/// Mac Quick Voice: click the microphone in the header, speak, get an ordinary note.
///
/// A compact sheet over the two-panel window — not a third panel, not a voice browser. The note does
/// not exist until a transcript with visible text does (`QuickVoiceNote`, `RULES.md` §2), and it is
/// filed in the project that was active **when the microphone was clicked**, however the sidebar moves
/// while it transcribes.
struct MacQuickVoiceSheet: View {
    /// Captured at the click. Carried on the request so nothing read later can change it.
    let projectID: UUID?
    var onCaptured: (String, UUID?, TranscriptDelivery) -> Void
    var onClose: () -> Void

    @State private var model: VoiceCaptureModel?
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if let model {
                MacVoicePanel(model: model, placement: .quickVoice, onClose: onClose)
            } else {
                Color.ds.surface.frame(height: 180)
            }
        }
        .fixedSize()
        .accessibilityIdentifier("mac-quick-voice")
        .focusable()
        // Keep keyboard focus for voice shortcuts without outlining the whole capsule.
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear { isFocused = true }
        // Escape is Cancel even when a note's text view had focus a moment ago. Leaving the sheet
        // any other way still finishes a recording the person already made (`finishOnLeave`).
        .onExitCommand {
            model?.cancel()
            onClose()
        }
        .task { await start() }
        // Closing the window or the app with the sheet up is leaving, not discarding (RULES.md §2).
        .onDisappear { model?.finishOnLeave() }
    }

    private func start() async {
        guard model == nil else { return }
        let projectID = projectID
        let delivery = TranscriptDelivery()
        let capture = VoiceCaptureModel(
            recorder: MacVoiceFactory.recorder(),
            service: MacTranscriptionConfig.makeService(),
            retention: MacVoiceFactory.retention(),
            origin: .quickVoice
        ) { text in
            onCaptured(text, projectID, delivery)
        }
        model = capture
        await capture.begin()
        #if DEBUG
        await MacDebugVoice.drive(capture)
        #endif
    }
}

/// The one recording that outlived its capture, offered back once at launch (`docs/10-voice-v2.md`
/// §13): **Retry** or **Delete Recording**, nothing else. A recovered transcript always arrives as a new
/// note — the editor it was meant for is long gone, and guessing where it should go would be inventing
/// an anchor nobody chose.
struct MacRecoveredRecordingSheet: View {
    let recording: RetainedVoiceRecording
    var onTranscribed: (String, TranscriptDelivery) -> Void
    var onClose: () -> Void

    @State private var model: VoiceCaptureModel?

    var body: some View {
        Group {
            if let model {
                if model.phase == .idle {
                    offer(model).padding(DSSpacing.s6)
                } else if model.phase == .needsConsent {
                    consent(model).padding(DSSpacing.s6)
                } else {
                    // Transcribing, and the same failure / Retry surface any capture shows.
                    MacVoicePanel(model: model, placement: .quickVoice, onClose: onClose)
                }
            }
        }
        .frame(width: 320)
        .background(Color.ds.surface)
        .task {
            guard model == nil else { return }
            let delivery = TranscriptDelivery()
            model = VoiceCaptureModel(recovering: recording,
                                      service: MacTranscriptionConfig.makeService(),
                                      retention: MacVoiceFactory.retention()) { text in
                onTranscribed(text, delivery)
            }
        }
    }

    private func offer(_ model: VoiceCaptureModel) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            Text(recording.origin == .interrupted ? "A recording was saved when As Told closed"
                                                   : "A recording wasn't transcribed")
                .font(.ds.preview)
                .fontWeight(.semibold)
                .foregroundStyle(Color.ds.textPrimary)
            Text(VoiceErrorCopy.retainedNotice + " Transcribing it now adds it as a new note.")
                .font(.ds.preview)
                .foregroundStyle(Color.ds.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer(minLength: 0)
                Button(VoiceErrorCopy.deleteRecordingLabel) { model.deleteRecording(); onClose() }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityHint("Deletes this recording from this Mac")
                Button(VoiceErrorCopy.recoverySendLabel(for: recording.origin)) { model.retry() }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityHint("Sends this recording to be transcribed")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mac-recovered-recording")
    }

    /// The disclosure for a recovered recording that was never sent (A1). Not Now keeps it.
    private func consent(_ model: VoiceCaptureModel) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            Text("Voice transcription")
                .font(.ds.preview)
                .fontWeight(.semibold)
                .foregroundStyle(Color.ds.textPrimary)
            Text(VoiceErrorCopy.consentMessage)
                .font(.ds.preview)
                .foregroundStyle(Color.ds.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer(minLength: 0)
                Button(VoiceErrorCopy.notNowLabel) { onClose() }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityHint("Keeps this recording without sending it")
                Button("Continue") { model.grantConsent() }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityHint("Sends this recording to be transcribed, and doesn't ask again")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mac-recovered-consent")
    }
}

/// The one place a Mac capture gets its recorder, so a debug stand-in can replace the microphone for
/// screenshot runs without any surface knowing.
@MainActor
enum MacVoiceFactory {
    static func recorder() -> AudioRecording {
        #if DEBUG
        if let stand_in = MacDebugVoice.recorder() { return stand_in }
        #endif
        return AVAudioRecorderService()
    }

    /// Where a kept recording is remembered across launches. A Debug in-memory run (screenshots,
    /// verification) must leave no trace in the real app's state — the same rule `-inMemoryStore`
    /// already applies to notes — so it remembers nothing.
    static func retention() -> RetainedRecordingStoring {
        #if DEBUG
        // A hosted test run is an in-memory run too (`AsToldMacApp` treats it as one for notes), and it
        // must not remember a recording into the real Debug app's slot.
        if ProcessInfo.processInfo.arguments.contains("-inMemoryStore")
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return NoRetainedRecordingStore()
        }
        #endif
        return UserDefaultsRetainedRecording()
    }
}
