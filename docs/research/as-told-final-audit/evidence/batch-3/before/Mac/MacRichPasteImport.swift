import AppKit
import Foundation
import UniformTypeIdentifiers

/// NSPasteboard adapter for the shared rich-paste pipeline.
/// Flavor priority matches iOS `RichPasteImport` — never invents structure from plain text alone.
enum MacRichPasteImport {
    static let markdownTypes = [
        "net.daringfireball.markdown",
        "public.markdown",
        "text/markdown"
    ]

    static func source(from pasteboard: NSPasteboard = .general) -> String? {
        if let structured = pasteboard.string(forType: .init(StructuredTextExport.pasteboardType)),
           !structured.isEmpty {
            return structured
        }

        if let html = string(from: pasteboard, type: .html),
           let source = RichPasteHTML.source(from: html) {
            return source
        }

        for type in [NSPasteboard.PasteboardType.rtf, .rtfd] {
            guard let data = pasteboard.data(forType: type),
                  let attributed = attributedString(from: data, type: type),
                  let source = source(fromAttributed: attributed)
            else { continue }
            return source
        }

        for name in markdownTypes {
            let type = NSPasteboard.PasteboardType(name)
            guard let markdown = pasteboard.string(forType: type),
                  let source = RichPasteMarkdown.source(from: markdown)
            else { continue }
            return source
        }

        return nil
    }

    static func plainString(from pasteboard: NSPasteboard = .general) -> String? {
        pasteboard.string(forType: .string)
    }

    /// Converts list-bearing attributed text into As Told source (same rules as iOS).
    static func source(fromAttributed attributed: NSAttributedString) -> String? {
        RichPasteDocument.canonicalSource(document(fromAttributed: attributed))
    }

    private static func document(fromAttributed attributed: NSAttributedString) -> [ImportedBlock] {
        let text = attributed.string as NSString
        guard text.length > 0 else { return [] }

        var blocks: [ImportedBlock] = []
        var counter = 1
        var previousFormat: NSTextList.MarkerFormat?

        for paragraph in paragraphRanges(in: text) {
            let content = text.substring(with: paragraph)
            let style = paragraph.length > 0
                ? attributed.attribute(
                    .paragraphStyle,
                    at: paragraph.location,
                    effectiveRange: nil
                ) as? NSParagraphStyle
                : nil

            guard let list = style?.textLists.last else {
                previousFormat = nil
                blocks.append(.line(ImportedLine(kind: .paragraph, text: content, startsElement: false)))
                continue
            }

            if previousFormat != list.markerFormat { counter = list.startingItemNumber }
            previousFormat = list.markerFormat

            let kind: BlockKind
            let item: String
            if let box = RichPasteDocument.checkbox(startingLine: content) {
                (kind, item) = (.checklist(checked: box.checked), box.rest)
            } else if list.markerFormat == .box {
                (kind, item) = (.checklist(checked: false), strippingListMarker(content))
            } else if list.markerFormat == .check {
                (kind, item) = (.checklist(checked: true), strippingListMarker(content))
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

    private static let bulletGlyphs: Set<Character> = [
        "•", "◦", "▪", "▸", "‣", "-", "–", "—", "*", "☐", "☑", "◆", "○"
    ]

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

    private static func isMarkerOnly(_ text: Substring) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return true }
        if let only = trimmed.first, trimmed.count == 1, bulletGlyphs.contains(only) { return true }
        let digits = trimmed.prefix(while: { $0.isASCII && $0.isNumber })
        guard !digits.isEmpty else { return false }
        let tail = trimmed.dropFirst(digits.count)
        return tail.isEmpty || tail == "." || tail == ")"
    }

    private static func paragraphRanges(in text: NSString) -> [NSRange] {
        var ranges: [NSRange] = []
        var start = 0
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

    private static func attributedString(
        from data: Data,
        type: NSPasteboard.PasteboardType
    ) -> NSAttributedString? {
        let documentType: NSAttributedString.DocumentType = type == .rtf ? .rtf : .rtfd
        return try? NSAttributedString(
            data: data,
            options: [.documentType: documentType],
            documentAttributes: nil
        )
    }

    private static func string(
        from pasteboard: NSPasteboard,
        type: NSPasteboard.PasteboardType
    ) -> String? {
        if let string = pasteboard.string(forType: type), !string.isEmpty { return string }
        guard let data = pasteboard.data(forType: type), !data.isEmpty else { return nil }
        for encoding: String.Encoding in [.utf8, .utf16, .windowsCP1252, .isoLatin1] {
            if let string = String(data: data, encoding: encoding), !string.isEmpty { return string }
        }
        return nil
    }
}
