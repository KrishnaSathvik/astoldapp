import SwiftUI

/// Profile — the top-level "you" screen in As Told's Quiet Editorial style (warm canvas, chromeless
/// rows, no iOS cards). Holds an optional name and Settings / About / Rating.
struct ProfileView: View {
    @Bindable var lock: AppLockModel
    @Environment(ThemeStore.self) private var themeStore
    @AppStorage("profileName") private var name = ""
    @State private var choosingCode = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.s8) {
                VStack(spacing: DSSpacing.s3) {
                    ProfileAvatar(name: name, size: 72)
                    TextField("Your name", text: $name)
                        .font(.ds.groupTitle)
                        .foregroundStyle(Color.ds.textPrimary)
                        .multilineTextAlignment(.center)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done)
                        .accessibilityLabel("Display name, optional")
                    Text("Stored on this device. As Told does not require an account.")
                        .font(.ds.caption)
                        .foregroundStyle(Color.ds.textTertiary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, DSSpacing.s2)

                section(.appearance) {
                    NavigationLink { ThemeView() } label: {
                        ProfileRow(title: "Theme") {
                            HStack(spacing: DSSpacing.s2) {
                                Text(themeStore.theme.title)
                                    .font(.ds.preview)
                                    .foregroundStyle(Color.ds.textSecondary)
                                Chevron()
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }

                section(.lock) {
                    ProfileRow(title: AppLockCopy.title) {
                        Toggle("", isOn: Binding(
                            get: { lock.enabled },
                            set: { on in
                                if on {
                                    if lock.usesDeviceAuthentication {
                                        Task { _ = await lock.enable() }
                                    } else {
                                        choosingCode = true
                                    }
                                } else {
                                    lock.disable()
                                }
                            }
                        ))
                        .labelsHidden()
                    }
                }

                section(.iCloud) {
                    ICloudSyncSettings()
                    RecentlyDeletedNotes()
                }

                section(.about) {
                    NavigationLink { AboutView() } label: {
                        ProfileRow(title: "What is As Told") { Chevron() }
                    }
                    .buttonStyle(.plain)
                    Separator()
                    NavigationLink { PrivacyView() } label: {
                        ProfileRow(title: "Privacy") { Chevron() }
                    }
                    .buttonStyle(.plain)
                    Separator()
                    // A link to the listing's review sheet, not `requestReview()`. SwiftUI's
                    // review action is a *system* prompt: Apple rate-limits it and may show
                    // nothing at all, which makes a row someone deliberately tapped look broken.
                    // The write-review deep link always opens something.
                    Link(destination: AppLinks.writeReview) {
                        ProfileRow(title: "Rate As Told") { Chevron() }
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the App Store to write a review")
                    Separator()
                    ProfileRow(title: "Version") {
                        Text(appVersion).font(.ds.preview).foregroundStyle(Color.ds.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Version \(appVersion)")
                }

                Spacer(minLength: DSSpacing.s10)
            }
            .padding(.horizontal, DSSpacing.screenH)
            .padding(.top, DSSpacing.s5)
        }
        .scrollIndicators(.hidden)
        .libraryPage()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .fullScreenCover(isPresented: $choosingCode) {
            ChosenCodeSetup(showsCancel: true, onCancel: { choosingCode = false }) { code in
                let saved = lock.enable(withPasscode: code)
                if saved { choosingCode = false }
                return saved
            }
        }
    }

    // MARK: Section helpers

    @ViewBuilder private func section<Content: View>(_ kind: SettingsSectionKind, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            // The same tile-and-capitals label the Mac's Settings uses (`SettingsSectionHeader`).
            SettingsSectionHeader(kind: kind)
                .padding(.top, DSSpacing.s4)
                .padding(.bottom, DSSpacing.s2)
            content()
        }
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }
}

/// A chromeless profile row: leading title (optional icon) + trailing accessory.
private struct ProfileRow<Trailing: View>: View {
    let title: String
    var systemImage: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: DSSpacing.s3) {
            if let systemImage {
                Image(systemName: systemImage).foregroundStyle(Color.ds.accent)
            }
            Text(title)
                .font(.ds.editorBody)
                .foregroundStyle(Color.ds.textPrimary)
            Spacer()
            trailing()
        }
        .frame(minHeight: 36)
        .contentShape(Rectangle())
    }
}

private struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.ds.textTertiary)
    }
}

private typealias Separator = SettingsSeparator
