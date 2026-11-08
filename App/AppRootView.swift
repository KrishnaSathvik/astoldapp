import SwiftUI
import SwiftData

/// Routes first-run Welcome → Home, and gates content behind the privacy lock when enabled.
/// No tab bar (docs/03-design-system.md §3). See docs/05-architecture.md §18, RULES.md §3.
struct AppRootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(SyncController.self) private var sync
    @AppStorage("hasCompletedWelcome") private var hasCompletedWelcome = false

    @State private var lock = AppLockModel(
        enabled: UserDefaults.standard.bool(forKey: "appLockEnabled"),
        authenticator: DeviceAuthenticator(),
        usesDeviceAuthentication: AppLockCopy.hasBiometry
    )
    @State private var themeStore = ThemeStore()
    @State private var editorSaves = EditorSaveRegistry()

    var body: some View {
        ZStack {
            main
                .safeAreaInset(edge: .top) {
                    if editorSaves.hasDetachedFailures {
                        SaveFailureBanner { editorSaves.retryDetached() }
                    }
                }
                .environment(editorSaves)
                .environment(lock)
                .environment(themeStore)

            switch lock.phase {
            case .covered:
                PrivacyCover().transition(.opacity)
            case .locked:
                LockView(lock: lock) { Task { await lock.attemptUnlock() } }.transition(.opacity)
            case .unlocked:
                #if DEBUG
                if DebugLaunch.forceLocked { LockView(lock: lock, onUnlock: {}) }
                #endif
            }
        }
        .preferredColorScheme(themeStore.colorScheme)
        .animation(DSMotion.fast, value: lock.phase)
        // `onChange(of: scenePhase)` never fires for the scene's *initial* active value, so a cold
        // launch needs its own prompt — otherwise the lock screen would just sit there waiting.
        .task {
            // Sweep audio left behind by a crash/force-quit during a recording (RULES.md §3) —
            // **except** the one recording a failed capture kept and the user can still retry, while
            // it is inside its 24 hours. `recoverable` is what tells the two apart, and it forgets an
            // expired or missing one on the way past, so the sweep and the memory of it agree
            // (`docs/10-voice-v2.md` §13).
            let recoverable = UserDefaultsRetainedRecording().recoverable()
            AVAudioRecorderService.purgeAbandonedRecordings(keeping: recoverable.map { [$0] } ?? [])
            await lock.didBecomeActive()
        }
        .onChange(of: lock.enabled) { _, isOn in
            UserDefaults.standard.set(isOn, forKey: "appLockEnabled")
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
    }

    @ViewBuilder private var main: some View {
        #if DEBUG
        if DebugLaunch.openSampleEditor {
            NavigationStack { EditorView(note: Note()) }
        } else if DebugLaunch.openSeededNote {
            NavigationStack { SeededNoteEditor() }
        } else if DebugLaunch.openAbout {
            NavigationStack { AboutView() }
        } else if DebugLaunch.openPrivacy {
            NavigationStack { PrivacyView() }
        } else if DebugLaunch.openTheme {
            NavigationStack { ThemeView() }
        } else {
            routed
        }
        #else
        routed
        #endif
    }

    @ViewBuilder private var routed: some View {
        if hasCompletedWelcome {
            HomeView()
                .task {
                    let store = SwiftDataNoteStore(context: context)
                    try? store.purgeDeleted()
                    // Drafts stranded by a termination while an editor was open (RULES.md §4).
                    if !editorSaves.hasSessions { try? store.purgeEmptyDrafts() }
                }
        } else {
            WelcomeView(onContinue: { hasCompletedWelcome = true })
        }
    }
}

#if DEBUG
/// Debug-only: routes straight into the newest existing note, for verifying the reading state.
private struct SeededNoteEditor: View {
    @Query(filter: #Predicate<Note> { $0.deletedAt == nil },
           sort: \Note.createdAt, order: .reverse)
    private var notes: [Note]

    var body: some View {
        if let note = notes.first { EditorView(note: note) }
    }
}
#endif
