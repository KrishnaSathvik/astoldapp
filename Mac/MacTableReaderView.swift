import SwiftUI

/// A table too large for its card, read as a table — the Mac twin of iOS `TableReaderView`.
///
/// It reads; it never writes. No cell editing, no row or column controls, no sorting (RULES.md §7).
/// The note keeps canonical pipe rows in `body`; this sheet only lets them be scanned.
struct MacTableReaderView: View {
    let table: TableBlock
    var onClose: () -> Void

    private let columnWidth: CGFloat = 160

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Table")
                    .font(.ds.noteTitle)
                    .foregroundStyle(Color.ds.textPrimary)
                Text("\(table.records.count) rows · \(table.width) columns")
                    .font(.ds.caption)
                    .foregroundStyle(Color.ds.textSecondary)
                Spacer()
                Button("Done", action: onClose)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(DSSpacing.s4)
            Divider()

            // One horizontal scroll holds the heading row and the rows under it, so headings stay above
            // their own column while the rows scroll vertically beneath them.
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 0) {
                    row(table.header, isHeader: true)
                    Divider()
                    ScrollView(.vertical) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(table.records.enumerated()), id: \.offset) { index, cells in
                                row(cells, isHeader: false)
                                    .background(index.isMultiple(of: 2)
                                                ? Color.clear : Color.ds.textPrimary.opacity(0.025))
                                Divider().opacity(0.4)
                            }
                        }
                    }
                }
                .padding(.horizontal, DSSpacing.s4)
            }
        }
        .frame(minWidth: 560, idealWidth: 760, minHeight: 360, idealHeight: 520)
        .background(Color.ds.canvas)
        .accessibilityLabel("Table, \(table.records.count) rows, \(table.width) columns")
        .accessibilityIdentifier("mac-table-reader")
    }

    private func row(_ cells: [String], isHeader: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(0..<table.width, id: \.self) { column in
                let value = column < cells.count ? cells[column] : ""
                // Cells wrap. A table that truncates has lost the words.
                Text(value)
                    .font(isHeader ? .ds.noteTitle : .ds.editorBody)
                    .foregroundStyle(isHeader ? Color.ds.textPrimary : Color.ds.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: columnWidth, alignment: .leading)
                    .padding(.vertical, DSSpacing.s3)
                    .padding(.trailing, DSSpacing.s3)
                    .textSelection(.enabled)
                    .accessibilityLabel(label(for: value, column: column, isHeader: isHeader))
            }
        }
    }

    /// VoiceOver reads a cell with its column heading — a cell without its heading has lost its meaning.
    private func label(for value: String, column: Int, isHeader: Bool) -> String {
        let spoken = value.isEmpty ? "empty" : value
        guard !isHeader, column < table.header.count, !table.header[column].isEmpty else { return spoken }
        return "\(table.header[column]), \(spoken)"
    }
}

/// `TableBlock` as a sheet item.
struct MacReadingTable: Identifiable {
    let id = UUID()
    let table: TableBlock
}
