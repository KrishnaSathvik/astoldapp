import SwiftUI
import SwiftData

/// Full-screen destination picker. Same white (or black) ground as the library, with the sage
/// folder mark used on the library's Folders label.
struct MoveToProjectSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil },
           sort: \Project.name, order: .forward)
    private var projects: [Project]

    @State private var folderMutations = FolderMutations()

    let note: Note

    private var folders: [Project] { projects.filter(\.isUserVisible) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Text("Move to Folder")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.ds.textPrimary)
                HStack {
                    Button("Cancel") { dismiss() }
                        .font(.body)
                        .foregroundStyle(Color.ds.textPrimary)
                    Spacer()
                }
            }
            .padding(.horizontal, DSSpacing.s6)
            .padding(.top, DSSpacing.s3)
            .padding(.bottom, DSSpacing.s5)

            if folderMutations.hasFailure {
                SaveFailureBanner(message: folderMutations.failureMessage) { folderMutations.retry() }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        folderMutations.move(note, to: nil, in: context) { dismiss() }
                    } label: {
                        destinationRow(
                            title: "Standalone Notes",
                            symbol: "tray",
                            tint: Color.ds.iconCompose,
                            selected: note.projectID == nil
                        )
                    }
                    .buttonStyle(.plain)

                    LibrarySectionHeader(title: "Folders", tint: Color.ds.iconCalendar)
                        .padding(.horizontal, DSSpacing.s6)

                    if folders.isEmpty {
                        Text("No folders yet")
                            .font(.ds.noteBody)
                            .foregroundStyle(Color.ds.textPrimary)
                            .padding(.horizontal, DSSpacing.s6)
                            .padding(.vertical, DSSpacing.s3)
                    } else {
                        ForEach(folders, id: \.id) { project in
                            Button {
                                folderMutations.move(note, to: project, in: context) { dismiss() }
                            } label: {
                                destinationRow(
                                    title: project.displayName,
                                    symbol: "folder.fill",
                                    tint: Color.ds.iconCalendar,
                                    selected: note.projectID == project.id
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.ds.groupedCanvas.ignoresSafeArea())
    }

    private func destinationRow(title: String, symbol: String, tint: Color, selected: Bool) -> some View {
        HStack(spacing: DSSpacing.s3) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(tint)
                .frame(width: 28)
                .accessibilityHidden(true)
            Text(title)
                .font(.ds.noteTitle)
                .foregroundStyle(Color.ds.textPrimary)
                .lineLimit(1)
            Spacer(minLength: DSSpacing.s3)
            if selected {
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.ds.iconCompose)
                    .accessibilityLabel("Current folder")
            }
        }
        .padding(.horizontal, DSSpacing.s6)
        .padding(.vertical, DSSpacing.s3)
        .contentShape(Rectangle())
    }
}
