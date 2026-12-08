import CloudKit
import Foundation
import SwiftData
import Testing
#if os(macOS)
@testable import AsToldMac
#else
@testable import Yourly
#endif

// Recently Deleted moved out of Settings into the library, and gained Delete Now (2026-12-08).
//
// Delete Now has to mean the same thing everywhere: gone from this device at once, and — when the note
// ever reached iCloud — gone from the server on the next send rather than after the 30-day grace, so it
// leaves the other devices' Recently Deleted too. Uses the two-device fake from `SyncTwoDeviceTests`.
@MainActor
struct RecentlyDeletedTests {
    let cloud = FakeCloud()

    // MARK: Delete Now and iCloud

    @Test func deleteNowRemovesTheNoteEverywhereWithoutWaitingOutTheGrace() throws {
        let a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("gone for good")
        try a.sync(); try b.sync()
        try a.softDelete(id)
        try a.sync(); try b.sync()
        #expect(try b.fetch(id)?.deletedAt != nil, "the other device has it in Recently Deleted")

        try a.coordinator.removeDeletedNotesNow([id])
        #expect(try a.fetch(id) == nil)

        try a.sync(); try b.sync()
        #expect(cloud.record(id.uuidString) == nil, "the server record went on the next send")
        #expect(try b.fetch(id) == nil, "the other device dropped it too")
        #expect(try a.metadata.row(id.uuidString) == nil)
        #expect(try b.metadata.row(id.uuidString) == nil)
    }

    @Test func deleteNowBeforeTheSoftDeleteWasSentStillReachesTheServer() throws {
        let a = try FakeDevice(1, cloud: cloud), b = try FakeDevice(2, cloud: cloud)
        let id = try a.write("deleted offline")
        try a.sync(); try b.sync()
        try a.softDelete(id)                       // not sent yet
        try a.coordinator.removeDeletedNotesNow([id])

        try a.sync(); try b.sync()
        #expect(cloud.record(id.uuidString) == nil)
        #expect(try b.fetch(id) == nil)
    }

    @Test func deleteNowSurvivesARelaunchBeforeItIsSent() throws {
        let a = try FakeDevice(1, cloud: cloud)
        let id = try a.write("flag on disk")
        try a.sync()
        try a.softDelete(id)
        try a.sync()
        try a.coordinator.removeDeletedNotesNow([id])
        try a.relaunch()
        #expect(try a.coordinator.pendingChanges().deletes == [id.uuidString])
    }

    @Test func aNoteThatNeverSyncedIsSimplyDeleted() throws {
        let a = try FakeDevice(1, cloud: cloud)
        let id = try a.write("local only")
        try a.softDelete(id)
        try a.coordinator.removeDeletedNotesNow([id])
        #expect(try a.fetch(id) == nil)
        #expect(try a.coordinator.pendingChanges().isEmpty)
    }

    @Test func deleteNowNeverTouchesANoteThatIsNotInRecentlyDeleted() throws {
        let a = try FakeDevice(1, cloud: cloud)
        let id = try a.write("still in the library")
        try a.sync()
        try a.coordinator.removeDeletedNotesNow([id])
        #expect(try a.fetch(id)?.body == "still in the library")
        #expect(try a.coordinator.pendingChanges().isEmpty)
        #expect(cloud.record(id.uuidString) != nil)
    }

    @Test func aPlainDeletionStillWaitsTheFullThirtyDays() throws {
        let a = try FakeDevice(1, cloud: cloud)
        let id = try a.write("waits")
        try a.sync()
        try a.softDelete(id)
        try a.sync()
        #expect(try a.coordinator.pendingChanges().deletes.isEmpty)
        #expect(cloud.record(id.uuidString) != nil)
    }

    // MARK: What the page shows

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    @Test func daysLeftCountsDownByCalendarDay() {
        let deleted = Date(timeIntervalSince1970: 1_800_000_000)
        let day: TimeInterval = 24 * 60 * 60
        #expect(RecentlyDeleted.daysLeft(deletedAt: deleted, now: deleted, calendar: utc) == 30)
        #expect(RecentlyDeleted.daysLeft(deletedAt: deleted, now: deleted + 29 * day, calendar: utc) == 1)
        #expect(RecentlyDeleted.daysLeft(deletedAt: deleted, now: deleted + 30 * day, calendar: utc) == 0)
        #expect(RecentlyDeleted.daysLeft(deletedAt: deleted, now: deleted + 40 * day, calendar: utc) == 0)
    }

    @Test func theRemainingLabelReadsNaturally() {
        #expect(RecentlyDeleted.remainingLabel(daysLeft: 12) == "12 days left")
        #expect(RecentlyDeleted.remainingLabel(daysLeft: 1) == "1 day left")
        #expect(RecentlyDeleted.remainingLabel(daysLeft: 0) == "Removed within a day")
    }

    @Test func thePageListsDeletedNotesNewestFirstAndSkipsEmptyDrafts() {
        let older = Note(projectID: nil)
        older.body = "older"
        older.deletedAt = Date(timeIntervalSince1970: 1_000)
        let newer = Note(projectID: nil)
        newer.body = "newer"
        newer.deletedAt = Date(timeIntervalSince1970: 2_000)
        let empty = Note(projectID: nil)
        empty.deletedAt = Date(timeIntervalSince1970: 3_000)
        let live = Note(projectID: nil)
        live.body = "not deleted"

        #expect(RecentlyDeleted.notes([older, empty, live, newer]).map(\.body) == ["newer", "older"])
    }
}
