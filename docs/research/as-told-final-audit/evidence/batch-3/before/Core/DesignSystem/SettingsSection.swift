import SwiftUI

/// An SF Symbol on a soft square of its own tint — the one icon treatment both apps share: Mac sidebar
/// rows and page headers, and the Settings sections on iPhone and Mac.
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

/// The Settings sections, named and coloured once so iPhone and Mac can't drift apart. Colours are
/// the four shared `Icon*` tokens — never new ones.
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

    var symbol: String {
        switch self {
        case .appearance: "circle.lefthalf.filled"
        case .lock: "lock.fill"
        case .voice: "mic.fill"
        case .iCloud: "icloud.fill"
        case .about: "info.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .appearance, .iCloud: Color.ds.iconCompose
        case .lock: Color.ds.iconProfile
        case .voice: Color.ds.iconVoice
        case .about: Color.ds.iconCalendar
        }
    }
}

/// A Settings section's label: its filled tile and the library's tracked capitals, the same on both
/// platforms. Sizes follow each platform's type scale.
struct SettingsSectionHeader: View {
    let kind: SettingsSectionKind

    #if os(macOS)
    private let tileSize: CGFloat = 20
    private let fontSize: CGFloat = 11
    private let tracking: CGFloat = 0.9
    #else
    private let tileSize: CGFloat = 26
    private let fontSize: CGFloat = 15
    private let tracking: CGFloat = 1.2
    #endif

    var body: some View {
        HStack(spacing: DSSpacing.s2) {
            IconTile(symbol: kind.symbol, tint: kind.tint, size: tileSize, filled: true)
            Text(kind.title)
                .font(.system(size: fontSize, weight: .semibold))
                .tracking(tracking)
                .textCase(.uppercase)
                .foregroundStyle(Color.ds.textPrimary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The hairline between Settings rows.
struct SettingsSeparator: View {
    var body: some View {
        Rectangle().fill(Color.ds.textTertiary.opacity(0.12)).frame(height: 0.5)
    }
}
