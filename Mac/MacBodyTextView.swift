import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// AppKit NSTextView body editor for Mac.
/// Backing store holds raw source; DocumentAction owns structural edits; styler paints attributes only.
struct MacBodyTextView: NSViewRepresentable {
    @Binding var text: String
    var minHeight: CGFloat

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = false

        let storage = NSTextStorage()
        let layout = MacStructuredLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        container.containerSize = NSSize(
            width: 0,
            height: CGFloat.greatestFiniteMagnitude
        )
        layout.addTextContainer(container)

        let tv = MacStructuredTextView(frame: .zero, textContainer: container)
        tv.delegate = context.coordinator
        tv.isRichText = true
        tv.allowsUndo = true
        tv.isEditable = true
        tv.isSelectable = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = true
        tv.drawsBackground = false
        tv.backgroundColor = .clear
        tv.textContainerInset = NSSize(width: 0, height: 6)
        tv.font = MacStructuredTextStyle.bodyFont()
        tv.textColor = NSColor(Color.ds.textPrimary)
        tv.insertionPointColor = NSColor(Color.ds.textPrimary)
        tv.minSize = NSSize(width: 0, height: minHeight)
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.string = text

        context.coordinator.textView = tv
        context.coordinator.applyChrome(to: layout)
        context.coordinator.restyle(tv)

