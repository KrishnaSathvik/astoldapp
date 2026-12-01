import Testing
import UIKit
@testable import Yourly

/// Phase B7 (final verification): at the accessibility text sizes the list gutter grows with the
/// marker drawn in it, so a number never touches its words and a ring never sits on them. See
/// `docs/research/as-told-design-audit/PHASE_B7_FINAL_VERIFICATION.md` §2.
@MainActor
struct B7ListGutterTests {

    nonisolated private static let sizes: [UIContentSizeCategory] = [
        .large, .extraExtraExtraLarge,
        .accessibilityMedium, .accessibilityLarge, .accessibilityExtraLarge,
        .accessibilityExtraExtraLarge, .accessibilityExtraExtraExtraLarge,
    ]

    private static func body(_ size: UIContentSizeCategory) -> UIFont {
        UIFont.preferredFont(forTextStyle: .body,
                             compatibleWith: UITraitCollection(preferredContentSizeCategory: size))
    }

    private static func width(_ marker: String, _ font: UIFont) -> CGFloat {
        (marker as NSString).size(withAttributes: [.font: font]).width
    }

    // MARK: Default size is unchanged

    /// The page a writer at the default size sees is the page they saw before B7: a 28-point gutter
    /// for every single-digit list.
    @Test func theDefaultSizeKeepsTheTwentyEightPointGutter() {
        let font = Self.body(.large)
        #expect(StructuredTextStyle.listIndent(for: font) == StructuredTextStyle.listIndent)
        #expect(StructuredTextStyle.listIndent(for: font, numbers: 1...9) == StructuredTextStyle.listIndent)
    }

    // MARK: Every marker clears its words at every size

    @Test(arguments: sizes)
    func theRingClearsItsWords(_ size: UIContentSizeCategory) {
        let font = Self.body(size)
        let gutter = StructuredTextStyle.listIndent(for: font)
        let ring = StructuredTextStyle.checkboxFrame(x: 0, baselineY: 100, font: font)
        #expect(ring.maxX + 6 <= gutter, "ring ends at \(ring.maxX), words start at \(gutter) (\(size.rawValue))")
    }

    @Test(arguments: sizes)
    func aNumberClearsItsWords(_ size: UIContentSizeCategory) {
        let font = Self.body(size)
        for numbers in [[1], [9], [1, 2, 3, 10], [12], [99], [100]] {
            let gutter = StructuredTextStyle.listIndent(for: font, numbers: numbers)
            for n in numbers {
                let end = StructuredTextStyle.markerLead + Self.width("\(n).", font)
                #expect(end + 6 <= gutter, "\"\(n).\" ends at \(end), words start at \(gutter) (\(size.rawValue))")
            }
        }
    }

    @Test(arguments: sizes)
    func aBulletClearsItsWords(_ size: UIContentSizeCategory) {
        let font = Self.body(size)
        let end = StructuredTextStyle.markerLead + Self.width("•", font)
        #expect(end + 6 <= StructuredTextStyle.listIndent(for: font))
    }

    /// The gap is proportionate at large type, not a fixed six points beside a 53-point word.
    @Test func theGapGrowsWithTheType() {
        let ax5 = Self.body(.accessibilityExtraExtraExtraLarge)
        #expect(StructuredTextStyle.markerGap(for: ax5) >= 12)
        #expect(StructuredTextStyle.markerGap(for: Self.body(.large)) == 6)
    }

    /// The gutter grows, but a 375-point phone still has most of its width for the words.
    @Test func theAX5GutterLeavesTheWordsMostOfAnSEWidth() {
        let ax5 = Self.body(.accessibilityExtraExtraExtraLarge)
        let gutter = StructuredTextStyle.listIndent(for: ax5, numbers: [1, 10])
        let writingWidth: CGFloat = 375 - 2 * 20
        #expect(gutter < writingWidth * 0.35, "gutter \(gutter) of \(writingWidth)")
    }

    // MARK: One edge for a whole note

    /// A list's words stay on one edge as it passes from item 9 to item 10: the gutter is the note's,
    /// not the line's.
    @Test func everyListLineOfANoteSharesOneGutter() {
        let source = (1...10).map { "\($0). Item" }.joined(separator: "\n") + "\n- Bullet\n- [ ] Ring"
        let storage = NSTextStorage(string: source)
        StructuredTextStyler.apply(to: storage, textColor: .label)
        let doc = MarkupDocument(source)
        let expected = StructuredTextStyle.listIndent(for: doc)
        var indents = Set<CGFloat>()
        for line in doc.lines {
            let style = storage.attribute(.paragraphStyle, at: line.sourceRange.location,
                                          effectiveRange: nil) as? NSParagraphStyle
            indents.insert(style?.firstLineHeadIndent ?? -1)
            #expect(style?.headIndent == style?.firstLineHeadIndent, "wrapped lines hang at the same edge")
        }
        #expect(indents == [expected])
        #expect(expected >= StructuredTextStyle.listIndent)
    }

    /// Paragraphs are never indented by the list rule, however wide the gutter grows.
    @Test func paragraphsKeepTheMargin() {
        let source = "Plain words\n1. One\nMore words"
        let storage = NSTextStorage(string: source)
        StructuredTextStyler.apply(to: storage, textColor: .label)
        for location in [0, (source as NSString).length - 1] {
            let style = storage.attribute(.paragraphStyle, at: location, effectiveRange: nil) as? NSParagraphStyle
            #expect((style?.firstLineHeadIndent ?? 0) == 0)
        }
    }

    /// Rendering only: styling a note never changes its characters.
    @Test func theSourceIsUntouched() {
        let source = "1. One\n10. Ten\n- [x] Done"
        let storage = NSTextStorage(string: source)
        StructuredTextStyler.apply(to: storage, textColor: .label)
        #expect(storage.string == source)
    }
}
