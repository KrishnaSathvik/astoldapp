import SwiftUI

/// The one recording surface for Quick Voice and in-note voice, on iPhone and Mac.
///
/// A small floating capsule. It does not replace the library or the note. It draws `VoiceCaptureModel`
/// and decides nothing about audio: Cancel, Pause, Resume, Done, Retry, and Delete Recording call the
/// model, and the model is what keeps the words.
///
/// Live words are not drawn here. The transcript is still the final result of the existing recording,
/// because a partial on-device or streamed preview is not yet accurate enough for Telugu, Hindi, and
/// mixed speech (`docs/10-voice-v2.md`, live preview).
struct VoiceCapsule: View {
    @Bindable var model: VoiceCaptureModel
    /// Quick Voice creates a note. In-note voice inserts into the note already open.
    var isQuickVoice: Bool
    /// Named in delete hints: "iPhone" or "Mac".
    var platformName: String
    var settingsTitle: String
    var onOpenSettings: () -> Void
    var onClose: () -> Void
    var accessibilityIdentifier: String

    @Environment(\.colorScheme) private var colorScheme
    @State private var levels: [Float] = Array(repeating: 0.08, count: 16)
    @State private var ticker: Timer?

    var body: some View {
        Group {
            switch model.phase {
            case .recording:
                compact(paused: false)
            case .paused:
                compact(paused: true)
            case .finishing, .transcribing:
                transcribing
            case .stoppedUnexpectedly:
                expanded(
                    title: VoiceErrorCopy.unexpectedStopMessage,
                    message: VoiceErrorCopy.unexpectedStopNotice,
                    primary: VoiceErrorCopy.transcribeCapturedLabel,
                    primaryHint: "Transcribes what was recorded before it stopped",
                    primaryAction: { model.transcribeCaptured() },
                    secondary: VoiceErrorCopy.deleteRecordingLabel,
                    secondaryHint: "Deletes this recording from this \(platformName)",
                    secondaryAction: { model.deleteRecording(); onClose() }
                )
            case .needsConsent:
                consent
            case .failed(let error):
                failure(error)
            case .permissionDenied:
                permissionDenied
            case .idle, .requestingPermission:
                // The system's microphone prompt is the thing on screen. A fixed height keeps the
                // capsule from collapsing out from under it.
                Color.clear.frame(width: Metrics.width, height: Metrics.height)
            }
        }
        .accessibilityIdentifier(accessibilityIdentifier)
        .onAppear(perform: startTicker)
        .onDisappear { ticker?.invalidate() }
    }

    // MARK: Compact

