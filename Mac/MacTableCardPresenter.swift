import AppKit

/// Keeps Mac table cards aligned with the note body (same rules as iOS `TableCardPresenter`).
@MainActor
final class MacTableCardPresenter {
    private var cards: [ClosedRange<Int>: MacTableCardView] = [:]
    private var plans: [(table: TableBlock, layout: TableCardLayout.Layout)] = []
    private var measured: [Key: TableCardLayout.Layout] = [:]

    private struct Key: Hashable {
        let rows: [[String]]
        let hasHeaderRule: Bool
        let width: CGFloat
        let textSize: CGFloat
    }

    var isEditingACell: Bool { cards.values.contains { $0.isEditingACell } }

    func plan(for tv: NSTextView, sourceLines: ClosedRange<Int>?) -> [ClosedRange<Int>: CGFloat] {
        _ = sourceLines
        let width = (tv.textContainer?.size.width ?? 0) - (tv.textContainer?.lineFragmentPadding ?? 0) * 2
        guard width > 0 else { plans = []; return [:] }
        let textSize = NSFont.preferredFont(forTextStyle: .body).pointSize
        if measured.count > 64 { measured.removeAll(keepingCapacity: true) }

        plans = TableBlock.tables(in: tv.string).compactMap { table in
            guard let layout = layout(for: table, width: width, textSize: textSize) else { return nil }
            return (table, layout)
        }
        return plans.reduce(into: [:]) { heights, plan in
            heights[plan.table.lineRange] = plan.layout.reservedHeight
        }
    }

    private func layout(for table: TableBlock, width: CGFloat, textSize: CGFloat) -> TableCardLayout.Layout? {
        let key = Key(
            rows: table.rows,
            hasHeaderRule: table.hasHeaderRule,
            width: width,
            textSize: textSize
        )
        if let hit = measured[key] { return hit }
        guard let layout = TableCardLayout.layout(for: table, availableWidth: width) else { return nil }
        measured[key] = layout
        return layout
    }

    func sync(
        in tv: NSTextView,
        palette: MacTableCardView.Palette,
        commit: ((TableBlock, TableBlock.CellPosition, String) -> Void)?,
        openPreview: ((TableBlock) -> Void)?
    ) {
        let wanted = Set(plans.map(\.table.lineRange))
        for (range, card) in cards where !wanted.contains(range) {
            card.endEditing()
            card.removeFromSuperview()
            cards[range] = nil
        }
        for plan in plans {
            let card: MacTableCardView
            if let existing = cards[plan.table.lineRange] {
                existing.update(table: plan.table, layout: plan.layout, palette: palette)
                card = existing
            } else {
                card = MacTableCardView(table: plan.table, layout: plan.layout, palette: palette)
                cards[plan.table.lineRange] = card
                tv.addSubview(card)
            }
            let table = plan.table
            card.onCommit = { position, text in
                commit?(table, position, text)
            }
            card.onOpenPreview = {
                openPreview?(table)
            }
        }
        position(in: tv)
    }

    func commitActiveCellEdits() {
        for card in cards.values { card.endEditing() }
    }

    func position(in tv: NSTextView) {
        guard !cards.isEmpty, let layoutManager = tv.layoutManager, let container = tv.textContainer
        else { return }
        layoutManager.ensureLayout(for: container)
        let inset = tv.textContainerInset
        let doc = MarkupDocument(tv.string)

        for plan in plans {
            guard let card = cards[plan.table.lineRange],
                  plan.table.lineRange.lowerBound < doc.lines.count,
                  plan.table.lineRange.upperBound < doc.lines.count
            else { continue }
            let start = doc.lines[plan.table.lineRange.lowerBound].sourceRange.location
            let endLine = doc.lines[plan.table.lineRange.upperBound]
            let end = endLine.sourceRange.location + endLine.sourceRange.length
            let range = NSRange(location: start, length: max(0, end - start))
            let glyphRange = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            var rect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: container)
            rect.origin.x = 0
            rect.size.width = container.size.width
            card.frame = CGRect(
                x: rect.minX + inset.width,
                y: rect.minY + inset.height + TableCardLayout.Metrics.blockMargin,
                width: plan.layout.size.width,
                height: plan.layout.size.height
            )
        }
    }
}
