import AppKit
import SwiftUI
import SwiftData

/// Native macOS entry point for As Told.
///
/// Shares Models + platform-agnostic Core persistence with the iOS app. The Mac UI lives under
/// `Mac/` and must not reuse the iPhone single-column chrome (docs/11-unified-mac-ios.md).
@main
struct AsToldMacApp: App {
    private let container: ModelContainer
    /// Optional iCloud sync. Off until the person turns it on (`docs/m5.0-icloud-sync-design.md`).
    @State private var sync: SyncController

    init() {
        var ephemeral = false
        do {
            #if DEBUG
            // Screenshot / verification runs seed into memory and never touch the real store. Neither
            // does a unit-test run: the test host *is* this app, in the owner's real container, and
            // its launch purges would otherwise run against the owner's real library.
            let inMemory = ProcessInfo.processInfo.arguments.contains("-inMemoryStore")
                || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            container = try NoteStoreContainer.make(inMemory: inMemory)
            ephemeral = inMemory
            #else
            container = try NoteStoreContainer.make()
            #endif
        } catch {
            fatalError("Failed to create the note store: \(error)")
        }
        _sync = State(initialValue: SyncController(library: container, isEphemeral: ephemeral))
    }

    var body: some Scene {
        WindowGroup {
            MacRootView()
                .environment(sync)
                .task {
                    sync.observeAccountChanges()
                    await sync.startIfEnabled()
                    #if DEBUG
                    // UI tests and screenshot runs launch with -inMemoryStore. Bring the library
                    // window forward so the accessibility tree contains it; a background launch
                    // can leave the process idle with no window for XCTest to see.
                    if ProcessInfo.processInfo.arguments.contains("-inMemoryStore") {
                        NSApp.activate()
                    }
                    #endif
                }
        }
        .modelContainer(container)
        .defaultSize(width: 1100, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Note") {
                    NotificationCenter.default.post(name: .asToldNewNote, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)
                // No key equivalent: ⌘⌫ is "delete to start of line" in the editor, and a menu shortcut
                // would take it from someone mid-sentence. Delete in the focused sidebar list instead.
                Button("Delete Note") {
                    NotificationCenter.default.post(name: .asToldDeleteNote, object: nil)
                }
                Button("New Voice Note") {
                    NotificationCenter.default.post(name: .asToldQuickVoice, object: nil)
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(!MacTranscriptionConfig.isVoiceAvailable)
                Button("Search…") {
                    NotificationCenter.default.post(name: .asToldFocusSearch, object: nil)
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                Button("Calendar") {
                    NotificationCenter.default.post(name: .asToldOpenCalendar, object: nil)
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                Button("Settings…") {
                    NotificationCenter.default.post(name: .asToldOpenSettings, object: nil)
                }
                .keyboardShortcut(",", modifiers: .command)
            }
            MacFormatCommands()
            MacVoiceCommands()
        }
    }
}

extension Notification.Name {
    static let asToldNewNote = Notification.Name("asToldNewNote")
    static let asToldDeleteNote = Notification.Name("asToldDeleteNote")
    static let asToldQuickVoice = Notification.Name("asToldQuickVoice")
    static let asToldFocusSearch = Notification.Name("asToldFocusSearch")
    static let asToldOpenCalendar = Notification.Name("asToldOpenCalendar")
    static let asToldOpenSettings = Notification.Name("asToldOpenSettings")
}
