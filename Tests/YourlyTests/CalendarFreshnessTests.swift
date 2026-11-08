import Testing
import SwiftUI
import SwiftData
#if os(macOS)
import AppKit
@testable import AsToldMac
#else
import UIKit
@testable import Yourly
#endif

@Suite(.serialized)
@MainActor
struct CalendarFreshnessTests {
    @Test func visibleCalendarTracksLocalAndFakeRemoteChanges() async throws {
        let cloud = FakeCloud()
        let device = try FakeDevice(51, cloud: cloud, clock: AppClock.now)
        let remote = try FakeDevice(52, cloud: cloud, clock: AppClock.now)
        let context = device.container.mainContext
        var rendered = CalendarRenderEvidence()
        #if os(macOS)
        let navigation = MacNavigation()
        navigation.showCalendar()
        let calendarView = AnyView(MacCalendarPane(navigation: navigation))
        #else
        let calendarView = AnyView(NavigationStack { CalendarPage() })
        #endif
        let root = AnyView(calendarView.modelContainer(device.container)
            .environment(\.modelContext, context).environment(ThemeStore())
            .onPreferenceChange(CalendarRenderEvidenceKey.self) { rendered = $0 })
        let host = CalendarTestHost(root)
        defer { host.close() }
        try await settle()
        let selected = try #require(rendered.day)
        #expect(rendered.counts?[selected] == nil)
        #expect(rendered.rows == [])
        func check(_ ids: [UUID], _ stage: String) async throws {
            for _ in 0..<30 {
                if rendered.counts?[selected, default: 0] == ids.count && Set(rendered.rows ?? []) == Set(ids) { break }
                try await Task.sleep(for: .milliseconds(50))
            }
            #expect(rendered.day == selected, "\(stage): refresh preserves selection")
            #expect(rendered.counts?[selected, default: 0] == ids.count, "\(stage): rendered counts")
            #expect(Set(rendered.rows ?? []) == Set(ids), "\(stage): rendered rows")
        }
        // A separate native window owns the mutation controls on Mac. The calendar host is never
        // replaced or reopened; its shared main context matches production WindowGroup windows.
        var localID: UUID?
        var mutationError: Error?
        let create = {
            do {
                let store = SwiftDataNoteStore(context: context)
                let note = try store.createDraft(); note.body = "Synthetic local calendar note"
                try store.save(note); localID = note.id
            } catch { mutationError = error }
        }
        #if os(macOS)
        let writer = CalendarTestHost(AnyView(Text("Synthetic second-window mutation")))
        defer { writer.close() }
        writer.window.setFrame(NSRect(x: 1000, y: 40, width: 280, height: 160), display: true)
        #expect(host.window.isVisible && writer.window.isVisible)
        #else
        let writer = host
        #endif
        writer.perform(create)
        try #require(mutationError == nil)
        let id = try #require(localID)
        try await check([id], "local create")
        let note = try #require(try device.fetch(id, in: context))
        writer.perform { do { try SwiftDataNoteStore(context: context).delete(note) } catch { mutationError = error } }
        try #require(mutationError == nil)
        try await check([], "local delete")
        writer.perform { if !NoteDeletion().restore(note, in: context) { mutationError = NSError(domain: "restore", code: 1) } }
        try #require(mutationError == nil)
        try await check([id], "local restore")
        try device.sync(); try remote.sync()
        let remoteID = try remote.write("Synthetic remote calendar note")
        try remote.sync(); try device.sync()
        try await check([id, remoteID], "fake remote create")
        try remote.softDelete(remoteID); try remote.sync(); try device.sync()
        try await check([id], "fake remote delete")
        let remoteContext = remote.context
        let remoteNote = try #require(try remote.fetch(remoteID, in: remoteContext))
        #expect(NoteDeletion().restore(remoteNote, in: remoteContext))
        try remote.sync(); try device.sync()
        try await check([id, remoteID], "fake remote restore")
    }


