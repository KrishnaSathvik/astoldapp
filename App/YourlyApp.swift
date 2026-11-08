import SwiftUI
import SwiftData
import UIKit

@main
struct YourlyApp: App {
    private let container: ModelContainer
    /// Optional iCloud sync. Off until the person turns it on (`docs/m5.0-icloud-sync-design.md`).
    @State private var sync: SyncController

    init() {
        let container: ModelContainer
        do {
            container = try NoteStoreContainer.make()
        } catch {
            fatalError("Failed to create the note store: \(error)")
        }
        self.container = container
        _sync = State(initialValue: SyncController(library: container))
        // Seeding happens *before* the first render, not from a `.task` after it.
        //
        // It used to run after, and `-openSeededNote` opened whatever note was in the store at that
        // moment — which, in a test run that had already put notes there, was one `-resetStore` was
        // about to delete. `EditorView` builds its `EditorModel` once, from the note it first sees, so
        // the editor then went on displaying a note that no longer existed while the store held the
        // seeded one. Reliably, and only ever when some earlier test had left a note behind, which is
        // why it read as a flake (2026-08-21).
        #if DEBUG
        DebugLaunch.seedIfRequested(container.mainContext)
        #endif
        Self.applyLibraryChrome()
    }

    /// Every screen uses the library ground. The system bar otherwise stays a gray material.
    private static func applyLibraryChrome() {
        let ground = UIColor(named: "GroupedCanvas") ?? .systemBackground
        let ink = UIColor(named: "TextPrimary") ?? .label
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = ground
        bar.shadowColor = .clear
        bar.titleTextAttributes = [.foregroundColor: ink]
        bar.largeTitleTextAttributes = [.foregroundColor: ink]
        UINavigationBar.appearance().standardAppearance = bar
        UINavigationBar.appearance().scrollEdgeAppearance = bar
        UINavigationBar.appearance().compactAppearance = bar
        UINavigationBar.appearance().tintColor = ink
    }

    var body: some Scene {
        WindowGroup {
            AppRootView()
                .environment(sync)
                .task {
                    sync.observeAccountChanges()
                    await sync.startIfEnabled()
                }
        }
        .modelContainer(container)
    }
}
