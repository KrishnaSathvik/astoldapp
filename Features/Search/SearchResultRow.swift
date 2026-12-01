import SwiftUI

/// Search result: the Home row's hierarchy (`NoteRowContent`) plus the date.
/// Dates appear in search even though normal Home rows omit them (docs/03-design-system.md §4.5).
///
/// B3: an untitled result no longer promotes its first line into a semibold title — the row rule in
/// RULES.md §1 ("a body never masquerades as a title") applies to every list of notes, not only Home.
struct SearchResultRow: View {
    let note: Note

    // The excerpt comes from `previewLines`: neither hidden structure markers nor a table's pipe
    // source ever surfaces in a result (RULES.md §4).

    private var content: NoteRowContent {
        .make(title: note.title, lines: StructuredTextExport.previewLines(note.body))
    }

    /// Title, excerpt, date — the three things the row draws, in the ear's spelling.
    ///
    /// The label used to be title and date alone, so the excerpt on screen was never spoken and an
    /// untitled result announced its first line as `☐ Call Ravi`. A row that shows three things and
    /// says two of them is a row VoiceOver reads differently from everyone else.
    private var accessibilityText: String {
        "\(StructuredTextExport.spokenRow(title: normalizedTitle(note.title), body: note.body)). \(dateText)"
    }

    /// The reader's locale, not a hand-written English pattern ("November 12, 2026" in en-US).
    private var dateText: String {
        note.createdAt.formatted(date: .long, time: .omitted)
    }

    var body: some View {
        let content = content
        VStack(alignment: .leading, spacing: DSSpacing.s1) {
            if let title = content.title {
                Text(title)
                    .font(.ds.noteTitle)
                    .foregroundStyle(Color.ds.textPrimary)
                    .lineLimit(1)
            }
            if !content.preview.isEmpty {
                Text(content.preview)
                    .font(content.previewFont)
                    .foregroundStyle(Color.ds.textSecondary)
                    .lineLimit(NoteRowContent.previewLineLimit)
            }
            Text(dateText)
                .font(.ds.caption)
                .foregroundStyle(Color.ds.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }
}
