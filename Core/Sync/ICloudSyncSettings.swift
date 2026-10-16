import SwiftUI

/// The iCloud Sync section of Settings, the same on iPhone and Mac. Functional, minimal styling; the
/// final visual pass is M7.
///
/// Turning sync on is the moment notes leave the device, so it is confirmed in words first. Turning it
/// off never deletes anything, and says so.
struct ICloudSyncSettings: View {
    @Environment(SyncController.self) private var sync
    @State private var confirmingEnable = false
    @State private var confirmingAccount = false
    @State private var confirmingReupload = false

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
                        if on { confirmingEnable = true } else { sync.disable() }
                    }
                ))
                .labelsHidden()
                .disabled(!SyncController.isBuiltWithICloud)
                .accessibilityHint("Keeps your notes and projects in step across devices signed in to your Apple Account")
            }
            .padding(.vertical, DSSpacing.s1)

            Text(statusText)
                .font(.ds.caption)
                .foregroundStyle(Color.ds.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("icloud-sync-status")

            action
        }
        .confirmationDialog("Sync with iCloud?", isPresented: $confirmingEnable, titleVisibility: .visible) {
            Button("Turn On iCloud Sync") { Task { await sync.enable() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your notes and projects will be copied to your private iCloud and kept in step with your other devices on the same Apple Account. Turning sync off later keeps every note on this device.")
        }
        .confirmationDialog("Sync with the account now signed in?", isPresented: $confirmingAccount,
                            titleVisibility: .visible) {
            Button("Sync With This Account") { Task { await sync.useCurrentAccount() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every note on this device, including notes that came from the previous iCloud account, will be uploaded to the iCloud account signed in now.")
        }
        .confirmationDialog("Upload this library to iCloud again?", isPresented: $confirmingReupload,
                            titleVisibility: .visible) {
            Button("Upload Again") { Task { await sync.uploadLibraryAgain() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("As Told's data was removed from iCloud. Every note on this device will be uploaded again.")
        }
    }

    @ViewBuilder private var action: some View {
        switch sync.phase {
        case .differentAccount:
            Button("Sync With This Account…") { confirmingAccount = true }
        case .iCloudDataRemoved:
            Button("Upload Library Again…") { confirmingReupload = true }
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
                return "Notes are stored on this device only. iCloud sync isn't set up in this build yet."
            }
            return "Notes are stored on this device only."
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
