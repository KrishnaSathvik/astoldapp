import SwiftUI
import SwiftData

/// Native macOS entry point for As Told.
///
/// Shares Models + platform-agnostic Core persistence with the iOS app. The Mac UI lives under
/// `Mac/` and must not reuse the iPhone single-column chrome (docs/11-unified-mac-ios.md).
@main
struct AsToldMacApp: App {
    private let container: ModelContainer

    init() {
        do {
            container = try NoteStoreContainer.make()
        } catch {
            fatalError("Failed to create the note store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            MacRootView()
        }
        .modelContainer(container)
        .defaultSize(width: 1100, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Note") {
                    NotificationCenter.default.post(name: .asToldNewNote, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)
            }
        }
    }
}

extension Notification.Name {
    static let asToldNewNote = Notification.Name("asToldNewNote")
}
