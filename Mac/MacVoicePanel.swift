import SwiftUI
import AppKit

/// The Mac's recording surface — one compact panel for both Quick Voice and in-note voice.
///
/// **A presentation, never a second voice stack** (`docs/10-voice-v2.md` §1). It draws the shared
/// `VoiceCaptureModel` — the same state machine, recorder, disclosure, failure copy, retry, and
/// recovery rules the iPhone uses — and owns layout and nothing else. Every state below is one of the
/// model's phases; nothing here decides what happens to audio.
///
/// Mac conventions over iPhone ones: the keyboard drives it (Return = Done, Escape = Cancel,
/// Space = Pause / Resume), state changes are announced to VoiceOver through AppKit, and it sits in the
/// M2/M3 monochrome system rather than the iPhone's dark island.
struct MacVoicePanel: View {
    enum Placement {
        /// Its own compact sheet: there is no note underneath yet.
        case quickVoice
        /// In place of the writing toolbar, above the note the transcript will land in.
        case inNote
    }

    @Bindable var model: VoiceCaptureModel
    var placement: Placement
    var onClose: () -> Void

    @State private var levels: [Float] = Array(repeating: 0.05, count: 36)
    @State private var ticker: Timer?
    /// Whether this capture ever got going, so the `idle` it starts in is not read as the `idle` it
    /// ends in — the same guard both iPhone surfaces use.
    @State private var wasActive = false
    /// In-note only: Space / Return / Escape without stealing keys from text fields (`MacVoiceKeys`).
    @State private var keys = MacVoiceKeyMonitor()

    var body: some View {
        content
            .padding(placement == .quickVoice ? DSSpacing.s6 : DSSpacing.s4)
            .frame(maxWidth: .infinity)
            .background(panelBackground)
            .onAppear {
                startTicker()
                if placement == .inNote { keys.start(handleKey) }
            }
            .onDisappear {
                ticker?.invalidate()
                keys.stop()
            }
            .onChange(of: model.phase) { old, new in
                if let said = VoiceCaptureModel.Phase.announcement(from: old, to: new) {
                    MacAccessibility.announce(said)
                }
                switch new {
                case .idle:
                    if wasActive { onClose() }
                default:
                    wasActive = true
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(placement == .quickVoice ? "mac-quick-voice" : "mac-note-voice")
    }

    @ViewBuilder private var panelBackground: some View {
        switch placement {
        case .quickVoice:
            // Elevated, so the sheet separates from the note behind it in Dark as well as Light.
            Color.ds.surface
        case .inNote:
            RoundedRectangle(cornerRadius: DSRadius.large, style: .continuous)
                .fill(Color.ds.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: DSRadius.large, style: .continuous)
                        .strokeBorder(Color.ds.border, lineWidth: DSInteraction.borderWidth)
                )
        }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .recording:
            capture(paused: false)
        case .paused:
            capture(paused: true)
        case .finishing, .transcribing:
            working
        case .stoppedUnexpectedly:
            unexpectedStop
        case .needsConsent:
            consentRequest
        case .failed(let error):
            failure(error)
        case .permissionDenied:
            permissionDenied
        case .idle, .requestingPermission:
            // Before the first state, and while the system's own microphone prompt is on screen.
            // A fixed height keeps the sheet from resizing under the prompt.
            Color.clear.frame(height: placement == .quickVoice ? 180 : 44)
        }
    }

    // MARK: States

