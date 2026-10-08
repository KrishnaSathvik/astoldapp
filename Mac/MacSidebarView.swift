import SwiftUI
import SwiftData

/// Left sidebar only — no icon rail, no third notes column.
struct MacSidebarView: View {
    @Query(
        filter: #Predicate<Note> { $0.deletedAt == nil },
        sort: [SortDescriptor(\Note.updatedAt, order: .reverse)]
    )
    private var notes: [Note]

    @Binding var selection: MacWorkspaceSelection?
    @Binding var selectedNoteID: UUID?
    @Binding var expandedProjectIDs: Set<UUID>
    var onNewNote: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            List(selection: sidebarSelection) {
                Section("Projects") {
                    Text("No projects yet")
                        .font(.ds.caption)
                        .foregroundStyle(Color.ds.textTertiary)
                        .tag(MacSidebarItem.projectsPlaceholder)
                }

                Section("Notes") {
                    let visible = userVisibleNotes(notes)
                    if visible.isEmpty {
                        Text("No notes yet")
                            .font(.ds.caption)
                            .foregroundStyle(Color.ds.textTertiary)
                            .tag(MacSidebarItem.emptyNotes)
                    } else {
                        ForEach(visible, id: \.id) { note in
                            MacSidebarNoteRow(note: note)
                                .tag(MacSidebarItem.note(note.id))
                        }
                    }
                }
            }
            .listStyle(.sidebar)

            Divider()

            VStack(spacing: 0) {
                sidebarFooterButton(
                    title: "Calendar",
                    systemImage: "calendar",
                    item: .calendar
                )
                sidebarFooterButton(
                    title: "Settings",
                    systemImage: "gearshape",
                    item: .settings
                )
            }
            .padding(.vertical, DSSpacing.s2)
        }
        .background(Color.ds.groupedCanvas)
    }

    private var header: some View {
        HStack(spacing: DSSpacing.s2) {
            FeatherMark(size: 22)
            Text("As Told")
                .font(.ds.groupTitle)
                .foregroundStyle(Color.ds.textPrimary)
            Spacer()
            Button(action: onNewNote) {
                Image(systemName: "square.and.pencil")
            }
            .buttonStyle(.borderless)
            .help("New Note")
            .accessibilityLabel("New Note")
        }
        .padding(.horizontal, DSSpacing.s4)
        .padding(.vertical, DSSpacing.s2)
    }

    private func sidebarFooterButton(title: String, systemImage: String, item: MacSidebarItem) -> some View {
        Button {
            switch item {
            case .calendar:
                selection = .calendar
                selectedNoteID = nil
            case .settings:
                selection = .settings
                selectedNoteID = nil
            default:
                break
            }
        } label: {
            Label(title, systemImage: systemImage)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DSSpacing.s4)
                .padding(.vertical, DSSpacing.s2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(footerForeground(for: item))
    }

    private func footerForeground(for item: MacSidebarItem) -> Color {
        switch (item, selection) {
        case (.calendar, .calendar), (.settings, .settings):
            return Color.ds.textPrimary
        default:
            return Color.ds.textSecondary
        }
    }

    private var sidebarSelection: Binding<MacSidebarItem?> {
        Binding(
            get: {
                if let id = selectedNoteID { return .note(id) }
                switch selection {
                case .calendar: return .calendar
                case .settings: return .settings
                case .notes, .none: return nil
                }
            },
            set: { newValue in
                switch newValue {
                case .note(let id):
                    selectedNoteID = id
                    selection = .notes
                case .calendar:
                    selectedNoteID = nil
                    selection = .calendar
                case .settings:
                    selectedNoteID = nil
                    selection = .settings
                case .projectsPlaceholder, .emptyNotes, .none:
                    break
                }
            }
        )
    }
}

private enum MacSidebarItem: Hashable {
    case note(UUID)
    case projectsPlaceholder
    case emptyNotes
    case calendar
    case settings
}

private struct MacSidebarNoteRow: View {
    let note: Note

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(displayTitle)
                .font(.ds.noteTitle)
                .foregroundStyle(Color.ds.textPrimary)
                .lineLimit(1)
            if let excerpt = displayExcerpt {
                Text(excerpt)
                    .font(.ds.caption)
                    .foregroundStyle(Color.ds.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }

    private var displayTitle: String {
        normalizedTitle(note.title) ?? "Untitled"
    }

    private var displayExcerpt: String? {
        let visible = MarkupDocument(note.body).visibleText()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !visible.isEmpty else { return nil }
        return visible.replacingOccurrences(of: "\n", with: " ")
    }
}
