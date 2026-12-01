import SwiftUI
import SwiftData

/// Destination picker under the shared `DSSheetHeader`.
///
/// B4: a native sheet (owner-approved for short folder tasks) at the medium detent, pulled to large for
/// a long folder list, and large from the start at accessibility text sizes. Destination glyphs are
/// neutral — a folder icon in a list is not a control, so it takes no accent — and the current folder
/// is a graphite checkmark plus the `.isSelected` trait. A failed move keeps the sheet open with Retry,
/// exactly as before (`FolderMutations`).
struct MoveToProjectSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil },
           sort: \Project.name, order: .forward)
    private var projects: [Project]

    @State private var folderMutations = FolderMutations()

    let note: Note

    private var folders: [Project] { projects.filter(\.isUserVisible) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DSSheetHeader(title: "Move to Folder", onCancel: { dismiss() })
                .padding(.top, DSSpacing.s2)
                .padding(.bottom, DSSpacing.s4)

            if folderMutations.hasFailure {
                SaveFailureBanner(message: folderMutations.failureMessage) { folderMutations.retry() }
                    .padding(.horizontal, DSSpacing.screenH)
                    .padding(.bottom, DSSpacing.s2)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        folderMutations.move(note, to: nil, in: context) { dismiss() }
                    } label: {
                        destinationRow(
                            title: "Standalone Notes",
                            symbol: "tray",
                            selected: note.projectID == nil
                        )
                    }
                    .buttonStyle(DSRowPressStyle())
                    .accessibilityAddTraits(note.projectID == nil ? .isSelected : [])

                    DSSectionHeader("Folders")
                        .padding(.horizontal, DSSpacing.s6)

                    if folders.isEmpty {
                        Text("No folders yet")
                            .font(.ds.noteBody)
                            .foregroundStyle(Color.ds.textSecondary)
                            .padding(.horizontal, DSSpacing.s6)
                            .padding(.vertical, DSSpacing.s3)
                    } else {
                        ForEach(folders, id: \.id) { project in
                            Button {
                                folderMutations.move(note, to: project, in: context) { dismiss() }
                            } label: {
                                destinationRow(
                                    title: project.displayName,
                                    symbol: "folder",
                                    selected: note.projectID == project.id
                                )
                            }
                            .buttonStyle(DSRowPressStyle())
                            .accessibilityAddTraits(note.projectID == project.id ? .isSelected : [])
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.ds.groupedCanvas.ignoresSafeArea())
        #if os(iOS)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.ds.groupedCanvas)
        #endif
    }

    /// One destination. Neutral glyph, `noteTitle` name, graphite checkmark on the current one; at
    /// least 48 pt tall (see `rowHeight`); a long name wraps to two lines rather than truncating at large text.
    private func destinationRow(title: String, symbol: String, selected: Bool) -> some View {
        HStack(spacing: DSSpacing.s3) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Color.ds.textSecondary)
                .frame(width: 28)
                .accessibilityHidden(true)
            Text(title)
                .font(.ds.noteTitle)
                .foregroundStyle(Color.ds.textPrimary)
                .lineLimit(2)
            Spacer(minLength: DSSpacing.s3)
            if selected {
                // The state is the `.isSelected` trait on the row; the glyph is its picture.
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.ds.accent)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, DSSpacing.s6)
        .padding(.vertical, DSSpacing.s3)
        // 48, not 44: at the medium detent iOS 26 draws the whole sheet at 96 % (386 of 402 pt on a
        // 17 Pro), and a 44-pt row measured 42.9 there. 48 keeps every row at least 46 pt on screen.
        .frame(minHeight: Self.rowHeight)
        .contentShape(Rectangle())
    }

    static let rowHeight: CGFloat = 48
}
