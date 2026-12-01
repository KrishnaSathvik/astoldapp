#if DEBUG
import AppKit
import Foundation
import SwiftData

/// Launch-argument seeds for Mac screenshots and local verification. DEBUG only.
enum MacDebugSeed {
    /// Applies seeds and returns a note ID to select in the sidebar, if any.
    @discardableResult
    static func applyIfNeeded(in context: ModelContext) -> UUID? {
        let args = ProcessInfo.processInfo.arguments
        let reset = args.contains("-resetStore")
        let seedSamples = args.contains("-seedSampleNotes")
        let seedStructured = args.contains("-seedStructuredDemo")
        let seedConflict = args.contains("-seedConflictCopy")
        let seedLibrary = args.contains("-seedLibrary")
        guard reset || seedSamples || seedStructured || seedConflict || seedLibrary else { return nil }

        if reset {
            for note in (try? context.fetch(FetchDescriptor<Note>())) ?? [] {
                context.delete(note)
            }
            for project in (try? context.fetch(FetchDescriptor<Project>())) ?? [] {
                context.delete(project)
            }
            try? context.save()
        }

        if seedConflict && !seedSamples && !seedStructured {
            let original = Note(title: "Morning list", body: "Buy milk.")
            let copy = Note(title: "Morning list", body: "Buy milk and bread.")
            copy.conflictOf = original.id
            context.insert(original)
            context.insert(copy)
            try? context.save()
            return copy.id
        }

        let existing = (try? context.fetchCount(FetchDescriptor<Note>())) ?? 0
        guard existing == 0 else { return nil }

        // Layout-only fixture, gated to an ephemeral store so it cannot replace a real library.
        if seedLibrary && args.contains("-seedCompactLayout") && args.contains("-inMemoryStore") {
            let folder = Project(name: "Learning about languages and thoughtful writing")
            context.insert(folder)
            for name in ["Ideas", "Learning", "Personal", "Work"] { context.insert(Project(name: name)) }
            let previousDay = Calendar.current.date(byAdding: .day, value: -1, to: AppClock.now)!
            let member = Note(title: "Folder layout note", body: "Synthetic folder layout content.",
                              createdAt: previousDay, updatedAt: previousDay)
            member.projectID = folder.id
            context.insert(member)
            for index in 1...11 {
                let date = AppClock.now.addingTimeInterval(Double(index))
                context.insert(Note(title: String(format: "Layout note %02d", index),
                                    body: "Synthetic calendar layout content.", createdAt: date, updatedAt: date))
            }
            try? context.save()
            return nil
        }

        if seedLibrary {
            seedPopulatedLibrary(in: context)
            // `-seedLongTitle` (B6 screenshots, ephemeral store only): one more standalone note whose
            // title is longer than the reading column, to show how the title field wraps.
            if args.contains("-seedLongTitle") && args.contains("-inMemoryStore") {
                context.insert(Note(title: longTitle,
                                    body: "The road climbs for an hour after the last town. Nobody else was out.",
                                    createdAt: AppClock.now.addingTimeInterval(-60),
                                    updatedAt: AppClock.now.addingTimeInterval(-60)))
            }
            try? context.save()
            return nil
        }

        var selectID: UUID?
        let seedProjects = args.contains("-seedProjects") || seedSamples

        var learningID: UUID?
        var workID: UUID?
        if seedProjects || seedSamples {
            let learning = Project(name: "Learning")
            let work = Project(name: "Work")
            context.insert(learning)
            context.insert(work)
            learningID = learning.id
            workID = work.id
        }

        if seedStructured {
            let body = """
            # Why winter feels different

            I visited in January and the first thing I noticed was how quiet it felt.

            ## What to pack

            - warm layers
            - waterproof boots
            - empty roads

            Launch checklist

            - [ ] Finish screenshots
            - [x] Privacy page
            - [ ] TestFlight

            Route

            1. Anchorage
            2. Seward
            3. Denali

            Sample query

            ```sql
            SELECT day, count(*)
            FROM notes
            WHERE project IS NULL
            GROUP BY day;
            ```

            Planning table

            | Day | Place | Focus |
            | --- | --- | --- |
            | 1 | Anchorage | Arrive |
            | 2 | Seward | Cruise |
            | 3 | Denali | Hike |

            Park log

            | Park | State | Month | Miles | Elevation | Weather | Notes |
            | --- | --- | --- | --- | --- | --- | --- |
            | Kenai Fjords | AK | June | 8 | 3500 | Rain | Harding Icefield trail |
            | Denali | AK | July | 12 | 2400 | Clear | Savage River loop |
            | Glacier | MT | August | 11 | 6646 | Wind | Highline trail |
            | Zion | UT | October | 5 | 5790 | Clear | Angels Landing permit |
            | Acadia | ME | September | 4 | 1530 | Fog | Precipice trail |

            Link back to the [As Told](https://example.com) product page when sharing.
            """
            let note = Note(
                title: "Yellowstone notes",
                body: body,
                createdAt: AppClock.now,
                updatedAt: AppClock.now,
                projectID: learningID
            )
            context.insert(note)
            selectID = note.id
        }

        if seedSamples {
            let cal = Calendar.current
            func at(_ daysAgo: Int, _ hour: Int, _ minute: Int) -> Date {
                let day = cal.date(byAdding: .day, value: -daysAgo, to: AppClock.now)!
                return cal.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
            }

            let samples: [(String?, String, Date, UUID?)] = [
                ("Alaska trip idea",
                 "I keep thinking maybe instead of staying the entire week in Anchorage we could rent a car and drive down toward Seward for a couple of nights.",
                 at(0, 9, 12), learningID),
                ("SwiftData migration notes",
                 "Optional projectID keeps CloudKit simpler. Existing notes stay standalone after upgrade.",
                 at(0, 10, 5), learningID),
                ("Something I remembered",
                 "Need to call them tomorrow and ask about what happened with the paperwork before it gets too late in the week.",
                 at(0, 8, 40), workID),
                ("Dark theme writing surface.",
                 "A quiet graphite canvas for longer thoughts. Spacing and hierarchy should feel intentional in both appearances.",
                 at(1, 11, 0), nil),
                ("Random thoughts at night",
                 "It's weird how some songs take you back to a place you didn't even realize you missed.",
                 at(1, 22, 30), nil),
            ]
            for (title, body, date, projectID) in samples {
                let note = Note(title: title, body: body, createdAt: date, updatedAt: date, projectID: projectID)
                context.insert(note)
                if selectID == nil { selectID = note.id }
            }
        }

        try? context.save()
        return selectID
    }

