import AppKit
import SwiftData
import SwiftUI
import Testing
@testable import AsToldMac

/// Phase B7 (final verification): the Mac body's visible source markers read at the secondary
/// level, as on iPhone. See `docs/research/as-told-design-audit/PHASE_B7_FINAL_VERIFICATION.md` §2.
@Suite
struct MacB7StandardsTests {

    /// A normalized paste reports where the caret belongs: just after the pasted words, even when
    /// the paste ends with the same character the old title had next (an ambiguous diff).
    @Test
    func aNormalizedPasteReportsTheCaretAfterThePastedWords() {
        let middle = NoteTitleRules.applyEdit(from: "Trip: end", to: "Trip: A\nB end")
        #expect(middle.text == "Trip: A B end")
        #expect(middle.caret == 10)
        let crlf = NoteTitleRules.applyEdit(from: "Trip: ", to: "Trip: Bozeman\r\nGardiner")
        #expect(crlf.text == "Trip: Bozeman Gardiner")
        #expect(crlf.caret == 22)
        // Not rewritten: the native caret is left alone.
        #expect(NoteTitleRules.applyEdit(from: "Alaska", to: "Alaska!").caret == nil)
        #expect(NoteTitleRules.applyEdit(from: "Alaska", to: "Alaska\n").caret == nil)
    }

    @Test
    func visibleSourceMarkersUseSecondaryInk() {
        #expect(MacBodyTextView.sourceMarkerInk == Color.ds.textSecondary)
    }

    /// The pipes of a table being edited take the ink the body passes in — and only the pipes.
    @MainActor
    @Test
    func tablePipesTakeTheSourceMarkerInkAndWordsKeepThePrimary() {
        let source = "| a | b |\n| --- | --- |\n| 1 | 2 |"
        let storage = NSTextStorage(string: source)
        let marker = NSColor(MacBodyTextView.sourceMarkerInk)
        let words = NSColor(Color.ds.textPrimary)
        MacStructuredTextStyler.apply(
            to: storage, textColor: words, secondaryColor: marker,
            checkedTextColor: NSColor(Color.ds.textSecondary), linkColor: NSColor(Color.ds.link),
            codeTokens: [:], underlinesLinks: false, tableCards: [:], codeCards: [:]
        )
        let pipe = storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        let letter = storage.attribute(.foregroundColor, at: 2, effectiveRange: nil) as? NSColor
        #expect(pipe == marker)
        #expect(letter == words)
        #expect(storage.string == source)
    }

    /// Light, Dark and both Increase Contrast variants: the marker ink is readable on the page.
    @MainActor
    @Test(arguments: [
        NSAppearance.Name.aqua, .darkAqua,
        .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
    ])
    func sourceMarkerInkIsReadableOnThePage(_ name: NSAppearance.Name) throws {
        let appearance = try #require(NSAppearance(named: name))
        var ratio: CGFloat = 0
        appearance.performAsCurrentDrawingAppearance {
            let ink = NSColor(MacBodyTextView.sourceMarkerInk).usingColorSpace(.sRGB)
            let page = NSColor(Color.ds.canvas).usingColorSpace(.sRGB)
            if let ink, let page { ratio = Self.contrast(ink, page) }
        }
        #expect(ratio >= 4.5, "\(name.rawValue): \(ratio):1")
    }

