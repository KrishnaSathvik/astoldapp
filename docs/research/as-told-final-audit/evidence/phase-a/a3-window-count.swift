import CoreGraphics
import Foundation
let pid = Int32(CommandLine.arguments[1])!
let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as! [[String: Any]]
let mine = list.filter { ($0[kCGWindowOwnerPID as String] as? Int32) == pid }
var onscreen = 0
for w in mine {
    let layer = w[kCGWindowLayer as String] as? Int ?? -1
    let on = w[kCGWindowIsOnscreen as String] as? Bool ?? false
    let b = w[kCGWindowBounds as String] as? [String: Any] ?? [:]
    let width = b["Width"] as? Double ?? 0, height = b["Height"] as? Double ?? 0
    if layer == 0 && on && width > 200 && height > 200 { onscreen += 1 }
    print("layer=\(layer) onscreen=\(on) size=\(Int(width))x\(Int(height))")
}
print("USABLE_WINDOWS=\(onscreen)")
