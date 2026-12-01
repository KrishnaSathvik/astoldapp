import AppKit
import Foundation
import Testing
@testable import AsToldMac

/// The Mac reads a clipboard the way the iPhone does (2026-12-01 parity pass).
///
/// Every case uses a private, uniquely named pasteboard — never `.general`, which is the owner's real
/// clipboard.
@Suite("Mac paste parity", .serialized)
struct MacPasteParityTests {

    private func withBoard(_ body: (NSPasteboard) throws -> Void) rethrows {
        let board = NSPasteboard(name: .init("com.astold.tests.paste-\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        board.clearContents()
        try body(board)
    }

    private func listed(_ items: [NSAttributedString], format: NSTextList.MarkerFormat) -> NSAttributedString {
        let list = NSTextList(markerFormat: format, options: 0)
        let style = NSMutableParagraphStyle()
        style.textLists = [list]
        let out = NSMutableAttributedString()
        for (i, item) in items.enumerated() {
            let line = NSMutableAttributedString(string: "\t\(list.marker(forItemNumber: i + 1))\t")
            line.append(item)
            if i < items.count - 1 { line.append(NSAttributedString(string: "\n")) }
            line.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: line.length))
            out.append(line)
        }
        return out
    }

    @Test
    func richTextListKeepsItsLinksLikeTheIPhone() throws {
        let item = NSMutableAttributedString(string: "Read ")
        item.append(NSAttributedString(string: "the spec",
                                       attributes: [.link: URL(string: "https://example.com/spec")!]))
        let attributed = listed([item, NSAttributedString(string: "Ship it")], format: .disc)
        let expected = "- Read " + LinkSpan.source(label: "the spec", destination: "https://example.com/spec")
            + "\n- Ship it"

        // The reader itself, and the same content through a real RTF clipboard round trip.
        #expect(MacRichPasteImport.source(fromAttributed: attributed) == expected)
        try withBoard { board in
            let rtf = try #require(attributed.rtf(from: NSRange(location: 0, length: attributed.length),
                                                  documentAttributes: [:]))
            board.setData(rtf, forType: .rtf)
            #expect(MacRichPasteImport.source(from: board) == expected)
        }
    }

    /// The iPhone suite's own fixture (`RichPasteAttributedTests`), so the two platforms answer the same input.
    private func listedText(_ items: [String], format: NSTextList.MarkerFormat) -> NSAttributedString {
        let list = NSTextList(markerFormat: format, options: 0)
        let style = NSMutableParagraphStyle()
        style.textLists = [list]
        let result = NSMutableAttributedString()
        for (index, item) in items.enumerated() {
            if index > 0 { result.append(NSAttributedString(string: "\n")) }
            result.append(NSAttributedString(string: item, attributes: [.paragraphStyle: style]))
        }
        return result
    }

    @Test
    func richTextChecklistAndNumberingSurvive() {
        let boxes = listedText(["\t☐\tCall Ravi", "\t☑\tBook tickets"], format: .box)
        #expect(MacRichPasteImport.source(fromAttributed: boxes) == "- [ ] Call Ravi\n- [x] Book tickets")
        let numbered = listed([NSAttributedString(string: "one"), NSAttributedString(string: "two")],
                              format: .decimal)
        #expect(MacRichPasteImport.source(fromAttributed: numbered) == "1. one\n2. two")
    }

    @Test
    func htmlTableFromABrowserBecomesATable() throws {
        let html = "<table><tr><th>Name</th><th>Role</th></tr><tr><td>Alice</td><td>Design</td></tr></table>"
        try withBoard { board in
            board.setString(html, forType: .html)
            board.setString("Name Role Alice Design", forType: .string)
            let source = try #require(MacRichPasteImport.source(from: board))
            #expect(source == RichPasteHTML.source(from: html))
            #expect(source.contains("Alice") && source.contains("|"))
        }
    }

    @Test
    func declaredMarkdownBecomesStructure() throws {
        try withBoard { board in
            board.setString("# Plan\n\n- one\n- two", forType: .init("net.daringfireball.markdown"))
            let source = try #require(MacRichPasteImport.source(from: board))
            #expect(source.contains("# Plan"))
            #expect(source.contains("- one\n- two"))
        }
    }

    @Test
    func asToldSourceWinsOverEveryOtherFlavor() throws {
        try withBoard { board in
            board.declareTypes([.init(StructuredTextExport.pasteboardType), .html, .string], owner: nil)
            board.setString("- [x] exact source", forType: .init(StructuredTextExport.pasteboardType))
            board.setString("<h1>Other</h1>", forType: .html)
            board.setString("Other", forType: .string)
            #expect(MacRichPasteImport.source(from: board) == "- [x] exact source")
        }
    }

    @Test
    func copiedSQLPastesAsAnSQLCodeBlockWithTheWordsUnchanged() throws {
        let sql = """
        SELECT day, count(*)
        FROM notes
        WHERE project IS NULL
        GROUP BY day;
        """
        try withBoard { board in
            board.setString(sql, forType: .string)
            // Plain text states no structure, so the rich readers decline…
            #expect(MacRichPasteImport.source(from: board) == nil)
            #expect(MacRichPasteImport.plainString(from: board) == sql)
        }
        // …and the same detector the iPhone uses fences it as SQL, characters untouched.
        let match = try #require(CodeDetection.detect(sql))
        #expect(match.language == "sql")
        let edit = try #require(DocumentAction.pasteAsCodeEdit(sql, language: match.language, text: "",
                                                              selection: NSRange(location: 0, length: 0)))
        let applied = edit.applied(to: "").text
        #expect(applied.contains("```sql"))
        #expect(applied.contains(sql))
    }

    @Test
    func plainTextMarkdownDropsMarkersButKeepsTheWords() throws {
        let note = try #require(RichPasteMarkdown.noteIfPlainText("## Today\n\n- **Gym** at 6\n- `npm test`"))
        #expect(!note.contains("**"))
        #expect(note.contains("Gym at 6") || note.contains("Gym"))
        #expect(note.contains("## Today"))
    }
}
