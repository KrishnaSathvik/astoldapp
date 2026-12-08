import Foundation
import Observation
import SwiftData

// Recently Deleted (moved out of Settings 2026-12-08).
//
// It used to be drawn inline under iCloud in Settings: every deleted note as a row with its own Restore
// button, growing for 30 days, under a heading that implied it was an iCloud feature. It is a place in
// the library instead — one quiet row at the foot of the iPhone library and the Mac sidebar, shown
// only while something is in it, opening its own page. Both pages share what is here: which notes it
// holds, how long each has left, and the two things a person can do — Restore, or Delete Now.

enum RecentlyDeleted {
    /// The notes a Recently Deleted page shows, most recently deleted first. A deleted draft that never
    /// held a word has nothing to restore and is left for the launch purge.
    static func notes(_ deleted: [Note]) -> [Note] {
        deleted
            .filter { $0.deletedAt != nil && !$0.isEmptyDraft }
            .sorted { ($0.deletedAt ?? .distantPast) > ($1.deletedAt ?? .distantPast) }
    }

    /// Whole calendar days until the launch purge removes the note (`DeletionRetention`). Calendar
    /// days rather than 24-hour blocks, so the count steps at midnight like every other date in the
    /// app (RULES.md, date grouping).
    static func daysLeft(deletedAt: Date, now: Date, calendar: Calendar = .current) -> Int {
        let expiry = deletedAt.addingTimeInterval(DeletionRetention.interval)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: expiry)).day ?? 0
        return max(0, days)
    }

    static func remainingLabel(daysLeft: Int) -> String {
        switch daysLeft {
        case 0: "Removed within a day"
        case 1: "1 day left"
        default: "\(daysLeft) days left"
        }
    }

    static func remainingLabel(for note: Note, now: Date = .now) -> String {
        guard let deletedAt = note.deletedAt else { return "" }
        return remainingLabel(daysLeft: daysLeft(deletedAt: deletedAt, now: now))
    }

    static let explanation = "Notes stay here for 30 days, then they’re deleted for good."
    static let deleteNowWarning = "This can’t be undone. If iCloud Sync is on, it’s also deleted from your other devices."
}

/// **Delete Now** from a Recently Deleted page. Restore goes through `NoteDeletion`, like Undo.
@MainActor
@Observable
final class RecentlyDeletedRemoval {
    private(set) var failed: [UUID]?
    var hasFailure: Bool { failed != nil }
    let failureMessage = "Those notes couldn’t be deleted. Try again."

    /// Only notes still in Recently Deleted are removed; a note restored meanwhile is left alone.
    func deleteNow(_ notes: [Note], in context: ModelContext, sync: SyncController?) {
        perform(notes.map(\.id), in: context, sync: sync)
    }

    func retry(in context: ModelContext, sync: SyncController?) {
        guard let failed else { return }
        perform(failed, in: context, sync: sync)
    }

    private func perform(_ ids: [UUID], in context: ModelContext, sync: SyncController?) {
        guard !ids.isEmpty else { return }
        do {
            if let sync {
                try sync.removeDeletedNotesNow(ids)
            } else {
                try SyncController.removeDeletedNotesLocally(ids, in: context)
            }
            failed = nil
        } catch {
            failed = ids
        }
    }
}
