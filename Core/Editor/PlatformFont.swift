#if canImport(UIKit)
import UIKit

/// The font type the shared card layouts measure with — `UIFont` on iPhone, `NSFont` on Mac.
/// The arithmetic in `CodeCardLayout` / `TableCardLayout` is the same on both; only the type differs.
typealias PlatformFont = UIFont
#else
import AppKit

typealias PlatformFont = NSFont

extension NSFont {
    /// `UIFont.lineHeight`, so the shared layout arithmetic reads the same on both platforms.
    var lineHeight: CGFloat { ceil(ascender - descender + leading) }
}
#endif
