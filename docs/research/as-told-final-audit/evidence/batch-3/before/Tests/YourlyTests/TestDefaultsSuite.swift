import Darwin
import Foundation

/// Removes a test's own `UserDefaults` suite, and sweeps the empty suite files earlier runs left.
///
/// `removePersistentDomain(forName:)` empties a suite, but `cfprefsd` later flushes an empty
/// `<suite>.plist` into the host app's container. On Mac that is the real app's
/// `~/Library/Containers/com.astold.app`, where they piled up by the hundred. Deleting the file
/// straight away loses the race with that flush, so each run sweeps the files from *earlier* runs
/// instead, which are already on disk. At most one run's worth remains. The files were always empty,
/// and the app reads only `.standard`, so this is hygiene, not a leak.
func removeTestDefaultsSuite(_ name: String) {
    _ = sweepEarlierTestSuites
    UserDefaults(suiteName: name)?.removePersistentDomain(forName: name)
}

private let testSuitePrefixes = ["retained-", "allowance-", "consent-test-", "writing-education-tests-"]

/// Runs once per test process. Only files last written before this process started are touched, so
/// a suite another test in this run is still using is never pulled out from under it.
private let sweepEarlierTestSuites: Void = {
    let fm = FileManager.default
    let folder = URL.libraryDirectory.appending(path: "Preferences")
    let started = processStart()
    let files = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
    for file in files where file.hasSuffix(".plist") && testSuitePrefixes.contains(where: file.hasPrefix) {
        let url = folder.appending(path: file)
        let written = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        if let written, written < started { try? fm.removeItem(at: url) }
    }
}()

/// When this test process started, from the kernel; `.distantPast` (sweep nothing) if unreadable.
private func processStart() -> Date {
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
    guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return .distantPast }
    let t = info.kp_proc.p_starttime
    return Date(timeIntervalSince1970: TimeInterval(t.tv_sec) + TimeInterval(t.tv_usec) / 1_000_000)
}
