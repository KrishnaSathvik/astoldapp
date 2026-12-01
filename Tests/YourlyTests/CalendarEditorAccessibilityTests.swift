import Testing
import Foundation
import UIKit
import SwiftUI
@testable import Yourly

/// Phase B5 contracts: the iPhone Calendar at accessibility sizes (AT-016), the wrapping note title,
/// and the sheet header's targets. Standards: PHASE_B5_CALENDAR_EDITOR_ACCESSIBILITY.md.
@MainActor
struct CalendarEditorAccessibilityTests {

    // MARK: Calendar

    /// Seven full-size day circles and their accessibility-size gutters fit the narrowest supported
    /// phone (375 points, minus the 20-point page margins) — so the grid never has to shrink a date
    /// below the touch target to fit a week.
    @Test func sevenAccessibleDaysFitTheNarrowestPhone() {
        let content: CGFloat = 375 - 2 * DSSpacing.screenH
        let week = 7 * MonthGrid.Metrics.dayCircleMax + 6 * MonthGrid.Metrics.accessibleColumnGap
        #expect(week <= content)
        #expect(MonthGrid.Metrics.dayCircleMax >= DSLayout.touchTarget)
    }

    /// Day numbers scale well past the default before they stop, and the cap still fits two digits
    /// inside the circle.
    @Test func dayNumbersScaleToAReadableCapThatFitsTheCircle() {
        #expect(MonthGrid.Metrics.dayTextCap >= 28)
        let widest = ("28" as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: MonthGrid.Metrics.dayTextCap)])
        #expect(widest.width < MonthGrid.Metrics.dayCircleMax - 4)
        #expect(MonthGrid.Metrics.dayCircle == 36)   // unchanged at the default text size
    }

    // MARK: Sheet header

    /// iOS draws a medium-detent sheet at about 96 %; a 48-point control still measures at least 44.
    @Test func sheetHeaderTargetsSurviveTheMediumDetentScale() {
        #expect(DSLayout.sheetHeaderTarget == 48)
        #expect(DSLayout.sheetHeaderTarget * 0.96 >= DSLayout.touchTarget)
    }

    // MARK: Title rules

    @Test func lineBreaksInATitleBecomeSpaces() {
        #expect(NoteTitleRules.insertion("a\nb") == "a b")
        #expect(NoteTitleRules.insertion("a\r\nb") == "a b")
        #expect(NoteTitleRules.insertion("a\u{2028}b\u{2029}c") == "a b c")
        #expect(NoteTitleRules.insertion("one\n\n\ntwo") == "one two")
        #expect(NoteTitleRules.insertion("Trip  notes ✓ తెలుగు") == "Trip  notes ✓ తెలుగు")
        #expect(NoteTitleRules.isReturn("\n"))
        #expect(!NoteTitleRules.isReturn("a\n"))
    }

    // MARK: Title editing, hosted

    private struct Harness {
        let coordinator: BodyTextView.Coordinator
        let page: NotePageView
        let window: UIWindow
        let title: () -> String
        let titleFocused: () -> Bool
        let ended: () -> Int
    }

    private func harness(title initial: String = "Yellowstone notes") -> Harness {
        var body = "First line\nSecond line"
        var range = NSRange(location: 0, length: 0)
        var focused = false
        var titleFocused = false
        var titleValue = initial
        var endedCount = 0
        let parent = BodyTextView(
            text: Binding(get: { body }, set: { body = $0 }),
            selectedRange: Binding(get: { range }, set: { range = $0 }),
            isFocused: Binding(get: { focused }, set: { focused = $0 }),
            isEditable: true,
            keyboardAppearance: .light,
            title: Binding(get: { titleValue }, set: { titleValue = $0 }),
            titleFocused: Binding(get: { titleFocused }, set: { titleFocused = $0 }),
            titleEditingEnded: { endedCount += 1 }
        )
        let co = parent.makeCoordinator()
        let tv = StructuredTextView.make()
        tv.delegate = co
        tv.font = StructuredTextStyle.bodyFont()
        tv.text = body
        let page = NotePageView(textView: tv)
        page.header.titleField.text = initial
        page.header.titleField.delegate = co.titleEditing
        co.page = page
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 852))
        page.frame = CGRect(x: 0, y: 0, width: 353, height: 700)
        window.addSubview(page)
        window.makeKeyAndVisible()
        page.layoutIfNeeded()
        return Harness(coordinator: co, page: page, window: window,
                       title: { titleValue }, titleFocused: { titleFocused }, ended: { endedCount })
    }

    /// Return in the title inserts nothing and hands the caret to the body.
    @Test func returnInTheTitleMovesToTheBodyWithoutANewline() {
        let h = harness()
        let field = h.page.header.titleField
        _ = field.becomeFirstResponder()
        let end = NSRange(location: field.text.utf16.count, length: 0)
        let accepted = h.coordinator.titleEditing.textView(field, shouldChangeTextIn: end, replacementText: "\n")
        #expect(!accepted)
        #expect(field.text == "Yellowstone notes")
        #expect(h.page.textView.isFirstResponder)
        #expect(h.ended() == 1, "leaving the title tidies it once")
    }

    /// A pasted line break becomes a space, as one edit, and the model follows.
    @Test func pastedLineBreaksArriveAsSpaces() {
        let h = harness(title: "")
        let field = h.page.header.titleField
        _ = field.becomeFirstResponder()
        let accepted = h.coordinator.titleEditing.textView(
            field, shouldChangeTextIn: NSRange(location: 0, length: 0), replacementText: "Trip\nnotes")
        #expect(!accepted)
        #expect(field.text == "Trip notes")
        #expect(h.title() == "Trip notes")
        #expect(!field.text.contains("\n"))
    }

    /// A title that already holds a line break — written somewhere else — is shown and kept as it is.
    @Test func anExistingLineBreakIsNotRewrittenByShowingIt() {
        let h = harness(title: "Line one\nLine two")
        #expect(h.page.header.titleField.text == "Line one\nLine two")
        #expect(h.title() == "Line one\nLine two")
    }

    /// As the title wraps, the body starts below its last line — the title never covers the note.
    @Test func theBodyStartsBelowAWrappedTitle() {
        let h = harness()
        let field = h.page.header.titleField
        let shortInset = h.page.textView.textContainerInset.top
        field.text = "Notes from the long winter drive through Yellowstone and everything we packed for it"
        h.page.titleDidChange()
        let header = h.page.header.frame
        let inset = h.page.textView.textContainerInset.top
        #expect(inset > shortInset)
        #expect(inset >= header.height + NotePageHeaderView.gap)
        #expect(field.frame.height == header.height)
    }

    /// Focus is still two-way and the placeholder still follows the text.
    @Test func focusAndPlaceholderFollowTheTitle() {
        let h = harness(title: "")
        let field = h.page.header.titleField
        #expect(!field.placeholderLabel.isHidden)
        _ = field.becomeFirstResponder()
        #expect(h.titleFocused())
        field.insertText("A")
        #expect(field.placeholderLabel.isHidden)
        #expect(h.title() == "A")
        _ = field.resignFirstResponder()
        #expect(!h.titleFocused())
    }
}