    private func capture(paused: Bool) -> some View {
        VStack(spacing: placement == .quickVoice ? DSSpacing.s5 : DSSpacing.s3) {
            HStack(spacing: DSSpacing.s3) {
                // The word, not only the glyph: state is never carried by shape or colour alone (§6).
                Text(paused ? "Paused" : "Listening")
                    .font(placement == .quickVoice ? .ds.noteTitle : .ds.preview)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.ds.textPrimary)
                Spacer(minLength: 0)
                Text(timeString)
                    .font(.system(.body, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(Color.ds.textSecondary)
                    // Announced on state change, never once a second (§6).
                    .accessibilityHidden(true)
            }

            WaveformView(levels: paused ? levels.map { _ in 0.05 } : levels,
                         tint: paused ? Color.ds.textTertiary : Color.ds.textPrimary)
                .frame(height: placement == .quickVoice ? 44 : 28)
                .accessibilityHidden(true)

            HStack(spacing: DSSpacing.s3) {
                Button("Cancel") { stopTicker(); model.cancel(); onClose() }
                    .voiceShortcut(.cancelAction, in: placement)
                    .accessibilityHint(placement == .quickVoice
                        ? "Discards this recording without creating a note"
                        : "Discards this recording without changing the note")
                Spacer(minLength: 0)
                Button(paused ? "Resume" : "Pause") {
                    if paused { model.resume() } else { model.pause() }
                }
                .voiceShortcut(KeyboardShortcut(.space, modifiers: []), in: placement)
                .accessibilityHint(paused
                    ? "Continues this recording where it stopped"
                    : "Holds the recording without ending it")
                Button("Done") { stopTicker(); model.done() }
                    .voiceShortcut(.defaultAction, in: placement)
                    .accessibilityHint(placement == .quickVoice
                        ? "Stops recording and turns it into a note"
                        : "Stops recording and adds the words to this note")
            }
            .controlSize(placement == .quickVoice ? .large : .regular)
        }
        .accessibilityLabel(paused ? "Paused" : "Recording")
    }

    private var working: some View {
        HStack(spacing: DSSpacing.s3) {
            ProgressView().controlSize(.small)
            Text(model.phase == .finishing ? "Finishing…" : "Transcribing…")
                .font(.ds.preview)
                .foregroundStyle(Color.ds.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: placement == .quickVoice ? 180 : 44)
        .accessibilityElement(children: .combine)
    }

    private var consentRequest: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            Text("Voice transcription")
                .font(.ds.preview)
                .fontWeight(.semibold)
                .foregroundStyle(Color.ds.textPrimary)
            Text("To turn your recording into text, As Told sends it to OpenAI. Nothing else from your notes is sent.")
                .font(.ds.preview)
                .foregroundStyle(Color.ds.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer(minLength: 0)
                Button("Cancel") { model.discard(); onClose() }
                    .voiceShortcut(.cancelAction, in: placement)
                    .accessibilityHint("Deletes this recording without sending it")
                Button("Continue") { model.grantConsent() }
                    .voiceShortcut(.defaultAction, in: placement)
                    .accessibilityHint("Sends this recording to be transcribed, and doesn't ask again")
            }
        }
    }

    private func failure(_ error: TranscriptionError) -> some View {
        let retained = model.retainedRecording != nil
        return VStack(alignment: .leading, spacing: DSSpacing.s3) {
            if let title = VoiceErrorCopy.title(for: error) {
                Text(title)
                    .font(.ds.preview)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.ds.textPrimary)
            }
            Text(VoiceErrorCopy.message(for: error))
                .font(.ds.preview)
                .foregroundStyle(Color.ds.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if retained {
                Text(VoiceErrorCopy.retainedNotice)
                    .font(.ds.preview)
                    .foregroundStyle(Color.ds.textSecondary)
            }
            HStack {
                Spacer(minLength: 0)
                if retained {
                    Button(VoiceErrorCopy.deleteRecordingLabel) { model.deleteRecording(); onClose() }
                        .accessibilityHint("Deletes this recording from this Mac")
                    Button(VoiceErrorCopy.retryLabel) { model.retry() }
                        .voiceShortcut(.defaultAction, in: placement)
                        .accessibilityHint("Sends this recording to be transcribed again")
                } else if error == .noSpeech {
                    // No audio to send again, so the second chance is the microphone (§14).
                    Button("Cancel") { model.discard(); onClose() }
                        .voiceShortcut(.cancelAction, in: placement)
                    Button(VoiceErrorCopy.recordAgainLabel) {
                        startTicker()
                        Task { await model.begin() }
                    }
                    .voiceShortcut(.defaultAction, in: placement)
                    .accessibilityHint("Starts a new recording")
                } else {
                    // Sending the same audio again cannot succeed; nothing to offer, nothing to upsell.
                    Button("OK") { model.discard(); onClose() }
                        .voiceShortcut(.defaultAction, in: placement)
                }
            }
        }
    }

