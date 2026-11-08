import Foundation

/// Inserts a transcript verbatim into the body at a character offset, adding a single boundary space
/// only when needed to avoid gluing words together. Never rewrites/trims internal content (RULES.md §2,
/// docs/04-voice-transcription.md §8). Returns the new body and the caret position after the insertion.
func insertTranscript(_ transcript: String, into body: String, at offset: Int) -> (text: String, cursor: Int) {
    guard !transcript.isEmpty else { return (body, min(max(offset, 0), body.count)) }

    let clamped = min(max(offset, 0), body.count)
    let idx = body.index(body.startIndex, offsetBy: clamped)
    let before = String(body[body.startIndex..<idx])
    let after = String(body[idx..<body.endIndex])

    func isWordJoin(_ left: Character?, _ right: Character?) -> Bool {
        guard let left, let right else { return false }
        return !left.isWhitespace && !right.isWhitespace
    }

    let leadPad = isWordJoin(before.last, transcript.first) ? " " : ""
    let trailPad = isWordJoin(transcript.last, after.first) ? " " : ""

    let inserted = leadPad + transcript + trailPad
    let newText = before + inserted + after
    let cursor = before.count + inserted.count
    return (newText, cursor)
}

// Shared by both platforms' editors (moved from the iOS `BodyTextView` for M4.1, unchanged).
extension String {
    /// Converts a UTF-16 offset (as used by NSRange/UITextView) to a Character offset for the pure
    /// insertion logic. Clamps into range.
    func characterOffset(fromUTF16 utf16Offset: Int) -> Int {
        let clamped = max(0, min(utf16Offset, utf16.count))
        guard let u16 = utf16.index(utf16.startIndex, offsetBy: clamped, limitedBy: utf16.endIndex),
              let idx = u16.samePosition(in: self) else {
            return count
        }
        return distance(from: startIndex, to: idx)
    }

    /// Converts a Character offset back to the UTF-16 offset UITextView needs for the caret.
    func utf16Offset(fromCharacter characterOffset: Int) -> Int {
        let clamped = max(0, min(characterOffset, count))
        let idx = index(startIndex, offsetBy: clamped)
        return utf16.distance(from: utf16.startIndex, to: idx.samePosition(in: utf16)!)
    }
}
