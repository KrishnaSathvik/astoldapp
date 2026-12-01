import Testing
import SwiftUI
import UIKit
@testable import Yourly

/// B2 component contracts, measured by laying the real components out (ImageRenderer reports the
/// size SwiftUI chose). Targets are checked at the *smallest* type size, where a short label is most
/// likely to shrink below 44 pt. Standards: PHASE_B2_COMPONENTS.md.
@MainActor
struct ComponentStandardsTests {
    private func size(_ view: some View, typeSize: DynamicTypeSize = .xSmall) throws -> CGSize {
        let renderer = ImageRenderer(content: view.environment(\.dynamicTypeSize, typeSize))
        renderer.scale = 1
        return try #require(renderer.uiImage).size
    }

    @Test(arguments: ["OK", "Undo", "Retry"])
    func textActionKeepsTheTouchTarget(title: String) throws {
        let measured = try size(Button(title) {}.buttonStyle(DSTextButtonStyle()))
        #expect(measured.width >= DSLayout.touchTarget && measured.height >= DSLayout.touchTarget,
                "\(title): \(measured)")
        let header = try size(Button(title) {}.buttonStyle(DSTextButtonStyle(weight: .header)))
        #expect(header.height >= DSLayout.touchTarget)
    }

    @Test func iconActionKeepsTheTouchTarget() throws {
        let measured = try size(Button {} label: { Image(systemName: "mic") }.buttonStyle(DSIconButtonStyle()))
        #expect(measured.width >= DSLayout.touchTarget && measured.height >= DSLayout.touchTarget)
    }

    @Test func primaryActionMeetsItsHeight() throws {
        let measured = try size(Button("Go") {}.buttonStyle(DSPrimaryButtonStyle()))
        #expect(measured.height >= DSLayout.primaryButtonHeight)
    }

    @Test func sheetHeaderActionsAreFullTargets() throws {
        let header = DSSheetHeader(title: "New Folder", onCancel: {},
                                   confirm: .init(accessibilityLabel: "Create folder", identifier: "x",
                                                  action: {}))
        #expect(try size(header).height >= DSLayout.touchTarget)
    }

    @Test func feedbackBannerActionIsAFullTarget() throws {
        let banner = UndoBanner(onUndo: {}).frame(width: 393)
        #expect(try size(banner).height >= DSLayout.touchTarget)
    }

    @Test func settingsRowIsAFullTarget() throws {
        let row = SettingsRow(title: "Privacy") { Image(systemName: "chevron.right") }.frame(width: 393)
        #expect(try size(row).height >= DSLayout.touchTarget)
    }

    /// The old label was a fixed 15 pt and stayed small at accessibility sizes.
    @Test func sectionHeaderFollowsDynamicType() throws {
        let label = DSSectionHeader("Folders", spacing: .none)
        let regular = try size(label, typeSize: .large)
        let largest = try size(label, typeSize: .accessibility5)
        #expect(largest.height > regular.height * 1.5)
    }

    /// At accessibility sizes the sentence wraps (and the action drops under it) rather than truncating.
    @Test func feedbackBannerWrapsAtAccessibilitySizes() throws {
        let banner = SaveFailureBanner(retry: {}).frame(width: 393)
        let regular = try size(banner, typeSize: .large)
        let largest = try size(banner, typeSize: .accessibility5)
        #expect(largest.height > regular.height * 2)
    }
}
