import Foundation

/// Selection is a reader's visit, not a live-follow-today mode. Clock/data refreshes keep it.
enum CalendarVisit {
    static func stepped(_ delta: Int, month: Date, now: Date, calendar: Calendar) -> (month: Date, day: Date) {
        let next = MonthMath.addMonths(delta, to: month, calendar: calendar)
        let day = calendar.isDate(next, equalTo: now, toGranularity: .month)
            ? calendar.startOfDay(for: now) : next
        return (next, day)
    }

    /// Preserve the civil date the reader selected when the time zone changes. An absolute midnight
    /// from the previous zone can represent the preceding day in the new zone.
    static func rebased(_ date: Date, from old: Calendar, to new: Calendar) -> Date {
        let components = old.dateComponents([.era, .year, .month, .day], from: date)
        return new.startOfDay(for: new.date(from: components) ?? date)
    }
}
