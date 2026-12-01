import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// Rich text (RTF / RTFD) → As Told source, shared by the iPhone and Mac paste importers so both read a
// clipboard the same way: real text lists become bullets, numbers and checklists, and `.link` runs keep
// their destinations. Moved here verbatim from `RichPasteImport` on 2026-12-01; the Mac had its own copy
// that never learned links (RULES.md §4).

enum RichPasteAttributed {

    /// Converts an attributed string into As Told source, or `nil` when it holds no list structure.
    ///
    /// Rich text says far less about a document than HTML does: it has real *text lists*, which is
    /// exactly the structure As Told can keep, but a heading in RTF is only larger, bolder type. Type
    /// size is not a statement that a line is a heading, so nothing here reads one — a line that merely
    /// looks like a title stays a paragraph.
    static func source(fromAttributed attributed: NSAttributedString) -> String? {
        RichPasteDocument.canonicalSource(document(fromAttributed: attributed))
    }

    static func document(fromAttributed attributed: NSAttributedString) -> [ImportedBlock] {
        let text = attributed.string as NSString
        guard text.length > 0 else { return [] }

        var blocks: [ImportedBlock] = []
        var counter = 1
        // What the paragraph above was, so a list continues its numbering and a new one restarts it.
        // Compared by marker format rather than by object: an importer may hand every paragraph of one
        // list its own `NSTextList`, and restarting at each item would number a list "1. 1. 1.".
        var previousFormat: NSTextList.MarkerFormat?

        // A `.link` attribute is a hyperlink the source *stated* — not an appearance guessed at from
        // blue underlined type — so it is structure that travels (RULES.md §4).
        let carriesLinks = attributed.hasLink(in: NSRange(location: 0, length: text.length))

        for paragraph in paragraphRanges(in: text) {
            let content = carriesLinks
                ? linked(attributed, paragraph: paragraph, text: text)
                : text.substring(with: paragraph)
            let style = paragraph.length > 0
                ? attributed.attribute(.paragraphStyle, at: paragraph.location, effectiveRange: nil) as? NSParagraphStyle
                : nil

            guard let list = style?.textLists.last else {
                previousFormat = nil
                // `startsElement: false` throughout: rich text has no element boundaries to read, only
                // paragraphs, and a blank line between two of them is one the writer actually left.
                blocks.append(.line(ImportedLine(kind: .paragraph, text: content, startsElement: false)))
                continue
            }

            if previousFormat != list.markerFormat { counter = list.startingItemNumber }
            previousFormat = list.markerFormat

            let kind: BlockKind
            let item: String
            if let box = RichPasteDocument.checkbox(startingLine: content) {
                // The list drew a tick box. Reducing it to a bullet — which is what this did until
                // 2026-08-20 — threw away the one thing the writer wants back: a box they can tick.
                (kind, item) = (.checklist(checked: box.checked), box.rest)
            } else if let ticked = checklistFormat(list.markerFormat) {
                (kind, item) = (.checklist(checked: ticked), strippingListMarker(content))
            } else if isOrdered(list.markerFormat) {
                (kind, item) = (.numbered(counter), strippingListMarker(content))
                counter += 1
            } else {
                (kind, item) = (.bullet, strippingListMarker(content))
            }
            blocks.append(.line(ImportedLine(kind: kind, text: item, startsElement: false)))
        }

        return blocks
    }

    /// One paragraph's text, with every `.link` run written as canonical link source.
    private static func linked(_ attributed: NSAttributedString, paragraph: NSRange,
                               text: NSString) -> String {
        guard paragraph.length > 0 else { return "" }
        var out = ""
        var index = paragraph.location
        let end = NSMaxRange(paragraph)

        while index < end {
            var run = NSRange(location: 0, length: 0)
            let value = attributed.attribute(.link, at: index, longestEffectiveRange: &run,
                                             in: NSRange(location: index, length: end - index))
            guard run.length > 0 else { break }
            let words = text.substring(with: run)
            let destination = (value as? URL)?.absoluteString ?? (value as? String)
            out += destination.map { LinkSpan.source(label: words, destination: $0) } ?? words
            index = NSMaxRange(run)
        }
        return out
    }

