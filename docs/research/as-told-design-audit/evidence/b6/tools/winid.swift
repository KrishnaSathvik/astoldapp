import CoreGraphics
import Foundation
// usage: winid <pid> [index]  — prints the CGWindowID of that process's on-screen, normal-level
// windows, largest first. Reads window-list metadata only.
let pid = Int32(CommandLine.arguments[1])!
let index = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2])! : 0
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
let mine = list.filter { ($0[kCGWindowOwnerPID as String] as? Int32) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 }
    .sorted { a, b in
        let ra = a[kCGWindowBounds as String] as? [String: Double] ?? [:]
        let rb = b[kCGWindowBounds as String] as? [String: Double] ?? [:]
        return (ra["Width"] ?? 0) * (ra["Height"] ?? 0) > (rb["Width"] ?? 0) * (rb["Height"] ?? 0)
    }
guard mine.indices.contains(index) else { exit(1) }
let w = mine[index]
let b = w[kCGWindowBounds as String] as? [String: Double] ?? [:]
print(w[kCGWindowNumber as String] as! Int, Int(b["Width"] ?? 0), Int(b["Height"] ?? 0))
