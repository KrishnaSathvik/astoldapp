import SwiftUI

/// Home's Quick Voice capture: tap the mic, speak, get an ordinary note.
///
/// The library stays on screen. This view is the floating capsule and nothing else — the same
/// `VoiceCaptureModel` the editor drives, through the same recorder, relay, disclosure, and failure
/// copy. It never touches SwiftData (`QuickVoiceNote`).
struct QuickVoiceCaptureView: View {
    /// Called with a successful, non-empty transcript. The caller owns note creation.
    var onCaptured: (String, TranscriptDelivery) -> Void
    var onClose: () -> Void

    /// Injectable so tests and previews can drive the flow without a microphone or a network.
    var makeModel: (@escaping (String) -> Void) -> VoiceCaptureModel = { onTranscript in
        #if DEBUG
        if let standIn = DebugVoice.captureModel(onTranscript: onTranscript) { return standIn }
        #endif
        return VoiceCaptureModel(recorder: AVAudioRecorderService(),
                                 service: TranscriptionConfig.makeService(),
                                 onTranscript: onTranscript)
    }

    @Environment(\.scenePhase) private var scenePhase

    @State private var model: VoiceCaptureModel?
    /// Whether this capture ever got going, so the `idle` it starts in is not read as the `idle` it
    /// ends in.
    @State private var wasActive = false

    var body: some View {
        // Keep a mounted container before the model exists. An empty Group has no child
        // to run the startup task, leaving Home's microphone tap with no visible response.
        ZStack {
            if let model {
                VoiceCapsule(
                    model: model,
                    isQuickVoice: true,
                    platformName: "iPhone",
                    settingsTitle: "Open Settings",
                    onOpenSettings: openSettings,
                    onClose: onClose,
                    accessibilityIdentifier: "quick-voice"
                )
                .sensoryFeedback(trigger: model.phase) { Self.haptic(from: $0, to: $1) }
                .onChange(of: model.phase) { old, new in
                    if let said = VoiceCaptureModel.Phase.announcement(from: old, to: new) {
                        UIAccessibility.post(notification: .announcement, argument: said)
                    }
                    switch new {
                    case .idle:
                        if wasActive { onClose() }
                    default:
                        wasActive = true
                    }
                }
            }
        }
        .task { await start() }
        .onDisappear { model?.finishOnLeave() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { model?.finishOnBackground() }
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    /// Permission, then recording, immediately — no editor, no note, no keyboard on the way in.
    private func start() async {
        guard model == nil else { return }
        let delivery = TranscriptDelivery()
        let capture = makeModel { text in
            onCaptured(text, delivery)
            onClose()
        }
        model = capture
        await capture.begin()
        #if DEBUG
        if DebugLaunch.voiceAutoPause {
            try? await Task.sleep(for: .seconds(DebugLaunch.voicePauseAfter))
            capture.pause()
        }
        #endif
    }

    private static func haptic(from old: VoiceCaptureModel.Phase?,
                               to new: VoiceCaptureModel.Phase?) -> SensoryFeedback? {
        switch (old, new) {
        case (.recording, .paused), (.paused, .recording): return .selection
        case (_, .recording): return .start
        case (.recording, .transcribing), (.recording, .needsConsent),
             (.paused, .transcribing), (.paused, .needsConsent),
             (.finishing, .transcribing), (.finishing, .needsConsent): return .stop
        case (.transcribing, .idle): return .success
        case (_, .failed), (_, .permissionDenied): return .error
        default: return nil
        }
    }
}
