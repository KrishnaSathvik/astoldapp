import SwiftUI

/// The iCloud Sync section of Settings, the same on iPhone and Mac. Functional, minimal styling; the
/// final visual pass is M7.
///
/// Turning sync on is the moment notes leave the device, so it is confirmed in words first. Turning it
/// off never deletes anything, and says so.
struct ICloudSyncSettings: View {
    @Environment(SyncController.self) private var sync
    @State private var choice: SyncChoice?

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            HStack(alignment: .firstTextBaseline) {
                Text("iCloud Sync")
                    .font(.ds.editorBody)
                    .foregroundStyle(Color.ds.textPrimary)
                Spacer(minLength: DSSpacing.s4)
                Toggle("iCloud Sync", isOn: Binding(
                    get: { sync.isEnabled },
                    set: { on in
                        if on { choice = .enable } else { sync.disable() }
                    }
                ))
                .labelsHidden()
                .disabled(!SyncController.isBuiltWithICloud)
                .accessibilityHint("Uses the Apple Account already signed in to iCloud. As Told has no account.")
            }
            .padding(.vertical, DSSpacing.s1)

            if !statusText.isEmpty {
                Text(statusText)
                    .font(.ds.caption)
                    .foregroundStyle(Color.ds.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("icloud-sync-status")
            }

            action
        }
        .modifier(SyncChoicePresentation(choice: $choice, sync: sync))
    }

    @ViewBuilder private var action: some View {
        switch sync.phase {
        case .differentAccount:
            Button("Sync With This Account…") { choice = .account }
        case .iCloudDataRemoved:
            Button("Upload Library Again…") { choice = .reupload }
        case .on where sync.issue != nil:
            Button("Try Again") { Task { await sync.syncNow() } }
        default:
            EmptyView()
        }
    }

    private var statusText: String {
        switch sync.phase {
        case .off:
            if !SyncController.isBuiltWithICloud {
                return "iCloud sync isn't set up in this build yet."
            }
            return ""
        case .starting:
            return "Connecting to iCloud…"
        case .noAccount:
            return "Sign in to iCloud in \(settingsAppName) to sync. Your notes stay on this device."
        case .signedOut:
            return "iCloud is signed out. Your notes stay on this device and sync again when you sign back in."
        case .differentAccount:
            return "A different iCloud account is signed in. Your notes are safe on this device and aren't syncing."
        case .iCloudDataRemoved:
            return "As Told's data was removed from iCloud. Your notes are safe on this device and aren't syncing."
        case .unavailable(let reason):
            return "\(reason) Your notes stay on this device."
        case .on:
            if let issue = sync.issue { return Self.text(for: issue) }
            if sync.needsNewerApp { return "Some notes were written by a newer version of As Told. Update to see them." }
            if sync.isTransferring { return "Syncing…" }
            if sync.pendingCount > 0 {
                let changes = sync.pendingCount == 1 ? "1 change" : "\(sync.pendingCount) changes"
                return "Saved on this device · \(changes) waiting to sync"
            }
            if let last = sync.lastSynced {
                return "Synced with iCloud · \(last.formatted(.relative(presentation: .named)))"
            }
            return "Synced with iCloud."
        }
    }

    static func text(for issue: SyncIssue) -> String {
        switch issue {
        case .quotaExceeded: "Your iCloud storage is full. Notes are saved on this device and sync when there's space."
        case .networkUnavailable: "Waiting for a network connection. Notes are saved on this device."
        case .notAuthenticated: "Sign in to iCloud to keep syncing. Notes are saved on this device."
        case .newerAppVersionNeeded: "Update As Told to keep syncing. Notes are saved on this device."
        case .serviceUnavailable: "iCloud is busy. Sync retries on its own; notes are saved on this device."
        case .couldNotSaveLocally: "Changes from iCloud couldn't be saved on this device. Your notes here are unchanged; sync will try again."
        case .other(let code): "Sync couldn't finish (code \(code)). Notes are saved on this device."
        }
    }

    private var settingsAppName: String {
        #if os(macOS)
        "System Settings"
        #else
        "Settings"
        #endif
    }
}

private enum SyncChoice: Identifiable {
    case enable
    case account
    case reupload

    var id: String {
        switch self {
        case .enable: "enable"
        case .account: "account"
        case .reupload: "reupload"
        }
    }

    static var deviceName: String {
        #if os(macOS)
        "this Mac"
        #else
        "this iPhone"
        #endif
    }

    static var settingsAppName: String {
        #if os(macOS)
        "System Settings"
        #else
        "Settings"
        #endif
    }

    var title: String { "Sync with iCloud?" }

