#if DEBUG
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
        guard reset || seedSamples || seedStructured || seedConflict else { return nil }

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
}
#endif
