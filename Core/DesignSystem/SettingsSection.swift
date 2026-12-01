import SwiftUI

/// An SF Symbol on a soft square of its own tint — Mac sidebar rows and page headers (`MacIconTile`).
/// iPhone and Mac Settings no longer use it (B4).
struct IconTile: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 24
    var filled: Bool = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(filled ? Color.ds.canvas : tint)
            .frame(width: size, height: size)
            .background(
                filled ? tint : tint.opacity(0.14),
                in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            )
            .accessibilityHidden(true)
    }
}

/// The Settings sections, named once so iPhone and Mac can't drift apart.
///
/// B4: sections carry no symbol or tint any more. The filled tile they used to draw was decoration in
/// an accent colour, which the accent policy forbids (RULES.md §4); `IconTile` itself stays for the
/// Mac sidebar, whose tiles are B6 work.
enum SettingsSectionKind {
    case appearance, lock, voice, iCloud, about

    var title: String {
        switch self {
        case .appearance: "Appearance"
        case .lock: "Lock"
        case .voice: "Voice"
        case .iCloud: "iCloud"
        case .about: "About"
        }
    }
}

/// A Settings section's label, the same on both platforms: the shared `DSSectionHeader` — sentence
/// case, neutral ink, Dynamic Type, a VoiceOver heading — and nothing beside it (B4: no tile).
struct SettingsSectionHeader: View {
    let kind: SettingsSectionKind

    var body: some View {
        DSSectionHeader(kind.title, spacing: .none)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One Settings row on iPhone: a `body` label leading and an accessory trailing (value in
/// `textSecondary`, a chevron, or a control), chromeless — no card, no tile. At least 44 pt tall, so
/// a row that navigates is a full touch target (it was 36 before B2). Mac rows are laid out by
/// `MacSettingsSection`, which supplies its own denser rhythm.
struct SettingsRow<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            // At accessibility sizes the value goes under the label (B4) instead of squeezing beside
            // it one word per line ("Use / device / settings" at AX5).
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    label
                    trailing()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, DSSpacing.s2)
            } else {
                HStack(spacing: DSSpacing.s3) {
                    label
                    Spacer()
                    trailing()
                }
            }
        }
        .frame(minHeight: DSLayout.touchTarget)
        .contentShape(Rectangle())
    }

    private var label: some View {
        Text(title)
            .font(.ds.editorBody)
            .foregroundStyle(Color.ds.textPrimary)
    }
}

/// The trailing navigation glyph. `textSecondary`, not the legacy tertiary grey (2.5:1), and hidden
/// from VoiceOver: the row's button trait already says it goes somewhere.
struct SettingsChevron: View {
    var external = false

    var body: some View {
        Image(systemName: external ? "arrow.up.right" : "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.ds.textSecondary)
            .accessibilityHidden(true)
    }
}

/// The hairline between Settings rows: the `separator` role, so Increase Contrast strengthens it.
struct SettingsSeparator: View {
    var body: some View {
        Rectangle().fill(Color.ds.separator).frame(height: DSLayout.hairline)
    }
}
