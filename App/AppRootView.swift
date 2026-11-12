import SwiftUI
import SwiftData

/// Routes first-run Welcome → Home, and gates content behind the privacy lock when enabled.
/// No tab bar (docs/03-design-system.md §3). See docs/05-architecture.md §18, RULES.md §3.
struct AppRootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(SyncController.self) private var sync
    @AppStorage("hasCompletedWelcome") private var hasCompletedWelcome = false

    @State private var lock = AppRootView.makeLock()
    @State private var themeStore = ThemeStore()
    @State private var editorSaves = EditorSaveRegistry()
    @State private var lockWindow = AppLockWindowController()

    var body: some View {
        ZStack {
            if lock.hasOpenedSinceLaunch {
            main
                .safeAreaInset(edge: .top) {
                    if editorSaves.hasDetachedFailures {
                        SaveFailureBanner { editorSaves.retryDetached() }
                    }
                }
                .environment(editorSaves)
                .environment(lock)
                .environment(themeStore)
                .protectedBehindLock(lock.contentIsProtected)
            } else {
                // Nothing protected is built until the first unlock of this launch.
                Color.ds.canvas.ignoresSafeArea()
            }

            if lock.contentIsProtected {
                PrivacyCover().transition(.opacity)
            }
            #if DEBUG
            if DebugLaunch.forceLocked { LockView(lock: lock, onUnlock: {}) }
            #endif
        }
        .background(MainWindowReader { lockWindow.attach(to: $0, lock: lock, theme: themeStore) })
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

    private static func makeLock() -> AppLockModel {
        #if DEBUG
        if let code = DebugLaunch.lockCode {
            return AppLockModel(enabled: true, authenticator: DeviceAuthenticator(),
                                usesDeviceAuthentication: false,
                                passcodes: DebugMemoryPasscodeStore(code: code),
                                security: DebugMemorySecurityStore())
        }
        #endif
        return AppLockModel(enabled: UserDefaults.standard.bool(forKey: "appLockEnabled"),
                            authenticator: DeviceAuthenticator(),
                            usesDeviceAuthentication: AppLockCopy.hasBiometry)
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

/// Hands over the UIWindow that holds the app's content.
private struct MainWindowReader: UIViewRepresentable {
    var onWindow: (UIWindow) -> Void

    final class Probe: UIView {
        var onWindow: ((UIWindow) -> Void)?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window { onWindow?(window) }
        }
    }

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.onWindow = onWindow
        return probe
    }

    func updateUIView(_ uiView: Probe, context: Context) {}
}

private struct AppLockSurface: View {
    var lock: AppLockModel

    var body: some View {
        if lock.phase == .locked {
            LockView(lock: lock) { Task { await lock.attemptUnlock() } }
        } else {
            PrivacyCover()
        }
    }
}

/// The lock boundary after the first unlock. The main window, with every sheet and cover presented
/// from it, is hidden, which removes it from drawing, the accessibility tree and key input. It stays
/// alive, so open notes and a running recording are untouched. Tearing the view tree down instead
/// would end recordings and lose navigation (`docs/research/as-told-final-audit/APP_LOCK_SECURITY_COMPLETION.md`).
@MainActor
private final class AppLockWindowController {
    private weak var mainWindow: UIWindow?
    private var lockWindow: UIWindow?
    private var theme: ThemeStore?

    func attach(to window: UIWindow, lock: AppLockModel, theme: ThemeStore) {
        guard mainWindow !== window, lockWindow == nil, let scene = window.windowScene else { return }
        mainWindow = window
        self.theme = theme
        let cover = UIWindow(windowScene: scene)
        cover.windowLevel = window.windowLevel + 1
        cover.rootViewController = UIHostingController(rootView: AppLockSurface(lock: lock))
        lockWindow = cover
        lock.onPhaseChange = { [weak self] phase in self?.apply(phase) }
        apply(lock.phase)
    }

    private func apply(_ phase: AppLockModel.Phase) {
        guard let mainWindow, let lockWindow else { return }
        if phase == .unlocked {
            mainWindow.isHidden = false
            mainWindow.makeKey()
            lockWindow.isHidden = true
        } else {
            switch theme?.colorScheme {
            case .dark: lockWindow.overrideUserInterfaceStyle = .dark
            case .light: lockWindow.overrideUserInterfaceStyle = .light
            default: lockWindow.overrideUserInterfaceStyle = .unspecified
            }
            mainWindow.endEditing(true)
            lockWindow.isHidden = false
            lockWindow.makeKey()
            mainWindow.isHidden = true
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