    private func compact(paused: Bool) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(Color.white.opacity(paused ? 0.35 : 0.95))
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)

            Text(timeString)
                .font(.system(size: 15, weight: .medium, design: .monospaced))
                .foregroundStyle(.white)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityHidden(true)

            WaveformView(levels: paused ? levels.map { _ in Float(0.08) } : levels, tint: .white)
                .frame(height: 22)
                .accessibilityHidden(true)

            Button {
                if paused { model.resume() } else { model.pause() }
            } label: {
                Image(systemName: paused ? "play.fill" : "pause.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Color.white.opacity(0.16), in: Circle())
                    // Grown by the same uneven amounts it gives back below, so the glyph stays put.
                    .padding(.leading, -Metrics.pauseLeadingInset)
                    .padding(.trailing, -Metrics.pauseTrailingInset)
                    .frame(height: Metrics.controlTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, Metrics.pauseLeadingInset)
            .padding(.trailing, Metrics.pauseTrailingInset)
            .accessibilityLabel(paused ? "Resume" : "Pause")
            .accessibilityHint(paused
                ? "Continues this recording where it stopped"
                : "Holds the recording without ending it")

            Button {
                ticker?.invalidate()
                model.done()
            } label: {
                Image(systemName: "stop.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color(white: 0.12))
                    .frame(width: 32, height: 32)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .frame(width: Metrics.controlTarget, height: Metrics.controlTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, Metrics.doneInset)
            .accessibilityLabel("Done")
            .accessibilityHint(isQuickVoice
                ? "Stops recording and turns it into a note"
                : "Stops recording and adds the words to this note")

            Button(role: .destructive) {
                ticker?.invalidate()
                model.cancel()
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Discard Recording")
            .help("Discard Recording")
            .accessibilityHint(isQuickVoice
                ? "Discards this recording without creating a note"
                : "Discards this recording and leaves the note unchanged")
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .frame(width: Metrics.width, height: Metrics.height)
        .modifier(CapsuleChrome(colorScheme: colorScheme))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(paused ? "Paused" : "Listening")
    }

    private var transcribing: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
                .tint(.white)
            Text(model.phase == .finishing ? "Finishing…" : "Transcribing…")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
        }
        .frame(width: Metrics.width, height: Metrics.height)
        .modifier(CapsuleChrome(colorScheme: colorScheme))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Transcribing")
    }

    // MARK: Expanded

    private var consent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Voice transcription")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
            Text("To turn your recording into text, As Told sends it to OpenAI. Nothing else from your notes is sent.")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer(minLength: 0)
                capsuleButton("Cancel", prominent: false) {
                    model.discard()
                    onClose()
                }
                .accessibilityHint("Deletes this recording without sending it")
                capsuleButton("Continue", prominent: true) { model.grantConsent() }
                    .accessibilityHint("Sends this recording to be transcribed, and doesn't ask again")
            }
        }
        .padding(16)
        .frame(width: Metrics.expandedWidth, alignment: .leading)
        .modifier(CapsuleChrome(colorScheme: colorScheme))
        .accessibilityElement(children: .contain)
    }

    private func failure(_ error: TranscriptionError) -> some View {
        let retained = model.retainedRecording != nil
        return VStack(alignment: .leading, spacing: 12) {
            if let title = VoiceErrorCopy.title(for: error) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(VoiceErrorCopy.message(for: error))
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            if retained {
                Text(VoiceErrorCopy.retainedNotice)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer(minLength: 0)
                if retained {
                    capsuleButton(VoiceErrorCopy.deleteRecordingLabel, prominent: false) {
                        model.deleteRecording()
                        onClose()
                    }
                    .accessibilityHint("Deletes this recording from this \(platformName)")
                    capsuleButton(VoiceErrorCopy.retryLabel, prominent: true) { model.retry() }
                        .accessibilityHint("Sends this recording to be transcribed again")
                } else if error == .noSpeech {
                    capsuleButton("Cancel", prominent: false) {
                        model.discard()
                        onClose()
                    }
                    capsuleButton(VoiceErrorCopy.recordAgainLabel, prominent: true) {
                        Task { await model.begin() }
                    }
                    .accessibilityHint("Starts a new recording")
                } else {
                    capsuleButton("OK", prominent: true) {
                        model.discard()
                        onClose()
                    }
                }
            }
        }
        .padding(16)
        .frame(width: Metrics.expandedWidth, alignment: .leading)
        .modifier(CapsuleChrome(colorScheme: colorScheme))
        .accessibilityElement(children: .contain)
    }

    private var permissionDenied: some View {
        expanded(
            title: "Microphone access is off.",
            message: platformName == "Mac"
                ? "Turn on As Told in System Settings › Privacy & Security › Microphone."
                : "Turn on the microphone for As Told in Settings.",
            primary: settingsTitle,
            primaryHint: "Opens settings so the microphone can be turned on",
            primaryAction: onOpenSettings,
            secondary: "Close",
            secondaryHint: "Closes this recording",
            secondaryAction: { model.discard(); onClose() }
        )
    }

    private func expanded(
        title: String,
        message: String,
        primary: String,
        primaryHint: String,
        primaryAction: @escaping () -> Void,
        secondary: String,
        secondaryHint: String,
        secondaryAction: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer(minLength: 0)
                capsuleButton(secondary, prominent: false, action: secondaryAction)
                    .accessibilityHint(secondaryHint)
                capsuleButton(primary, prominent: true, action: primaryAction)
                    .accessibilityHint(primaryHint)
            }
        }
        .padding(16)
        .frame(width: Metrics.expandedWidth, alignment: .leading)
        .modifier(CapsuleChrome(colorScheme: colorScheme))
        .accessibilityElement(children: .contain)
    }

    private func capsuleButton(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: prominent ? .semibold : .regular))
                .foregroundStyle(prominent ? Color(white: 0.12) : .white)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background {
                    if prominent {
                        Capsule().fill(Color.white)
                    }
                }
                // Width too: a short title such as "OK" draws narrower than one target.
                .frame(minWidth: Metrics.actionTarget, minHeight: Metrics.actionTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, Metrics.actionInset)
    }

    // MARK: Time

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
                levels.append(max(0.08, model.level))
            }
        }
    }

    private enum Metrics {
        static let width: CGFloat = 320
        static let height: CGFloat = 56
        static let expandedWidth: CGFloat = 300
        // Invisible touch area only: the drawn controls keep their size and place. Each 44-point
        // target gives back 12 points, so it still takes the 32 it always did in the row. The extra
        // reaches only into the 10-point gaps: Pause's 4 and Done's 6 fill the gap between them
        // exactly, Pause's other 8 goes over the waveform, which takes no touches, and Done's other
        // 6 stops short of Discard's own 44-point target.
        #if os(iOS)
        static let controlTarget: CGFloat = 44
        static let pauseLeadingInset: CGFloat = -8
        static let pauseTrailingInset: CGFloat = -4
        static let doneInset: CGFloat = -6
        static let actionTarget: CGFloat = 44
        static let actionInset: CGFloat = -4
        #else
        static let controlTarget: CGFloat = 32
        static let pauseLeadingInset: CGFloat = 0
        static let pauseTrailingInset: CGFloat = 0
        static let doneInset: CGFloat = 0
        static let actionTarget: CGFloat = 36
        static let actionInset: CGFloat = 0
        #endif
    }
}

/// Graphite in Dark, the same near-black capsule in Light, so the recording object is one thing
/// on both appearances. White on that ground is the contrast.
private struct CapsuleChrome: ViewModifier {
    var colorScheme: ColorScheme

    func body(content: Content) -> some View {
        content
            .background(fill, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.08), lineWidth: 1)
            )
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.45 : 0.16), radius: 14, y: 8)
    }

    private var fill: Color {
        colorScheme == .dark ? Color(white: 0.17) : Color(white: 0.10)
    }
}
