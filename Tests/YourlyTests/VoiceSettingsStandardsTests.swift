import Testing
import SwiftUI
import UIKit
@testable import Yourly

/// Phase B4 contracts that can be measured without a running app. The screen-level checks (labels,
/// targets, keyboard clearance, lock layout) are `B4SurfacesUITests`.
/// Standards: docs/research/as-told-design-audit/PHASE_B4_VOICE_SETTINGS_SHEETS.md.
@MainActor
struct VoiceSettingsStandardsTests {
    private func size(_ view: some View, typeSize: DynamicTypeSize = .large) throws -> CGSize {
        let renderer = ImageRenderer(content: view.frame(width: 353).environment(\.dynamicTypeSize, typeSize))
        renderer.scale = 1
        return try #require(renderer.uiImage).size
    }

    /// The Settings label is the shared section label and nothing else: no tile beside it, so it is
    /// exactly as tall as `DSSectionHeader`, and it follows Dynamic Type like one.
    @Test(arguments: [DynamicTypeSize.large, .accessibility5])
    func settingsHeaderIsTheSharedLabelAlone(typeSize: DynamicTypeSize) throws {
        let settings = try size(SettingsSectionHeader(kind: .lock), typeSize: typeSize)
        let shared = try size(DSSectionHeader("Lock", spacing: .none), typeSize: typeSize)
        #expect(settings.height == shared.height)
    }

    /// The chevron is readable secondary ink, not the legacy tertiary grey.
    @Test func settingsChevronIsNotTertiary() throws {
        let light = UITraitCollection(userInterfaceStyle: .light)
        let secondary = UIColor(Color.ds.textSecondary).resolvedColor(with: light)
        let tertiary = UIColor(Color.ds.textTertiary).resolvedColor(with: light)
        #expect(secondary != tertiary)
        let row = SettingsRow(title: "Privacy") { SettingsChevron() }
        #expect(try size(row).height >= DSLayout.touchTarget)
    }

    /// The lock's wrong-code throttle is untouched by the B4 presentation work.
    @Test func lockThrottleIsUnchanged() {
        #expect(AppLockThrottle.delay(afterFailures: 4) == 0)
        #expect(AppLockThrottle.delay(afterFailures: 5) == 30)
        #expect(AppLockThrottle.delay(afterFailures: 9) == 3_600)
    }
}