    /// `NSTextList` has two marker formats that *are* checkboxes. A list that names one is stating
    /// checklist structure as plainly as an `<input type="checkbox">` does.
    private static func checklistFormat(_ format: NSTextList.MarkerFormat) -> Bool? {
        switch format {
        case .box: return false
        case .check: return true
        default: return nil
        }
    }

    private static func paragraphRanges(in text: NSString) -> [NSRange] {
        var ranges: [NSRange] = []
        var start = 0
        // Paragraph separators as TextKit writes them: "\n", and the U+2028/U+2029 an RTF import can use.
        let separators = CharacterSet(charactersIn: "\n\u{2028}\u{2029}")
        while start <= text.length {
            let rest = NSRange(location: start, length: text.length - start)
            let separator = text.rangeOfCharacter(from: separators, options: [], range: rest)
            if separator.location == NSNotFound {
                ranges.append(rest)
                break
            }
            ranges.append(NSRange(location: start, length: separator.location - start))
            start = separator.location + separator.length
        }
        return ranges
    }

    /// The ordinal formats. Everything else — disc, circle, square, hyphen, box, check — is a bullet.
    private static func isOrdered(_ format: NSTextList.MarkerFormat) -> Bool {
        switch format {
        case .decimal, .octal, .lowercaseHexadecimal, .uppercaseHexadecimal,
             .lowercaseAlpha, .uppercaseAlpha, .lowercaseLatin, .uppercaseLatin,
             .lowercaseRoman, .uppercaseRoman:
            return true
        default:
            return false
        }
    }

    /// The glyphs a rich-text list draws in front of an item. Ordinals are handled separately.
    private static let bulletGlyphs: Set<Character> = ["•", "◦", "▪", "▸", "‣", "-", "–", "—",
                                                       "*", "☐", "☑", "◆", "○"]

    /// Removes the marker text a rich-text list item carries in front of its words ("\t•\t", "1.\t").
    ///
    /// Only ever applied to a paragraph the document itself declared a list item, where the marker is a
    /// duplicate of the structure being applied — never to prose, which would be reading a leading dash
    /// as a bullet. Everything before the marker's tab has to *be* a marker, so an item whose own words
    /// contain a tab keeps them.
    private static func strippingListMarker(_ line: String) -> String {
        if let tab = line.prefix(16).lastIndex(of: "\t"),
           isMarkerOnly(line[line.startIndex..<tab]) {
            return String(line[line.index(after: tab)...])
        }

        var rest = line[...].drop(while: { $0 == " " || $0 == "\u{00A0}" })
        if let first = rest.first, bulletGlyphs.contains(first) {
            rest = rest.dropFirst()
        } else {
            let digits = rest.prefix(while: { $0.isASCII && $0.isNumber })
            guard !digits.isEmpty,
                  let terminator = rest.dropFirst(digits.count).first,
                  terminator == "." || terminator == ")"
            else { return line }
            rest = rest.dropFirst(digits.count + 1)
        }
        guard let next = rest.first, next == " " || next == "\u{00A0}" || next == "\t" else { return line }
        return String(rest.drop(while: { $0 == " " || $0 == "\u{00A0}" || $0 == "\t" }))
    }

    /// Whether a run of text is nothing but a list's own marker — blank, a bullet glyph, or an ordinal.
    private static func isMarkerOnly(_ text: Substring) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return true }
        if let only = trimmed.first, trimmed.count == 1, bulletGlyphs.contains(only) { return true }
        let digits = trimmed.prefix(while: { $0.isASCII && $0.isNumber })
        guard !digits.isEmpty else { return false }
        let tail = trimmed.dropFirst(digits.count)
        return tail.isEmpty || tail == "." || tail == ")"
    }
}

private extension NSAttributedString {
    /// Whether any run in `range` carries a `.link`. Answers the common case — rich text with no
    /// hyperlink in it — without walking the string run by run.
    func hasLink(in range: NSRange) -> Bool {
        var found = false
        enumerateAttribute(.link, in: range, options: .longestEffectiveRangeNotRequired) { value, _, stop in
            if value != nil { found = true; stop.pointee = true }
        }
        return found
    }
}