    private static func luminance(_ c: NSColor) -> CGFloat {
        func lin(_ v: CGFloat) -> CGFloat { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(c.redComponent) + 0.7152 * lin(c.greenComponent) + 0.0722 * lin(c.blueComponent)
    }

    private static func contrast(_ a: NSColor, _ b: NSColor) -> CGFloat {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
}

// MARK: - The real title field, driven in-process

/// The B6 title rules exercised through the **real** `MacNoteEditorView` title field and its field
/// editor, in a window inside the test host — no XCUITest, no other app touched, and paste goes through
/// a private, uniquely named pasteboard rather than the person's clipboard (B7.2).
@MainActor
@Suite(.serialized)
struct MacB7TitleInteractionTests {

    @MainActor
    private final class Fixture {
        let window: NSWindow
        let host: NSHostingView<AnyView>
        let note: Note
        let context: ModelContext

        init(title: String) throws {
            let container = try NoteStoreContainer.make(inMemory: true)
            context = ModelContext(container)
            note = Note(title: title, body: "Body words")
            context.insert(note)
            try context.save()
            window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 700),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            host = NSHostingView(rootView: AnyView(MacNoteEditorView(note: note, onDeleteNote: { _ in })
                .environment(\.modelContext, context)))
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
        }

        func tearDown() {
            host.rootView = AnyView(Text("Left"))
            window.orderOut(nil)
            window.contentView = nil
        }

        func settle() async throws {
            for _ in 0..<6 {
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(30))
            }
        }

        var titleField: NSTextField? {
            Self.all(NSTextField.self, in: host).first { $0.placeholderString == "Title" && $0.isEditable }
        }

        var body: MacStructuredTextView? { Self.all(MacStructuredTextView.self, in: host).first }

        /// Puts the caret in the title at `location` and returns its field editor.
        func editTitle(caretAt location: Int) async throws -> NSTextView {
            let field = try #require(titleField, "the title field was not found")
            #expect(window.makeFirstResponder(field))
            try await settle()
            let editor = try #require(field.currentEditor() as? NSTextView, "no field editor")
            editor.setSelectedRange(NSRange(location: location, length: 0))
            return editor
        }

        static func all<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
            var found: [T] = []
            if let match = view as? T { found.append(match) }
            for sub in view.subviews { found += all(type, in: sub) }
            return found
        }
    }

    private func paste(_ text: String, into editor: NSTextView) {
        let board = NSPasteboard(name: NSPasteboard.Name("com.astold.tests.b7.\(UUID().uuidString)"))
        board.clearContents()
        board.setString(text, forType: .string)
        _ = editor.readSelection(from: board)
        board.releaseGlobally()
    }

    @Test(arguments: [17, 5])   // at the end, and in the middle of the words
    func returnInTheTitleMovesToTheBodyAndInsertsNothing(caret: Int) async throws {
        let fixture = try Fixture(title: "Yellowstone notes")
        defer { fixture.tearDown() }
        try await fixture.settle()
        let editor = try await fixture.editTitle(caretAt: caret)
        editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        try await fixture.settle()

        #expect(fixture.titleField?.stringValue == "Yellowstone notes")
        let body = try #require(fixture.body)
        #expect(fixture.window.firstResponder === body, "Return should hand the caret to the body")
        #expect(body.string == "Body words")
    }

    @Test
    func aPastedLineBreakAtTheEndBecomesOneSpaceAndTheCaretFollowsThePaste() async throws {
        let fixture = try Fixture(title: "Trip: ")
        defer { fixture.tearDown() }
        try await fixture.settle()
        let editor = try await fixture.editTitle(caretAt: 6)
        paste("Bozeman\nGardiner", into: editor)
        try await fixture.settle()

        let expected = "Trip: Bozeman Gardiner"
        #expect(fixture.titleField?.stringValue == expected)
        let live = try #require(fixture.titleField?.currentEditor() as? NSTextView)
        #expect(live.selectedRange() == NSRange(location: (expected as NSString).length, length: 0))
    }

    /// The B6 caveat: a normalized paste reassigns the title, which may move the caret to the end.
    @Test
    func aPastedLineBreakInTheMiddleLeavesTheCaretAfterThePaste() async throws {
        let fixture = try Fixture(title: "Trip: end")
        defer { fixture.tearDown() }
        try await fixture.settle()
        let editor = try await fixture.editTitle(caretAt: 6)
        paste("A\nB ", into: editor)
        try await fixture.settle()

        #expect(fixture.titleField?.stringValue == "Trip: A B end")
        let live = try #require(fixture.titleField?.currentEditor() as? NSTextView)
        #expect(live.selectedRange() == NSRange(location: 10, length: 0),
                "caret at \(live.selectedRange()), expected just after the paste (10)")
    }

    /// Ordinary typing is not reassigned, so its caret is native.
    @Test
    func ordinaryTypingInTheMiddleKeepsTheCaret() async throws {
        let fixture = try Fixture(title: "Trip: end")
        defer { fixture.tearDown() }
        try await fixture.settle()
        let editor = try await fixture.editTitle(caretAt: 6)
        editor.insertText("the ", replacementRange: editor.selectedRange())
        try await fixture.settle()

        #expect(fixture.titleField?.stringValue == "Trip: the end")
        let live = try #require(fixture.titleField?.currentEditor() as? NSTextView)
        #expect(live.selectedRange() == NSRange(location: 10, length: 0))
    }
}
