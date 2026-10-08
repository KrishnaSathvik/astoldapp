import SwiftUI
import SwiftData

/// iPhone sheet for assigning a note to a project or returning it to standalone Notes.
struct MoveToProjectSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil },
           sort: \Project.name, order: .forward)
    private var projects: [Project]

    let note: Note

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        try? SwiftDataProjectStore(context: context).move(note, to: nil)
                        dismiss()
                    } label: {
                        Label("Standalone Notes", systemImage: note.projectID == nil ? "checkmark" : "tray")
                    }
                }

                Section("Projects") {
                    if projects.filter(\.isUserVisible).isEmpty {
                        Text("No projects yet")
                            .font(.ds.caption)
                            .foregroundStyle(Color.ds.textTertiary)
                    } else {
                        ForEach(projects.filter(\.isUserVisible), id: \.id) { project in
                            Button {
                                try? SwiftDataProjectStore(context: context).move(note, to: project)
                                dismiss()
                            } label: {
                                Label(
                                    project.displayName,
                                    systemImage: note.projectID == project.id ? "checkmark" : "folder"
                                )
                            }
                        }
                    }
                }
            }
            .navigationTitle("Move to Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
