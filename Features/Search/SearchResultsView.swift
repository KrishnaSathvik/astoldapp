import SwiftUI
import SwiftData

/// Flat search results shown while searching. Lexical filter over title + body. Queries ALL live
/// notes itself (independent of the Home timeline's pagination) so search covers everything.
struct SearchResultsView: View {
    @Query(filter: #Predicate<Note> { $0.deletedAt == nil },
           sort: \Note.createdAt, order: .reverse)
    private var allNotes: [Note]
    let query: String
    var onSelect: (Note) -> Void

    private var results: [Note] { searchNotes(userVisibleNotes(allNotes), query: query) }

    var body: some View {
        Group {
            if results.isEmpty {
                VStack {
                    Spacer()
                    Text("No notes found.")
                        .font(.ds.noteBody)
                        .foregroundStyle(Color.ds.textSecondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                List {
                    ForEach(results) { note in
                        Button { onSelect(note) } label: { SearchResultRow(note: note) }
                            .buttonStyle(DSRowPressStyle())
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            // The library's leading edge, so results line up under the search field
                            // and with the rows they came from.
                            .listRowInsets(EdgeInsets(
                                top: DSSpacing.s3,
                                leading: DSSpacing.screenH,
                                bottom: DSSpacing.s3,
                                trailing: DSSpacing.screenH
                            ))
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .scrollIndicators(.hidden)
                .libraryPage()
            }
        }
        .libraryPage()
    }
}