    @Test func nativeDateSignalsRefreshTodayAndZoneWithoutMovingCivilSelection() async throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        func date(_ day: Int, _ hour: Int = 12) -> Date {
            cal.date(from: DateComponents(year: 2028, month: 2, day: day, hour: hour))!
        }
        var now = date(28)
        let device = try FakeDevice(61, cloud: FakeCloud(), clock: date(28, 23))
        let id = try device.write("Synthetic boundary note")
        let source = CalendarDateSource(now: { now }, calendar: { cal })
        var rendered = CalendarRenderEvidence()
        #if os(macOS)
        let navigation = MacNavigation(now: now, calendar: cal)
        let page = AnyView(MacCalendarPane(navigation: navigation, dateSource: source))
        #else
        let page = AnyView(NavigationStack { CalendarPage(dateSource: source) })
        #endif
        let host = CalendarTestHost(AnyView(page.modelContainer(device.container).environment(ThemeStore())
            .onPreferenceChange(CalendarRenderEvidenceKey.self) { rendered = $0 }))
        defer { host.close() }
        try await settle()
        #expect(rendered.rows == [id])
        let original = try #require(rendered.day)
        now = date(29)
        NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
        try await settle()
        #expect(rendered.today == cal.startOfDay(for: now))
        #expect(rendered.day == original)
        #expect(rendered.rows == [id])
        cal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        NotificationCenter.default.post(name: .NSSystemTimeZoneDidChange, object: nil)
        try await settle()
        let selected = try #require(rendered.day)
        #expect(cal.component(.day, from: selected) == 28)
        #expect(rendered.rows == [])
        #expect(rendered.counts?[cal.startOfDay(for: date(29))] == 1)
        now = date(27)
        NotificationCenter.default.post(name: .NSSystemClockDidChange, object: nil)
        try await settle()
        #expect(rendered.today == cal.startOfDay(for: now))
        #expect(rendered.day == selected)
    }

    @Test func observedMonthKeepsCreatedAtMembershipAndDraftVisibility() async throws {
        let device = try FakeDevice(71, cloud: FakeCloud(), clock: AppClock.now)
        let context = device.container.mainContext
        let cal = Calendar.current, month = AppClock.now
        let day = cal.startOfDay(for: month)
        var rendered = CalendarRenderEvidence()
        let host = CalendarTestHost(AnyView(CalendarMonthQuery(month: month, calendar: cal) { notes, counts in
            Text("Synthetic query host").calendarRenderEvidence(CalendarRenderEvidence(counts: counts, rows: notes.map(\.id)))
        }.modelContainer(device.container).onPreferenceChange(CalendarRenderEvidenceKey.self) { rendered = $0 }))
        defer { host.close() }
        let store = SwiftDataNoteStore(context: context)
        let draft = try store.createDraft()
        try await settle()
        #expect(rendered.rows == [])
        draft.title = "Title-only note"
        try store.save(draft)
        try await settle()
        #expect(rendered.rows == [draft.id])
        var ids = [draft.id]
        for target in [3, 11] {
            while ids.count < target {
                let n = try store.createDraft(); n.body = "Synthetic busy day"; try store.save(n); ids.append(n.id)
            }
            try await settle()
            #expect(rendered.counts?[day] == target)
            #expect(Set(rendered.rows ?? []) == Set(ids))
        }
        // Updating a prior month's note today must not move it into this month.
        let old = try store.createDraft(); old.body = "Prior month"
        old.createdAt = MonthMath.addMonths(-1, to: month, calendar: cal)
        try store.save(old)
        draft.updatedAt = MonthMath.addMonths(1, to: month, calendar: cal)
        try context.save()
        try await settle()
        #expect(rendered.counts?[day] == 11)
        #expect(Set(rendered.rows ?? []) == Set(ids))
        draft.title = nil
        try store.save(draft)
        try await settle()
        #expect(rendered.counts?[day] == 10)
        #expect(!(rendered.rows ?? []).contains(draft.id))
    }

    @Test(arguments: [3, 11]) func dstDayIntervalsUseCalendarArithmetic(_ month: Int) async throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Chicago")!
        let start = cal.date(from: DateComponents(year: 2026, month: month, day: month == 3 ? 8 : 1))!
        let end = cal.date(byAdding: .day, value: 1, to: start)!
        #expect(end.timeIntervalSince(start) == Double(month == 3 ? 23 : 25) * 3600)
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = container.mainContext
        for date in [start.addingTimeInterval(-1), start, end.addingTimeInterval(-1), end] {
            let n = Note(body: "Synthetic DST boundary")
            n.createdAt = date; context.insert(n)
        }
        try context.save()
        var counts: [Date: Int] = [:]
        let host = CalendarTestHost(AnyView(CalendarMonthQuery(month: start, calendar: cal) { _, values in
            Text("DST query").calendarRenderEvidence(CalendarRenderEvidence(counts: values))
        }.modelContainer(container).onPreferenceChange(CalendarRenderEvidenceKey.self) { counts = $0.counts ?? [:] }))
        defer { host.close() }
        try await settle()
        #expect(counts[start] == 2)
        #expect(counts[end] == 1)
    }

    @Test func monthSteppingHandlesLeapDayAndYearBoundary() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let leap = cal.date(from: DateComponents(year: 2028, month: 2, day: 29, hour: 12))!
        let march = CalendarVisit.stepped(1, month: leap, now: leap, calendar: cal)
        #expect(cal.component(.month, from: march.month) == 3)
        #expect(cal.component(.day, from: march.day) == 1)
        let back = CalendarVisit.stepped(-1, month: march.month, now: leap, calendar: cal)
        #expect(back.day == cal.startOfDay(for: leap))
        let december = cal.date(from: DateComponents(year: 2027, month: 12, day: 31))!
        let january = CalendarVisit.stepped(1, month: december, now: leap, calendar: cal)
        #expect(cal.component(.year, from: january.month) == 2028)
        #expect(cal.component(.month, from: january.day) == 1)
        #expect(cal.component(.day, from: january.day) == 1)
        #expect(MonthMath.gridCells(for: leap, calendar: cal).compactMap(\.date).count == 29)
        #if os(macOS)
        let nav = MacNavigation(now: leap, calendar: cal)
        nav.showCalendar(); nav.stepCalendar(1, now: leap, calendar: cal)
        #expect(nav.calendarDay == march.day)
        nav.showToday(now: leap, calendar: cal)
        #expect(nav.calendarDay == cal.startOfDay(for: leap))
        #expect(nav.calendarMonth == MonthMath.startOfMonth(for: leap, calendar: cal))
        nav.openNoteFromCalendar(UUID()); nav.back()
        #expect(nav.destination == .calendar)
        #expect(nav.calendarDay == cal.startOfDay(for: leap))
        #endif
    }

    private func settle() async throws { try await Task.sleep(for: .milliseconds(500)) }
}

@MainActor
private final class CalendarTestHost {
    #if os(macOS)
    let window: NSWindow
    init(_ root: AnyView) {
        window = NSWindow(contentRect: NSRect(x: 60, y: 60, width: 1180, height: 788),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: root)
        window.makeKeyAndOrderFront(nil)
    }
    func perform(_ action: @escaping () -> Void) {
        window.makeKeyAndOrderFront(nil)
        let target = CalendarMutationTarget(action)
        let button = NSButton(title: "Apply synthetic local change", target: target, action: #selector(CalendarMutationTarget.invoke))
        button.frame = NSRect(x: 12, y: 12, width: 250, height: 32)
        window.contentView?.addSubview(button)
        button.performClick(nil)
        button.removeFromSuperview()
    }
    func close() { window.orderOut(nil); window.contentView = nil; window.close() }
    #else
    let window: UIWindow
    init(_ root: AnyView) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!
        window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = UIHostingController(rootView: root)
        window.makeKeyAndVisible()
    }
    func perform(_ action: () -> Void) { action() }
    func close() { window.isHidden = true; window.rootViewController = nil }
    #endif
}

#if os(macOS)
@MainActor
private final class CalendarMutationTarget: NSObject {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
    @objc func invoke() { action() }
}
#endif
