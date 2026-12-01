import Testing
import SwiftUI
import UIKit
@testable import Yourly

/// Phase B3 contracts for the iPhone library and editor. Standards: PHASE_B3_LIBRARY_EDITOR.md.
@MainActor
struct LibraryEditorStandardsTests {
    /// Section labels, folder rows, and note rows share one leading edge — the page margin.
    @Test func libraryRowsAlignWithTheSectionLabels() {
        #expect(LibraryNotesList.rowInsets.leading == DSSpacing.screenH)
        #expect(LibraryNotesList.rowInsets.trailing == DSSpacing.screenH)
        #expect(DSSpacing.screenH == DSSpacing.s5)   // the section label's row inset
    }

    /// The title wraps at its full 28-point role instead of shrinking or truncating (B5; it was a
    /// one-line field that shrank to fit in B3).
    @Test func editorTitleWrapsAtItsFullSize() {
        let header = NotePageHeaderView(frame: CGRect(x: 0, y: 0, width: 353, height: 80))
        let field = header.titleField
        #expect(!field.isScrollEnabled)
        #expect(field.textContainer.maximumNumberOfLines == 0)
        #expect(field.font?.pointSize == StructuredTextStyle.editorTitleFont().pointSize)
        #expect((field.font?.pointSize ?? 0) > StructuredTextStyle.headingFont().pointSize)
        let oneLine = header.height(forWidth: 353)
        field.text = "Notes from the long winter drive through Yellowstone and everything we packed"
        let wrapped = header.height(forWidth: 353)
        #expect(wrapped > oneLine * 1.8, "a long title takes more than one line")
        #expect(field.accessibilityIdentifier == "Title")
        #expect(field.accessibilityLabel == "Title")
    }

    /// Placeholders are readable: `textSecondary`, which clears 4.5:1 on the canvas in every mode
    /// (DesignSystemTokenTests), not the legacy tertiary at 2.52:1.
    @Test func editorPlaceholdersUseReadableInk() throws {
        let header = NotePageHeaderView(frame: CGRect(x: 0, y: 0, width: 353, height: 80))
        let placeholder = header.titleField.placeholderLabel
        #expect(placeholder.text == "Title")
        #expect(!placeholder.isHidden)
        let traits = UITraitCollection(userInterfaceStyle: .light)
        #expect(placeholder.textColor.resolvedColor(with: traits) == UIColor(Color.ds.textSecondary).resolvedColor(with: traits))
        header.titleField.text = "A title"
        #expect(placeholder.isHidden)
    }

    /// Toolbar glyphs grow with Dynamic Type but stay inside their fixed 44-pt targets.
    @Test func writingToolbarGlyphsFitTheirTargets() {
        #expect(WritingToolbar.glyphCap <= DSLayout.touchTarget / 2)
    }

    /// A search result follows the Home row rule: an untitled note gets no promoted title line.
    @Test func untitledSearchResultHasNoTitleLine() {
        let content = NoteRowContent.make(title: nil, lines: ["I don't know why but today"])
        #expect(content.title == nil)
        #expect(content.previewFont == .ds.noteBody)
    }
}
