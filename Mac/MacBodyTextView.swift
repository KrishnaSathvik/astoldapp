import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Handle for Mac writing chrome — style actions land in the live text view.
/// The Mac twin of iOS `BodyEditorActions`: the toolbar and the Format menu reach the editor through
/// this, never by holding the text view themselves.
@MainActor
final class MacBodyEditorActions {
    fileprivate var applyStyle: ((BlockStyle) -> Void)?
    fileprivate var currentStyle: (() -> BlockStyle?)?
    fileprivate var selectionInCode: (() -> Bool)?
    fileprivate var commitAndRead: (() -> String?)?
    fileprivate var editingCaret: (() -> Int?)?
    fileprivate var insertVoice: ((String, Int) -> Bool)?
    fileprivate var focusBody: (() -> Void)?

    /// Called whenever the caret or the text moves, so the toolbar can show the style under the caret.
    var onSelectionChange: (() -> Void)?
    /// Called when a table preview card asks to show its whole table.
    var onOpenTable: ((TableBlock) -> Void)?
    /// Starts in-note voice in this editor — set by the editor view, invoked by the menu bar.
    var startVoice: (() -> Void)?

    func apply(_ style: BlockStyle) { applyStyle?(style) }
    func current() -> BlockStyle? { currentStyle?() }
    func inCode() -> Bool { selectionInCode?() ?? false }

    /// Commits any open table cell into the body and returns the body as it now stands — `nil` when no
    /// editor is attached. Every save / teardown path calls this first, so an open cell is never lost.
    func commitPendingEdits() -> String? { commitAndRead?() }

    /// The body's caret as a UTF-16 source offset **if the body is being edited**, else `nil`.
    ///
    /// `nil` is an answer, not a failure: a note being read, or one whose title has focus, has no caret
    /// in the body, and voice then appends to the end (`docs/04-voice-transcription.md` §8).
    func voiceCaret() -> Int? { editingCaret?() }

    /// Moves keyboard focus to the body, keeping its own selection — Return in the title (B6).
    func focusBodyText() { focusBody?() }

    /// Insert a transcript at a UTF-16 offset as **one** undoable edit (`docs/10-voice-v2.md` §15),
    /// leaving the caret after it. Returns `false` when no text view is attached any more, so the
    /// caller can fall back to writing the stored note.
    func insertTranscript(_ transcript: String, atUTF16 offset: Int) -> Bool {
        insertVoice?(transcript, offset) ?? false
    }
}

/// AppKit NSTextView body editor for Mac.
/// Backing store holds raw source; DocumentAction owns structural edits; styler paints attributes only.
struct MacBodyTextView: NSViewRepresentable {
    /// The ink for source the reader still reads while editing — a table's pipes, an empty code
    /// block's fences. `textSecondary`, as on iPhone (docs/03 §4.7, B3): legacy `textTertiary` measured
    /// 2.52:1 on the page, under the 4.5:1 readable text needs (B7, 2026-11-24).
    static let sourceMarkerInk = Color.ds.textSecondary

    @Binding var text: String
    var minHeight: CGFloat
    var actions: MacBodyEditorActions? = nil
    /// Off while a voice capture owns the note: the transcript's landing place was fixed when recording
    /// began, and typing above it in the meantime would move the text out from under that anchor.
    var isEditable: Bool = true

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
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
        context.coordinator.bindActions()
        context.coordinator.applyChrome(to: layout)
        context.coordinator.restyle(tv)

