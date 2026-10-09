import AppKit
import SwiftUI

/// Mac reading presentation for a table — drawn grid over reserved source space.
/// Cell edits commit through `onCommit` as ordinary `TextEdit`s against `body`.
@MainActor
final class MacTableCardView: NSView {
    struct Palette {
        var surface: NSColor
        var text: NSColor
        var secondaryText: NSColor
        var separator: NSColor
        var headerFill: NSColor
        var accent: NSColor
    }

    let lineRange: ClosedRange<Int>
    private(set) var table: TableBlock
    private(set) var layout: TableCardLayout.Layout
    private var palette: Palette

    private(set) var editingCell: TableBlock.CellPosition?
    private lazy var cellField: NSTextField = {
        let field = NSTextField()
        field.isBordered = false
        field.focusRingType = .none
        field.drawsBackground = true
        field.backgroundColor = NSColor(Color.ds.canvas)
        field.delegate = self
        field.isHidden = true
        return field
    }()

    var onCommit: ((TableBlock.CellPosition, String) -> Void)?
    var onOpenPreview: (() -> Void)?

    var isEditingACell: Bool { editingCell != nil }

    init(table: TableBlock, layout: TableCardLayout.Layout, palette: Palette) {
        self.lineRange = table.lineRange
        self.table = table
        self.layout = layout
        self.palette = palette
        super.init(frame: CGRect(origin: .zero, size: layout.size))
        wantsLayer = true
        layer?.cornerRadius = TableCardLayout.Metrics.corner
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        addSubview(cellField)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    func update(table: TableBlock, layout: TableCardLayout.Layout, palette: Palette) {
        self.table = table
        self.layout = layout
        self.palette = palette
        needsDisplay = true
        if editingCell != nil { positionCellField() }
    }

    @discardableResult
    func beginEditing(_ position: TableBlock.CellPosition) -> Bool {
        guard !layout.isPreview,
              layout.cellFrame(row: position.row, column: position.column) != nil,
              let value = table.cell(at: position)
        else { return false }
        if let open = editingCell, open != position { commitActiveCellIfNeeded() }
        editingCell = position
        cellField.stringValue = value
        cellField.font = position.row == 0
            ? NSFont.preferredFont(forTextStyle: .body).addingWeight(.semibold)
            : NSFont.preferredFont(forTextStyle: .body)
        cellField.textColor = palette.text
        cellField.alignment = position.column < layout.alignments.count
            ? layout.alignments[position.column] : .left
        cellField.isHidden = false
        positionCellField()
        needsDisplay = true
        window?.makeFirstResponder(cellField)
        return true
    }

    func endEditing() {
        commitActiveCellIfNeeded()
        editingCell = nil
        guard !cellField.isHidden else { return }
        cellField.isHidden = true
        needsDisplay = true
    }

    @discardableResult
    func commitActiveCellIfNeeded() -> Bool {
        guard let position = editingCell else { return false }
        let text = cellField.stringValue
        editingCell = nil
        guard text != table.cell(at: position) else { return false }
        onCommit?(position, text)
        return true
    }

    private func positionCellField() {
        guard let position = editingCell,
              let frame = layout.cellFrame(row: position.row, column: position.column) else { return }
        cellField.frame = frame.insetBy(dx: 0, dy: TableCardLayout.Metrics.rowInsetV)
    }

    override func draw(_ dirtyRect: NSRect) {
        palette.surface.setFill()
        NSBezierPath(
            roundedRect: bounds,
            xRadius: TableCardLayout.Metrics.corner,
            yRadius: TableCardLayout.Metrics.corner
        ).fill()

        palette.headerFill.setFill()
        CGRect(x: 0, y: 0, width: bounds.width, height: layout.headerHeight).fill()

        let rowCount = 1 + layout.rows.count
        for row in 0..<rowCount {
            if row > 0, let top = layout.rowTop(row) {
                palette.separator.withAlphaComponent(0.35).setStroke()
                let line = NSBezierPath()
                line.move(to: NSPoint(x: TableCardLayout.Metrics.cardInsetH, y: top))
                line.line(to: NSPoint(x: bounds.width - TableCardLayout.Metrics.cardInsetH, y: top))
                line.lineWidth = 1
                line.stroke()
            }
            let cells = row == 0 ? layout.header : layout.rows[row - 1].cells
            let font = row == 0
                ? NSFont.preferredFont(forTextStyle: .body).addingWeight(.semibold)
                : NSFont.preferredFont(forTextStyle: .body)
            for column in layout.columnWidths.indices {
                if editingCell?.row == row, editingCell?.column == column { continue }
                guard let frame = layout.cellFrame(row: row, column: column) else { continue }
                let text = column < cells.count ? cells[column] : ""
                let alignment = column < layout.alignments.count ? layout.alignments[column] : .left
                let style = NSMutableParagraphStyle()
                style.alignment = alignment
                style.lineBreakMode = layout.isPreview ? .byTruncatingTail : .byWordWrapping
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font as Any,
                    .foregroundColor: palette.text,
                    .paragraphStyle: style
                ]
                let drawRect = frame.insetBy(dx: 0, dy: TableCardLayout.Metrics.rowInsetV)
                (text as NSString).draw(in: drawRect, withAttributes: attrs)
            }
        }

        if let footer = layout.footer {
            let y = layout.headerHeight + layout.rows.reduce(CGFloat(0)) { $0 + $1.height }
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.preferredFont(forTextStyle: .footnote),
                .foregroundColor: palette.secondaryText
            ]
            let rect = CGRect(
                x: TableCardLayout.Metrics.cardInsetH,
                y: y,
                width: bounds.width - TableCardLayout.Metrics.cardInsetH * 2,
                height: layout.footerHeight
            )
            (footer as NSString).draw(in: rect.insetBy(dx: 0, dy: 6), withAttributes: attrs)
        }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if layout.isPreview {
            onOpenPreview?()
            return
        }
        if let position = layout.cell(at: point) {
            _ = beginEditing(position)
            return
        }
        super.mouseDown(with: event)
    }

    static var dsPalette: Palette {
        Palette(
            surface: NSColor(Color.ds.surface),
            text: NSColor(Color.ds.textPrimary),
            secondaryText: NSColor(Color.ds.textSecondary),
            separator: NSColor(Color.ds.separator),
            headerFill: NSColor(Color.ds.textPrimary).withAlphaComponent(0.04),
            accent: NSColor(Color.ds.accent)
        )
    }
}

extension MacTableCardView: NSTextFieldDelegate {
    func controlTextDidEndEditing(_ obj: Notification) {
        endEditing()
    }

    func control(
        _ control: NSControl,
        textView: NSTextView,
        doCommandBy commandSelector: Selector
    ) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            endEditing()
            return true
        }
        return false
    }
}

private extension NSFont {
    func addingWeight(_ weight: NSFont.Weight) -> NSFont {
        let descriptor = fontDescriptor.addingAttributes([
            .traits: [NSFontDescriptor.TraitKey.weight: weight]
        ])
        return NSFont(descriptor: descriptor, size: pointSize) ?? self
    }
}