        scroll.documentView = tv
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let tv = scroll.documentView as? MacStructuredTextView else { return }
        context.coordinator.parent = self
        tv.minSize = NSSize(width: 0, height: minHeight)
        if let layout = tv.layoutManager as? MacStructuredLayoutManager {
            context.coordinator.applyChrome(to: layout)
        }
        // Sync store → view whenever SwiftUI holds fresher source (seed, note switch, relaunch).
        // Skip only while composing IME marked text or applying a structural edit.
        let composing = tv.hasMarkedText()
        if !context.coordinator.isApplyingEdit, !composing, tv.string != text {
            let selection = tv.selectedRange()
            tv.string = text
            let length = (tv.string as NSString).length
            let location = min(selection.location, length)
            tv.setSelectedRange(NSRange(location: location, length: min(selection.length, length - location)))
            context.coordinator.restyle(tv)
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MacBodyTextView
        weak var textView: MacStructuredTextView?
        var isApplyingEdit = false

        init(_ parent: MacBodyTextView) {
            self.parent = parent
        }

        func applyChrome(to layout: MacStructuredLayoutManager) {
            layout.accentColor = NSColor(Color.ds.accent)
            layout.tickColor = NSColor(Color.ds.onAccent)
            layout.markerColor = NSColor(Color.ds.textSecondary)
            layout.tableFill = NSColor(Color.ds.textPrimary).withAlphaComponent(0.04)
            layout.codeFill = NSColor(Color.ds.codeSurface)
        }

        func restyle(_ tv: NSTextView) {
            let selection = tv.selectedRange()
            MacStructuredTextStyler.apply(
                to: tv.textStorage!,
                textColor: NSColor(Color.ds.textPrimary),
                secondaryColor: NSColor(Color.ds.textTertiary),
                checkedTextColor: NSColor(Color.ds.textSecondary),
                linkColor: NSColor(Color.ds.link),
                codeTokens: [
                    .keyword: NSColor(Color.ds.codeKeyword),
                    .string: NSColor(Color.ds.codeString),
                    .comment: NSColor(Color.ds.codeComment),
                    .number: NSColor(Color.ds.codeNumber),
                    .type: NSColor(Color.ds.codeType)
                ],
                underlinesLinks: NSWorkspace.shared.accessibilityDisplayShouldDifferentiateWithoutColor
            )
            let length = (tv.string as NSString).length
            let location = min(selection.location, length)
            tv.setSelectedRange(NSRange(location: location, length: min(selection.length, length - location)))
            syncTypingAttributes(tv)
        }

        func syncTypingAttributes(_ tv: NSTextView) {
            let loc = min(tv.selectedRange().location, max(0, (tv.string as NSString).length - 1))
            guard (tv.string as NSString).length > 0,
                  let storage = tv.textStorage else {
                tv.typingAttributes = [
                    .font: MacStructuredTextStyle.bodyFont(),
                    .foregroundColor: NSColor(Color.ds.textPrimary)
                ]
                return
            }
            let attrs = storage.attributes(at: max(0, loc), effectiveRange: nil)
            tv.typingAttributes = attrs
        }

        @discardableResult
        func apply(_ edit: TextEdit, to tv: NSTextView, caret: NSRange? = nil) -> Bool {
            let before = tv.string
            let caretBefore = tv.selectedRange()
            let undoManager = tv.undoManager
            undoManager?.disableUndoRegistration()
            isApplyingEdit = true
            if let storage = tv.textStorage {
                storage.replaceCharacters(in: edit.range, with: edit.string)
            }
            isApplyingEdit = false
            undoManager?.enableUndoRegistration()

            let length = (tv.string as NSString).length
            let target = caret ?? edit.selection
            let location = min(target.location, length)
            tv.setSelectedRange(NSRange(location: location, length: min(target.length, length - location)))
            restyle(tv)
            syncBindings(tv)

            let inverse = edit.inverse(in: before, caret: caretBefore)
            undoManager?.registerUndo(withTarget: self) { [weak tv] coordinator in
                guard let tv else { return }
                coordinator.apply(inverse, to: tv, caret: inverse.selection)
            }
            return true
        }

        private func syncBindings(_ tv: NSTextView) {
            if parent.text != tv.string { parent.text = tv.string }
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            if tv.markedRange().location == NSNotFound { restyle(tv) }
            syncBindings(tv)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView, !isApplyingEdit else { return }
            let selection = tv.selectedRange()
            guard selection.length == 0 else {
                syncBindings(tv)
                return
            }
            let doc = MarkupDocument(tv.string)
            if let escape = doc.caretEscapingHiddenSyntax(from: selection.location, movingForward: true) {
                tv.setSelectedRange(NSRange(location: escape, length: 0))
            } else {
                let line = doc.line(containingSource: selection.location)
                if line.markerLength > 0, selection.location < line.contentStart {
                    tv.setSelectedRange(NSRange(location: line.contentStart, length: 0))
                }
            }
            syncTypingAttributes(tv)
            syncBindings(tv)
        }

        func textView(_ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange, replacementString: String?) -> Bool {
            guard !isApplyingEdit else { return true }
            let text = replacementString ?? ""
            let range = affectedCharRange

            if range.length == 0, !text.isEmpty, textView.markedRange().location == NSNotFound {
                let doc = MarkupDocument(textView.string)
                let line = doc.line(containingSource: range.location)
                var destination: Int?
                if let escape = doc.caretEscapingHiddenSyntax(from: range.location, movingForward: true) {
                    destination = escape
                } else if line.markerLength > 0, range.location < line.contentStart {
                    destination = line.contentStart
                }
                if let destination {
                    let caret = NSRange(location: destination, length: 0)
                    let edit = text == "\n"
                        ? (DocumentAction.returnEdit(text: textView.string, selection: caret)
                            ?? DocumentAction.insertEdit(text, selection: caret))
                        : DocumentAction.insertEdit(text, selection: caret)
                    if apply(edit, to: textView) { return false }
                }
            }

            if text == "\n" {
                if let edit = DocumentAction.returnEdit(text: textView.string, selection: range),
                   apply(edit, to: textView) {
                    return false
                }
                return true
            }

            if !text.isEmpty,
               let edit = DocumentAction.prefixNormalizationEdit(
                   text: textView.string,
                   selection: range,
                   replacementText: text
               ),
               apply(edit, to: textView) {
                return false
            }

            if !text.isEmpty,
               let edit = DocumentAction.markerReplacementEdit(
                   text: textView.string,
                   selection: range,
                   replacementText: text
               ),
               apply(edit, to: textView) {
                return false
            }

            if text.isEmpty, textView.selectedRange().length == 0 {
                if let edit = DocumentAction.backspaceEdit(
                    text: textView.string,
                    selection: textView.selectedRange()
                ), apply(edit, to: textView) {
                    return false
                }
            }

            return true
        }
    }
}

final class MacStructuredTextView: NSTextView {
    override func paste(_ sender: Any?) {
        if let structured = MacRichPasteImport.source(), !structured.isEmpty,
           let coordinator = delegate as? MacBodyTextView.Coordinator {
            let edit = DocumentAction.pasteEdit(structured, text: string, selection: selectedRange())
            if coordinator.apply(edit, to: self) { return }
        }

        if let coordinator = delegate as? MacBodyTextView.Coordinator,
           let plain = MacRichPasteImport.plainString() {
            if let match = CodeDetection.detect(plain),
               let edit = DocumentAction.pasteAsCodeEdit(
                   plain,
                   language: match.language,
                   text: string,
                   selection: selectedRange()
               ),
               coordinator.apply(edit, to: self) {
                return
            }
            if PreformattedDetection.isDiagram(plain),
               let edit = DocumentAction.pasteAsPreformattedEdit(
                   plain,
                   text: string,
                   selection: selectedRange()
               ),
               coordinator.apply(edit, to: self) {
                return
            }
        }

        super.pasteAsPlainText(sender)
    }

