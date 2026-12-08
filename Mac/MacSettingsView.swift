import AppKit
import SwiftUI

/// Mac Settings, in the workspace — the iPhone's Settings (`ProfileView`), section for section: your
/// name, then Appearance › Theme, Lock, iCloud, About. Nothing the iPhone doesn't have.
///
/// The name is optional and stays on this Mac (`profileName`, as on iPhone); As Told has no account.
/// Device housekeeping — Forget This Mac — is in the app menu (`MacForgetThisMac`), not here.
struct MacSettingsPane: View {
    @Environment(ThemeStore.self) private var themeStore
    @Environment(AppLockModel.self) private var lock
    @AppStorage("profileName") private var name = ""
    @State private var showingAbout = false

    var body: some View {
        // Laid out like the iPhone's Settings: sentence-case labels over chromeless rows and hairlines. Not
        // a grouped `Form` — on the Mac that caps its own width and centres inside the page, so it
        // never shares an edge with the header or the other pages.
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.s8) {
                profileHeader
                    .padding(.bottom, MacPage.headerSpacing - DSSpacing.s8)

                MacSettingsSection(kind: .appearance) {
                    HStack {
                        Text("Theme")
                        Spacer(minLength: DSSpacing.s4)
                        Picker("Theme", selection: Bindable(themeStore).theme) {
                            ForEach(AppTheme.allCases) { theme in
                                Text(theme.title).tag(theme)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .fixedSize()
                        .accessibilityIdentifier("mac-settings-appearance")
                    }
                }

                MacSettingsSection(kind: .lock) {
                    HStack {
                        Text(AppLockCopy.title)
                        Spacer(minLength: DSSpacing.s4)
                        Toggle(AppLockCopy.title, isOn: Binding(
                            get: { lock.enabled },
                            set: { on in
                                if on { Task { _ = await lock.enable() } } else { lock.disable() }
                            }
                        ))
                        .labelsHidden()
                        .tint(Color.ds.switchOn)
                        .accessibilityIdentifier("mac-settings-lock")
                    }
                }

                MacSettingsSection(kind: .iCloud) {
                    ICloudSyncSettings()
                }

                MacSettingsSection(kind: .about) {
                    Button { showingAbout = true } label: {
                        MacSettingsLinkRow(title: "What is As Told")
                    }
                    .buttonStyle(MacRowPressStyle())
                    Link(destination: Self.privacyPolicy) {
                        MacSettingsLinkRow(title: "Privacy", external: true)
                    }
                    .buttonStyle(MacRowPressStyle())
                    .accessibilityHint("Opens the privacy policy in your browser")
                    MacSettingsValueRow(label: "Version", value: Self.version)
                }
            }
            .padding(.horizontal, MacPage.horizontalPadding)
            .padding(.top, MacPage.topPadding)
            .padding(.bottom, DSSpacing.s10)
            .frame(maxWidth: MacPage.maxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Color.ds.canvas)
        .sheet(isPresented: $showingAbout) { MacAboutSheet() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mac-settings")
    }

    /// Where the iPhone shows its avatar and name: the same avatar, and the name as the page's title.
    private var profileHeader: some View {
        HStack(alignment: .center, spacing: DSSpacing.s4) {
            ProfileAvatar(name: name, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                TextField("Your name", text: $name)
                    .textFieldStyle(.plain)
                    .font(.ds.pageTitle)
                    .foregroundStyle(Color.ds.textPrimary)
                    .accessibilityLabel("Display name, optional")
                Text("Stored on this Mac. As Told does not require an account.")
                    .font(.body)
                    .foregroundStyle(Color.ds.textSecondary)
            }
        }
    }

    /// The same hosted policy the iPhone links to (`AppLinks.privacyPolicy`, iOS-only).
    private static let privacyPolicy = URL(string: "https://www.astold.app/privacy")!

    /// The marketing version alone, as the iPhone shows it.
    private static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }
}

/// A row that goes somewhere: its title, and the iPhone's chevron.
private struct MacSettingsLinkRow: View {
    let title: String
    var external = false

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            SettingsChevron(external: external)
        }
        .contentShape(Rectangle())
    }
}

/// "What is As Told", in the words of the iPhone's `AboutView`.
private struct MacAboutSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: DSSpacing.s5) {
            AppMark()
            Text("Write it. Say it. Keep it.")
                .font(.system(size: 20, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
                .foregroundStyle(Color.ds.textPrimary)
            Text("A quiet place for anything you want to put into words — write it, say it, shape it your way. No account. No noise. Your notes stay on your device.")
                .font(.body)
                .foregroundStyle(Color.ds.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Done") { dismiss() }
                .keyboardShortcut(.defaultAction)
                .padding(.top, DSSpacing.s2)
        }
        .padding(DSSpacing.s8)
        .frame(width: 400)
        .background(Color.ds.canvas)
    }
}

/// Forget This Mac, from the app menu. It frees this Mac's voice setup so another Mac on the same
/// Apple Account can use voice (`docs/m4.0-mac-voice-security.md` §5a). Housekeeping, so it lives in
/// the menu rather than in Settings, which now matches the iPhone's.
enum MacForgetThisMac {
    static var isAvailable: Bool { MacTranscriptionConfig.canForgetThisMac }

    @MainActor
    static func run() {
        let ask = NSAlert()
        ask.messageText = "Forget This Mac for Voice?"
        ask.informativeText = "Use this only if another Mac needs this one's place for voice. Voice sets itself up again the next time you record here."
        ask.addButton(withTitle: "Forget This Mac")
        ask.addButton(withTitle: "Cancel")
        guard ask.runModal() == .alertFirstButtonReturn else { return }
        Task { @MainActor in
            let done = NSAlert()
            do {
                try await MacTranscriptionConfig.forgetThisMac()
                done.messageText = "This Mac's voice setup was removed."
            } catch {
                done.messageText = "Couldn't reach the transcription service."
                done.informativeText = "Try again when you're online."
            }
            done.runModal()
        }
    }
}

/// One Settings group, as the iPhone draws it: the shared tiled capitals, then chromeless rows with
/// hairlines between them, then an optional footnote. No card.
private struct MacSettingsSection<Content: View>: View {
    let kind: SettingsSectionKind
    var footer: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        // B6 rhythm: the label sits `sectionLabelBottom` (8) above its rows, as on iPhone (B4); the
        // page's 32-pt section spacing does the separating.
        VStack(alignment: .leading, spacing: DSSpacing.sectionLabelBottom) {
            SettingsSectionHeader(kind: kind)
            VStack(alignment: .leading, spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                        if index > 0 { SettingsSeparator() }
                        row
                            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                            .padding(.vertical, DSSpacing.s1)
                    }
                }
            }
            .font(.body)
            .foregroundStyle(Color.ds.textPrimary)
            // Outside a Form a Mac toggle is a checkbox; these are switches, at the size a Form draws.
            .toggleStyle(.switch)
            .controlSize(.small)
            if let footer {
                Text(footer)
                    .settingsFootnote()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A label on the left, its value on the right — what `LabeledContent` draws inside a `Form`.
private struct MacSettingsValueRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
            Spacer(minLength: DSSpacing.s4)
            Text(value)
                .foregroundStyle(Color.ds.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

private extension View {
    func settingsFootnote() -> some View {
        font(.system(size: 12))
            .foregroundStyle(Color.ds.textSecondary)
    }
}
