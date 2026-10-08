import SwiftUI
import SwiftData

/// Left sidebar only — Projects + Notes + Calendar/Settings. No icon rail.
struct MacSidebarView: View {
    @Query(filter: #Predicate<Note> { $0.deletedAt == nil },
           sort: \Note.updatedAt, order: .reverse)
    private var notes: [Note]

    @Binding var selection: MacWorkspaceSelection
    @Binding var selectedNoteID: UUID?
    @Binding var searchQuery: String
    @Binding var isSearchPresented: Bool
    var onNewNote: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            MacSidebarHeader(
                onSearch: {
                    selection = .search
                    isSearchPresented = true
                    selectedNoteID = nil
                },
                onNewNote: onNewNote
            )

            List {
                Section {
                    ProjectsEmptyState()
                        .listRowInsets(EdgeInsets(
                            top: DSSpacing.s1,
                            leading: DSSpacing.s3,
                            bottom: DSSpacing.s1,
                            trailing: DSSpacing.s3
                        ))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } header: {
                    LibrarySectionHeader(title: "Projects")
                }

                Section {
                    let visible = userVisibleNotes(notes)
                    if visible.isEmpty {
                        Text("No notes yet")
                            .font(.ds.caption)
                            .foregroundStyle(Color.ds.textTertiary)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    } else {
                        ForEach(visible, id: \.id) { note in
                            Button {
                                selectedNoteID = note.id
                                selection = .notes
                                isSearchPresented = false
                            } label: {
                                MacSidebarNoteRow(
                                    note: note,
                                    isSelected: selectedNoteID == note.id
                                )
                            }
                            .buttonStyle(.plain)
                            .listRowInsets(EdgeInsets(
                                top: DSSpacing.s1,
                                leading: DSSpacing.s2,
                                bottom: DSSpacing.s1,
                                trailing: DSSpacing.s2
                            ))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                        }
                    }
                } header: {
                    LibrarySectionHeader(title: "Notes")
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)

            Divider().overlay(Color.ds.border.opacity(0.7))

            MacSidebarFooter(
                selection: selection,
                onCalendar: {
                    selection = .calendar
                    selectedNoteID = nil
                    isSearchPresented = false
                },
                onSettings: {
                    selection = .settings
                    selectedNoteID = nil
                    isSearchPresented = false
                }
            )
        }
        .background(Color.ds.sidebar)
        .accessibilityIdentifier("mac-sidebar")
    }
}

private struct MacSidebarHeader: View {
    var onSearch: () -> Void
    var onNewNote: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s4) {
            HStack(spacing: DSSpacing.s2) {
                FeatherMark(size: 18)
                Text("As Told")
                    .font(.ds.groupTitle)
                    .foregroundStyle(Color.ds.textPrimary)
                Spacer(minLength: 0)
            }

            HStack(spacing: DSSpacing.s2) {
                MacChromeButton(systemImage: "magnifyingglass", label: "Search",
                                help: "Search notes", enabled: true, action: onSearch)
                MacChromeButton(systemImage: "square.and.pencil", label: "New Note",
                                help: "New Note", enabled: true, action: onNewNote)
                MacChromeButton(
                    systemImage: "mic",
                    label: "Quick Voice",
                    help: "Quick Voice arrives once Mac transcription security is ready",
                    enabled: false,
                    action: {}
                )
            }
        }
        .padding(.horizontal, DSSpacing.s4)
        .padding(.top, DSSpacing.s5)
        .padding(.bottom, DSSpacing.s4)
    }
}

private struct MacChromeButton: View {
    let systemImage: String
    let label: String
    let help: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body.weight(.medium))
                .foregroundStyle(enabled ? Color.ds.textPrimary : Color.ds.textTertiary)
                .frame(width: 34, height: 30)
                .background(
                    Color.ds.surface.opacity(enabled ? 1 : 0.6),
                    in: RoundedRectangle(cornerRadius: DSRadius.small, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DSRadius.small, style: .continuous)
                        .strokeBorder(Color.ds.border.opacity(0.85), lineWidth: DSInteraction.borderWidth)
                )
                .opacity(enabled ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .help(help)
        .accessibilityLabel(label)
        .accessibilityHint(enabled ? "" : "Unavailable until Mac voice security ships")
    }
}

private struct MacSidebarFooter: View {
    let selection: MacWorkspaceSelection
    var onCalendar: () -> Void
    var onSettings: () -> Void

    var body: some View {
        VStack(spacing: DSSpacing.s1) {
            row(title: "Calendar", systemImage: "calendar",
                selected: selection == .calendar, action: onCalendar)
            row(title: "Settings", systemImage: "gearshape",
                selected: selection == .settings, action: onSettings)
        }
        .padding(.horizontal, DSSpacing.s2)
        .padding(.vertical, DSSpacing.s3)
    }

    private func row(title: String, systemImage: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.ds.preview)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DSSpacing.s3)
                .padding(.vertical, DSSpacing.s2 + 2)
                .background(
                    selected ? Color.ds.selection : Color.clear,
                    in: RoundedRectangle(cornerRadius: DSRadius.small, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(selected ? Color.ds.textPrimary : Color.ds.textSecondary)
        .accessibilityLabel(title)
        .accessibilityIdentifier("mac-footer-\(title.lowercased())")
    }
}

private struct MacSidebarNoteRow: View {
    let note: Note
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s1) {
            Text(normalizedTitle(note.title) ?? "Untitled")
                .font(.ds.noteTitle)
                .foregroundStyle(Color.ds.textPrimary)
                .lineLimit(1)
            if let excerpt {
                Text(excerpt)
                    .font(.ds.caption)
                    .foregroundStyle(Color.ds.textSecondary)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, DSSpacing.s3)
        .padding(.vertical, DSSpacing.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isSelected ? Color.ds.selection : Color.clear,
            in: RoundedRectangle(cornerRadius: DSRadius.small, style: .continuous)
        )
        .contentShape(Rectangle())
    }

    private var excerpt: String? {
        let visible = MarkupDocument(note.body).visibleText()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !visible.isEmpty else { return nil }
        return visible.replacingOccurrences(of: "\n", with: " ")
    }
}
