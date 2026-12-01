import SwiftUI

/// Error-only retry; ordinary writing still saves automatically. Never includes note/error content.
/// Drawn by the shared `DSFeedbackBanner` (UndoBanner.swift).
struct SaveFailureBanner: View {
    var message = "Changes couldn’t be saved. Keep As Told open and try again."
    var retry: () -> Void

    var body: some View {
        DSFeedbackBanner(kind: .failure, message: message, actionTitle: "Retry",
                         actionIdentifier: "retry-note-save", action: retry)
            .padding(.vertical, DSSpacing.s1)
    }
}