        scroll.documentView = tv
        #if DEBUG
        context.coordinator.placeDebugCaretIfRequested(in: tv)
        #endif
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let tv = scroll.documentView as? MacStructuredTextView else { return }
        context.coordinator.parent = self
        context.coordinator.bindActions()
        if tv.isEditable != isEditable {
            tv.isEditable = isEditable
            if !isEditable, tv.window?.firstResponder === tv { tv.window?.makeFirstResponder(nil) }
        }
        tv.minSize = NSSize(width: 0, height: minHeight)
        if let layout = tv.layoutManager as? MacStructuredLayoutManager {
            context.coordinator.applyChrome(to: layout)
        }
        // Sync store → view whenever SwiftUI holds fresher source (seed, note switch, relaunch).
        // Skip only while composing IME marked text or applying a structural edit.
        let composing = tv.hasMarkedText()
        if !context.coordinator.isApplyingEdit, !composing, tv.string != text {
            let selection = tv.selectedRange()
            // Inside a SwiftUI update: AppKit reports these selection changes, and they must not be
            // written back as state. The editor redraws its toolbar from `bodyText` changing instead.
            context.coordinator.isApplyingExternalText = true
            tv.string = text
            let length = (tv.string as NSString).length
            let location = min(selection.location, length)
            tv.setSelectedRange(NSRange(location: location, length: min(selection.length, length - location)))
            context.coordinator.restyle(tv)
            context.coordinator.isApplyingExternalText = false
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MacBodyTextView
        weak var textView: MacStructuredTextView?
        var isApplyingEdit = false
        let codeCards = MacCodeCardPresenter()
        let tableCards = MacTableCardPresenter()

        init(_ parent: MacBodyTextView) {
            self.parent = parent
        }

        func bindActions() {
            guard let actions = parent.actions else { return }
            actions.applyStyle = { [weak self] style in
                self?.applyStyle(style)
            }
            actions.currentStyle = { [weak self] in
                guard let tv = self?.textView else { return nil }
                return BlockStyle.current(in: tv.string, selection: tv.selectedRange())
            }
            actions.selectionInCode = { [weak self] in
                guard let tv = self?.textView else { return false }
                let line = StructuredText.lineIndex(of: tv.selectedRange().location, in: tv.string as NSString)
                return CodeBlock.blocks(in: tv.string).contains { $0.lineRange.contains(line) }
            }
            actions.commitAndRead = { [weak self] in
                guard let self, let tv = self.textView else { return nil }
                self.tableCards.commitActiveCellEdits()
                return tv.string
            }
            actions.editingCaret = { [weak self] in
                guard let tv = self?.textView, tv.window?.firstResponder === tv else { return nil }
                return tv.selectedRange().location
            }
            actions.focusBody = { [weak self] in
                guard let tv = self?.textView, tv.isEditable else { return }
                tv.window?.makeFirstResponder(tv)
            }
            actions.insertVoice = { [weak self] transcript, offset in
                guard let self, let tv = self.textView else { return false }
                self.tableCards.commitActiveCellEdits()
                let before = tv.string
                let (after, cursor) = VoiceStructureParser.apply(transcript, into: before, atUTF16: offset)
                guard after != before else { return true }
                // The difference, not a reassignment: one replace through the editor's own edit path
                // is what makes the whole transcription a single Undo.
                let caret = NSRange(location: cursor, length: 0)
                return self.apply(TextEdit.diff(from: before, to: after, caret: caret), to: tv, caret: caret)
            }
        }

        func applyChrome(to layout: MacStructuredLayoutManager) {
            layout.accentColor = NSColor(Color.ds.accent)
            layout.tickColor = NSColor(Color.ds.onAccent)
            layout.markerColor = NSColor(Color.ds.textSecondary)
            layout.tableFill = NSColor(Color.ds.textPrimary).withAlphaComponent(0.04)
            layout.codeFill = NSColor(Color.ds.codeSurface)
        }

        /// What the last restyle rendered as source — the lines the caret was in — so a caret move that
        /// stays on the same lines does not repaint the note (iOS `renderedSourceLines`).
        private var renderedSourceLines: ClosedRange<Int>??
        private var previousCaret = 0
        /// True only while `updateNSView` applies text SwiftUI already holds.
        var isApplyingExternalText = false

        /// Re-applies structure styling (attributes only) and rebuilds the cards it made room for.
        /// Only the code block the caret is in shows its source; every other block stays a card.
        /// - Parameter editing: overrides the first-responder check while focus is mid-change.
        func restyle(_ tv: NSTextView, editing: Bool? = nil) {
            let selection = tv.selectedRange()
            let editing = editing ?? (tv.window?.firstResponder === tv)
            let sourceLines: ClosedRange<Int>? = editing
                ? StructuredText.lineIndices(touchedBy: selection, in: tv.string as NSString)
                : nil
            renderedSourceLines = .some(sourceLines)
            let tableHeights = tableCards.plan(for: tv, sourceLines: sourceLines)
            let codeHeights = codeCards.plan(for: tv, sourceLines: sourceLines)

            MacStructuredTextStyler.apply(
                to: tv.textStorage!,
                textColor: NSColor(Color.ds.textPrimary),
                secondaryColor: NSColor(MacBodyTextView.sourceMarkerInk),
                checkedTextColor: NSColor(Color.ds.textSecondary),
                linkColor: NSColor(Color.ds.link),
                codeTokens: MacCodeBlockView.dsPalette.tokens,
                // Always: colour alone read as plain text (RULES.md §4).
                underlinesLinks: true,
                tableCards: tableHeights,
                codeCards: codeHeights
            )
            let length = (tv.string as NSString).length
            let location = min(selection.location, length)
            tv.setSelectedRange(NSRange(location: location, length: min(selection.length, length - location)))
            syncTypingAttributes(tv)
            tableCards.sync(
                in: tv,
                palette: MacTableCardView.dsPalette,
                commit: { [weak self] table, position, text in
                    self?.commitCell(table, at: position, to: text, in: tv)
                },
                openPreview: { [weak self] table in
                    self?.parent.actions?.onOpenTable?(table)
                }
            )
            codeCards.sync(in: tv, palette: MacCodeBlockView.dsPalette)
        }

        #if DEBUG
        /// `-editorCaret <text>`: focus the body with the caret at `<text>` — for capturing the editing
        /// state of a block in screenshots. DEBUG only.
        func placeDebugCaretIfRequested(in tv: NSTextView) {
            let args = ProcessInfo.processInfo.arguments
            guard let index = args.firstIndex(of: "-editorCaret"), index + 1 < args.count else { return }
            let needle = args[index + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak tv] in
                guard let tv else { return }
                let found = (tv.string as NSString).range(of: needle)
                guard found.location != NSNotFound else { return }
                tv.window?.makeFirstResponder(tv)
                tv.setSelectedRange(NSRange(location: found.location, length: 0))
                tv.scrollRangeToVisible(found)
            }
        }
        #endif

