import Testing
import SwiftUI
import UIKit
@testable import Yourly

/// Design-system invariants: semantic tokens exist, geometry stays on the agreed scale, and every
/// text and glyph role clears its WCAG floor on every neutral ground — measured from the shipped
/// asset catalog in Light, Dark, and Increase Contrast, not from numbers copied into a doc.
/// Values and rationale: docs/research/as-told-design-audit/PHASE_B1_DESIGN_FOUNDATION.md.
@MainActor
struct DesignSystemTokenTests {
    @Test func semanticSurfacesAreDistinctTokens() {
        // Equality of Color values is not reliable across asset catalogs; the contract is that
        // each role has a named accessor so call sites never hardcode hex.
        _ = Color.ds.canvas
        _ = Color.ds.groupedCanvas
        _ = Color.ds.surface
        _ = Color.ds.surfaceSubtle
        _ = Color.ds.border
        _ = Color.ds.selection
        _ = Color.ds.textPrimary
        _ = Color.ds.textSecondary
        _ = Color.ds.controlDisabled
        _ = Color.ds.destructive
        _ = Color.ds.calendarAccent
    }

    @Test func everyColorRoleResolvesFromTheAssetCatalog() {
        for name in Palette.allAssetNames {
            #expect(UIColor(named: name, in: Palette.bundle, compatibleWith: nil) != nil, "missing asset \(name)")
        }
        // Removed in B1 as a duplicate of GroupedCanvas.
        #expect(UIColor(named: "Sidebar", in: Palette.bundle, compatibleWith: nil) == nil)
    }

    @Test func spacingFoundationIsFourPointBased() {
        #expect(DSSpacing.s2 == 8)
        #expect(DSSpacing.s4 == 16)
        #expect(DSSpacing.s8 == 32)
        #expect(DSSpacing.screenH == 20)
        #expect(DSSpacing.rowVertical == 12)
        #expect(DSSpacing.readingColumn == 800)
        for value in [DSSpacing.s1, DSSpacing.s2, DSSpacing.s3, DSSpacing.s4, DSSpacing.s5, DSSpacing.s6,
                      DSSpacing.s8, DSSpacing.s10, DSSpacing.s12, DSSpacing.s16] {
            #expect(value.truncatingRemainder(dividingBy: 4) == 0)
        }
    }

    @Test func geometryTokensMatchTheAgreedScale() {
        #expect(DSRadius.control == 6)
        #expect(DSRadius.small == 8)
        #expect(DSRadius.medium == 12)
        #expect(DSRadius.large == 18)
        #expect(DSLayout.touchTarget == 44)
        #expect(DSLayout.headerGlyph < DSLayout.touchTarget)
        #expect(DSLayout.primaryButtonHeight >= DSLayout.touchTarget)
        #expect(DSLayout.macSidebarWidth == 270)   // protected
    }

    @Test func interactionTokensStayRestrained() {
        #expect(DSInteraction.borderWidth == 1)
        #expect(DSInteraction.focusRingWidth == 2)
    }

    @Test func reduceMotionRemovesAnimation() {
        #expect(DSMotion.resolved(DSMotion.standard, reduceMotion: true) == nil)
        #expect(DSMotion.resolved(DSMotion.standard, reduceMotion: false) != nil)
    }

    @Test func themeCasesCoverLightDarkSystem() {
        #expect(AppTheme.allCases.map(\.rawValue) == ["light", "dark", "system"])
    }

    // MARK: Typography

    /// A note's title must never read as its first heading (B1.2).
    @Test func editorTitleIsLargerThanTheFirstHeading() {
        let title = StructuredTextStyle.editorTitleFont().pointSize
        let heading = StructuredTextStyle.headingFont().pointSize
        let body = StructuredTextStyle.bodyFont().pointSize
        #expect(title > heading)
        #expect(title - heading >= 4)
        #expect(heading > body)
    }

    // MARK: Contrast

    /// Text roles: 4.5:1 on every neutral ground, both themes, default and Increase Contrast.
    @Test(arguments: Palette.modes)
    func textRolesClearAAOnEveryGround(mode: Palette.Mode) {
        for text in ["TextPrimary", "TextSecondary", "Link", "Destructive"] {
            for ground in Palette.grounds {
                let ratio = Palette.contrast(text, ground, mode)
                #expect(ratio >= 4.5, "\(text) on \(ground) in \(mode): \(ratio)")
            }
        }
    }

    /// Function accents are glyph-only, so the floor is 3:1 (WCAG 1.4.11), on every ground.
    @Test(arguments: Palette.modes)
    func accentGlyphsClearNonTextContrast(mode: Palette.Mode) {
        for accent in ["IconCalendar", "IconCompose", "IconProfile", "IconVoice", "Accent", "CalendarAccent"] {
            for ground in Palette.grounds {
                let ratio = Palette.contrast(accent, ground, mode)
                #expect(ratio >= 3, "\(accent) on \(ground) in \(mode): \(ratio)")
            }
        }
    }

