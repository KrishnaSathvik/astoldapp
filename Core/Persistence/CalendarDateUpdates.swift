import SwiftUI

/// Injectable presentation clock/calendar; production always reads the current local values.
struct CalendarDateSource {
    var now: () -> Date = { AppClock.now }
    var calendar: () -> Calendar = { .current }
}

/// Native date/zone/clock notifications update an open calendar; foreground catches changes while
/// suspended. No polling, system-clock mutation, or forced view identity/scroll reset.
private struct CalendarDateUpdates: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    let refresh: () -> Void
    func body(content: Content) -> some View {
        content
            .onAppear(perform: refresh)
            .onChange(of: scenePhase) { _, phase in if phase == .active { refresh() } }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refresh() }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in refresh() }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemClockDidChange)) { _ in refresh() }
    }
}

extension View {
    func calendarDateUpdates(_ refresh: @escaping () -> Void) -> some View {
        modifier(CalendarDateUpdates(refresh: refresh))
    }
}
