import SwiftUI
import SwiftData

/// Only the displayed month is observed. Body edits may redraw visible rows, but do not trigger
/// manual whole-library fetches. Counts and rows share the same createdAt/visibility rules.
struct CalendarMonthQuery<Content: View>: View {
    @Query private var notes: [Note]
    let calendar: Calendar
    let content: ([Note], [Date: Int]) -> Content

    init(month: Date, calendar: Calendar, @ViewBuilder content: @escaping ([Note], [Date: Int]) -> Content) {
        self.calendar = calendar
        self.content = content
        let start = MonthMath.startOfMonth(for: month, calendar: calendar)
        let end = MonthMath.addMonths(1, to: start, calendar: calendar)
        _notes = Query(FetchDescriptor<Note>(
            predicate: #Predicate { $0.deletedAt == nil && $0.createdAt >= start && $0.createdAt < end },
            sortBy: [SortDescriptor(\Note.createdAt, order: .reverse), SortDescriptor(\Note.id, order: .reverse)]
        ))
    }

    var body: some View {
        let visible = userVisibleNotes(notes)
        let counts = visible.reduce(into: [Date: Int]()) { result, note in
            result[calendar.startOfDay(for: note.createdAt), default: 0] += 1
        }
        content(visible, counts)
    }
}
