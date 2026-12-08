import AppKit
import SwiftUI

// AppKit TextKit styling for the Mac structured editor.
// Shares DocumentAction / MarkupDocument / CodeBlock / TableBlock with iOS.
// Storage characters never change here — attributes and gutter drawing only.

extension NSAttributedString.Key {
    static let astHiddenMarker = NSAttributedString.Key("astHiddenMarker")
    static let astTableBlock = NSAttributedString.Key("astTableBlock")
    static let astCodeBlock = NSAttributedString.Key("astCodeBlock")
    static let astLink = NSAttributedString.Key("astLink")
}

enum MacStructuredTextStyle {
    static let listIndent: CGFloat = 28
    static let lineSpacing: CGFloat = 4
    static let checkboxHitWidth: CGFloat = 44
    static let checkboxStrokeWidth: CGFloat = 1.5
    static let checkboxInset: CGFloat = 2
    static let codeInset: CGFloat = 14

    static func bodyFont() -> NSFont {
        NSFont.preferredFont(forTextStyle: .body)
    }

    static func headingFont() -> NSFont {
        scaled(.title2, weight: .semibold)
    }

    static func subheadingFont() -> NSFont {
        NSFont.preferredFont(forTextStyle: .headline)
    }

    static func codeFont() -> NSFont {
        let size = bodyFont().pointSize * 0.92
        return NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
    }

    static func font(for kind: BlockKind) -> NSFont {
        switch kind {
        case .heading: return headingFont()
        case .subheading: return subheadingFont()
        case .paragraph, .bullet, .numbered, .checklist: return bodyFont()
        }
    }

    static func spacingBefore(_ kind: BlockKind) -> CGFloat {
        switch kind {
        case .heading: return bodyFont().boundingRectForFont.height * 0.55
        case .subheading: return bodyFont().boundingRectForFont.height * 0.4
        default: return 0
        }
    }

    static func spacingAfter(_ kind: BlockKind) -> CGFloat {
        switch kind {
        case .heading, .subheading: return 4
        default: return 0
        }
    }

    static func checkboxDiameter(for font: NSFont) -> CGFloat {
        max(14, font.pointSize * 0.95)
    }

    static func checkboxFrame(x: CGFloat, baselineY: CGFloat, font: NSFont) -> CGRect {
        let diameter = checkboxDiameter(for: font)
        let centerY = baselineY - font.xHeight / 2
        return CGRect(
            x: x + checkboxInset,
            y: centerY - diameter / 2,
            width: diameter,
            height: diameter
        )
    }

    static func attributes(
        for kind: BlockKind,
        isFirstLine: Bool,
        textColor: NSColor,
        checkedTextColor: NSColor
    ) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        if !isFirstLine { paragraph.paragraphSpacingBefore = spacingBefore(kind) }
        paragraph.paragraphSpacing = spacingAfter(kind)
        if kind.isList {
            paragraph.firstLineHeadIndent = listIndent
            paragraph.headIndent = listIndent
        }
        let colour: NSColor = {
            if case .checklist(checked: true) = kind { return checkedTextColor }
            return textColor
        }()
        return [
            .font: font(for: kind),
            .paragraphStyle: paragraph,
            .foregroundColor: colour
        ]
    }

    private static func scaled(_ style: NSFont.TextStyle, weight: NSFont.Weight) -> NSFont {
        let base = NSFont.preferredFont(forTextStyle: style)
        let descriptor = base.fontDescriptor.addingAttributes([
            .traits: [NSFontDescriptor.TraitKey.weight: weight]
        ])
        return NSFont(descriptor: descriptor, size: 0) ?? base
    }
}

