import SwiftUI
import SwiftData

/// Right-hand workspace: one purpose at a time (editor, calendar, settings, or empty state).
struct MacWorkspaceView: View {
    let selection: MacWorkspaceSelection?
    @Binding var selectedNoteID: UUID?
    var onNewNote: () -> Void

    @Query(
        filter: #Predicate<Note> { $0.deletedAt == nil },
        sort: [SortDescriptor(\Note.updatedAt, order: .reverse)]
    )
    private var notes: [Note]

    var body: some View {
        Group {
            switch selection {
            case .calendar:
                MacPlaceholderPane(
                    title: "Calendar",
                    subtitle: "Month view and day notes arrive in a later milestone."
                )
            case .settings:
                MacSettingsPane()
            case .notes, .none:
                if let id = selectedNoteID, let note = notes.first(where: { $0.id == id }) {
                    MacNoteEditorView(note: note)
                } else {
                    MacEmptyWorkspace(onNewNote: onNewNote)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.ds.canvas)
    }
}

private struct MacEmptyWorkspace: View {
    var onNewNote: () -> Void

    var body: some View {
        VStack(spacing: DSSpacing.s4) {
            FeatherMark(size: 40)
            Text("Write it. Say it. Keep it.")
                .font(.ds.groupTitle)
                .foregroundStyle(Color.ds.textPrimary)
            Text("Select a note, or start a new one.")
                .font(.ds.editorBody)
                .foregroundStyle(Color.ds.textSecondary)
            Button("New Note", action: onNewNote)
                .keyboardShortcut("n", modifiers: .command)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct MacPlaceholderPane: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: DSSpacing.s2) {
            Text(title)
                .font(.ds.screenTitle)
                .foregroundStyle(Color.ds.textPrimary)
            Text(subtitle)
                .font(.ds.editorBody)
                .foregroundStyle(Color.ds.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct MacSettingsPane: View {
    @Environment(ThemeStore.self) private var themeStore

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Theme", selection: Bindable(themeStore).theme) {
                    ForEach(AppTheme.allCases) { theme in
                        Text(theme.title).tag(theme)
                    }
                }
            }
            Section("About") {
                LabeledContent("App", value: "As Told")
                LabeledContent("Platform", value: "macOS")
                Text("iCloud Sync, Voice, and Export arrive in later milestones.")
                    .font(.ds.caption)
                    .foregroundStyle(Color.ds.textSecondary)
            }
        }
        .formStyle(.grouped)
        .padding(DSSpacing.s6)
        .frame(maxWidth: 640, alignment: .topLeading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
