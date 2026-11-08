import AppKit
import SwiftUI
import Testing
@testable import AsToldMac

/// M3.5 — the real Mac editor, hosted in a window and driven through AppKit: reading cards, Copy Code,
/// caret-driven source mode, writing controls, table cell commits, undo. Not screenshots — behaviour.
@MainActor
@Suite("Mac editor parity (M3.5)", .serialized)
struct MacEditorParityTests {

    static let note = """
    Intro line

    ```sql
    SELECT day, count(*)
    FROM notes;
    ```

    Middle line

    | Day | Place |
    | --- | --- |
    | 1 | Anchorage |
    | 2 | Seward |

    Last line
    """

    /// A hosted editor and the source it writes to.
    ///
    /// The binding keeps its own source box. An `unowned` harness here crashes the whole test
    /// process: SwiftUI still lays the window out after the harness is gone, and the next test's
    /// run-loop sleep (the real-recorder pause) is where that update lands.
    @MainActor
    final class Harness {
        final class Source {
            var text: String
            init(_ text: String) { self.text = text }
        }

        let source: Source
        var text: String {
            get { source.text }
            set { source.text = newValue }
        }
        let actions: MacBodyEditorActions
        let window: NSWindow
        let host: NSHostingView<MacBodyTextView>
        var textView: MacStructuredTextView!

        init(_ text: String, width: CGFloat = 640) {
            let source = Source(text)
            let actions = MacBodyEditorActions()
            self.source = source
            self.actions = actions
            window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: width, height: 900),
                styleMask: [.titled, .resizable],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            let binding = Binding<String>(get: { source.text }, set: { source.text = $0 })
            host = NSHostingView(rootView: MacBodyTextView(text: binding, minHeight: 400, actions: actions))
            window.contentView = host
        }

        deinit {
            let window = window
            MainActor.assumeIsolated {
                window.orderOut(nil)
                window.contentView = nil
            }
        }

        func load() async throws {
            window.makeKeyAndOrderFront(nil)
            host.layoutSubtreeIfNeeded()
            try await settle()
            textView = try #require(Self.find(MacStructuredTextView.self, in: host).first)
        }

