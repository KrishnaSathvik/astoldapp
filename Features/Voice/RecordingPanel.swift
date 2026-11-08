import SwiftUI

/// In-note voice on iPhone: the shared capsule, in the toolbar's place, so it takes its own room
/// and never covers the line being written.
///
/// Drives the injected `VoiceCaptureModel`. Layout lives in `VoiceCapsule`.
struct RecordingPanel: View {
    @Bindable var model: VoiceCaptureModel
    var onClose: () -> Void

    @State private var wasActive = false

    var body: some View {
        HStack {
            Spacer(minLength: 0)
            VoiceCapsule(
                model: model,
                isQuickVoice: false,
                platformName: "iPhone",
                settingsTitle: "Open Settings",
                onOpenSettings: openSettings,
                onClose: onClose,
                accessibilityIdentifier: "recording-panel"
            )
            Spacer(minLength: 0)
        }
        .padding(.vertical, DSSpacing.s3)
        .sensoryFeedback(trigger: model.phase) { Self.haptic(from: $0, to: $1) }
        .onChange(of: model.phase) { old, new in
            if let said = VoiceCaptureModel.Phase.announcement(from: old, to: new) {
                UIAccessibility.post(notification: .announcement, argument: said)
            }
            switch new {
            case .requestingPermission, .recording, .paused, .finishing, .stoppedUnexpectedly,
                 .needsConsent, .transcribing, .failed, .permissionDenied:
                wasActive = true
            case .idle:
                if wasActive { onClose() }
            }
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    /// One haptic per meaningful capture transition; silence for everything else.
    private static func haptic(from old: VoiceCaptureModel.Phase,
                               to new: VoiceCaptureModel.Phase) -> SensoryFeedback? {
        switch (old, new) {
        case (.recording, .paused), (.paused, .recording): return .selection
        case (_, .recording): return .start
        case (.finishing, .transcribing), (.finishing, .needsConsent): return .stop
        case (.transcribing, .idle): return .success
        case (_, .failed), (_, .permissionDenied): return .error
        default: return nil
        }
    }

    // Failure copy is shared. These forward so existing tests keep one call site.
    static func title(for error: TranscriptionError) -> String? {
        VoiceErrorCopy.title(for: error)
    }

    static func allowanceMessage(resetsAt: Date?) -> String {
        VoiceErrorCopy.allowanceMessage(resetsAt: resetsAt)
    }

    static func lengthLimitMessage(maxSeconds: Int) -> String {
        VoiceErrorCopy.lengthLimitMessage(maxSeconds: maxSeconds)
    }
}
