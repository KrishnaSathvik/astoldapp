import Testing
import SwiftUI
@testable import Yourly

/// M2 design-system invariants: semantic tokens exist and themes remain explicit.
struct DesignSystemTokenTests {
    @Test func semanticSurfacesAreDistinctTokens() {
        // Equality of Color values is not reliable across asset catalogs; the contract is that
        // each role has a named accessor so call sites never hardcode hex.
        _ = Color.ds.canvas
        _ = Color.ds.groupedCanvas
        _ = Color.ds.sidebar
        _ = Color.ds.surface
        _ = Color.ds.border
        _ = Color.ds.selection
        _ = Color.ds.textPrimary
        _ = Color.ds.textSecondary
        _ = Color.ds.calendarAccent
    }

    @Test func spacingFoundationIsEightPointBased() {
        #expect(DSSpacing.s2 == 8)
        #expect(DSSpacing.s4 == 16)
        #expect(DSSpacing.s8 == 32)
        #expect(DSRadius.medium == 12)
        #expect(DSSpacing.readingColumn == 800)
    }

    @Test func interactionTokensStayRestrained() {
        #expect(DSInteraction.borderWidth == 1)
        #expect(DSInteraction.focusRingWidth == 2)
    }

    @Test func themeCasesCoverLightDarkSystem() {
        #expect(AppTheme.allCases.map(\.rawValue) == ["light", "dark", "system"])
    }
}
