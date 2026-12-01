import Foundation

/// The title as it is **stored**: a title of nothing but whitespace is no title, and anything else is
/// exactly what the writer typed (RULES.md §5 — "`title` normalized: whitespace-only → nil").
///
/// It does not trim. A title is the writer's words, and the space they just pressed is one of them —
/// briefly the last one, every single time, because a space is always trailing until the next letter
/// arrives. Trimming on every autosave is what ate it: the store rewrote `"Alaska "` to `"Alaska"`
/// 400 ms after the keystroke, the model published the shorter value back to the text field, and the
/// space vanished from under the caret (fixed 2026-08-20).
///
/// Applied when an edit *ends*, never while one is in progress.
func storedTitle(_ raw: String?) -> String? {
    guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
    return raw
}

/// The title as it is **shown** — in a timeline row, a search result, a preview. Read-only: this
/// trims for layout's sake so a stray leading space cannot indent a row, and never writes back.
func normalizedTitle(_ raw: String?) -> String? {
    guard let raw else { return nil }
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
}

/// What a title may contain, decided in one place so the editor and its tests agree.
enum NoteTitleRules {
    /// The text that actually goes into the title for a proposed insertion: line breaks — `\n`,
    /// `\r\n`, the Unicode line and paragraph separators — each become one space. Everything else is
    /// kept exactly as typed; this is not a tidy-up (that happens once, on leaving the field).
    static func insertion(_ text: String) -> String {
        guard text.contains(where: \.isNewline) else { return text }
        var out = ""
        var previousWasBreak = false
        for character in text {
            if character.isNewline {
                if !previousWasBreak { out.append(" ") }
                previousWasBreak = true
            } else {
                out.append(character)
                previousWasBreak = false
            }
        }
        return out
    }

    /// Whether this insertion is the Return key on its own — which means "on to the note", not a
    /// character.
    static func isReturn(_ text: String) -> Bool { text == "\n" || text == "\r" }

    /// The Mac title field reports whole values, not insertions (B6). Given the value before and
    /// after one edit, this applies the same rules to **only the inserted text**: the Return key on
    /// its own is no character — the edit is undone and the caret moves on to the body — and any
    /// other inserted line break becomes one space. A break that was already in the stored title is
    /// outside the edit, so it is shown as it is and never rewritten by opening the note.
    ///
    /// `caret` is set only when the value was rewritten (a normalized paste): the offset, in
    /// characters of `text`, just after the inserted words — where the writer's caret was. Rewriting a
    /// field's value otherwise drops its caret at the end (B7, 2026-11-24). `nil` means "leave the
    /// native caret alone".
    static func applyEdit(from old: String, to new: String) -> (text: String, movesToBody: Bool, caret: Int?) {
        guard new.count > 0, new != old else { return (new, false, nil) }
        let oldChars = Array(old), newChars = Array(new)
        var prefix = 0
        while prefix < oldChars.count, prefix < newChars.count, oldChars[prefix] == newChars[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < oldChars.count - prefix, suffix < newChars.count - prefix,
              oldChars[oldChars.count - 1 - suffix] == newChars[newChars.count - 1 - suffix] { suffix += 1 }
        let inserted = String(newChars[prefix..<(newChars.count - suffix)])
        guard inserted.contains(where: \.isNewline) else { return (new, false, nil) }
        let removed = oldChars.count - prefix - suffix
        if removed == 0, isReturn(inserted) { return (old, true, nil) }
        let normalized = insertion(inserted)
        return (String(newChars[..<prefix]) + normalized + String(newChars[(newChars.count - suffix)...]),
                false, prefix + normalized.count)
    }
}