enum MacStructuredTextStyler {
    @MainActor
    static func apply(
        to storage: NSTextStorage,
        textColor: NSColor,
        secondaryColor: NSColor,
        checkedTextColor: NSColor,
        linkColor: NSColor,
        codeTokens: [CodeHighlighting.Token: NSColor],
        underlinesLinks: Bool,
        tableCards: [ClosedRange<Int>: CGFloat] = [:],
        codeCards: [ClosedRange<Int>: CGFloat] = [:]
    ) {
        let text = storage.string
        let doc = MarkupDocument(text)
        let full = NSRange(location: 0, length: (text as NSString).length)

        storage.beginEditing()
        storage.removeAttribute(.astHiddenMarker, range: full)
        storage.removeAttribute(.astTableBlock, range: full)
        storage.removeAttribute(.astCodeBlock, range: full)
        storage.removeAttribute(.astLink, range: full)
        storage.removeAttribute(.underlineStyle, range: full)
        storage.removeAttribute(.cursor, range: full)
        storage.removeAttribute(.toolTip, range: full)

        for (index, line) in doc.lines.enumerated() {
            let lineEnd = line.sourceRange.location + line.sourceRange.length
            let styled = NSRange(
                location: line.sourceRange.location,
                length: line.sourceRange.length + (lineEnd < full.length ? 1 : 0)
            )
            storage.addAttributes(
                MacStructuredTextStyle.attributes(
                    for: line.kind,
                    isFirstLine: index == 0,
                    textColor: textColor,
                    checkedTextColor: checkedTextColor
                ),
                range: styled
            )
            if line.markerLength > 0 {
                let markerRange = NSRange(location: line.sourceRange.location, length: line.markerLength)
                storage.addAttribute(.astHiddenMarker, value: true, range: markerRange)
            }
            for link in line.links {
                for run in link.hiddenRuns {
                    storage.addAttribute(.astHiddenMarker, value: true, range: run)
                }
                let visible = link.displayRange
                guard visible.length > 0, NSMaxRange(visible) <= full.length else { continue }
                storage.addAttribute(.foregroundColor, value: linkColor, range: visible)
                storage.addAttribute(.astLink, value: link.destination, range: visible)
                // A link says it is one before it is clicked: the pointing hand over its words, and
                // the address it goes to on hover — a labelled link's destination is otherwise hidden.
                storage.addAttribute(.cursor, value: NSCursor.pointingHand, range: visible)
                storage.addAttribute(.toolTip, value: link.destination, range: visible)
                if underlinesLinks {
                    storage.addAttribute(
                        .underlineStyle,
                        value: NSUnderlineStyle.single.rawValue,
                        range: visible
                    )
                    storage.addAttribute(.underlineColor, value: linkColor, range: visible)
                }
            }
        }

        styleTableSource(
            in: storage,
            doc: doc,
            secondaryColor: secondaryColor,
            drawnAsCards: Set(tableCards.keys)
        )
        reserveCards(in: storage, doc: doc, heights: tableCards, full: full)
        styleCodeSource(
            in: storage,
            doc: doc,
            secondaryColor: secondaryColor,
            tokens: codeTokens,
            full: full,
            drawnAsCards: Set(codeCards.keys)
        )
        reserveCards(in: storage, doc: doc, heights: codeCards, full: full)
        storage.endEditing()
    }

    private static func reserveCards(
        in storage: NSTextStorage,
        doc: MarkupDocument,
        heights: [ClosedRange<Int>: CGFloat],
        full: NSRange
    ) {
        for (lineRange, height) in heights {
            let lines: [(line: MarkupDocument.Line, styled: NSRange)] = lineRange.compactMap { index in
                guard index < doc.lines.count else { return nil }
                let line = doc.lines[index]
                let lineEnd = line.sourceRange.location + line.sourceRange.length
                let styled = NSRange(
                    location: line.sourceRange.location,
                    length: line.sourceRange.length + (lineEnd < full.length ? 1 : 0)
                )
                guard styled.length > 0 else { return nil }
                return (line, styled)
            }
            guard !lines.isEmpty else { continue }
            let collapsed: CGFloat = 1
            let tail = CGFloat(max(0, lines.count - 1)) * collapsed
            let first = max(1, height - tail)
            for (offset, entry) in lines.enumerated() {
                let occupies = offset == 0 ? first : collapsed
                let paragraph = NSMutableParagraphStyle()
                paragraph.minimumLineHeight = occupies
                paragraph.maximumLineHeight = occupies
                storage.addAttribute(.paragraphStyle, value: paragraph, range: entry.styled)
                if entry.line.sourceRange.length > 0 {
                    storage.addAttribute(.astHiddenMarker, value: true, range: entry.line.sourceRange)
                }
            }
        }
    }

