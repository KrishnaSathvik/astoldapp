import SwiftUI

/// The header of a short-form cover or sheet (B2.4): Cancel leading, the title centred, and an
/// optional confirm glyph trailing. New Folder, Move to Folder, and the iCloud choice sheet share it.
///
/// - Title: `noteTitle` (iOS 17 / Mac 13 semibold), `textPrimary`, a VoiceOver heading.
/// - Cancel: `DSTextButtonStyle(weight: .header)`, never destructive-coloured; dismissing only.
/// - Confirm: a checkmark in `DSIconButtonStyle` tinted Compose slate (the function accent for
///   making something); disabled draws `controlDisabled`. Its VoiceOver label names the action.
/// - Targets: both actions are designed at 48 × 48 on iPhone (`DSLayout.sheetHeaderTarget`, B5), so
///   they still measure at least 44 inside a medium-detent sheet, which iOS draws at about 96 %.
///
/// Presentation (full-screen cover vs native sheet) stays with the caller: New Folder and Move are
/// native sheets since B4; the iCloud choice is still a full-screen cover.
struct DSSheetHeader: View {
    struct Confirm {
        let accessibilityLabel: String
        let identifier: String
        var isEnabled = true
        let action: () -> Void
    }

    let title: String
    var onCancel: () -> Void
    var confirm: Confirm? = nil

    var body: some View {
        ZStack {
            Text(title)
                .font(.ds.noteTitle)
                .foregroundStyle(Color.ds.textPrimary)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                // Clear of both actions, so a long title never runs under Cancel.
                .padding(.horizontal, 88)
            HStack {
                Button(action: onCancel) {
                    Text("Cancel")
                        #if os(iOS)
                        .frame(minWidth: DSLayout.sheetHeaderTarget, minHeight: DSLayout.sheetHeaderTarget)
                        #endif
                }
                .buttonStyle(DSTextButtonStyle(weight: .header))
                Spacer()
                if let confirm {
                    Button(action: confirm.action) {
                        Image(systemName: "checkmark")
                            .font(.title3.weight(.semibold))
                            #if os(iOS)
                            .frame(minWidth: DSLayout.sheetHeaderTarget, minHeight: DSLayout.sheetHeaderTarget)
                            #endif
                    }
                    .buttonStyle(DSIconButtonStyle(tint: Color.ds.iconCompose))
                    .disabled(!confirm.isEnabled)
                    .accessibilityLabel(confirm.accessibilityLabel)
                    .accessibilityIdentifier(confirm.identifier)
                }
            }
        }
        .padding(.horizontal, DSSpacing.screenH)
        .padding(.top, DSSpacing.s2)
    }
}
