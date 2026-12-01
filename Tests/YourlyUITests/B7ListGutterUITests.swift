import XCTest

/// Phase B7: list items at the largest accessibility text size. The gutter widens to the marker drawn
/// in it, so the ring a reader can see is a ring they can tick — across its whole width, not only the
/// first 44 points of it — and typing in a list behaves as it does at the default size.
final class B7ListGutterUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launchAtTheLargestText() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-openSampleEditor", "-exposeSourceForTests", "-resetStore",
                               "-UIPreferredContentSizeCategoryName",
                               "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 15), "editor body did not appear")
        return app
    }

    /// At AX5 the ring is ~56 points wide. A tap on its right-hand part — past the old 44-point hit
    /// width — ticks it rather than dropping a caret into the gutter.
    func testAtTheLargestTextTheWholeRingTicks() {
        let app = launchAtTheLargestText()
        let field = app.textViews.firstMatch
        field.tap()
        field.typeText("- [ ] Task")
        XCTAssertEqual(field.value as? String, "- [ ] Task")

        let title = app.textViews["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        // The body's first line starts 18 points under the title (`NotePageHeaderView.gap` plus the
        // body inset); at AX5 a line is ~63 points tall, so +50 is inside it.
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: field.frame.minX + 52, dy: title.frame.maxY + 50))
            .tap()

        let toggled = expectation(for: NSPredicate(format: "value == %@", "- [x] Task"), evaluatedWith: field)
        wait(for: [toggled], timeout: 5)
    }

    /// Keyboard editing at AX5: Return continues a numbered list past 9 into 10, and Return on the
    /// empty item leaves the list — the same structure as at the default size.
    func testAtTheLargestTextNumberingContinuesPastNine() {
        let app = launchAtTheLargestText()
        let field = app.textViews.firstMatch
        field.tap()
        field.typeText("9. Nine\nTen\n\nAfter")
        XCTAssertEqual(field.value as? String, "9. Nine\n10. Ten\nAfter")
    }
}

/// Phase B7 screenshot evidence for the list gutter. **Not a test of behaviour**; skipped unless
/// `B7_CAPTURE_DIR` is set (pass `TEST_RUNNER_B7_CAPTURE_DIR` to `xcodebuild`). `B7_CAPTURE_AX=1`
/// launches at AX5; `B7_CAPTURE_PREFIX` names the files. Appearance is the simulator's.
final class B7EvidenceCaptureUITests: XCTestCase {
    private var directory: URL!
    private var prefix = ""
    private var largestText = false

    override func setUpWithError() throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["B7_CAPTURE_DIR"], !dir.isEmpty else {
            throw XCTSkip("B7 evidence capture runs only when B7_CAPTURE_DIR is set")
        }
        directory = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        prefix = env["B7_CAPTURE_PREFIX"] ?? "shot"
        largestText = env["B7_CAPTURE_AX"] == "1"
        continueAfterFailure = true
    }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        var args = ["-hasCompletedWelcome", "YES", "-resetStore", "-iCloudSyncEnabled", "NO",
                    "-appTheme", "system", "-appLockEnabled", "NO", "-pinnedNow", "2026-11-18T09:41:00"]
        if largestText {
            args += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launchArguments = args + extra
        app.launch()
        return app
    }

    private func shot(_ name: String, settle: TimeInterval = 1.0) {
        Thread.sleep(forTimeInterval: settle)
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(to: directory.appendingPathComponent("\(prefix)-\(name).png"))
    }

    /// The B5 fixture ("1Anchorage", the ring on "TestFlight"), opened for reading.
    func testStructuredDemoLists() {
        let app = launch(["-seedStructuredDemo", "-openSeededNote"])
        XCTAssertTrue(app.textViews["Title"].waitForExistence(timeout: 15))
        app.textViews.firstMatch.swipeUp()
        shot("lists-structured-demo")
        app.textViews.firstMatch.swipeUp()
        shot("lists-structured-demo-end")
    }

    /// Wide numbers (10–12), a wrapped item, a wrapped ring item; then keyboard editing at the end.
    func testListGutterFixture() {
        let app = launch(["-seedListGutterDemo", "-openSeededNote"])
        XCTAssertTrue(app.textViews["Title"].waitForExistence(timeout: 15))
        shot("lists-gutter-top")
        app.textViews.firstMatch.swipeUp()
        shot("lists-gutter-numbers")
        let relaunched = launch(["-seedListGutterDemo", "-openSeededNote", "-caretAtEnd"])
        XCTAssertTrue(relaunched.textViews["Title"].waitForExistence(timeout: 15))
        _ = relaunched.keyboards.firstMatch.waitForExistence(timeout: 5)
        relaunched.typeText("\nThirteen")
        shot("lists-gutter-typing")
    }
}