    private static func styleTableSource(
        in storage: NSTextStorage,
        doc: MarkupDocument,
        secondaryColor: NSColor,
        drawnAsCards: Set<ClosedRange<Int>> = []
    ) {
        let text = storage.string
        guard text.contains("|") else { return }
        let ns = text as NSString

        for table in TableBlock.tables(in: text) where !drawnAsCards.contains(table.lineRange) {
            guard table.lineRange.lowerBound < doc.lines.count else { continue }
            let last = doc.lines[min(table.lineRange.upperBound, doc.lines.count - 1)]
            let start = doc.lines[table.lineRange.lowerBound].sourceRange.location
            let block = NSRange(
                location: start,
                length: last.sourceRange.location + last.sourceRange.length - start
            )
            guard block.length > 0 else { continue }
            storage.addAttribute(.astTableBlock, value: NSValue(range: block), range: block)

            let ruleLine = table.hasHeaderRule ? table.lineRange.lowerBound + 1 : nil
            for lineIndex in table.lineRange where lineIndex < doc.lines.count {
                let line = doc.lines[lineIndex]
                guard line.sourceRange.length > 0 else { continue }
                if lineIndex == ruleLine {
                    storage.addAttribute(.astHiddenMarker, value: true, range: line.sourceRange)
                    let lineEnd = line.sourceRange.location + line.sourceRange.length
                    let paragraphRange = NSRange(
                        location: line.sourceRange.location,
                        length: line.sourceRange.length + (lineEnd < storage.length ? 1 : 0)
                    )
                    let paragraph = NSMutableParagraphStyle()
                    paragraph.minimumLineHeight = 1
                    paragraph.maximumLineHeight = 1
                    storage.addAttribute(.paragraphStyle, value: paragraph, range: paragraphRange)
                    continue
                }
                var index = line.sourceRange.location
                let end = line.sourceRange.location + line.sourceRange.length
                while index < end {
                    if ns.character(at: index) == unichar(124) {
                        storage.addAttribute(
                            .foregroundColor,
                            value: secondaryColor,
                            range: NSRange(location: index, length: 1)
                        )
                    }
                    index += 1
                }
            }
        }
    }

    private static func styleCodeSource(
        in storage: NSTextStorage,
        doc: MarkupDocument,
        secondaryColor: NSColor,
        tokens: [CodeHighlighting.Token: NSColor],
        full: NSRange,
        drawnAsCards: Set<ClosedRange<Int>> = []
    ) {
        let text = storage.string
        guard text.contains(CodeBlock.fence) else { return }
        let font = MacStructuredTextStyle.codeFont()

        for block in CodeBlock.blocks(in: text) where !drawnAsCards.contains(block.lineRange) {
            guard block.lineRange.lowerBound < doc.lines.count,
                  block.lineRange.upperBound < doc.lines.count else { continue }
            let opening = doc.lines[block.lineRange.lowerBound]
            let closing = doc.lines[block.lineRange.upperBound]
            let range = NSRange(
                location: opening.sourceRange.location,
                length: closing.sourceRange.location + closing.sourceRange.length
                    - opening.sourceRange.location
            )
            guard range.length > 0 else { continue }

            storage.addAttribute(.astCodeBlock, value: NSValue(range: range), range: range)
            storage.addAttribute(.font, value: font, range: range)

            guard block.lineRange.upperBound > block.lineRange.lowerBound + 1 else {
                for line in [opening, closing] where line.sourceRange.length > 0 {
                    storage.addAttribute(.foregroundColor, value: secondaryColor, range: line.sourceRange)
                }
                continue
            }

            if let language = CodeHighlighting.language(named: block.language), !tokens.isEmpty {
                let firstCode = doc.lines[block.lineRange.lowerBound + 1]
                let lastCode = doc.lines[block.lineRange.upperBound - 1]
                let start = firstCode.sourceRange.location
                let end = lastCode.sourceRange.location + lastCode.sourceRange.length
                if end > start {
                    for span in CodeHighlighting.spans(in: block.code, language: language) {
                        guard let colour = tokens[span.token] else { continue }
                        let mapped = NSRange(
                            location: start + span.range.location,
                            length: span.range.length
                        )
                        guard mapped.location >= start, NSMaxRange(mapped) <= end else { continue }
                        storage.addAttribute(.foregroundColor, value: colour, range: mapped)
                    }
                }
            }

            let inset = MacStructuredTextStyle.codeInset
            for index in (block.lineRange.lowerBound + 1)...(block.lineRange.upperBound - 1)
            where index < doc.lines.count {
                let line = doc.lines[index]
                let lineEnd = line.sourceRange.location + line.sourceRange.length
                let styled = NSRange(
                    location: line.sourceRange.location,
                    length: line.sourceRange.length + (lineEnd < storage.length ? 1 : 0)
                )
                guard styled.length > 0 else { continue }
                let existing = storage.attribute(
                    .paragraphStyle,
                    at: styled.location,
                    effectiveRange: nil
                ) as? NSParagraphStyle
                let paragraph = (existing?.mutableCopy() as? NSMutableParagraphStyle)
                    ?? NSMutableParagraphStyle()
                paragraph.firstLineHeadIndent = inset
                paragraph.headIndent = inset
                paragraph.tailIndent = -inset
                storage.addAttribute(.paragraphStyle, value: paragraph, range: styled)
            }

            // Same reservation as iOS: the opening fence carries the air above the block, the header
            // strip and the card's top padding; the closing fence the bottom padding and the air below.
            // A block then occupies the same space as source or as a card, and the header strip has
            // room of its own instead of sitting on the first line of code.
            hideFence(opening, in: storage,
                      height: CodeCardLayout.Metrics.blockMargin
                          + CodeCardLayout.Metrics.headerHeight
                          + CodeCardLayout.Metrics.cardInsetV,
                      full: full)
            hideFence(closing, in: storage,
                      height: CodeCardLayout.Metrics.cardInsetV + CodeCardLayout.Metrics.blockMargin,
                      full: full)
        }
    }