    private var unexpectedStop: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            Text(VoiceErrorCopy.unexpectedStopMessage)
                .font(.ds.preview)
                .fontWeight(.semibold)
                .foregroundStyle(Color.ds.textPrimary)
            Text(VoiceErrorCopy.unexpectedStopNotice)
                .font(.ds.preview)
                .foregroundStyle(Color.ds.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer(minLength: 0)
                Button(VoiceErrorCopy.deleteRecordingLabel) { model.deleteRecording(); onClose() }
                    .accessibilityHint("Deletes this recording from this Mac")
                Button(VoiceErrorCopy.transcribeCapturedLabel) { model.transcribeCaptured() }
                    .voiceShortcut(.defaultAction, in: placement)
                    .accessibilityHint("Transcribes what was recorded before it stopped")
            }
        }
    }

    private var permissionDenied: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            Text("Microphone access is off.")
                .font(.ds.preview)
                .fontWeight(.semibold)
                .foregroundStyle(Color.ds.textPrimary)
            Text("Turn on As Told in System Settings › Privacy & Security › Microphone.")
                .font(.ds.preview)
                .foregroundStyle(Color.ds.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer(minLength: 0)
                Button("Close") { model.discard(); onClose() }
                    .voiceShortcut(.cancelAction, in: placement)
                Button("Open System Settings") { MacVoicePanel.openMicrophoneSettings() }
                    .voiceShortcut(.defaultAction, in: placement)
            }
        }
    }

    // MARK: Keys (in-note)

    /// What each key does in the in-note panel — exactly what that phase's buttons do, so the keyboard
    /// never reaches anything the panel is not showing. Returns whether the key was used.
    private func handleKey(_ action: MacVoiceKeys.Action) -> Bool {
        switch (action, model.phase) {
        case (.togglePause, .recording): model.pause()
        case (.togglePause, .paused): model.resume()
        case (.done, .recording), (.done, .paused): stopTicker(); model.done()
        case (.cancel, .recording), (.cancel, .paused): stopTicker(); model.cancel(); onClose()
        case (.done, .needsConsent): model.grantConsent()
        case (.cancel, .needsConsent): model.discard(); onClose()
        case (.done, .failed) where model.retainedRecording != nil: model.retry()
        case (.done, .stoppedUnexpectedly): model.transcribeCaptured()
        case (.cancel, .permissionDenied): model.discard(); onClose()
        default: return false
        }
        return true
    }

    // MARK: Helpers

    static func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    private var timeString: String {
        let seconds = Int(model.elapsedRecording.components.seconds)
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private func startTicker() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
            Task { @MainActor in
                guard model.phase == .recording else { return }
                model.refreshLevel()
                levels.removeFirst()
                levels.append(max(0.05, model.level))
            }
        }
    }

    private func stopTicker() { ticker?.invalidate() }
}

/// VoiceOver announcements through AppKit — the Mac's equivalent of `UIAccessibility.post`.
enum MacAccessibility {
    @MainActor
    static func announce(_ text: String) {
        guard let element = NSApp.mainWindow ?? NSApp.keyWindow else { return }
        NSAccessibility.post(element: element,
                             notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}

private extension View {
    /// A standard SwiftUI shortcut in the modal Quick Voice sheet; nothing in the in-note panel, whose
    /// keys go through `MacVoiceKeyMonitor` so they never fire while someone is typing elsewhere.
    @ViewBuilder
    func voiceShortcut(_ shortcut: KeyboardShortcut, in placement: MacVoicePanel.Placement) -> some View {
        if placement == .quickVoice { keyboardShortcut(shortcut) } else { self }
    }
}
