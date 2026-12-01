import SwiftUI
import SwiftData

/// A folder, opened in the workspace: its name, how many notes it holds, and those notes.
///
/// Clicking a note opens it in this same workspace; Back (or the breadcrumb) returns here with the
/// note you came from still in view. No cards, no statistics — a readable list at reading width.
struct MacFolderView: View {
    let project: Project
    @Bindable var navigation: MacNavigation
    var onNewNote: (UUID?) -> Void
    var onDeleteNotes: ([Note]) -> Void

    @Environment(\.modelContext) private var context
    @Environment(FolderMutations.self) private var folderMutations
    @Environment(\.openWindow) private var openWindow

    @Query(filter: #Predicate<Note> { $0.deletedAt == nil },
           sort: \Note.updatedAt, order: .reverse)
    private var notes: [Note]

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil },
           sort: \Project.name, order: .forward)
    private var projects: [Project]

    private var members: [Note] {
        userVisibleNotes(notes).filter { $0.projectID == project.id }
    }

    private var lastOpened: UUID? { navigation.lastOpenedInFolder[project.id] }

    var body: some View {
        let members = members
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(count: members.count)
                        .padding(.bottom, MacPage.headerSpacing)

                    if members.isEmpty {
                        emptyState
                    } else {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(members, id: \.id) { note in
                                Button { navigation.openNoteInActiveFolder(note.id) } label: {
                                    MacNoteListRow(note: note, isHighlighted: note.id == lastOpened)
                                }
                                .buttonStyle(MacRowPressStyle())
                                .id(note.id)
                                .draggable(MacNoteReference(id: note.id))
                                .contextMenu { menu(for: note) }
                                .accessibilityIdentifier("mac-folder-note-\(note.id.uuidString)")
                            }
                        }
                        .padding(.horizontal, -DSSpacing.s3)
                    }
                }
                .padding(.horizontal, MacPage.horizontalPadding)
                .padding(.top, MacPage.topPadding)
                .padding(.bottom, DSSpacing.s10)
                .frame(maxWidth: MacPage.maxWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .onAppear {
                if let lastOpened { proxy.scrollTo(lastOpened, anchor: .center) }
            }
        }
        .background(Color.ds.canvas)
        .accessibilityIdentifier("mac-folder-view")
    }

    private func header(count: Int) -> some View {
        MacPageHeader(title: project.displayName,
                      subtitle: count == 0 ? "Empty folder" : (count == 1 ? "1 note" : "\(count) notes"),
                      subtitleIdentifier: "mac-folder-count") {
            // Starts the note in this folder — the same as ⌘N while the folder is open. The empty
            // state keeps its own larger button, so this one only shows once there are notes.
            if count > 0 {
                Button { onNewNote(project.id) } label: {
                    Label("New Note", systemImage: "square.and.pencil")
                }
                .buttonStyle(MacQuietButtonStyle())
                .help("New Note in \(project.displayName) (⌘N)")
                .accessibilityIdentifier("mac-folder-new-note")
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: DSSpacing.s3) {
            Image(systemName: "square.and.pencil")
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(MacRowGlyph.ink)
                .accessibilityHidden(true)
                .padding(.bottom, DSSpacing.s1)
            Text("No notes in \(project.displayName) yet")
                .font(.ds.groupTitle)
                .foregroundStyle(Color.ds.textPrimary)
            Text("Notes you start here stay in this folder. You can also drag notes in from the sidebar.")
                .font(.body)
                .foregroundStyle(Color.ds.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 340)
            Button { onNewNote(project.id) } label: {
                Label("New Note", systemImage: "square.and.pencil")
            }
            .buttonStyle(DSPrimaryButtonStyle())
            .accessibilityIdentifier("mac-folder-empty-new-note")
            .padding(.top, DSSpacing.s2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DSSpacing.s10)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.large, style: .continuous)
                .strokeBorder(Color.ds.border, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mac-folder-empty")
    }

    @ViewBuilder
    private func menu(for note: Note) -> some View {
        Button("Open") { navigation.openNoteInActiveFolder(note.id) }
        Button("Open in New Window") { openWindow(value: MacWindowTarget.note(note.id)) }
        Divider()
        Menu("Move to") {
            Button("Notes (No Folder)") { move(note, to: nil) }
            Divider()
            ForEach(projects.filter { $0.isUserVisible && $0.id != project.id }, id: \.id) { other in
                Button(other.displayName) { move(note, to: other) }
            }
        }
        Divider()
        Button("Delete Note", role: .destructive) { onDeleteNotes([note]) }
    }

    private func move(_ note: Note, to destination: Project?) {
        folderMutations.move(note, to: destination, in: context) {
            navigation.noteMoved(note.id, to: destination?.id)
        }
    }
}
