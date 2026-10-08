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
        guard reset || seedSamples || seedStructured else { return nil }

        if reset {
            for note in (try? context.fetch(FetchDescriptor<Note>())) ?? [] {
                context.delete(note)
            }
            try? context.save()
        }

        let existing = (try? context.fetchCount(FetchDescriptor<Note>())) ?? 0
        guard existing == 0 else { return nil }

        var selectID: UUID?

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

            SELECT day, count(*)
            FROM notes
            WHERE project IS NULL
            GROUP BY day;

            Planning table (plain text until M3 rich tables)

            Day | Place | Focus
            --- | --- | ---
            1 | Anchorage | Arrive
            2 | Seward | Cruise
            3 | Denali | Hike

            Note: Mac currently shows structure as plain text. Styled headings, checklists, code cards, and tables ship with M3 editor parity.
            """
            let note = Note(
                title: "Yellowstone notes",
                body: body,
                createdAt: AppClock.now,
                updatedAt: AppClock.now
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
            let samples: [(String?, String, Date)] = [
                ("Alaska trip idea",
                 "I keep thinking maybe instead of staying the entire week in Anchorage we could rent a car and drive down toward Seward for a couple of nights.",
                 at(0, 9, 12)),
                ("Something I remembered",
                 "Need to call them tomorrow and ask about what happened with the paperwork before it gets too late in the week.",
                 at(0, 8, 40)),
                ("Dark theme writing surface.",
                 "A quiet graphite canvas for longer thoughts. Spacing and hierarchy should feel intentional in both appearances.",
                 at(0, 10, 5)),
                ("Two panels only. Sidebar and workspace.",
                 "No icon rail. No middle notes column. The writing surface is the product.",
                 at(1, 11, 0)),
                ("Random thoughts at night",
                 "It's weird how some songs take you back to a place you didn't even realize you missed.",
                 at(1, 22, 30)),
            ]
            for (title, body, date) in samples {
                let note = Note(title: title, body: body, createdAt: date, updatedAt: date)
                context.insert(note)
                if selectID == nil { selectID = note.id }
            }
        }

        try? context.save()
        return selectID
    }
}
#endif
