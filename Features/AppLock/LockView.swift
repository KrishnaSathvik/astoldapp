import SwiftUI

/// Locked root. A lock turned on with Face ID or Touch ID uses Apple's prompt, which falls back to the
/// device passcode. A lock turned on with a chosen code asks for it here. This screen only ever opens
/// an existing lock: setup and Cancel belong to Settings, inside an unlocked session.
struct LockView: View {
    var lock: AppLockModel
    var onUnlock: () -> Void

    var body: some View {
        Group {
            switch lock.unlockMethod {
            case .deviceAuthentication:
                biometry
            case .chosenCode:
                ChosenCodeEntry(lock: lock)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.ds.canvas.ignoresSafeArea())
    }

    /// B4: the one action is the shared primary button (it was a bare plain-style label with no
    /// guaranteed target), the explanation sits under it in one reading order, and at accessibility
    /// text sizes the screen scrolls rather than clipping. Authentication is still `onUnlock`, unchanged.
    private var biometry: some View {
        ViewThatFits(in: .vertical) {
            biometryContent(markShowsWordmark: true)
            ScrollView { biometryContent(markShowsWordmark: false).padding(.vertical, DSSpacing.s8) }
        }
        .padding(.horizontal, DSSpacing.screenH)
    }

    private func biometryContent(markShowsWordmark: Bool) -> some View {
        VStack(spacing: DSSpacing.s6) {
            Spacer(minLength: DSSpacing.s4)
            AppMark(showsWordmark: markShowsWordmark)
                .accessibilityHidden(true)
            Text("Your notes are locked")
                .font(.ds.noteTitle)
                .foregroundStyle(Color.ds.textPrimary)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if lock.needsDevicePasscodeForBiometricChange {
                Text("Face ID or Touch ID changed. Use your device passcode to unlock.")
                    .font(.ds.preview)
                    .foregroundStyle(Color.ds.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("lock-enrollment-changed")
            } else if lock.deviceAuthenticationIsUnavailable {
                Text("Set a passcode for this device in Settings, then try again.")
                    .font(.ds.preview)
                    .foregroundStyle(Color.ds.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("lock-unavailable")
            }
            Button(action: onUnlock) {
                Label("Unlock", systemImage: AppLockCopy.symbol)
            }
            .buttonStyle(DSPrimaryButtonStyle())
            .accessibilityIdentifier("lock-unlock")
            Spacer(minLength: DSSpacing.s4)
        }
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
    }
}

extension View {
    /// Stops a live content tree from acting behind the lock, without destroying open notes or a
    /// recording. On iPhone the whole window is also hidden (`AppLockWindowController`), because
    /// `accessibilityHidden` does not reach content hosted inside a NavigationStack.
    func protectedBehindLock(_ isProtected: Bool) -> some View {
        disabled(isProtected)
            .accessibilityHidden(isProtected)
    }
}

/// First code, then the same code again. Cancel is offered only when Settings is turning the lock on.
struct ChosenCodeSetup: View {
    var showsCancel: Bool
    var onCancel: () -> Void
    var onChoose: (String) -> Bool

    @State private var first: String?
    @State private var mismatch = false
    @State private var saveFailed = false
    @State private var attempt = 0

    var body: some View {
        PasscodePad(
            title: first == nil ? "Choose a code" : "Enter it again",
            detail: detail,
            isError: mismatch || saveFailed,
            announcesDetail: mismatch || saveFailed || first != nil,
            showsCancel: showsCancel,
            onCancel: onCancel,
            onComplete: submit
        )
        .id(attempt)
    }

    private var detail: String {
        if saveFailed { return "That code couldn't be saved." }
        if mismatch { return "Those codes don't match." }
        if first == nil { return "As Told asks for this code to open. Your device passcode can reset it." }
        return "Enter the same code once more."
    }

    private func submit(_ code: String) {
        guard let first else {
            self.first = code
            mismatch = false
            saveFailed = false
            attempt += 1
            return
        }
        guard code == first else {
            self.first = nil
            mismatch = true
            attempt += 1
            return
        }
        if onChoose(code) { return }
        saveFailed = true
        self.first = nil
        attempt += 1
    }
}

/// Entry for a code already chosen. A miss stays on this screen.
struct ChosenCodeEntry: View {
    var lock: AppLockModel

    @State private var wrong = false
    @State private var attempt = 0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let wait = lock.codeRetryDelay
            PasscodePad(
                title: "Enter your code",
                detail: detail(wait: wait),
                isError: wrong || wait > 0,
                announcesDetail: wrong || wait > 0,
                showsCancel: false,
                isEnabled: wait == 0,
                onCancel: {},
                onComplete: submit,
                forgot: lock.canRecoverChosenCode
                    ? { Task { _ = await lock.recoverChosenCode() } }
                    : nil
            )
            .id(attempt)
        }
    }

    private func detail(wait: TimeInterval) -> String {
        if wait > 0 {
            let duration = Duration.seconds(wait.rounded(.up))
            return "Try again in \(duration.formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide)))."
        }
        return wrong ? "That code doesn't match." : "Your notes are locked."
    }

    private func submit(_ code: String) {
        if lock.unlock(withPasscode: code) { return }
        wrong = true
        attempt += 1
    }
}

/// Six digits, drawn on the app canvas. No system keyboard and no system passcode page.
///
/// B4 presentation: the layout picks the largest arrangement that fits the screen — the full mark on a
/// tall phone, the feather alone on a small one, no mark (and a scroll view) at accessibility sizes —
/// so nothing runs under the status bar or off the bottom (it did on iPhone SE). An error says so with
/// a glyph and primary ink, not with grey text that looked like the prompt. Keys are fixed 76-pt
/// targets; their digits follow Dynamic Type up to what still fits.
private struct PasscodePad: View {
    var title: String
    var detail: String
    var isError = false
    /// Spoken once when this pad appears, because a new attempt rebuilds it (`.id`) with new words.
    var announcesDetail = false
    var showsCancel: Bool
    var isEnabled = true
    var onCancel: () -> Void
    var onComplete: (String) -> Void
    var forgot: (() -> Void)? = nil

