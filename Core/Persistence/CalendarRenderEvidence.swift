import SwiftUI

/// Debug-only render observation for hosted calendar regressions. No note text or logging.
struct CalendarRenderEvidence: Equatable, Sendable {
    var counts: [Date: Int]?
    var day: Date?
    var rows: [UUID]?
    var today: Date?
}

struct CalendarRenderEvidenceKey: PreferenceKey {
    static var defaultValue: CalendarRenderEvidence { CalendarRenderEvidence() }
    static func reduce(value: inout CalendarRenderEvidence, nextValue: () -> CalendarRenderEvidence) {
        let next = nextValue()
        if let counts = next.counts { value.counts = counts }
        if let day = next.day { value.day = day }
        if let rows = next.rows { value.rows = rows }
        if let today = next.today { value.today = today }
    }
}

extension View {
    @ViewBuilder func calendarRenderEvidence(_ evidence: CalendarRenderEvidence) -> some View {
        #if DEBUG
        transformPreference(CalendarRenderEvidenceKey.self) { value in
            CalendarRenderEvidenceKey.reduce(value: &value) { evidence }
        }
        #else
        self
        #endif
    }
}
