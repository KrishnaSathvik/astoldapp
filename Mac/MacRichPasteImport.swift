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

    /// Rich text → As Told source, through the same shared reader as iOS (`RichPasteAttributed`),
    /// so list structure *and* links survive a rich-text paste on both platforms.
    static func source(fromAttributed attributed: NSAttributedString) -> String? {
        RichPasteAttributed.source(fromAttributed: attributed)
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
