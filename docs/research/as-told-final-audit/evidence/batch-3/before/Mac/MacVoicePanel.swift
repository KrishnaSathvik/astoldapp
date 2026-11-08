import SwiftUI
import AppKit

/// The Mac's recording surface — the same floating capsule as iPhone, for Quick Voice and in-note voice.
///
/// A presentation, never a second voice stack (`docs/10-voice-v2.md` §1). Keyboard: Return finishes,
/// Escape cancels, Space pauses, and only when no text field has focus (`MacVoiceKeys`).
struct MacVoicePanel: View {
    enum Placement {
        case quickVoice
        case inNote
    }

    @Bindable var model: VoiceCaptureModel
    var placement: Placement
    var onClose: () -> Void

    @State private var wasActive = false
    @State private var keys = MacVoiceKeyMonitor()

    var body: some View {
        VoiceCapsule(
            model: model,
            isQuickVoice: placement == .quickVoice,
            platformName: "Mac",
            settingsTitle: "Open System Settings",
            onOpenSettings: { MacVoicePanel.openMicrophoneSettings() },
            onClose: onClose,
            accessibilityIdentifier: placement == .quickVoice ? "mac-quick-voice" : "mac-note-voice"
        )
        .onAppear { keys.start(handleKey) }
        .onDisappear { keys.stop() }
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
    }

    /// What each key does — exactly what that phase's buttons do. Returns whether the key was used.
    private func handleKey(_ action: MacVoiceKeys.Action) -> Bool {
        switch (action, model.phase) {
        case (.togglePause, .recording): model.pause()
        case (.togglePause, .paused): model.resume()
        case (.done, .recording), (.done, .paused): model.done()
        case (.cancel, .recording), (.cancel, .paused): model.cancel(); onClose()
        case (.done, .needsConsent): model.grantConsent()
        case (.cancel, .needsConsent): model.discard(); onClose()
        case (.done, .failed) where model.retainedRecording != nil: model.retry()
        case (.done, .stoppedUnexpectedly): model.transcribeCaptured()
        case (.cancel, .permissionDenied): model.discard(); onClose()
        default: return false
        }
        return true
    }

    static func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }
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