    var confirmTitle: String {
        switch self {
        case .enable: "Turn On iCloud Sync"
        case .account: "Sync With This Account"
        case .reupload: "Upload Again"
        }
    }

    var sections: [(String, [(String, String)])] {
        let device = Self.deviceName
        switch self {
        case .enable:
            return [
                ("How it works", [
                    ("No sign-up", "As Told has no account."),
                    ("Your Apple Account", "The one already signed in to iCloud on \(device)."),
                    ("Not signed in", "Sign in to iCloud in \(Self.settingsAppName). As Told never asks for a password.")
                ]),
                ("What happens", [
                    ("Your notes", "Copied to your private iCloud."),
                    ("Other devices", "Stay in step on the same Apple Account."),
                    ("Turning sync off", "Keeps every note on \(device).")
                ])
            ]
        case .account:
            return [
                ("How it works", [
                    ("A different Apple Account", "The one signed in now is not the one this library used."),
                    ("Your notes", "They stay on \(device) either way.")
                ]),
                ("What happens", [
                    ("If you continue", "Every note on \(device) is uploaded to the account signed in now."),
                    ("Previous account", "Notes that came from it are included.")
                ])
            ]
        case .reupload:
            return [
                ("How it works", [
                    ("Removed from iCloud", "As Told's copy in iCloud is gone."),
                    ("Your notes", "They stay on \(device).")
                ]),
                ("What happens", [
                    ("If you continue", "Every note on \(device) is uploaded again.")
                ])
            ]
        }
    }
}

private struct SyncChoicePresentation: ViewModifier {
    @Binding var choice: SyncChoice?
    var sync: SyncController

    func body(content: Content) -> some View {
        #if os(iOS)
        content.fullScreenCover(item: $choice) { choice in
            SyncChoiceSheet(choice: choice) { Task { await run(choice) } }
        }
        #else
        content.sheet(item: $choice) { choice in
            SyncChoiceSheet(choice: choice) { Task { await run(choice) } }
        }
        #endif
    }

    private func run(_ choice: SyncChoice) async {
        switch choice {
        case .enable: await sync.enable()
        case .account: await sync.useCurrentAccount()
        case .reupload: await sync.uploadLibraryAgain()
        }
    }
}

private struct SyncChoiceSheet: View {
    @Environment(\.dismiss) private var dismiss
    let choice: SyncChoice
    var onConfirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Text(choice.title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.ds.textPrimary)
                HStack {
                    Button("Cancel") { dismiss() }
                        .font(.body)
                        .foregroundStyle(Color.ds.textPrimary)
                    Spacer()
                    Button {
                        onConfirm()
                        dismiss()
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Color.ds.iconCompose)
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(choice.confirmTitle)
                    .accessibilityIdentifier("icloud-sync-confirm")
                }
            }
            .padding(.horizontal, DSSpacing.s6)
            .padding(.top, DSSpacing.s3)
            .padding(.bottom, DSSpacing.s8)

            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.s8) {
                    ForEach(Array(choice.sections.enumerated()), id: \.offset) { index, section in
                        VStack(alignment: .leading, spacing: DSSpacing.s4) {
                            LibrarySectionHeader(
                                title: section.0,
                                tint: index == 0 ? Color.ds.iconCalendar : Color.ds.iconCompose
                            )
                            .padding(.horizontal, DSSpacing.s6)
                            ForEach(Array(section.1.enumerated()), id: \.offset) { _, row in
                                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                                    Text(row.0)
                                        .font(.ds.noteTitle)
                                        .foregroundStyle(Color.ds.textPrimary)
                                    Text(row.1)
                                        .font(.ds.noteBody)
                                        .foregroundStyle(Color.ds.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.horizontal, DSSpacing.s6)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, DSSpacing.s6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.ds.groupedCanvas.ignoresSafeArea())
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 520)
        #endif
    }
}

/// What a conflict copy says about itself. The words of the note are never altered to mark it,
/// and no title is invented (`docs/m5.0-icloud-sync-design.md` §5).
///
/// Keep Both clears the marker and leaves the note. Delete This Copy is the ordinary soft delete,
/// with Undo owned by the screen that presented the note.
struct ConflictCopyNotice: View {
    var onKeepBoth: () -> Void
    var onDeleteCopy: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            Text("Another version from another device")
                .font(.ds.caption)
                .foregroundStyle(Color.ds.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: DSSpacing.s4) {
                Button("Keep Both", action: onKeepBoth)
                    .accessibilityHint("Keeps this version as its own note")
                Button("Delete This Copy", role: .destructive, action: onDeleteCopy)
                    .accessibilityHint("Removes this version. The other version stays.")
            }
            .font(.ds.caption)
            .buttonStyle(.borderless)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("conflict-copy-notice")
    }
}
