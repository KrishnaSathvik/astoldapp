import SwiftUI

/// Error-only retry; ordinary writing still saves automatically. Never includes note/error content.
struct SaveFailureBanner: View {
    var message = "Changes couldn’t be saved. Keep As Told open and try again."
    var retry: () -> Void

    var body: some View {
        HStack(spacing: DSSpacing.s3) {
            Text(message)
                .font(.callout)
            Button("Retry", action: retry)
                .accessibilityIdentifier("retry-note-save")
        }
        .padding(DSSpacing.s3)
        .frame(maxWidth: .infinity)
        .background(Color.ds.groupedCanvas)
        .accessibilityElement(children: .contain)
    }
}
