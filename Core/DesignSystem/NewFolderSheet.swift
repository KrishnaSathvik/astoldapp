import SwiftUI

/// Names a new folder, under the shared `DSSheetHeader` (slate confirm).
///
/// B4: a native sheet on iPhone (owner-approved for short folder tasks), not a full-screen cover. It
/// opens at the medium detent and can be pulled to large; at accessibility text sizes it opens large,
/// so the field never sits behind the keyboard. Once a name is typed, a swipe can't throw it away —
/// Cancel is the deliberate way out. Validation, focus and `onCreate` are unchanged.
struct NewFolderSheet: View {
    var onCreate: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var name = ""
    @FocusState private var focused: Bool

    private var trimmed: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DSSheetHeader(
                title: "New Folder",
                onCancel: { dismiss() },
                confirm: .init(accessibilityLabel: "Create folder", identifier: "new-folder-create",
                               isEnabled: !trimmed.isEmpty, action: create)
            )
            .padding(.top, DSSpacing.s2)
            .padding(.bottom, DSSpacing.s6)

            DSSectionHeader("Name", spacing: .none)
                .padding(.horizontal, DSSpacing.s6)
                .padding(.bottom, DSSpacing.s3)

            HStack(spacing: DSSpacing.s3) {
                // Neutral (B4): a folder glyph in a field is decoration, not a control, so it takes no
                // accent (RULES.md §4). It was Calendar sage.
                Image(systemName: "folder")
                    .font(.title3)
                    .foregroundStyle(Color.ds.textSecondary)
                    .accessibilityHidden(true)
                TextField("Name", text: $name)
                    .font(.ds.editorBody)
                    .foregroundStyle(Color.ds.textPrimary)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(create)
                    .accessibilityIdentifier("new-folder-name")
            }
            .padding(.horizontal, DSSpacing.s4)
            .padding(.vertical, DSSpacing.s4)
            .background(Color.ds.surface, in: RoundedRectangle(cornerRadius: DSRadius.medium, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: DSRadius.medium, style: .continuous)
                    .strokeBorder(Color.ds.border, lineWidth: DSInteraction.borderWidth)
            )
            .padding(.horizontal, DSSpacing.s5)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.ds.groupedCanvas.ignoresSafeArea())
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 220)
        #else
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.ds.groupedCanvas)
        .interactiveDismissDisabled(!trimmed.isEmpty)
        #endif
        .onAppear { focused = true }
    }

    private func create() {
        guard !trimmed.isEmpty else { return }
        onCreate(trimmed)
        dismiss()
    }
}