        /// Focus moving in or out of the body flips the caret's code block between card and source.
        func focusChanged(_ tv: NSTextView, isFocused: Bool) {
            restyle(tv, editing: isFocused)
            parent.actions?.onSelectionChange?()
        }

        /// A new column width re-measures every card (window resize, sidebar toggle).
        func widthChanged(_ tv: NSTextView) {
            restyle(tv)
        }

        func applyStyle(_ style: BlockStyle) {
            guard let tv = textView, tv.isEditable else { return }
            // The toolbar and the Format menu act on the body even when focus is in the title: the
            // style lands at the body's own selection, and the body takes focus so the result is seen.
            if tv.window?.firstResponder !== tv { tv.window?.makeFirstResponder(tv) }
            let edit = DocumentAction.setBlockKindEdit(
                style.kind,
                text: tv.string,
                selection: tv.selectedRange()
            )
            _ = apply(edit, to: tv)
        }

        private func commitCell(
            _ table: TableBlock,
            at position: TableBlock.CellPosition,
            to text: String,
            in tv: NSTextView
        ) {
            guard let current = TableBlock.tables(in: tv.string)
                .first(where: { $0.lineRange == table.lineRange }),
                  let edit = TableBlock.cellEdit(
                      in: tv.string,
                      table: current,
                      at: position,
                      text: text
                  )
            else { return }
            let caret = tv.selectedRange()
            _ = apply(edit, to: tv, caret: caret)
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
            defer { if !isApplyingExternalText { parent.actions?.onSelectionChange?() } }
            let selection = tv.selectedRange()
            guard selection.length == 0 else {
                syncBindings(tv)
                return
            }
            let movingForward = selection.location >= previousCaret
            let doc = MarkupDocument(tv.string)
            if let escape = doc.caretEscapingHiddenSyntax(from: selection.location, movingForward: movingForward) {
                tv.setSelectedRange(NSRange(location: escape, length: 0))
            } else {
                let line = doc.line(containingSource: selection.location)
                if line.markerLength > 0, selection.location < line.contentStart {
                    tv.setSelectedRange(NSRange(location: line.contentStart, length: 0))
                }
            }
            // A hidden table rule and a hidden code fence are not places: the caret would be invisible
            // and the next keystroke would break the block back into prose (iOS parity, RULES.md §7).
            if tv.selectedRange().length == 0,
               let escape = TableBlock.caretEscape(in: tv.string, from: tv.selectedRange().location,
                                                   movingForward: movingForward),
               escape != tv.selectedRange().location {
                tv.setSelectedRange(NSRange(location: escape, length: 0))
            }
            if tv.selectedRange().length == 0,
               let escape = CodeBlock.caretEscape(in: tv.string, from: tv.selectedRange().location,
                                                  movingForward: movingForward),
               escape != tv.selectedRange().location {
                tv.setSelectedRange(NSRange(location: escape, length: 0))
            }
            previousCaret = tv.selectedRange().location
            syncTypingAttributes(tv)
            syncBindings(tv)

            // Moving the caret into or out of a code block flips it between card and source. Narrow on
            // purpose: only while the body has focus, only in a note holding a block, only on a line change.
            guard tv.window?.firstResponder === tv,
                  tv.string.contains(CodeBlock.fence) || tv.string.contains("|") else { return }
            let lines = StructuredText.lineIndices(touchedBy: tv.selectedRange(), in: tv.string as NSString)
            if renderedSourceLines != .some(.some(lines)) { restyle(tv) }
        }