    override func copy(_ sender: Any?) {
        writeSelectionToPasteboard()
    }

    override func cut(_ sender: Any?) {
        guard let coordinator = delegate as? MacBodyTextView.Coordinator else {
            super.cut(sender)
            return
        }
        let range = StructuredTextExport.copyRange(in: string, selection: selectedRange())
        writeSelectionToPasteboard()
        let edit = TextEdit(
            range: range,
            string: "",
            selection: NSRange(location: range.location, length: 0)
        )
        _ = coordinator.apply(edit, to: self)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let offset = characterIndexForInsertion(at: point) {
            let doc = MarkupDocument(string)
            let line = doc.line(containingSource: offset)
            if case .checklist = line.kind {
                let glyphIndex = layoutManager?.glyphIndexForCharacter(at: line.sourceRange.location) ?? 0
                let fragment = layoutManager?.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
                    ?? .zero
                let inset = textContainerOrigin
                let gutterMaxX = inset.x + MacStructuredTextStyle.checkboxHitWidth
                if point.x <= gutterMaxX,
                   point.y >= inset.y + fragment.minY,
                   point.y <= inset.y + fragment.maxY,
                   let coordinator = delegate as? MacBodyTextView.Coordinator,
                   let edit = DocumentAction.toggleChecklistEdit(
                       text: string,
                       sourceOffset: line.sourceRange.location
                   ) {
                    _ = coordinator.apply(edit, to: self)
                    return
                }
            }
            if let storage = textStorage,
               offset < storage.length,
               let destination = storage.attribute(.astLink, at: offset, effectiveRange: nil) as? String,
               let url = URL(string: destination),
               ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                // Reading-style open on Command-click; otherwise place caret.
                if event.modifierFlags.contains(.command) {
                    NSWorkspace.shared.open(url)
                    return
                }
            }
        }
        super.mouseDown(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu(title: "Edit")
        if MacRichPasteImport.plainString() != nil {
            menu.addItem(NSMenuItem.separator())
            menu.addItem(withTitle: "Paste as Code", action: #selector(pasteAsCode), keyEquivalent: "")
            menu.addItem(
                withTitle: "Paste as Preformatted",
                action: #selector(pasteAsPreformatted),
                keyEquivalent: ""
            )
        }
        return menu
    }

    @objc func pasteAsCode() {
        guard let coordinator = delegate as? MacBodyTextView.Coordinator,
              let pasted = MacRichPasteImport.plainString(),
              let edit = DocumentAction.pasteAsCodeEdit(
                  pasted,
                  text: string,
                  selection: selectedRange()
              )
        else { return }
        _ = coordinator.apply(edit, to: self)
    }

    @objc func pasteAsPreformatted() {
        guard let coordinator = delegate as? MacBodyTextView.Coordinator,
              let pasted = MacRichPasteImport.plainString(),
              let edit = DocumentAction.pasteAsPreformattedEdit(
                  pasted,
                  text: string,
                  selection: selectedRange()
              )
        else { return }
        _ = coordinator.apply(edit, to: self)
    }

    private func writeSelectionToPasteboard() {
        let selection = selectedRange()
        guard selection.length > 0 else { return }
        let board = NSPasteboard.general
        board.clearContents()
        var items: [NSPasteboard.PasteboardType: Data] = [
            .string: Data(StructuredTextExport.plainText(from: string, range: selection).utf8)
        ]
        if let html = StructuredTextExport.html(from: string, range: selection) {
            items[.html] = Data(html.utf8)
        }
        if let structured = StructuredTextExport.structuredText(from: string, range: selection) {
            items[.init(StructuredTextExport.pasteboardType)] = Data(structured.utf8)
        }
        board.declareTypes(Array(items.keys), owner: nil)
        for (type, data) in items {
            board.setData(data, forType: type)
        }
    }

    private func characterIndexForInsertion(at point: NSPoint) -> Int? {
        guard let layoutManager, let textContainer else { return nil }
        let location = NSPoint(
            x: point.x - textContainerOrigin.x,
            y: point.y - textContainerOrigin.y
        )
        var fraction: CGFloat = 0
        let index = layoutManager.characterIndex(
            for: location,
            in: textContainer,
            fractionOfDistanceBetweenInsertionPoints: &fraction
        )
        return index
    }
}
