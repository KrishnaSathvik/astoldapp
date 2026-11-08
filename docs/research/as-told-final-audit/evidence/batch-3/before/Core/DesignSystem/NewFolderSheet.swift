import SwiftUI

/// Names a new folder. Full screen, in the same black-and-white ground as the library,
/// with the sage folder mark and the slate confirm used in the header.
struct NewFolderSheet: View {
    var onCreate: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var focused: Bool

    private var trimmed: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: DSSpacing.s6) {
                Button("Cancel", action: { dismiss() })
                    .font(.body)
                    .foregroundStyle(Color.ds.textPrimary)
                    .accessibilityLabel("Cancel")

                Spacer(minLength: DSSpacing.s4)

                Text("New Folder")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.ds.textPrimary)

                Spacer(minLength: DSSpacing.s4)

                Button(action: create) {
                    Image(systemName: "checkmark")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(trimmed.isEmpty ? Color.ds.textTertiary : Color.ds.iconCompose)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .disabled(trimmed.isEmpty)
                .accessibilityLabel("Create folder")
                .accessibilityIdentifier("new-folder-create")
            }
            .padding(.horizontal, DSSpacing.s6)
            .padding(.top, DSSpacing.s3)
            .padding(.bottom, DSSpacing.s8)

            Text("Name")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.ds.iconCalendar)
                .textCase(.uppercase)
                .tracking(1.2)
                .padding(.horizontal, DSSpacing.s6)
                .padding(.bottom, DSSpacing.s3)

            HStack(spacing: DSSpacing.s3) {
                Image(systemName: "folder.fill")
                    .font(.title3)
                    .foregroundStyle(Color.ds.iconCalendar)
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
        #endif
        .onAppear { focused = true }
    }

    private func create() {
        guard !trimmed.isEmpty else { return }
        onCreate(trimmed)
        dismiss()
    }
}
