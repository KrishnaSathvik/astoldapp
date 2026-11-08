import SwiftUI

/// Month grid: weekday header + day cells.
///
/// **One accent, used to mean things.** Interaction state uses `calendarAccent` — monochrome in the
/// unified product (M2) — so colour carries state rather than decorating:
///
/// | State | Treatment |
/// |---|---|
/// | Ordinary day | plain `textPrimary` |
/// | Has notes | 1–3 density dots beneath |
/// | Today, unselected | thin ring |
/// | Selected | solid circle, `onAccent` number |
/// | Empty day | nothing at all |
///
/// Today's ring and the selected fill are deliberately different shapes, not different colours: one
/// says *you are here in time* and the other says *you are looking at this*, and a reader has to be
/// able to see both at once on the day they are both true.
struct MonthGrid: View {
    let month: Date
    /// Visible notes per day (`SwiftDataNoteStore.noteDayCounts`). Absent means none.
    let noteCounts: [Date: Int]
    let selectedDay: Date?
    /// Fill the space offered: rows stretch to the height, and the day circle sizes itself to the
    /// cells. The Mac uses this; iPhone keeps the compact 36-point grid.
    var fillsSpace = false
    var calendar: Calendar = .current
    var now: Date = AppClock.now
    var onSelect: (Date) -> Void
    private let columns = Array(repeating: GridItem(.flexible(), spacing: DSSpacing.s2), count: 7)

    /// Tallest a week may get in fill mode.
    static let maxRowHeight: CGFloat = 84

    /// Measured size of the day rows in fill mode.
    @State private var rowsSize: CGSize = .zero

    var body: some View {
        if fillsSpace { fillingGrid } else { compactGrid }
    }

    private var compactGrid: some View {
        VStack(spacing: DSSpacing.s3) {
            weekdayHeader
            LazyVGrid(columns: columns, spacing: DSSpacing.s2) {
                ForEach(MonthMath.gridCells(for: month, calendar: calendar)) { cell in
                    if let date = cell.date {
                        dayCell(date)
                    } else {
                        Color.clear.frame(height: daySize + 8)
                    }
                }
            }
        }
    }

    private var weekdayHeader: some View {
        LazyVGrid(columns: columns, spacing: DSSpacing.s2) {
            ForEach(Array(MonthMath.weekdayInitials(calendar: calendar).enumerated()), id: \.offset) { _, s in
                Text(s)
                    .font(.ds.caption)
                    .foregroundStyle(Color.ds.textTertiary)
            }
        }
    }

    /// Whole weeks, padded at the end so every row has seven cells.
    private var weeks: [[MonthCell]] {
        var cells = MonthMath.gridCells(for: month, calendar: calendar)
        while cells.count % 7 != 0 { cells.append(MonthCell(id: cells.count, date: nil)) }
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    private var fillingGrid: some View {
        let weeks = weeks
        return VStack(spacing: DSSpacing.s3) {
            weekdayHeader
            VStack(spacing: 0) {
                ForEach(weeks.indices, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(weeks[row]) { cell in
                            Group {
                                if let date = cell.date { dayCell(date) } else { Color.clear }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    // Rows grow with the space, but only so far: past this the weeks drift apart
                    // and the month stops reading as one thing.
                    .frame(maxHeight: Self.maxRowHeight)
                }
            }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { rowsSize = $0 }
        }
    }

    /// iPhone: 36. Mac: whatever the smaller side of a cell allows, between 28 and 52, leaving room
    /// for the density dots under it.
    private var daySize: CGFloat {
        guard fillsSpace, rowsSize != .zero else { return 36 }
        let cellWidth = rowsSize.width / 7
        let cellHeight = rowsSize.height / CGFloat(max(weeks.count, 1))
        return min(52, max(28, min(cellWidth - 12, cellHeight - 16)))
    }

    /// e.g. "day-2026-08-17".
    static func cellIdentifier(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "day-%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    @ViewBuilder private func dayCell(_ date: Date) -> some View {
        let isSelected = selectedDay.map { calendar.isDate($0, inSameDayAs: date) } ?? false
        let isToday = calendar.isDate(date, inSameDayAs: now)
        let count = noteCounts[calendar.startOfDay(for: date)] ?? 0
        let dots = CalendarDayDensity.dotCount(forNotes: count)

        Button { onSelect(date) } label: {
            VStack(spacing: 3) {
                Text("\(calendar.component(.day, from: date))")
                    .font(daySize == 36 ? .body : .system(size: (daySize * 0.4).rounded()))
                    .foregroundStyle(isSelected ? Color.ds.onAccent : Color.ds.textPrimary)
                    .frame(width: daySize, height: daySize)
                    .background {
                        if isSelected {
                            Circle().fill(Color.ds.calendarAccent)
                        } else if isToday {
                            // A ring, not a fill: today is a fact about the clock, and it must stay
                            // legible on the day it is also the selection.
                            Circle().strokeBorder(Color.ds.calendarAccent, lineWidth: 1.5)
                        }
                    }
                DensityDots(count: dots)
                    // The selection has already claimed the cell, and its notes are listed directly
                    // below — dots under a filled circle would be the same fact drawn twice.
                    .opacity(isSelected ? 0 : 1)
            }
            .frame(maxWidth: .infinity, maxHeight: fillsSpace ? .infinity : nil)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Stable handle for UI tests; invisible to users, who hear the accessibility label.
        .accessibilityIdentifier(Self.cellIdentifier(for: date, calendar: calendar))
        .accessibilityLabel(Text(date, style: .date))
        // State is never carried by colour alone (RULES.md §4). The *exact* count is spoken here
        // even though the grid only ever draws three dots: a reader who cannot see the dots is not
        // helped by hearing an approximation of them.
        .accessibilityValue(Self.spokenValue(noteCount: count, isToday: isToday))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    /// What a day cell says. Density is a visual shorthand; speech gets the real number.
    static func spokenValue(noteCount: Int, isToday: Bool) -> String {
        let notes = switch noteCount {
        case 0: "No notes"
        case 1: "1 note"
        default: "\(noteCount) notes"
        }
        return isToday ? "Today, \(notes)" : notes
    }
}

/// Up to three small sage dots under a day.
///
/// Drawn as `count` dots rather than a fixed row with some hidden, so the group stays centred at one,
/// two, and three. The reserved height keeps every cell the same size whether or not it has notes —
/// a grid whose rows shift by three points depending on what was written is a grid that ripples.
private struct DensityDots: View {
    let count: Int

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(0..<count, id: \.self) { _ in
                Circle()
                    .fill(Color.ds.calendarAccent)
                    .frame(width: 4.5, height: 4.5)
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)   // the cell speaks the real count
    }
}
