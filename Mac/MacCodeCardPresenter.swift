import AppKit

/// Keeps Mac code cards aligned with the note body (same rules as iOS `CodeCardPresenter`).
@MainActor
final class MacCodeCardPresenter {
    private var cards: [ClosedRange<Int>: MacCodeBlockView] = [:]
    private var plans: [(block: CodeBlock, layout: CodeCardLayout.Layout, mode: MacCodeBlockView.Mode)] = []
    private var measured: [Key: CodeCardLayout.Layout] = [:]

    private struct Key: Hashable {
        let code: String
        let language: String?
        let width: CGFloat
        let textSize: CGFloat
    }

    func plan(for tv: NSTextView, sourceLines: ClosedRange<Int>?) -> [ClosedRange<Int>: CGFloat] {
        let width = (tv.textContainer?.size.width ?? 0) - (tv.textContainer?.lineFragmentPadding ?? 0) * 2
        guard width > 0 else { plans = []; return [:] }
        let textSize = NSFont.preferredFont(forTextStyle: .body).pointSize
        if measured.count > 64 { measured.removeAll(keepingCapacity: true) }

        plans = CodeBlock.blocks(in: tv.string).compactMap { block in
            guard let layout = layout(for: block, width: width, textSize: textSize) else { return nil }
            let editing = sourceLines?.overlaps(block.lineRange) == true
            if editing, block.codeLines.isEmpty { return nil }
            return (block, layout, editing ? .editing : .reading)
        }
        return plans.reduce(into: [:]) { heights, plan in
            guard plan.mode == .reading else { return }
            heights[plan.block.lineRange] = plan.layout.reservedHeight
        }
    }

    private func layout(for block: CodeBlock, width: CGFloat, textSize: CGFloat) -> CodeCardLayout.Layout? {
        let key = Key(code: block.code, language: block.language, width: width, textSize: textSize)
        if let hit = measured[key] { return hit }
        guard let layout = CodeCardLayout.layout(for: block, availableWidth: width) else { return nil }
        measured[key] = layout
        return layout
    }

    func sync(in tv: NSTextView, palette: MacCodeBlockView.Palette) {
        let wanted = Set(plans.map(\.block.lineRange))
        for (range, card) in cards where !wanted.contains(range) {
            card.removeFromSuperview()
            cards[range] = nil
        }
        for plan in plans {
            if let card = cards[plan.block.lineRange] {
                card.update(block: plan.block, layout: plan.layout, palette: palette, mode: plan.mode)
            } else {
                let card = MacCodeBlockView(
                    block: plan.block,
                    layout: plan.layout,
                    palette: palette,
                    mode: plan.mode
                )
                cards[plan.block.lineRange] = card
                tv.addSubview(card)
            }
        }
        position(in: tv)
    }

    func position(in tv: NSTextView) {
        guard !cards.isEmpty, let layoutManager = tv.layoutManager, let container = tv.textContainer
        else { return }
        layoutManager.ensureLayout(for: container)
        let text = tv.string as NSString
        let inset = tv.textContainerInset

        for plan in plans {
            guard let card = cards[plan.block.lineRange] else { continue }
            if plan.mode == .editing {
                let opening = plan.block.lineRange.lowerBound
                guard let strip = blockRect(opening...opening, in: tv, text: text) else { continue }
                card.frame = CGRect(
                    x: strip.minX + inset.width,
                    y: strip.minY + inset.height + CodeCardLayout.Metrics.blockMargin,
                    width: plan.layout.size.width,
                    height: CodeCardLayout.Metrics.headerHeight
                )
            } else {
                guard let rect = blockRect(plan.block.lineRange, in: tv, text: text) else { continue }
                card.frame = CGRect(
                    x: rect.minX + inset.width,
                    y: rect.minY + inset.height + CodeCardLayout.Metrics.blockMargin,
                    width: plan.layout.size.width,
                    height: plan.layout.size.height
                )
            }
        }
    }

    private func blockRect(
        _ lines: ClosedRange<Int>,
        in tv: NSTextView,
        text: NSString
    ) -> CGRect? {
        guard let layoutManager = tv.layoutManager, let container = tv.textContainer else { return nil }
        let doc = MarkupDocument(tv.string)
        guard lines.lowerBound < doc.lines.count, lines.upperBound < doc.lines.count else { return nil }
        let start = doc.lines[lines.lowerBound].sourceRange.location
        let endLine = doc.lines[lines.upperBound]
        let end = endLine.sourceRange.location + endLine.sourceRange.length
        let range = NSRange(location: start, length: max(0, end - start))
        guard range.length > 0 || text.length > 0 else { return nil }
        let glyphRange = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        var rect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: container)
        rect.origin.x = 0
        rect.size.width = container.size.width
        return rect
    }
}
