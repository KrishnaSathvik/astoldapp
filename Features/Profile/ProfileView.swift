import SwiftUI

/// Profile — the top-level "you" screen in As Told's Quiet Editorial style (warm canvas, chromeless
/// rows, no iOS cards). Holds an optional name and Settings / About / Rating.
struct ProfileView: View {
    @Bindable var lock: AppLockModel
    @Environment(ThemeStore.self) private var themeStore
    @AppStorage("profileName") private var name = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.s8) {
                section("Appearance") {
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

                section("Privacy") {
                    ProfileRow(title: "Lock with Face ID") {
                        Toggle("", isOn: Binding(
                            get: { lock.enabled },
                            set: { on in
                                if on { Task { _ = await lock.enable() } } else { lock.disable() }
                            }
                        ))
                        .labelsHidden()
                    }
                }

                section("Voice") {
                    NavigationLink { PrivacyView() } label: {
                        ProfileRow(title: "Transcription & privacy") { Chevron() }
                    }
                    .buttonStyle(.plain)
                }

                section("iCloud Sync") {
                    ProfileRow(title: "iCloud Sync") {
                        Text("Coming later")
                            .font(.ds.preview)
                            .foregroundStyle(Color.ds.textTertiary)
                    }
                    Text("Optional private sync is not available yet. Your notes stay on this device.")
                        .font(.ds.caption)
                        .foregroundStyle(Color.ds.textSecondary)
                        .padding(.top, DSSpacing.s1)
                }

                section("Data") {
                    Text("Notes stay on this device. Export and restore arrive in a later update.")
                        .font(.ds.caption)
                        .foregroundStyle(Color.ds.textSecondary)
                }

                section("About") {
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

                // Optional local preference only — never an account wall.
                section("Optional") {
                    TextField("Display name", text: $name)
                        .font(.ds.editorBody)
                        .foregroundStyle(Color.ds.textPrimary)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done)
                        .accessibilityLabel("Display name, optional")
                    Text("Stored on this device. As Told does not require an account.")
                        .font(.ds.caption)
                        .foregroundStyle(Color.ds.textTertiary)
                        .padding(.top, DSSpacing.s1)
                }

                Spacer(minLength: DSSpacing.s10)
            }
            .padding(.horizontal, DSSpacing.screenH)
            .padding(.top, DSSpacing.s5)
        }
        .scrollIndicators(.hidden)
        .background(Color.ds.groupedCanvas.ignoresSafeArea())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: Section helpers

    @ViewBuilder private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            Text(title.uppercased())
                .font(.ds.dateLabel)
                .foregroundStyle(Color.ds.textTertiary)
                .padding(.bottom, DSSpacing.s1)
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

private struct Separator: View {
    var body: some View {
        Rectangle().fill(Color.ds.textTertiary.opacity(0.12)).frame(height: 0.5)
    }
}
