import AppKit
import SwiftUI
import Testing
@testable import AsToldMac

/// Phase B6 (Mac design refinement): the title's Return and line-break rules on the Mac field, the
/// neutral row glyph, and the selected writing-toolbar plate. See
/// `docs/research/as-told-design-audit/PHASE_B6_MACOS.md`.
@Suite
struct MacB6StandardsTests {

    // MARK: Title rules (the Mac field reports whole values; only the inserted text is judged)

    @Test
    func returnAtTheEndOfTheTitleInsertsNothingAndMovesToTheBody() {
        let edit = NoteTitleRules.applyEdit(from: "Yellowstone notes", to: "Yellowstone notes\n")
        #expect(edit.text == "Yellowstone notes")
        #expect(edit.movesToBody)
    }

    @Test
    func returnInTheMiddleOfTheTitleInsertsNothing() {
        let edit = NoteTitleRules.applyEdit(from: "Yellowstone notes", to: "Yellow\nstone notes")
        #expect(edit.text == "Yellowstone notes")
        #expect(edit.movesToBody)
    }

    @Test
    func aPastedLineBreakBecomesOneSpace() {
        let edit = NoteTitleRules.applyEdit(from: "Trip: ", to: "Trip: Bozeman\nGardiner\r\nMammoth")
        #expect(edit.text == "Trip: Bozeman Gardiner Mammoth")
        #expect(!edit.movesToBody)
    }

    @Test
    func aStoredLineBreakIsNotRewrittenByTypingElsewhere() {
        // A title that already holds a break (from an older build or another device) is shown as it is.
        let edit = NoteTitleRules.applyEdit(from: "First line\nSecond", to: "First line\nSecond!")
        #expect(edit.text == "First line\nSecond!")
        #expect(!edit.movesToBody)
    }

    @Test
    func ordinaryTypingIsUntouched() {
        let edit = NoteTitleRules.applyEdit(from: "Alaska", to: "Alaska ")
        #expect(edit.text == "Alaska ")
        #expect(!edit.movesToBody)
        #expect(NoteTitleRules.applyEdit(from: "", to: "").text == "")
    }

    @Test
    func replacingASelectionWithABreakIsNotAReturn() {
        // Select "notes" and paste a line break plus text: the break becomes a space.
        let edit = NoteTitleRules.applyEdit(from: "Yellowstone notes", to: "Yellowstone \nlog")
        #expect(edit.text == "Yellowstone  log")
        #expect(!edit.movesToBody)
    }

    // MARK: Accent policy

    @Test
    func libraryRowGlyphsAreNeutralSecondaryInk() {
        #expect(MacRowGlyph.ink == Color.ds.textSecondary)
    }

    // MARK: Selected toolbar plate (B5 treatment mirrored on the Mac)

    @MainActor
    @Test(arguments: [ColorScheme.light, .dark])
    func theSelectedToolbarPlateStandsOutFromThePage(_ scheme: ColorScheme) throws {
        let page = try #require(Self.pixel(of: Color.ds.canvas.frame(width: 28, height: 28), scheme: scheme, x: 14, y: 14))
        let selected = try #require(Self.pixel(of: Self.toolbarButton(isOn: true), scheme: scheme, x: 3, y: 14))
        let glyphless = try #require(Self.pixel(of: Self.toolbarButton(isOn: false), scheme: scheme, x: 3, y: 14))
        // WCAG 1.4.11: a state indicator needs 3:1 against what is next to it. The old plate was ~1.1:1.
        #expect(Self.contrast(selected, page) >= 3)
        // Unselected and not hovered: no plate at all.
        #expect(Self.contrast(glyphless, page) < 1.05)
    }

    // MARK: Helpers

    @MainActor
    private static func toolbarButton(isOn: Bool) -> some View {
        Button {} label: {
            Image(systemName: "list.bullet").frame(width: 28)
        }
        .buttonStyle(MacToolbarButtonStyle(isOn: isOn))
        .frame(width: 28, height: 28)
        .background(Color.ds.canvas)
    }

    /// Renders `view` at 1× in the given appearance and reads one pixel's sRGB value.
    @MainActor
    private static func pixel(of view: some View, scheme: ColorScheme, x: Int, y: Int) -> (Double, Double, Double)? {
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)!
        var result: (Double, Double, Double)?
        appearance.performAsCurrentDrawingAppearance {
            let renderer = ImageRenderer(content: view.environment(\.colorScheme, scheme))
            renderer.scale = 1
            guard let image = renderer.cgImage,
                  let rep = Optional(NSBitmapImageRep(cgImage: image)),
                  let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return }
            result = (Double(color.redComponent), Double(color.greenComponent), Double(color.blueComponent))
        }
        return result
    }

    private static func luminance(_ c: (Double, Double, Double)) -> Double {
        func channel(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * channel(c.0) + 0.7152 * channel(c.1) + 0.0722 * channel(c.2)
    }

    private static func contrast(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}
