import Testing
import Foundation
import UIKit
import SwiftUI
@testable import Yourly

// Links must look and act like links (RULES.md §4, §7, amended 2026-12-08).
//
// Until then a link was drawn in a graphite only a shade off body ink and underlined only under
// Differentiate Without Color, and a tap opened it only once the keyboard was down. To the people
// writing in the note, links read as plain text that did nothing. Now a link is always underlined, a
// tap opens it while writing too, and only a caret already inside the link's words keeps a tap there.
@MainActor
struct LinkAppearanceAndTapTests {

    private let source = "Booking is at [Open reservation](https://astold.app) — see you there"

    /// Somewhere inside "Open reservation", which is what the reader sees and what carries the styling.
    private let inTheWords = 16

    private func editor(_ text: String) -> (BodyTextView.Coordinator, UITextView) {
        var body = text
        var range = NSRange(location: 0, length: 0)
        var focused = false
        let parent = BodyTextView(text: Binding(get: { body }, set: { body = $0 }),
                                  selectedRange: Binding(get: { range }, set: { range = $0 }),
                                  isFocused: Binding(get: { focused }, set: { focused = $0 }),
                                  isEditable: true,
                                  keyboardAppearance: .light)
        let tv = StructuredTextView.make()
        tv.frame = CGRect(x: 0, y: 0, width: 360, height: 800)
        tv.textContainer.size = CGSize(width: 360, height: 100_000)
        tv.text = text
        return (parent.makeCoordinator(), tv)
    }

    // MARK: Appearance

    @Test func aLinkIsAlwaysUnderlined() {
        let (coordinator, tv) = editor(source)
        coordinator.restyle(tv)
        #expect(tv.textStorage.attribute(.underlineStyle, at: inTheWords, effectiveRange: nil) as? Int
                == NSUnderlineStyle.single.rawValue)
        #expect(tv.textStorage.attribute(.astLink, at: inTheWords, effectiveRange: nil) != nil)
    }

    @Test func proseIsNeverUnderlined() {
        let plain = "Just words, and a dash — nothing to open here"
        let (coordinator, tv) = editor(plain)
        coordinator.restyle(tv)
        var underlined = false
        tv.textStorage.enumerateAttribute(.underlineStyle,
                                          in: NSRange(location: 0, length: tv.textStorage.length)) {
            value, _, _ in
            if value != nil { underlined = true }
        }
        #expect(!underlined, "prose gained an underline it has no link to justify")
        #expect(tv.text == plain)
    }

    @Test func styleNeverTouchesTheNotesCharacters() {
        let (coordinator, tv) = editor(source)
        coordinator.restyle(tv)
        #expect(tv.text == source)
    }

    // MARK: Finding the link

    @Test func theLinkUnderACharacterReportsItsWholeRun() throws {
        let (coordinator, tv) = editor(source)
        coordinator.restyle(tv)
        let (url, range) = try #require(coordinator.link(in: tv, at: inTheWords))
        #expect(url.absoluteString == "https://astold.app")
        #expect((tv.text as NSString).substring(with: range) == "Open reservation")
    }

    @Test func plainWordsAreNotALink() {
        let (coordinator, tv) = editor(source)
        coordinator.restyle(tv)
        #expect(coordinator.link(in: tv, at: 2) == nil)
        #expect(coordinator.link(in: tv, at: 10_000) == nil)
    }

    // MARK: When a tap opens and when it edits

    @Test func aCaretStrictlyInsideTheLinkKeepsTheTapForEditing() {
        let words = NSRange(location: 15, length: 16)
        #expect(BodyTextView.Coordinator.caret(NSRange(location: 20, length: 0), isInside: words))
    }

    @Test func aCaretAtEitherEdgeIsStillOutsideTheLink() {
        let words = NSRange(location: 15, length: 16)
        #expect(!BodyTextView.Coordinator.caret(NSRange(location: 15, length: 0), isInside: words))
        #expect(!BodyTextView.Coordinator.caret(NSRange(location: 31, length: 0), isInside: words))
        #expect(!BodyTextView.Coordinator.caret(NSRange(location: 2, length: 0), isInside: words))
    }

    @Test func aSelectionIsNeverTreatedAsEditingTheLink() {
        let words = NSRange(location: 15, length: 16)
        #expect(!BodyTextView.Coordinator.caret(NSRange(location: 18, length: 4), isInside: words))
    }
}