        /// Lets SwiftUI updates and the deferred width restyle run.
        func settle() async throws {
            for _ in 0..<4 {
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(30))
            }
        }

        var codeCards: [MacCodeBlockView] { Self.find(MacCodeBlockView.self, in: textView) }
        var tableCards: [MacTableCardView] { Self.find(MacTableCardView.self, in: textView) }

        func focusBody(at offset: Int) async throws {
            window.makeFirstResponder(textView)
            textView.setSelectedRange(NSRange(location: offset, length: 0))
            try await settle()
        }

        func blurBody() async throws {
            window.makeFirstResponder(nil)
            try await settle()
        }

        static func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
            var found: [T] = []
            for sub in view.subviews {
                if let match = sub as? T { found.append(match) }
                found += find(type, in: sub)
            }
            return found
        }
    }

    // MARK: Reading presentation

    @Test
    func readingModeDrawsCodeAndTableCardsWithoutTouchingSource() async throws {
        let h = Harness(Self.note)
        try await h.load()
        try await h.blurBody()

        #expect(h.codeCards.count == 1)
        #expect(h.tableCards.count == 1)
        // Canonical source is untouched by presentation.
        #expect(h.textView.string == Self.note)
        #expect(h.text == Self.note)

        let card = try #require(h.codeCards.first)
        #expect(card.block.language == "sql")
        #expect(card.frame.height == card.cardLayout.size.height)
        #expect(card.frame.width > 0)
        let labels = Harness.find(NSTextField.self, in: card).map(\.stringValue)
        #expect(labels.contains { $0.uppercased() == "SQL" })
    }

    @Test
    func copyCodeCopiesOnlyTheCodeNotTheFences() async throws {
        let h = Harness(Self.note)
        try await h.load()
        try await h.blurBody()
        let card = try #require(h.codeCards.first)
        let button = try #require(Harness.find(NSButton.self, in: card).first { $0.title == "Copy Code" })

        NSPasteboard.general.clearContents()
        button.performClick(nil)

        let copied = NSPasteboard.general.string(forType: .string)
        #expect(copied == "SELECT day, count(*)\nFROM notes;")
        #expect(button.title == "Copied")
        #expect(h.text == Self.note)
    }

    @Test
    func caretInsideCodeShowsSourceAndLeavingRestoresTheCard() async throws {
        let h = Harness(Self.note)
        try await h.load()
        let inside = (Self.note as NSString).range(of: "FROM").location
        try await h.focusBody(at: inside)

        let card = try #require(h.codeCards.first)
        // Editing: the card collapses to its header strip; the source lines are real text again.
        #expect(card.frame.height == CodeCardLayout.Metrics.headerHeight)

        let outside = (Self.note as NSString).range(of: "Last line").location
        h.textView.setSelectedRange(NSRange(location: outside, length: 0))
        try await h.settle()
        let reading = try #require(h.codeCards.first)
        #expect(reading.frame.height == reading.cardLayout.size.height)
        #expect(h.text == Self.note)
    }

    @Test
    func widthChangeRemeasuresCards() async throws {
        let h = Harness(Self.note, width: 700)
        try await h.load()
        try await h.blurBody()
        let before = try #require(h.tableCards.first).frame.width

        h.window.setContentSize(NSSize(width: 460, height: 900))
        try await h.settle()
        let after = try #require(h.tableCards.first).frame.width
        #expect(after < before)
    }

    // MARK: Tables

    @Test
    func tableCellEditCommitsCanonicalPipeRowAndUndoes() async throws {
        let h = Harness(Self.note)
        try await h.load()
        try await h.blurBody()
        let card = try #require(h.tableCards.first)

        #expect(card.beginEditing(TableBlock.CellPosition(row: 1, column: 1)))
        let field = try #require(Harness.find(NSTextField.self, in: card).first { !$0.isHidden })
        field.stringValue = "Homer"
        card.endEditing()
        try await h.settle()

        #expect(h.text.contains("| 1 | Homer |"))
        #expect(!h.text.contains("Anchorage"))
        #expect(h.text.contains("| --- | --- |"))

        h.textView.undoManager?.undo()
        try await h.settle()
        #expect(h.text == Self.note)
    }

    @Test
    func commitPendingEditsFlushesAnOpenCell() async throws {
        let h = Harness(Self.note)
        try await h.load()
        try await h.blurBody()
        let card = try #require(h.tableCards.first)
        #expect(card.beginEditing(TableBlock.CellPosition(row: 2, column: 1)))
        let field = try #require(Harness.find(NSTextField.self, in: card).first { !$0.isHidden })
        field.stringValue = "Kenai"

        let body = h.actions.commitPendingEdits()
        #expect(body?.contains("| 2 | Kenai |") == true)
        #expect(h.text.contains("| 2 | Kenai |"))
    }

    @Test
    func caretNeverRestsOnHiddenTableRule() async throws {
        let h = Harness(Self.note)
        try await h.load()
        let rule = (Self.note as NSString).range(of: "| --- | --- |").location
        try await h.focusBody(at: rule + 2)
        let line = StructuredText.lineIndex(of: h.textView.selectedRange().location, in: h.textView.string as NSString)
        let ruleLine = StructuredText.lineIndex(of: rule, in: Self.note as NSString)
        #expect(line != ruleLine)
    }

    @Test
    func previewCardOpensTheReaderWithoutEditingSource() async throws {
        let wide = """
        Intro

        | Park | State | Month | Miles | Elevation | Weather | Notes |
        | --- | --- | --- | --- | --- | --- | --- |
        | Kenai Fjords | AK | June | 8 | 3500 | Rain | Harding Icefield trail |
        | Denali | AK | July | 12 | 2400 | Clear | Savage River loop |
        """
        let h = Harness(wide, width: 420)
        try await h.load()
        try await h.blurBody()
        var opened: TableBlock?
        h.actions.onOpenTable = { opened = $0 }
        let card = try #require(h.tableCards.first)
        #expect(card.layout.isPreview)

        let point = card.convert(NSPoint(x: 20, y: 20), to: nil)
        let click = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: point, modifierFlags: [], timestamp: 0,
            windowNumber: h.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
        card.mouseDown(with: click)
        #expect(opened?.width == 7)
        #expect(opened?.records.count == 2)
        #expect(h.text == wide)
    }

    // MARK: Writing controls

    @Test
    func styleActionsConvertTheCaretLineAndUndoAsOneStep() async throws {
        let source = "First\nSecond\nThird"
        let h = Harness(source)
        try await h.load()
        try await h.focusBody(at: 8) // inside "Second"

        h.actions.apply(.heading)
        try await h.settle()
        #expect(h.text == "First\n# Second\nThird")
        #expect(h.actions.current() == .heading)
        // Caret stays on the converted line.
        let caretLine = StructuredText.lineIndex(of: h.textView.selectedRange().location, in: h.text as NSString)
        #expect(caretLine == 1)

        h.actions.apply(.checklist)
        try await h.settle()
        #expect(h.text == "First\n- [ ] Second\nThird")
        #expect(h.actions.current() == .checklist)

        h.actions.apply(.numbered)
        try await h.settle()
        #expect(h.text == "First\n1. Second\nThird")

        h.actions.apply(.bullet)
        try await h.settle()
        #expect(h.text == "First\n- Second\nThird")

        h.actions.apply(.paragraph)
        try await h.settle()
        #expect(h.text == source)

        h.actions.apply(.subheading)
        try await h.settle()
        #expect(h.text == "First\n## Second\nThird")
        h.textView.undoManager?.undo()
        try await h.settle()
        #expect(h.text == source)
        #expect(h.window.firstResponder === h.textView)
    }

    @Test
    func styleActionAcrossSelectionConvertsEveryLine() async throws {
        let source = "One\nTwo\nThree"
        let h = Harness(source)
        try await h.load()
        try await h.focusBody(at: 0)
        h.textView.setSelectedRange(NSRange(location: 0, length: (source as NSString).length))
        h.actions.apply(.bullet)
        try await h.settle()
        #expect(h.text == "- One\n- Two\n- Three")
    }

    @Test
    func toolbarReportsCodeWhenCaretIsInAFence() async throws {
        let h = Harness(Self.note)
        try await h.load()
        try await h.focusBody(at: (Self.note as NSString).range(of: "FROM").location)
        #expect(h.actions.inCode())
        h.textView.setSelectedRange(NSRange(location: 2, length: 0))
        #expect(!h.actions.inCode())
    }

    @Test
    func formatShortcutsAreUniqueAndAvoidAppCommands() {
        let keys = MacFormatCommands.shortcuts.map { String($0.key.character) }
        #expect(Set(keys).count == keys.count)
        #expect(Set(MacFormatCommands.shortcuts.map(\.style)) == Set(BlockStyle.allCases))
        // ⇧⌘F Search, ⇧⌘L Calendar are app commands.
        #expect(!keys.contains("f"))
        #expect(!keys.contains("l"))
    }

    // MARK: Clipboard

    @Test
    func copyOfStructuredSelectionKeepsSourceOnThePasteboard() async throws {
        let source = "# Plan\n- [ ] Pack"
        let h = Harness(source)
        try await h.load()
        try await h.focusBody(at: 0)
        h.textView.setSelectedRange(NSRange(location: 0, length: (source as NSString).length))
        h.textView.copy(nil)
        let board = NSPasteboard.general
        let structured = board.string(forType: .init(StructuredTextExport.pasteboardType))
        #expect(structured == source)
        let plain = board.string(forType: .string) ?? ""
        #expect(plain.contains("Plan"))
        #expect(!plain.contains("# "))
    }
}
