import SwiftUI
import SwiftData

/// Right-hand workspace: one purpose at a time.
struct MacWorkspaceView: View {
    let selection: MacWorkspaceSelection
    @Binding var selectedNoteID: UUID?
    @Binding var searchQuery: String
    @Binding var isSearchPresented: Bool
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
                MacCalendarPane(onOpenNote: openNote)
            case .settings:
                MacSettingsPane()
            case .search:
                MacSearchPane(
                    query: $searchQuery,
                    onSelect: openNote
                )
            case .notes:
                if let id = selectedNoteID, let note = notes.first(where: { $0.id == id }) {
                    MacNoteEditorView(note: note)
                        .id(note.id)
                } else {
                    MacEmptyWorkspace(onNewNote: onNewNote)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.ds.canvas)
        .accessibilityIdentifier("mac-workspace")
    }

    private func openNote(_ note: Note) {
        selectedNoteID = note.id
        isSearchPresented = false
    }
}

private struct MacEmptyWorkspace: View {
    var onNewNote: () -> Void

    var body: some View {
        VStack(spacing: DSSpacing.s5) {
            FeatherMark(size: 40)
            Text("Write it. Say it. Keep it.")
                .font(.ds.groupTitle)
                .foregroundStyle(Color.ds.textPrimary)
            Text("Select a note from the sidebar, or start a new one.")
                .font(.ds.editorBody)
                .foregroundStyle(Color.ds.textSecondary)
                .multilineTextAlignment(.center)
            Button("New Note", action: onNewNote)
                .keyboardShortcut("n", modifiers: .command)
                .buttonStyle(.borderedProminent)
                .tint(Color.ds.textPrimary)
            Text("Quick Voice on Mac arrives with secure transcription.")
                .font(.ds.caption)
                .foregroundStyle(Color.ds.textTertiary)
        }
        .padding(DSSpacing.s8)
        .frame(maxWidth: DSSpacing.readingColumn)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Library")
        .accessibilityIdentifier("mac-empty-workspace")
    }
}

struct MacCalendarPane: View {
    var onOpenNote: (Note) -> Void
    @Environment(\.modelContext) private var context

    @State private var visibleMonth = AppClock.now
    @State private var selectedDay = Calendar.current.startOfDay(for: AppClock.now)
    @State private var noteCounts: [Date: Int] = [:]
    @State private var dayNotes: [Note] = []

    private let calendar = Calendar.current

    private var monthTitle: String {
        let df = DateFormatter()
        df.dateFormat = "MMMM yyyy"
        return df.string(from: visibleMonth)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.s6) {
                HStack {
                    Text(monthTitle)
                        .font(.ds.screenTitle)
                        .foregroundStyle(Color.ds.textPrimary)
                    Spacer()
                    Button { step(-1) } label: { Image(systemName: "chevron.left") }
                        .buttonStyle(.borderless)
                        .foregroundStyle(Color.ds.textSecondary)
                    Button { step(1) } label: { Image(systemName: "chevron.right") }
                        .buttonStyle(.borderless)
                        .foregroundStyle(Color.ds.textSecondary)
                }

                MonthGrid(
                    month: visibleMonth,
                    noteCounts: noteCounts,
                    selectedDay: selectedDay
                ) { day in
                    selectedDay = calendar.startOfDay(for: day)
                    reloadDay()
                }

                VStack(alignment: .leading, spacing: DSSpacing.s3) {
                    Text(selectedDay.formatted(date: .complete, time: .omitted))
                        .font(.ds.groupTitle)
                        .foregroundStyle(Color.ds.textPrimary)
                    if dayNotes.isEmpty {
                        Text("No notes on this day.")
                            .font(.ds.preview)
                            .foregroundStyle(Color.ds.textSecondary)
                    } else {
                        ForEach(dayNotes) { note in
                            Button { onOpenNote(note) } label: {
                                NoteRow(note: note)
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, DSSpacing.s2)
                        }
                    }
                }
            }
            .padding(.horizontal, DSSpacing.s8)
            .padding(.vertical, DSSpacing.s8)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(Color.ds.canvas)
        .navigationTitle("Calendar")
        .onAppear {
            reloadCounts()
            reloadDay()
        }
        .onChange(of: visibleMonth) { _, _ in
            reloadCounts()
            reloadDay()
        }
        .accessibilityIdentifier("mac-calendar")
    }

    private func step(_ delta: Int) {
        if let next = calendar.date(byAdding: .month, value: delta, to: visibleMonth) {
            visibleMonth = next
        }
    }

    private func reloadCounts() {
        let store = SwiftDataNoteStore(context: context)
        noteCounts = (try? store.noteDayCounts(in: visibleMonth)) ?? [:]
    }

    private func reloadDay() {
        let store = SwiftDataNoteStore(context: context)
        dayNotes = (try? store.notes(on: selectedDay)) ?? []
    }
}

struct MacSearchPane: View {
    @Binding var query: String
    var onSelect: (Note) -> Void
    @FocusState private var fieldFocused: Bool

    @Query(
        filter: #Predicate<Note> { $0.deletedAt == nil },
        sort: \Note.updatedAt,
        order: .reverse
    )
    private var allNotes: [Note]

