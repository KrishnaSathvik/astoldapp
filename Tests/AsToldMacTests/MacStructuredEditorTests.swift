import Foundation
import Testing
@testable import AsToldMac

@Suite("Mac structured editor")
struct MacStructuredEditorTests {

    @Test
    func markupDocumentPreservesStructuredSource() {
        let source = """
        # Heading
        ## Sub
        - bullet
        1. one
        - [ ] task
        - [x] done

        ```sql
        SELECT 1;
        ```

        | A | B |
        | --- | --- |
        | 1 | 2 |
        """
        let doc = MarkupDocument(source)
        #expect(doc.lines.contains { if case .heading = $0.kind { return true }; return false })
        #expect(doc.lines.contains { if case .subheading = $0.kind { return true }; return false })
        #expect(doc.lines.contains { if case .bullet = $0.kind { return true }; return false })
        #expect(doc.lines.contains { if case .numbered = $0.kind { return true }; return false })
        #expect(doc.lines.contains { if case .checklist(checked: false) = $0.kind { return true }; return false })
        #expect(doc.lines.contains { if case .checklist(checked: true) = $0.kind { return true }; return false })
        #expect(!CodeBlock.blocks(in: source).isEmpty)
        #expect(!TableBlock.tables(in: source).isEmpty)
    }

    @Test
    func returnContinuesBulletList() {
        let edit = DocumentAction.returnEdit(
            text: "- Milk",
            selection: NSRange(location: 6, length: 0)
        )
        #expect(edit != nil)
        let applied = edit!.applied(to: "- Milk")
        #expect(applied.text.hasPrefix("- Milk\n- "))
    }

    @Test
    func backspaceDemotesHeading() {
        let edit = DocumentAction.backspaceEdit(
            text: "# Hi",
            selection: NSRange(location: 2, length: 0)
        )
        #expect(edit != nil)
        let applied = edit!.applied(to: "# Hi")
        #expect(applied.text == "Hi")
    }

    @Test
    func toggleChecklistFlipsMarker() {
        let edit = DocumentAction.toggleChecklistEdit(
            text: "- [ ] Task",
            sourceOffset: 6
        )
        #expect(edit != nil)
        let applied = edit!.applied(to: "- [ ] Task")
        #expect(applied.text.hasPrefix("- [x] "))
    }

    @Test
    func pasteAsCodeWrapsFencesWithoutRewritingBody() {
        let pasted = "print(\"hello\")"
        let edit = DocumentAction.pasteAsCodeEdit(
            pasted,
            language: "python",
            text: "Intro\n",
            selection: NSRange(location: 6, length: 0)
        )
        #expect(edit != nil)
        let applied = edit!.applied(to: "Intro\n")
        #expect(applied.text.contains("```python"))
        #expect(applied.text.contains(pasted))
        #expect(applied.text.hasPrefix("Intro\n"))
    }

    @Test
    func richPasteHTMLBecomesCanonicalSource() {
        let html = "<h1>Title</h1><ul><li>One</li><li>Two</li></ul>"
        let source = RichPasteHTML.source(from: html)
        #expect(source != nil)
        #expect(source!.contains("# Title"))
        #expect(source!.contains("- One"))
        #expect(source!.contains("- Two"))
    }

    @Test
    func codeDetectionRecognizesSQL() {
        let sql = """
        SELECT day, count(*)
        FROM notes
        WHERE project IS NULL
        GROUP BY day;
        """
        let match = CodeDetection.detect(sql)
        #expect(match != nil)
        #expect(match?.language == "sql")
    }

    @Test
    func exportRoundTripKeepsSource() {
        let source = "# Hello\n- Eggs"
        let range = NSRange(location: 0, length: (source as NSString).length)
        let structured = StructuredTextExport.structuredText(from: source, range: range)
        #expect(structured == source)
        let plain = StructuredTextExport.plainText(from: source, range: range)
        #expect(plain.contains("Hello"))
        #expect(plain.contains("Eggs"))
        #expect(!plain.contains("# "))
    }
}
