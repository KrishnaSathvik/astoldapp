import Testing
import SwiftUI
import UIKit
@testable import Yourly

/// Renders the shared components to PNG for before/after review (Phase B2). It writes evidence, it
/// asserts nothing about pixels, and it only runs when asked:
///
///     TEST_RUNNER_B2_RENDER_PHASE=before xcodebuild test … -only-testing:YourlyTests/ComponentRenderEvidence
///
/// Output: docs/research/as-told-design-audit/evidence/b2/components/<phase>/<name>-<variant>.png.
/// Demo strings only — no note content.
@MainActor
struct ComponentRenderEvidence {
    nonisolated static let phase = ProcessInfo.processInfo.environment["B2_RENDER_PHASE"]

    enum Variant: String, CaseIterable {
        case light, dark, ax5
        var scheme: ColorScheme { self == .dark ? .dark : .light }
        var typeSize: DynamicTypeSize { self == .ax5 ? .accessibility5 : .large }
    }

    @Test(.enabled(if: phase != nil))
    func renderSharedComponents() throws {
        let samples: [(String, AnyView)] = [
            ("section-headers", AnyView(sectionHeaders)),
            ("undo-banner", AnyView(UndoBanner(onUndo: {}))),
            ("save-failure-banner", AnyView(SaveFailureBanner(retry: {}))),
            ("settings-header", AnyView(
                VStack(alignment: .leading, spacing: DSSpacing.s4) {
                    SettingsSectionHeader(kind: .appearance)
                    SettingsSectionHeader(kind: .lock)
                }
                .padding(.horizontal, DSSpacing.screenH)
            )),
            ("sheet-header", AnyView(
                VStack(spacing: DSSpacing.s4) {
                    DSSheetHeader(title: "New Folder", onCancel: {},
                                  confirm: .init(accessibilityLabel: "Create folder", identifier: "a",
                                                 isEnabled: true, action: {}))
                    DSSheetHeader(title: "New Folder", onCancel: {},
                                  confirm: .init(accessibilityLabel: "Create folder", identifier: "b",
                                                 isEnabled: false, action: {}))
                    DSSheetHeader(title: "Move to Folder", onCancel: {})
                }
            )),
            ("buttons", AnyView(buttons)),
            ("settings-rows", AnyView(
                VStack(alignment: .leading, spacing: DSSpacing.s2) {
                    SettingsSectionHeader(kind: .about)
                    SettingsRow(title: "Privacy") { Image(systemName: "chevron.right") }
                    SettingsSeparator()
                    SettingsRow(title: "Version") {
                        Text("1.4").font(.ds.preview).foregroundStyle(Color.ds.textSecondary)
                    }
                }
                .padding(.horizontal, DSSpacing.screenH)
            )),
        ]
        let dir = try Self.outputDirectory()
        for (name, view) in samples {
            for variant in Variant.allCases {
                let url = dir.appending(path: "\(name)-\(variant.rawValue).png")
                try Self.render(view, variant: variant, to: url)
            }
        }
    }

    private var sectionHeaders: some View {
        VStack(alignment: .leading, spacing: 0) {
            DSSectionHeader("Folders")
            Text("Garden").font(.ds.noteTitle).foregroundStyle(Color.ds.textPrimary)
            DSSectionHeader("Notes")
            Text("Basil inside before the frost").font(.ds.noteTitle).foregroundStyle(Color.ds.textPrimary)
        }
        .padding(.horizontal, DSSpacing.screenH)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Every action role, enabled and disabled. (Pressed states can't be rendered outside a touch.)
    private var buttons: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            Button("Continue") {}.buttonStyle(DSPrimaryButtonStyle(fillsWidth: true))
            Button("Continue") {}.buttonStyle(DSPrimaryButtonStyle(fillsWidth: true)).disabled(true)
            HStack {
                Button("Select All") {}.buttonStyle(DSTextButtonStyle())
                Button("Undo") {}.buttonStyle(DSTextButtonStyle())
                Spacer()
                Button("Delete", role: .destructive) {}.buttonStyle(DSTextButtonStyle())
                Button("Delete", role: .destructive) {}.buttonStyle(DSTextButtonStyle()).disabled(true)
            }
            HStack(spacing: DSSpacing.s4) {
                Button {} label: { Image(systemName: "calendar") }
                    .buttonStyle(DSIconButtonStyle(tint: Color.ds.iconCalendar))
                Button {} label: { Image(systemName: "square.and.pencil") }
                    .buttonStyle(DSIconButtonStyle(tint: Color.ds.iconCompose))
                Button {} label: { Image(systemName: "mic") }
                    .buttonStyle(DSIconButtonStyle(tint: Color.ds.iconVoice))
                Button {} label: { Image(systemName: "ellipsis") }
                    .buttonStyle(DSIconButtonStyle())
                Button {} label: { Image(systemName: "checkmark") }
                    .buttonStyle(DSIconButtonStyle(tint: Color.ds.iconCompose)).disabled(true)
            }
        }
        .padding(.horizontal, DSSpacing.screenH)
    }

    // MARK: Rendering

    static func render(_ view: AnyView, variant: Variant, to url: URL) throws {
        let framed = view
            .padding(.vertical, DSSpacing.s4)
            .frame(width: 393)
            .background(Color.ds.groupedCanvas)
            .environment(\.colorScheme, variant.scheme)
            .environment(\.dynamicTypeSize, variant.typeSize)
        let renderer = ImageRenderer(content: framed)
        renderer.scale = 3
        let image = try #require(renderer.uiImage, "nothing rendered for \(url.lastPathComponent)")
        let data = try #require(image.pngData())
        try data.write(to: url)
    }

    static func outputDirectory() throws -> URL {
        let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let dir = repo.appending(path: "docs/research/as-told-design-audit/evidence/b2/components/\(phase ?? "unset")")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
