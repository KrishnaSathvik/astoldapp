import Foundation

/// How long a deleted note can still be restored.
///
/// The Undo banner is only the first few seconds. After that the note stays in Recently Deleted,
/// on this device and as an iCloud tombstone, until this interval passes. Then the local row and
/// the CloudKit record are removed. Thirty days matches the recovery window people already know
/// from Apple Notes (decided for M6, 2026-10-16). No schema change: `deletedAt` already exists.
enum DeletionRetention {
    static let interval: TimeInterval = 30 * 24 * 60 * 60
}