    private static func hideFence(
        _ line: MarkupDocument.Line,
        in storage: NSTextStorage,
        height: CGFloat,
        full: NSRange
    ) {
        guard line.sourceRange.length > 0 else { return }
        storage.addAttribute(.astHiddenMarker, value: true, range: line.sourceRange)
        let lineEnd = line.sourceRange.location + line.sourceRange.length
        let paragraphRange = NSRange(
            location: line.sourceRange.location,
            length: line.sourceRange.length + (lineEnd < full.length ? 1 : 0)
        )
        let paragraph = NSMutableParagraphStyle()
        let clamp = max(1, height)
        paragraph.minimumLineHeight = clamp
        paragraph.maximumLineHeight = clamp
        storage.addAttribute(.paragraphStyle, value: paragraph, range: paragraphRange)
    }
}

final class MacStructuredLayoutManager: NSLayoutManager, NSLayoutManagerDelegate {
    var accentColor: NSColor = .labelColor
    var tickColor: NSColor = .white
    var markerColor: NSColor = .secondaryLabelColor
    var tableFill: NSColor = NSColor.labelColor.withAlphaComponent(0.04)
    var codeFill: NSColor = NSColor.labelColor.withAlphaComponent(0.05)

    override init() {
        super.init()
        delegate = self
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        delegate = self
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager,
        shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
        properties props: UnsafePointer<NSLayoutManager.GlyphProperty>,
        characterIndexes: UnsafePointer<Int>,
        font: NSFont,
        forGlyphRange glyphRange: NSRange
    ) -> Int {
        guard let storage = textStorage else {
            layoutManager.setGlyphs(
                glyphs,
                properties: props,
                characterIndexes: characterIndexes,
                font: font,
                forGlyphRange: glyphRange
            )
            return glyphRange.length
        }

        var newProps = Array(UnsafeBufferPointer(start: props, count: glyphRange.length))
        var changed = false
        for i in 0..<glyphRange.length {
            let charIndex = characterIndexes[i]
            if charIndex < storage.length,
               storage.attribute(.astHiddenMarker, at: charIndex, effectiveRange: nil) != nil {
                newProps[i] = .controlCharacter
                changed = true
            }
        }
        guard changed else {
            layoutManager.setGlyphs(
                glyphs,
                properties: props,
                characterIndexes: characterIndexes,
                font: font,
                forGlyphRange: glyphRange
            )
            return glyphRange.length
        }
        newProps.withUnsafeBufferPointer { buffer in
            layoutManager.setGlyphs(
                glyphs,
                properties: buffer.baseAddress!,
                characterIndexes: characterIndexes,
                font: font,
                forGlyphRange: glyphRange
            )
        }
        return glyphRange.length
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager,
        shouldUse action: NSLayoutManager.ControlCharacterAction,
        forControlCharacterAt charIndex: Int
    ) -> NSLayoutManager.ControlCharacterAction {
        guard let storage = textStorage, charIndex < storage.length else { return action }
        if storage.attribute(.astHiddenMarker, at: charIndex, effectiveRange: nil) != nil {
            return .zeroAdvancement
        }
        return action
    }

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: CGPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard let storage = textStorage, let container = textContainers.first else { return }
        let charRange = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)

        storage.enumerateAttribute(.astTableBlock, in: charRange) { value, range, _ in
            guard value != nil else { return }
            let glyphs = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            let bounds = boundingRect(forGlyphRange: glyphs, in: container)
            let rect = CGRect(
                x: origin.x - 10,
                y: origin.y + bounds.minY - 6,
                width: container.size.width + 20,
                height: bounds.height + 12
            )
            tableFill.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10).fill()
        }

        storage.enumerateAttribute(.astCodeBlock, in: charRange) { value, range, _ in
            guard value != nil else { return }
            let glyphs = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            let bounds = boundingRect(forGlyphRange: glyphs, in: container)
            let rect = CGRect(
                x: origin.x,
                y: origin.y + bounds.minY,
                width: container.size.width,
                height: bounds.height
            )
            codeFill.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10).fill()
        }
    }

    override func drawGlyphs(forGlyphRange glyphsToShow: NSRange, at origin: CGPoint) {
        super.drawGlyphs(forGlyphRange: glyphsToShow, at: origin)
        guard let storage = textStorage else { return }
        let charRange = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        let doc = MarkupDocument(storage.string)

        for line in doc.lines where line.kind.isList {
            guard NSIntersectionRange(line.sourceRange, charRange).length > 0
                || NSLocationInRange(line.sourceRange.location, charRange)
                || (line.sourceRange.length == 0 && line.sourceRange.location == charRange.location)
            else { continue }

            let glyphIndex = glyphIndexForCharacter(at: line.sourceRange.location)
            let fragment = lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
            let baselineY = origin.y + fragment.minY + location(forGlyphAt: glyphIndex).y
            drawMarker(for: line.kind, x: origin.x, baselineY: baselineY)
        }
    }

    private func drawMarker(for kind: BlockKind, x: CGFloat, baselineY: CGFloat) {
        let font = MacStructuredTextStyle.font(for: kind)
        switch kind {
        case .bullet:
            drawText("•", font: font, color: markerColor, x: x, baselineY: baselineY)
        case .numbered(let n):
            drawText("\(n).", font: font, color: markerColor, x: x, baselineY: baselineY)
        case .checklist(let checked):
            drawCheckbox(checked: checked, x: x, baselineY: baselineY, font: font)
        case .paragraph, .heading, .subheading:
            break
        }
    }

    private func drawText(
        _ string: String,
        font: NSFont,
        color: NSColor,
        x: CGFloat,
        baselineY: CGFloat
    ) {
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let point = CGPoint(x: x + 6, y: baselineY - font.ascender)
        (string as NSString).draw(at: point, withAttributes: attributes)
    }

    private func drawCheckbox(checked: Bool, x: CGFloat, baselineY: CGFloat, font: NSFont) {
        let frame = MacStructuredTextStyle.checkboxFrame(x: x, baselineY: baselineY, font: font)
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        if !checked {
            let stroke = MacStructuredTextStyle.checkboxStrokeWidth
            context.setStrokeColor(markerColor.cgColor)
            context.setLineWidth(stroke)
            context.strokeEllipse(in: frame.insetBy(dx: stroke / 2, dy: stroke / 2))
            return
        }

        context.setFillColor(accentColor.cgColor)
        context.fillEllipse(in: frame)
        let config = NSImage.SymbolConfiguration(pointSize: frame.width * 0.5, weight: .bold)
        guard let tick = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return }
        let tinted = tick.tinted(with: tickColor)
        let size = tinted.size
        tinted.draw(
            in: CGRect(
                x: frame.midX - size.width / 2,
                y: frame.midY - size.height / 2,
                width: size.width,
                height: size.height
            )
        )
    }
}

private extension NSImage {
    func tinted(with color: NSColor) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        let rect = NSRect(origin: .zero, size: size)
        draw(in: rect)
        color.set()
        rect.fill(using: .sourceAtop)
        image.unlockFocus()
        image.isTemplate = false
        return image
    }
}