    /// `-openFolder <name>` / `-openNote <title>`: where a screenshot run's window starts.
    @MainActor
    static func applyNavigation(to navigation: MacNavigation, in context: ModelContext) {
        let defaults = UserDefaults.standard
        if let name = defaults.string(forKey: "openFolder"),
           let project = ((try? context.fetch(FetchDescriptor<Project>())) ?? []).first(where: { $0.name == name }) {
            navigation.showFolder(project.id)
        }
        if let title = defaults.string(forKey: "openNote"),
           let note = ((try? context.fetch(FetchDescriptor<Note>())) ?? []).first(where: { $0.title == title }) {
            navigation.openNote(note.id, projectID: note.projectID)
        }
        if let place = defaults.string(forKey: "openPlace") {
            switch place {
            case "calendar": navigation.showCalendar()
            case "settings": navigation.showSettings()
            default: break
            }
        }
        if let query = defaults.string(forKey: "openSearch") {
            navigation.searchQuery = query
        }
    }

    /// The `-seedLongTitle` note's title.
    static let longTitle = "Notes from the long winter drive through the park, written at the overlook before the light went"

    /// A `-windowSize` screenshot run that restored no window (the zero-window start noted in Batch 4)
    /// performs File ▸ New Note, which — with no window to act on — only opens the main window.
    @MainActor
    static func ensureScreenshotWindow() {
        guard UserDefaults.standard.string(forKey: "windowSize") != nil,
              ProcessInfo.processInfo.arguments.contains("-inMemoryStore") else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }),
                  let menu = NSApp.mainMenu else { return }
            for top in menu.items {
                guard let sub = top.submenu,
                      let index = sub.items.firstIndex(where: { $0.title == "New Note" }) else { continue }
                sub.performActionForItem(at: index)
                return
            }
        }
    }

    /// `-windowSize <w>x<h>` (B6 screenshots): the first window's frame size in points, so a capture
    /// can be taken at the compact and expanded sizes without UI automation. DEBUG only.
    @MainActor
    static func applyWindowSize() {
        guard let raw = UserDefaults.standard.string(forKey: "windowSize") else { return }
        let parts = raw.split(separator: "x").compactMap { Double($0) }
        guard parts.count == 2 else { return }
        Task { @MainActor in
            for _ in 0..<20 {
                if let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }) {
                    var frame = window.frame
                    frame.origin.y += frame.height - parts[1]
                    frame.size = CGSize(width: parts[0], height: parts[1])
                    window.setFrame(frame, display: true)
                    NSApp.activate()
                    window.makeKeyAndOrderFront(nil)
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// A believable library: four folders, notes in three of them, and a few standalone notes.
    private static func seedPopulatedLibrary(in context: ModelContext) {
        let cal = Calendar.current
        func at(_ daysAgo: Int, _ hour: Int, _ minute: Int) -> Date {
            let day = cal.date(byAdding: .day, value: -daysAgo, to: AppClock.now)!
            return cal.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
        }
        let learning = Project(name: "Learning")
        let work = Project(name: "Work")
        let personal = Project(name: "Personal")
        let ideas = Project(name: "Ideas")
        [learning, work, personal, ideas].forEach(context.insert)

        let yellowstone = """
        # Why winter feels different

        I visited in January and the first thing I noticed was how quiet it felt. The geysers steam harder in the cold, and the boardwalks are almost empty by four.

        ## What to pack

        - warm layers
        - waterproof boots
        - a thermos for the long drive in

        ## Before the trip

        - [x] Book the snow coach
        - [ ] Check road closures
        - [ ] Charge the camera batteries

        Route

        1. Bozeman
        2. Gardiner
        3. Mammoth Hot Springs

        ```swift
        let days = trip.filter { $0.month == .january }
        print(days.count)
        ```

        | Day | Place | Focus |
        | --- | --- | --- |
        | 1 | Mammoth | Terraces |
        | 2 | Lamar Valley | Wolves |
        | 3 | Old Faithful | Snow coach |
        """

        let entries: [(String, String, Date, Project?)] = [
            ("Yellowstone notes", yellowstone, at(0, 9, 40), learning),
            ("SwiftData migration notes",
             "Optional project membership keeps CloudKit simpler. Existing notes stay standalone after the upgrade, and nothing about a note's words changes when it moves.",
             at(1, 16, 5), learning),
            ("Alaska trip idea",
             "Thinking about a winter trip — instead of staying the whole week in Anchorage we could rent a car and drive down toward Seward for a couple of nights.",
             at(3, 21, 12), learning),
            ("Quarterly planning",
             "Three things that matter this quarter: finish the client proposal, visit the shop on Thursday, and leave Friday afternoon clear.",
             at(0, 11, 20), work),
            ("Call with the printer",
             "They can do the run in two weeks if the files are in by Friday. Ask about the paper weight again.",
             at(2, 14, 0), work),
            ("Gift ideas",
             "A good field notebook, the hiking guide she mentioned, maybe a print from the gallery on Main Street.",
             at(5, 19, 30), personal),
            ("Quick thoughts",
             "It's strange how some songs take you back to a place you didn't even realise you missed.",
             at(0, 7, 55), nil),
            ("Weekend plans",
             "Farmers market early, then the long trail if the weather holds. Dinner with the neighbours on Sunday.",
             at(1, 18, 45), nil),
            ("Book list",
             "The Overstory. A Psalm for the Wild-Built. Braiding Sweetgrass — finally.",
             at(6, 22, 10), nil),
        ]
        for (title, body, date, project) in entries {
            context.insert(Note(title: title, body: body, createdAt: date, updatedAt: date, projectID: project?.id))
        }
    }
}
#endif