    private var results: [Note] {
        searchNotes(userVisibleNotes(allNotes), query: query)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s5) {
            TextField("Search notes", text: $query)
                .textFieldStyle(.plain)
                .font(.ds.editorTitle)
                .padding(.vertical, DSSpacing.s3)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(Color.ds.border)
                        .frame(height: DSInteraction.borderWidth)
                }
                .focused($fieldFocused)

            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("Type to search titles and note content.")
                    .font(.ds.preview)
                    .foregroundStyle(Color.ds.textSecondary)
            } else if results.isEmpty {
                Text("No notes found.")
                    .font(.ds.preview)
                    .foregroundStyle(Color.ds.textSecondary)
            } else {
                List(results) { note in
                    Button { onSelect(note) } label: {
                        SearchResultRow(note: note)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.ds.canvas)
                    .listRowInsets(EdgeInsets(
                        top: DSSpacing.s3,
                        leading: 0,
                        bottom: DSSpacing.s3,
                        trailing: 0
                    ))
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, DSSpacing.s8)
        .padding(.top, DSSpacing.s8)
        .frame(maxWidth: DSSpacing.readingColumn, alignment: .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.ds.canvas)
        .navigationTitle("Search")
        .onAppear { fieldFocused = true }
        .accessibilityIdentifier("mac-search")
    }
}

/// Voice status, and "Forget This Mac" — the one recovery a user can do without support when every
/// Mac slot for their Apple Account is in use (`docs/m4.0-mac-voice-security.md` §5a).
private struct MacVoiceSettings: View {
    @State private var forgetting = false
    @State private var outcome: String?

    var body: some View {
        if MacTranscriptionConfig.canForgetThisMac {
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                HStack(alignment: .firstTextBaseline) {
                    Text("This Mac")
                        .font(.ds.editorBody)
                        .foregroundStyle(Color.ds.textPrimary)
                    Spacer(minLength: DSSpacing.s4)
                    Button("Forget This Mac") { forget() }
                        .disabled(forgetting)
                        .accessibilityHint("Frees this Mac's voice setup so another Mac on your Apple Account can use voice")
                }
                .padding(.vertical, DSSpacing.s2)
                Text(outcome ?? "Frees this Mac's place among the Macs your Apple Account can use for voice. Voice sets itself up again the next time you record here.")
                    .font(.ds.caption)
                    .foregroundStyle(Color.ds.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Transcription")
                        .font(.ds.editorBody)
                        .foregroundStyle(Color.ds.textPrimary)
                    Spacer(minLength: DSSpacing.s4)
                    Text(MacTranscriptionConfig.isVoiceAvailable ? "On-device preview" : "Not available on Mac yet")
                        .font(.ds.preview)
                        .foregroundStyle(Color.ds.textSecondary)
                }
                .padding(.vertical, DSSpacing.s2)
                Text("Secure Mac transcription is being validated. iPhone voice is unchanged.")
                    .font(.ds.caption)
                    .foregroundStyle(Color.ds.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func forget() {
        forgetting = true
        Task {
            do {
                try await MacTranscriptionConfig.forgetThisMac()
                outcome = "This Mac's voice setup was removed."
            } catch {
                outcome = "Couldn't reach the transcription service. Try again when you're online."
            }
            forgetting = false
        }
    }
}

struct MacSettingsPane: View {
    @Environment(ThemeStore.self) private var themeStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.s8) {
                settingsSection("Appearance") {
                    HStack {
                        Text("Theme")
                            .font(.ds.editorBody)
                            .foregroundStyle(Color.ds.textPrimary)
                        Spacer()
                        Picker("Theme", selection: Bindable(themeStore).theme) {
                            ForEach(AppTheme.allCases) { theme in
                                Text(shortThemeTitle(theme)).tag(theme)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(maxWidth: 160, alignment: .trailing)
                    }
                    .padding(.vertical, DSSpacing.s2)
                }

                settingsSection("Voice") {
                    MacVoiceSettings()
                }

                settingsSection("iCloud Sync") {
                    settingsRow(title: "Status", value: "Coming later")
                    Text("Optional private iCloud sync is not available yet. Notes stay on this Mac.")
                        .font(.ds.caption)
                        .foregroundStyle(Color.ds.textSecondary)
                        .padding(.top, DSSpacing.s1)
                }

                settingsSection("Data") {
                    Text("Export and restore arrive in a later milestone. Sharing a single open note remains available on iPhone.")
                        .font(.ds.caption)
                        .foregroundStyle(Color.ds.textSecondary)
                }

                settingsSection("About") {
                    settingsRow(title: "App", value: "As Told")
                    settingsRow(title: "Platform", value: "macOS")
                    settingsRow(
                        title: "Version",
                        value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
                    )
                }
            }
            .padding(.horizontal, DSSpacing.s8)
            .padding(.vertical, DSSpacing.s10)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(Color.ds.canvas)
        .navigationTitle("Settings")
        .accessibilityIdentifier("mac-settings")
    }

    @ViewBuilder
    private func settingsSection<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            Text(title.uppercased())
                .font(.ds.dateLabel)
                .foregroundStyle(Color.ds.textTertiary)
                .tracking(0.5)
            content()
            Rectangle()
                .fill(Color.ds.separator.opacity(0.55))
                .frame(height: DSInteraction.borderWidth)
                .padding(.top, DSSpacing.s3)
        }
    }

    private func settingsRow(title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.ds.editorBody)
                .foregroundStyle(Color.ds.textPrimary)
            Spacer(minLength: DSSpacing.s4)
            Text(value)
                .font(.ds.preview)
                .foregroundStyle(Color.ds.textSecondary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, DSSpacing.s2)
    }

    private func shortThemeTitle(_ theme: AppTheme) -> String {
        switch theme {
        case .light: return "Light"
        case .dark: return "Dark"
        case .system: return "System"
        }
    }
}
