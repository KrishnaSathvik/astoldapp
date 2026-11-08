
import XCTest

final class AuditScreenshots: XCTestCase {
    func testRenderedStates() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        #if os(macOS)
        let states: [(String, [String])] = [
            ("empty", []), ("folder", ["-seedLibrary", "-openFolder", "Learning"]),
            ("editor", ["-seedStructuredDemo"]),
            ("calendar", ["-seedLibrary", "-openPlace", "calendar"]),
            ("search", ["-seedLibrary", "-openSearch", "winter"]),
            ("settings", ["-seedLibrary", "-openPlace", "settings"])]
        #else
        let states: [(String, [String])] = [
            ("welcome", ["-hasCompletedWelcome", "NO"]), ("empty", []),
            ("library", ["-seedSampleNotes"]),
            ("editor", ["-seedStructuredDemo", "-openSeededNote"]),
            ("long-keyboard", ["-seedLongNote", "-openSeededNote", "-caretAtEnd"]),
            ("calendar", ["-seedLibraryCalendar", "-openCalendar"]),
            ("settings", ["-openSettings"])]
        #endif
        for theme in ["light", "dark"] {
            for (name, flags) in states.filter({ !["empty", "editor"].contains($0.0) }) {
                #if os(macOS)
                app.launchArguments = ["-inMemoryStore", "-macVoiceSimulatedMic", "-ApplePersistenceIgnoreState", "YES", "-appTheme", theme] + flags
                #else
                app.launchArguments = ["-hasCompletedWelcome", "YES", "-resetStore", "-iCloudSyncEnabled", "NO", "-appLockEnabled", "NO", "-appTheme", theme] + flags
                #endif
                app.launch()
                #if os(macOS)
                app.activate()
                if !app.windows.firstMatch.waitForExistence(timeout: 8) {
                    app.typeKey("n", modifierFlags: [.command])
                }
                #endif
                guard app.windows.firstMatch.waitForExistence(timeout: 15) else {
                    XCTFail("Audit window unavailable: \(theme) \(name)"); app.terminate(); continue
                }
                // Let initial layout and keyboard transition settle before capturing.
                Thread.sleep(forTimeInterval: 1)
                let window = app.windows.firstMatch
                print("AUDIT_FRAME \(theme) \(name) \(window.frame)")
                let shot = XCTAttachment(screenshot: window.screenshot())
                shot.name = "audit-\(theme)-\(name)"
                shot.lifetime = .keepAlways
                add(shot)
                let tree = XCTAttachment(string: app.debugDescription)
                tree.name = "tree-\(theme)-\(name)"; tree.lifetime = .keepAlways; add(tree)
                #if os(macOS)
                if ["calendar", "editor", "folder"].contains(name) {
                    for size in [CGSize(width: 640, height: 448), CGSize(width: 1180, height: 788)] {
                        let before = window.frame
                        let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).withOffset(CGVector(dx: -2, dy: -2))
                        corner.press(forDuration: 0.2, thenDragTo: corner.withOffset(CGVector(dx: size.width - before.width, dy: size.height - before.height)))
                        Thread.sleep(forTimeInterval: 0.5)
                        print("AUDIT_RESIZE \(theme) \(name) requested=\(size) actual=\(window.frame)")
                        let resized = XCTAttachment(screenshot: window.screenshot())
                        resized.name = "audit-\(theme)-\(name)-\(Int(size.width))"; resized.lifetime = .keepAlways; add(resized)
                    }
                }
                #endif
                app.terminate()
            }
        }
    }
}
