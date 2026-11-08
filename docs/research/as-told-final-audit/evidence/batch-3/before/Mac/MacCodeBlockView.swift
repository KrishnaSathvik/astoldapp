import AppKit
import SwiftUI

/// Mac reading/editing chrome for a code block — language label, Copy Code, horizontal scroll.
/// Canonical fences stay in `body`; this view never rewrites source.
@MainActor
final class MacCodeBlockView: NSView {
    struct Palette {
        var surface: NSColor
        var text: NSColor
        var secondaryText: NSColor
        var accent: NSColor
        var tokens: [CodeHighlighting.Token: NSColor]
    }

    enum Mode: Equatable {
        case reading
        case editing
    }

    private(set) var block: CodeBlock
    private(set) var cardLayout: CodeCardLayout.Layout
    private var palette: Palette
    private var mode: Mode

    private let languageLabel = NSTextField(labelWithString: "")
    private let copyButton = NSButton(title: "Copy Code", target: nil, action: nil)
    private let scroller = NSScrollView()
    private let codeView = NSTextView()
    private var copyResetTask: Task<Void, Never>?

    init(block: CodeBlock, layout: CodeCardLayout.Layout, palette: Palette, mode: Mode = .reading) {
        self.block = block
        self.cardLayout = layout
        self.palette = palette
        self.mode = mode
        super.init(frame: CGRect(origin: .zero, size: layout.size))
        wantsLayer = true
        layer?.cornerRadius = CodeCardLayout.Metrics.corner
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true

        languageLabel.font = NSFont.preferredFont(forTextStyle: .caption1)
        languageLabel.isBezeled = false
        languageLabel.drawsBackground = false
        languageLabel.isEditable = false
        languageLabel.lineBreakMode = .byTruncatingTail

        copyButton.bezelStyle = .inline
        copyButton.isBordered = false
        copyButton.target = self
        copyButton.action = #selector(copyCode)
        copyButton.font = NSFont.preferredFont(forTextStyle: .caption1)

        scroller.hasHorizontalScroller = true
        scroller.hasVerticalScroller = false
        scroller.autohidesScrollers = true
        scroller.drawsBackground = false
        scroller.borderType = .noBorder

        codeView.isEditable = false
        codeView.isSelectable = false
        codeView.drawsBackground = false
        codeView.backgroundColor = .clear
        codeView.textContainerInset = .zero
        codeView.textContainer?.lineFragmentPadding = 0
        codeView.textContainer?.widthTracksTextView = false
        codeView.textContainer?.containerSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        codeView.isHorizontallyResizable = true
        codeView.isVerticallyResizable = false
        scroller.documentView = codeView

        addSubview(languageLabel)
        addSubview(copyButton)
        addSubview(scroller)
        apply()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func update(block: CodeBlock, layout: CodeCardLayout.Layout, palette: Palette, mode: Mode) {
        guard self.block != block || self.cardLayout != layout || self.mode != mode else {
            self.palette = palette
            apply()
            return
        }
        self.block = block
        self.cardLayout = layout
        self.palette = palette
        self.mode = mode
        apply()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        apply()
    }

    private func apply() {
        // A layer colour is a snapshot: resolve it in this view's own appearance, not whatever drawing
        // appearance happens to be current, or a Light window gets a Dark card.
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = (mode == .reading ? palette.surface : .clear).cgColor
        }
        scroller.isHidden = mode == .editing

        let name = block.cardLabel
        languageLabel.stringValue = name ?? ""
        languageLabel.textColor = palette.secondaryText
        languageLabel.isHidden = name == nil

        copyButton.title = copyTitle
        copyButton.contentTintColor = palette.accent

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = CodeCardLayout.Metrics.lineSpacing
        paragraph.lineBreakMode = .byClipping
        let code = NSMutableAttributedString(
            string: block.code,
            attributes: [
                .font: CodeCardLayout.font(),
                .foregroundColor: palette.text,
                .paragraphStyle: paragraph
            ]
        )
        if let language = CodeHighlighting.language(named: block.language) {
            for span in CodeHighlighting.spans(in: block.code, language: language) {
                guard let colour = palette.tokens[span.token],
                      NSMaxRange(span.range) <= code.length else { continue }
                code.addAttribute(.foregroundColor, value: colour, range: span.range)
            }
        }
        codeView.textStorage?.setAttributedString(mode == .reading ? code : NSAttributedString())
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let insetH = CodeCardLayout.Metrics.cardInsetH
        let insetV = CodeCardLayout.Metrics.cardInsetV
        let header = CodeCardLayout.Metrics.headerHeight

        // Flipped view (top-down), matching iOS `CodeBlockView`: header on top, code beneath it.
        // NSTextField draws from its top edge, so centre the label's own height in the header strip.
        let labelHeight = languageLabel.intrinsicContentSize.height
        languageLabel.frame = CGRect(x: insetH, y: (header - labelHeight) / 2,
                                     width: bounds.width / 2, height: labelHeight)
        let copyWidth = max(88, copyButton.intrinsicContentSize.width + 16)
        copyButton.frame = CGRect(x: bounds.width - insetH - copyWidth, y: 0,
                                  width: copyWidth, height: header)
        scroller.frame = CGRect(
            x: insetH,
            y: header + insetV,
            width: max(0, bounds.width - insetH * 2),
            height: max(0, bounds.height - header - insetV * 2)
        )
        let codeWidth = max(cardLayout.codeWidth, scroller.bounds.width)
        codeView.frame = CGRect(x: 0, y: 0, width: codeWidth, height: scroller.bounds.height)
        scroller.documentView?.setFrameSize(NSSize(width: codeWidth, height: scroller.bounds.height))
    }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        if hit === copyButton || hit?.isDescendant(of: copyButton) == true { return hit }
        return nil
    }

    private var copyTitle: String { block.isPreformatted ? "Copy Text" : "Copy Code" }

    @objc private func copyCode() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(block.code, forType: .string)
        copyResetTask?.cancel()
        copyButton.title = "Copied"
        copyResetTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled, let self else { return }
            self.copyButton.title = self.copyTitle
        }
    }

    static var dsPalette: Palette {
        Palette(
            surface: NSColor(Color.ds.codeSurface),
            text: NSColor(Color.ds.textPrimary),
            secondaryText: NSColor(Color.ds.textSecondary),
            accent: NSColor(Color.ds.accent),
            tokens: [
                .keyword: NSColor(Color.ds.codeKeyword),
                .string: NSColor(Color.ds.codeString),
                .comment: NSColor(Color.ds.codeComment),
                .number: NSColor(Color.ds.codeNumber),
                .type: NSColor(Color.ds.codeType)
            ]
        )
    }
}
