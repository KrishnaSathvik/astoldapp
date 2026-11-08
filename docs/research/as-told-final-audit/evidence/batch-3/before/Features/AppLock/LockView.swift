import SwiftUI

/// Locked root. Face ID and Touch ID use Apple's prompt. A device with neither asks for a
/// six-digit code on this screen — never the system passcode page.
struct LockView: View {
    var lock: AppLockModel
    var onUnlock: () -> Void

    var body: some View {
        Group {
            if lock.usesDeviceAuthentication {
                biometry
            } else if lock.hasChosenCode {
                ChosenCodeEntry { lock.unlock(withPasscode: $0) }
            } else {
                ChosenCodeSetup(showsCancel: true, onCancel: { lock.disable() }) { lock.enable(withPasscode: $0) }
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
            Spacer()
        }
        .padding(.horizontal, DSSpacing.screenH)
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
        if first == nil { return "As Told asks for this code to open." }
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
    var onUnlock: (String) -> Bool

    @State private var wrong = false
    @State private var attempt = 0

    var body: some View {
        PasscodePad(
            title: "Enter your code",
            detail: wrong ? "That code doesn't match." : "Your notes are locked.",
            showsCancel: false,
            onCancel: {},
            onComplete: { code in
                if onUnlock(code) { return }
                wrong = true
                attempt += 1
            }
        )
        .id(attempt)
    }
}

/// Six digits, drawn on the app canvas. No system keyboard and no system passcode page.
private struct PasscodePad: View {
    var title: String
    var detail: String
    var showsCancel: Bool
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