    /// With Increase Contrast on, even the light-mode sage and terracotta reach text contrast.
    @Test func increaseContrastLiftsLightAccentsToTextContrast() {
        for accent in ["IconCalendar", "IconProfile"] {
            #expect(Palette.contrast(accent, "Canvas", .lightHigh) >= 4.5)
        }
    }

    /// A switch's white knob must stand out from its on track. In dark mode the track used to be
    /// `accent` (#F5F5F5) and the knob vanished into it. White is `Canvas` in light mode and
    /// `TextPrimary` in dark mode.
    @Test func aSwitchKnobIsVisibleOnItsOnTrack() {
        #expect(Palette.contrast("SwitchOn", "Canvas", .light) >= 3)
        #expect(Palette.contrast("SwitchOn", "TextPrimary", .dark) >= 3)
        // And the on track is not the dark page it sits on.
        #expect(Palette.contrast("SwitchOn", "Canvas", .dark) >= 3)
    }

    /// Ink on a filled primary control.
    @Test(arguments: Palette.modes)
    func onAccentIsReadableOnAccent(mode: Palette.Mode) {
        #expect(Palette.contrast("OnAccent", "Accent", mode) >= 4.5)
    }

    /// Disabled is exempt from text minimums but must still be visible and clearly not enabled ink.
    @Test(arguments: Palette.modes)
    func disabledIsVisibleButDistinctFromEnabledInk(mode: Palette.Mode) {
        #expect(Palette.contrast("ControlDisabled", "Canvas", mode) >= 3)
        #expect(Palette.contrast("ControlDisabled", "TextPrimary", mode) >= 3)
    }

    /// Increase Contrast must make separators visible as boundaries (3:1).
    @Test(arguments: [Palette.Mode.lightHigh, .darkHigh])
    func increaseContrastSeparatorsAreVisible(mode: Palette.Mode) {
        #expect(Palette.contrast("Separator", "Canvas", mode) >= 3)
        #expect(Palette.contrast("Border", "Canvas", mode) >= 3)
    }

    /// Code highlighting is a separate concern, but every syntax colour is still text.
    @Test(arguments: [Palette.Mode.light, .dark])
    func codeColorsAreReadableOnTheCodeSurface(mode: Palette.Mode) {
        for token in ["CodeKeyword", "CodeString", "CodeComment", "CodeNumber", "CodeType", "TextPrimary"] {
            #expect(Palette.contrast(token, "CodeSurface", mode) >= 4.5, "\(token) in \(mode)")
        }
    }
}

/// Resolves asset-catalog colours under explicit traits and measures WCAG 2.x contrast.
enum Palette {
    enum Mode: String, CaseIterable, CustomTestStringConvertible, Sendable {
        case light, dark, lightHigh, darkHigh
        var testDescription: String { rawValue }

        @MainActor var traits: UITraitCollection {
            UITraitCollection { traits in
                traits.userInterfaceStyle = (self == .dark || self == .darkHigh) ? .dark : .light
                traits.accessibilityContrast = (self == .lightHigh || self == .darkHigh) ? .high : .normal
            }
        }
    }

    static let modes = Mode.allCases
    static let grounds = ["Canvas", "GroupedCanvas", "SurfaceElevated", "SurfaceSubtle", "SelectionFill"]
    static let allAssetNames = [
        "Canvas", "GroupedCanvas", "SurfaceElevated", "SurfaceSubtle", "SelectionFill", "Separator", "Border",
        "TextPrimary", "TextSecondary", "TextTertiary", "ControlDisabled", "Destructive", "Accent", "OnAccent",
        "Link", "CalendarAccent", "IconCalendar", "IconCompose", "IconProfile", "IconVoice", "CodeSurface",
        "CodeKeyword", "CodeString", "CodeComment", "CodeNumber", "CodeType", "SwitchOn",
    ]

    static var bundle: Bundle { Bundle(for: ThemeStore.self) }

    @MainActor static func contrast(_ foreground: String, _ background: String, _ mode: Mode) -> Double {
        let a = luminance(foreground, mode), b = luminance(background, mode)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    @MainActor private static func luminance(_ name: String, _ mode: Mode) -> Double {
        guard let color = UIColor(named: name, in: bundle, compatibleWith: nil) else { return .nan }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.resolvedColor(with: mode.traits).getRed(&r, green: &g, blue: &b, alpha: &a)
        func linear(_ c: CGFloat) -> Double {
            let c = Double(c)
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }
}
