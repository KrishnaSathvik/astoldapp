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
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: DSSpacing.s3) {
                    ProfileAvatar(name: name, size: 72)
                    // An explicit prompt in `textSecondary` (B4): the system placeholder grey is ~2.5:1.
                    TextField("Your name", text: $name,
                              prompt: Text("Your name").foregroundStyle(Color.ds.textSecondary))
                        .font(.ds.groupTitle)
                        .foregroundStyle(Color.ds.textPrimary)
                        .multilineTextAlignment(.center)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done)
                        .accessibilityLabel("Display name, optional")
                    Text("Stored on this device. As Told does not require an account.")
                        .font(.ds.caption)
                        .foregroundStyle(Color.ds.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)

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
                    .buttonStyle(DSRowPressStyle())
                }

                section(.lock) {
                    // A real label (B4): VoiceOver reads "App Lock, switch", and the whole row is the
                    // control. The binding is unchanged — turning it on still goes through `enable()`
                    // or code setup, and off through `disable()`.
                    Toggle(isOn: Binding(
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
                    )) {
                        // The 44-pt height is on the label, inside the control, so the switch's own
                        // accessibility frame — the thing a finger and VoiceOver hit — is the full row.
                        Text(AppLockCopy.title)
                            .font(.ds.editorBody)
                            .foregroundStyle(Color.ds.textPrimary)
                            .frame(minHeight: DSLayout.touchTarget)
                    }
                    .tint(Color.ds.accent)
                    .accessibilityIdentifier("settings-app-lock")
                }

                section(.iCloud) {
                    ICloudSyncSettings()
                    RecentlyDeletedNotes()
                }

                section(.about) {
                    NavigationLink { AboutView() } label: {
                        ProfileRow(title: "What is As Told") { Chevron() }
                    }
                    .buttonStyle(DSRowPressStyle())
                    Separator()
                    NavigationLink { PrivacyView() } label: {
                        ProfileRow(title: "Privacy") { Chevron() }
                    }
                    .buttonStyle(DSRowPressStyle())
                    Separator()
                    // A link to the listing's review sheet, not `requestReview()`. SwiftUI's
                    // review action is a *system* prompt: Apple rate-limits it and may show
                    // nothing at all, which makes a row someone deliberately tapped look broken.
                    // The write-review deep link always opens something.
                    Link(destination: AppLinks.writeReview) {
                        ProfileRow(title: "Rate As Told") { Chevron(external: true) }
                    }
                    .buttonStyle(DSRowPressStyle())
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

    /// One rhythm for every section (B4): 32 pt above the label, 8 below it, then rows that touch
    /// their hairlines — the row's own 44-pt height is the spacing. It was 48 above and a further 8
    /// around every hairline, so rows in a section floated apart and sections drifted.
    @ViewBuilder private func section<Content: View>(_ kind: SettingsSectionKind, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // The same label the Mac's Settings uses (`SettingsSectionHeader`).
            SettingsSectionHeader(kind: kind)
                .padding(.top, DSSpacing.s8)
                .padding(.bottom, DSSpacing.sectionLabelBottom)
            content()
        }
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }
}

/// The shared Settings row (Core/DesignSystem/SettingsSection.swift). Nothing here used the old
/// leading-icon option.
private typealias ProfileRow = SettingsRow

private typealias Chevron = SettingsChevron

private typealias Separator = SettingsSeparator
