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
    @State private var editorSaves: EditorSaveRegistry
    /// One theme and one lock for every window: unlocking one window unlocks the app.
    @State private var themeStore = ThemeStore()
    @State private var lock = AppLockModel(
        enabled: AsToldMacApp.initialLockEnabled,
        authenticator: DeviceAuthenticator()
    )
    @Environment(\.scenePhase) private var scenePhase

    init() {
        var ephemeral = false
        do {
            #if DEBUG
            // Screenshot / verification runs seed into memory and never touch the real store. Neither
            // does a unit-test run: the test host *is* this app, in the owner's real container, and
            // its launch purges would otherwise run against the owner's real library.
            let inMemory = ProcessInfo.processInfo.arguments.contains("-inMemoryStore")
                || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            if let testStore = MacTestStore.url {
                // A quit/relaunch UI test needs a library that survives the process, and must never
                // be the owner's: a throwaway file in this app's temporary folder.
                container = try NoteStoreContainer.make(inMemory: false, url: testStore)
            } else {
                container = try NoteStoreContainer.make(inMemory: inMemory)
            }
            ephemeral = inMemory
            #else
            container = try NoteStoreContainer.make()
            #endif
        } catch {
            fatalError("Failed to create the note store: \(error)")
        }
        _sync = State(initialValue: SyncController(library: container, isEphemeral: ephemeral))
        #if DEBUG
        // As on iPhone: a failing editor save is only a real failure if autosave cannot save it instead.
        if MacTestStore.url != nil, ProcessInfo.processInfo.arguments.contains("-failEditorSavesForTests") {
            container.mainContext.autosaveEnabled = false
        }
        #endif
        let saves = EditorSaveRegistry()
        _editorSaves = State(initialValue: saves)
        MacTermination.flushOnQuit(saves)
        #if DEBUG
        MacDebugSeed.ensureScreenshotWindow()
        #endif
    }

    /// UI tests and screenshot runs must not stop on the owner's lock. They also must not write
    /// that choice back over it.
    private static var initialLockEnabled: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-inMemoryStore") { return false }
        #endif
        return UserDefaults.standard.bool(forKey: "appLockEnabled")
    }

    var body: some Scene {
        WindowGroup("As Told", id: MacScene.main) {
            window(target: nil)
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
        .defaultSize(width: 1180, height: 760)
        .commands {
            MacLibraryCommands(lock: lock)
            MacFormatCommands()
            MacVoiceCommands()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                Task { await lock.didBecomeActive() }
                Task { await sync.resume() }
            case .inactive, .background:
                lock.willResignActive()
            @unknown default:
                break
            }
        }
        .onChange(of: lock.enabled) { _, isOn in
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-inMemoryStore") { return }
            #endif
            UserDefaults.standard.set(isOn, forKey: "appLockEnabled")
        }

        // Open in New Window: a folder or a note in its own window, with its own navigation.
        WindowGroup("As Told", for: MacWindowTarget.self) { $target in
            window(target: target)
        }
        .modelContainer(container)
        .defaultSize(width: 980, height: 700)
    }

    private func window(target: MacWindowTarget?) -> some View {
        MacRootView(target: target)
            .environment(editorSaves)
            .environment(sync)
            .environment(themeStore)
            .environment(lock)
    }
}

/// LA-004: the last thing the app does before it quits is commit every editor's pending words. The window
/// and scene-phase flushes already cover an ordinary ⌘Q (measured, A3); this also reaches editors whose
/// windows were already closed with a failed save, and runs whatever order AppKit closes things in.
@MainActor
enum MacTermination {
    private static var observer: NSObjectProtocol?

    static func flushOnQuit(_ saves: EditorSaveRegistry) {
        observer = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                                          object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { _ = saves.flushAllForTermination() }
        }
    }
}

#if DEBUG
/// `-inMemoryStore -testStoreName <name>`: an on-disk library for UI tests that quit and relaunch the app,
/// kept in this app's own temporary folder. Only together with `-inMemoryStore`, so every other
/// test-run behaviour (no lock, no remembered recordings, no sync) still applies.
enum MacTestStore {
    static var name: String? {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-inMemoryStore"), let i = args.firstIndex(of: "-testStoreName"),
              args.indices.contains(i + 1) else { return nil }
        let name = args[i + 1]
        return name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) ? name : nil
    }

    static var directory: URL? {
        guard let name else { return nil }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("as-told-ui-stores/\(name)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var url: URL? { directory?.appendingPathComponent("library.store") }

    /// `-macDebugTypeThenQuit <text>` (test store only): open a new note, put `text` into the body the way
    /// a keystroke does — which arms the 400 ms autosave — then quit through `NSApp.terminate`, the path
    /// ⌘Q takes, before the autosave can fire. Lets the quit path be checked without UI automation.
    static var typeThenQuit: String? {
        let args = ProcessInfo.processInfo.arguments
        guard url != nil, let i = args.firstIndex(of: "-macDebugTypeThenQuit"), args.indices.contains(i + 1)
        else { return nil }
        return args[i + 1]
    }
}
#endif