        func textView(_ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange, replacementString: String?) -> Bool {
            guard !isApplyingEdit else { return true }
            let text = replacementString ?? ""
            let range = affectedCharRange

            if text.utf16.count > 1, let note = RichPasteMarkdown.noteIfPlainText(text) {
                let edit = DocumentAction.pasteEdit(note, text: textView.string, selection: range)
                if apply(edit, to: textView) { return false }
            }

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
    private var coordinator: MacBodyTextView.Coordinator? { delegate as? MacBodyTextView.Coordinator }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { coordinator?.focusChanged(self, isFocused: true) }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { coordinator?.focusChanged(self, isFocused: false) }
        return resigned
    }

    override func setFrameSize(_ newSize: NSSize) {
        let widthChanged = abs(newSize.width - frame.width) > 0.5
        super.setFrameSize(newSize)
        guard widthChanged else { return }
        // Deferred: restyling changes the text's height, which would re-enter this mid-layout.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.coordinator?.widthChanged(self)
        }
    }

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
            if let note = RichPasteMarkdown.noteIfPlainText(plain) {
                let edit = DocumentAction.pasteEdit(note, text: string, selection: selectedRange())
                if coordinator.apply(edit, to: self) { return }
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
        }
        // A single click on a link opens it (the pointer is already a hand over its words). Three
        // ways keep a link editable without fighting the writer (RULES.md §7): Option-click places the
        // caret in it, a click while the caret is already inside that link moves the caret, and a
        // double-click or drag still selects. Command-click opens, as it always did.
        if event.clickCount == 1,
           !event.modifierFlags.contains(.option),
           !event.modifierFlags.contains(.shift),
           case let (url, range)? = link(at: point) {
            let editingThisLink = window?.firstResponder === self
                && selectedRange().length == 0
                && selectedRange().location > range.location
                && selectedRange().location < NSMaxRange(range)
            if event.modifierFlags.contains(.command) || !editingThisLink {
                NSWorkspace.shared.open(url)
                return
            }
        }
        super.mouseDown(with: event)
    }

    /// The link whose visible words are under `point` (view coordinates), and the run of those words.
    ///
    /// Hit-tested against the glyph's own box, not the nearest glyph: a click in the margin past the
    /// end of a line must not open the link that happens to end it.
    func link(at point: NSPoint) -> (URL, NSRange)? {
        guard let layoutManager, let textContainer, let storage = textStorage, storage.length > 0
        else { return nil }
        let origin = textContainerOrigin
        let local = NSPoint(x: point.x - origin.x, y: point.y - origin.y)
        let glyph = layoutManager.glyphIndex(for: local, in: textContainer,
                                             fractionOfDistanceThroughGlyph: nil)
        let box = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1),
                                             in: textContainer)
        guard box.contains(local) else { return nil }
        let character = layoutManager.characterIndexForGlyph(at: glyph)
        guard character < storage.length else { return nil }
        var range = NSRange(location: NSNotFound, length: 0)
        guard let destination = storage.attribute(
                .astLink, at: character, longestEffectiveRange: &range,
                in: NSRange(location: 0, length: storage.length)) as? String,
              LinkSpan.isAbsoluteWebURL(destination),
              let url = URL(string: destination)
        else { return nil }
        return (url, range)
    }

    @objc private func openLinkFromMenu(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func copyLinkFromMenu(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        let board = NSPasteboard.general
        board.clearContents()
        board.writeObjects([url as NSURL])
        board.setString(url.absoluteString, forType: .string)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu(title: "Edit")
        // Right-click on a link: open it, or copy where it goes.
        if case let (url, _)? = link(at: convert(event.locationInWindow, from: nil)) {
            let open = NSMenuItem(title: "Open Link", action: #selector(openLinkFromMenu(_:)),
                                  keyEquivalent: "")
            open.target = self
            open.representedObject = url
            let copy = NSMenuItem(title: "Copy Link", action: #selector(copyLinkFromMenu(_:)),
                                  keyEquivalent: "")
            copy.target = self
            copy.representedObject = url
            menu.insertItem(NSMenuItem.separator(), at: 0)
            menu.insertItem(copy, at: 0)
            menu.insertItem(open, at: 0)
        }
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
