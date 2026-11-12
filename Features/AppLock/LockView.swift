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

    private var biometry: some View {
        VStack(spacing: DSSpacing.s8) {
            Spacer()
            AppMark()
            Text("Your notes are locked")
                .font(.ds.preview)
                .foregroundStyle(Color.ds.textSecondary)
            Button(action: onUnlock) {
                Label("Unlock", systemImage: AppLockCopy.symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.ds.textPrimary)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("lock-unlock")
            if lock.needsDevicePasscodeForBiometricChange {
                Text("Face ID or Touch ID changed. Use your device passcode to unlock.")
                    .font(.ds.preview)
                    .foregroundStyle(Color.ds.textSecondary)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("lock-enrollment-changed")
            } else if lock.deviceAuthenticationIsUnavailable {
                Text("Set a passcode for this device in Settings, then try again.")
                    .font(.ds.preview)
                    .foregroundStyle(Color.ds.textSecondary)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("lock-unavailable")
            }
            Spacer()
        }
        .padding(.horizontal, DSSpacing.screenH)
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
            VStack(spacing: 0) {
                PasscodePad(
                    title: "Enter your code",
                    detail: detail(wait: wait),
                    showsCancel: false,
                    isEnabled: wait == 0,
                    onCancel: {},
                    onComplete: submit
                )
                .id(attempt)

                if lock.canRecoverChosenCode {
                    Button("Forgot your code?") {
                        Task { _ = await lock.recoverChosenCode() }
                    }
                    .font(.ds.preview)
                    .foregroundStyle(Color.ds.textSecondary)
                    .frame(minHeight: 44)
                    .padding(.bottom, DSSpacing.s4)
                    .accessibilityIdentifier("lock-code-forgot")
                }
            }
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
private struct PasscodePad: View {
    var title: String
    var detail: String
    var showsCancel: Bool
    var isEnabled = true
    var onCancel: () -> Void
    var onComplete: (String) -> Void

    @State private var entry = ""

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
                        .font(.body)
                        .foregroundStyle(Color.ds.textPrimary)
                        .accessibilityIdentifier("lock-code-cancel")
                    Spacer()
                }
                .padding(.top, DSSpacing.s3)
            }

            Spacer(minLength: DSSpacing.s8)

            VStack(spacing: DSSpacing.s6) {
                AppMark()
                VStack(spacing: DSSpacing.s2) {
                    Text(title)
                        .font(.ds.noteTitle)
                        .foregroundStyle(Color.ds.textPrimary)
                    Text(detail)
                        .font(.ds.preview)
                        .foregroundStyle(Color.ds.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 280)
                }
                dots
            }

            Spacer(minLength: DSSpacing.s8)

            VStack(spacing: DSSpacing.s2) {
                ForEach(rows, id: \.self) { row in
                    HStack(spacing: DSSpacing.s6) {
                        ForEach(row, id: \.self) { key in
                            keyButton(key)
                        }
                    }
                }
            }
            .padding(.bottom, DSSpacing.s10)
            .disabled(!isEnabled)
        }
        .padding(.horizontal, DSSpacing.s6)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.ds.canvas.ignoresSafeArea())
        .accessibilityIdentifier("lock-code")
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
            Color.clear.frame(width: 76, height: 76)
        } else if key == "delete" {
            Button(action: delete) {
                Image(systemName: "delete.left")
                    .font(.title3)
                    .foregroundStyle(entry.isEmpty ? Color.ds.textTertiary : Color.ds.textPrimary)
                    .frame(width: 76, height: 76)
            }
            .buttonStyle(.plain)
            .disabled(entry.isEmpty)
            .accessibilityLabel("Delete")
        } else {
            Button { append(key) } label: {
                Text(key)
                    .font(.system(size: 32, weight: .regular))
                    .foregroundStyle(Color.ds.textPrimary)
                    .frame(width: 76, height: 76)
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