    @State private var entry = ""

    private enum Mark { case full, feather, none }

    private static let keySize: CGFloat = 76

    private let rows = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["", "0", "delete"],
    ]

    var body: some View {
        VStack(spacing: 0) {
            if showsCancel {
                HStack {
                    Button("Cancel", action: onCancel)
                        .buttonStyle(DSTextButtonStyle(weight: .header))
                        .accessibilityIdentifier("lock-code-cancel")
                    Spacer()
                }
                .padding(.top, DSSpacing.s2)
            }

            ViewThatFits(in: .vertical) {
                layout(.full)
                layout(.feather)
                ScrollView { layout(.none).padding(.vertical, DSSpacing.s4) }
                    .scrollBounceBehavior(.basedOnSize)
            }
        }
        .padding(.horizontal, DSSpacing.s6)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.ds.canvas.ignoresSafeArea())
        .accessibilityIdentifier("lock-code")
        .onAppear {
            #if os(iOS)
            if announcesDetail {
                UIAccessibility.post(notification: .announcement, argument: detail)
            }
            #endif
        }
    }

    private func layout(_ mark: Mark) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: DSSpacing.s4)

            VStack(spacing: DSSpacing.s5) {
                switch mark {
                case .full: AppMark().accessibilityHidden(true)
                case .feather: AppMark(showsWordmark: false, markSize: 52).accessibilityHidden(true)
                case .none: EmptyView()
                }
                VStack(spacing: DSSpacing.s2) {
                    Text(title)
                        .font(.ds.noteTitle)
                        .foregroundStyle(Color.ds.textPrimary)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    detailLine
                }
                dots
            }

            Spacer(minLength: DSSpacing.s4)

            VStack(spacing: DSSpacing.s2) {
                ForEach(rows, id: \.self) { row in
                    HStack(spacing: DSSpacing.s6) {
                        ForEach(row, id: \.self) { key in
                            keyButton(key)
                        }
                    }
                }
            }
            .disabled(!isEnabled)

            if let forgot {
                Button("Forgot your code?", action: forgot)
                    .font(.ds.preview)
                    .foregroundStyle(Color.ds.textSecondary)
                    .frame(minWidth: DSLayout.touchTarget, minHeight: DSLayout.touchTarget)
                    .contentShape(Rectangle())
                    .padding(.top, DSSpacing.s2)
                    .accessibilityIdentifier("lock-code-forgot")
            }

            Spacer(minLength: DSSpacing.s2)
                .frame(maxHeight: DSSpacing.s8)
        }
    }

    /// The prompt in secondary ink; an error or a wait in primary ink behind a neutral glyph, so it
    /// reads as a change of state without relying on colour. Tabular digits keep a ticking wait still.
    private var detailLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s1) {
            if isError {
                Image(systemName: "exclamationmark.circle")
                    .accessibilityHidden(true)
            }
            Text(detail)
                .monospacedDigit()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.ds.preview)
        .foregroundStyle(isError ? Color.ds.textPrimary : Color.ds.textSecondary)
        .frame(maxWidth: 300)
        .accessibilityElement(children: .combine)
    }

    private var dots: some View {
        HStack(spacing: DSSpacing.s4) {
            ForEach(0..<AppPasscode.length, id: \.self) { index in
                Circle()
                    .fill(index < entry.count ? Color.ds.textPrimary : Color.clear)
                    .overlay(Circle().strokeBorder(Color.ds.textPrimary, lineWidth: 1.5))
                    .frame(width: 12, height: 12)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.count) of \(AppPasscode.length) digits")
    }

    @ViewBuilder private func keyButton(_ key: String) -> some View {
        if key.isEmpty {
            Color.clear.frame(width: Self.keySize, height: Self.keySize)
                .accessibilityHidden(true)
        } else if key == "delete" {
            Button(action: delete) {
                Image(systemName: "delete.left")
                    .font(.title3)
                    .foregroundStyle(entry.isEmpty || !isEnabled ? Color.ds.controlDisabled : Color.ds.textPrimary)
                    .frame(width: Self.keySize, height: Self.keySize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(entry.isEmpty)
            .accessibilityLabel("Delete")
        } else {
            Button { append(key) } label: {
                Text(key)
                    .dsScaledFont(size: 32, relativeTo: .title, maxSize: 40)
                    .foregroundStyle(isEnabled ? Color.ds.textPrimary : Color.ds.controlDisabled)
                    .frame(width: Self.keySize, height: Self.keySize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(key)
            .accessibilityIdentifier("lock-digit-\(key)")
        }
    }

    private func append(_ digit: String) {
        guard entry.count < AppPasscode.length else { return }
        entry.append(digit)
        guard entry.count == AppPasscode.length else { return }
        onComplete(entry)
    }

    private func delete() {
        guard !entry.isEmpty else { return }
        entry.removeLast()
    }
}
