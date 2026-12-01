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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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
                    secondaryRole: .destructive,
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

            // The monospaced `timer` convention, following Dynamic Type up to what the 56-pt capsule
            // holds (B4; it was a fixed 15 pt). Dimmed while paused, so a stopped clock looks stopped.
            Text(timeString)
                .dsScaledFont(size: 15, relativeTo: .body, maxSize: Metrics.timerCap,
                              weight: .medium, design: .monospaced)
                .foregroundStyle(.white.opacity(paused ? Metrics.pausedInk : 1))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityHidden(true)

            // Paused says so in words where the waveform was (B4). A flat waveform and a dimmer dot
            // were the only difference before — two faint signals, neither of them a word.
            if paused {
                Text("Paused")
                    .dsScaledFont(size: 15, relativeTo: .body, maxSize: Metrics.timerCap, weight: .medium)
                    .foregroundStyle(.white.opacity(Metrics.pausedInk))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
            } else {
                WaveformView(levels: levels, tint: .white)
                    .frame(height: 22)
                    .accessibilityHidden(true)
            }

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
                .dsScaledFont(size: 15, relativeTo: .body, maxSize: Metrics.timerCap, weight: .medium)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(width: Metrics.width, height: Metrics.height)
        .modifier(CapsuleChrome(colorScheme: colorScheme))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Transcribing")
    }

    // MARK: Expanded

    private var consent: some View {
        VStack(alignment: .leading, spacing: 12) {
            panelTitle("Voice transcription")
            panelMessage("To turn your recording into text, As Told sends it to OpenAI. Nothing else from your notes is sent.")
            actions {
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
        .frame(width: expandedWidth, alignment: .leading)
        .modifier(CapsuleChrome(colorScheme: colorScheme))
        .accessibilityElement(children: .contain)
    }

    private func failure(_ error: TranscriptionError) -> some View {
        let retained = model.retainedRecording != nil
        return VStack(alignment: .leading, spacing: 12) {
            if let title = VoiceErrorCopy.title(for: error) {
                panelTitle(title)
            }
            panelMessage(VoiceErrorCopy.message(for: error), primaryInk: true)
            if retained {
                panelMessage(VoiceErrorCopy.retainedNotice)
            }
            actions {
                if retained {
                    capsuleButton(VoiceErrorCopy.deleteRecordingLabel, prominent: false, role: .destructive) {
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
        .frame(width: expandedWidth, alignment: .leading)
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
        secondaryRole: ButtonRole? = nil,
        secondaryHint: String,
        secondaryAction: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            panelTitle(title)
            panelMessage(message)
            actions {
                capsuleButton(secondary, prominent: false, role: secondaryRole, action: secondaryAction)
                    .accessibilityHint(secondaryHint)
                capsuleButton(primary, prominent: true, action: primaryAction)
                    .accessibilityHint(primaryHint)
            }
        }
        .padding(16)
        .frame(width: expandedWidth, alignment: .leading)
        .modifier(CapsuleChrome(colorScheme: colorScheme))
        .accessibilityElement(children: .contain)
    }

    // MARK: Panel pieces (B4)
    //
    // One definition each for the expanded panels' title, message and action row. Type follows Dynamic
    // Type through `dsScaledFont` — the same design sizes as before (15 / 13 / 14) at the default size
    // and on Mac, where there is no Dynamic Type — capped where a 300-pt panel still reads. They were
    // fixed `.system(size:)` faces, which RULES.md §4 no longer allows, and never grew.

    private func panelTitle(_ text: String) -> some View {
        Text(text)
            .dsScaledFont(size: 15, relativeTo: .headline, maxSize: Metrics.panelTitleCap, weight: .semibold)
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func panelMessage(_ text: String, primaryInk: Bool = false) -> some View {
        Text(text)
            .dsScaledFont(size: 13, relativeTo: .subheadline, maxSize: Metrics.panelTextCap)
            .foregroundStyle(.white.opacity(primaryInk ? 1 : 0.82))
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Trailing side by side while both fit; stacked, primary last, when large text would squeeze them.
    private func actions<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let buttons = content()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                buttons
            }
            VStack(alignment: .trailing, spacing: 0) {
                buttons
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var expandedWidth: CGFloat {
        #if os(iOS)
        // Wider at accessibility sizes so a line holds more than a word or two; still inside an
        // iPhone SE's 375 pt with the page's own margins.
        dynamicTypeSize.isAccessibilitySize ? Metrics.expandedWidthLarge : Metrics.expandedWidth
        #else
        Metrics.expandedWidth
        #endif
    }

    /// `role` is semantic only: a destructive capsule action keeps white ink, because the capsule is
    /// always near-black and the `destructive` token is under 3:1 on it in Light.
    private func capsuleButton(_ title: String, prominent: Bool, role: ButtonRole? = nil,
                               action: @escaping () -> Void) -> some View {
        Button(role: role, action: action) {
            Text(title)
                .dsScaledFont(size: 14, relativeTo: .subheadline, maxSize: Metrics.panelTextCap,
                              weight: prominent ? .semibold : .regular)
                .foregroundStyle(prominent ? Color(white: 0.12) : .white)
                .multilineTextAlignment(.center)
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
        static let expandedWidthLarge: CGFloat = 340
        /// Type caps (B4): the timer stays on one line in the 56-pt capsule; panel text keeps a few
        /// words to a line in the panel's width.
        static let timerCap: CGFloat = 20
        static let panelTitleCap: CGFloat = 28
        static let panelTextCap: CGFloat = 26
        /// Paused timer and label: still 9:1 on the capsule, visibly quieter than a running clock.
        static let pausedInk: Double = 0.72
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
