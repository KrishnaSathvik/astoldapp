import Foundation
import SwiftData
import Testing
@testable import AsToldMac

@Suite
struct MacDesignStateTests {
    @MainActor
    @Test
    func workspaceSelectionCoversLibraryCalendarSettingsAndSearch() {
        let cases: [MacWorkspaceSelection] = [.notes, .calendar, .settings, .search]
        #expect(Set(cases).count == 4)
    }

    @Test
    func readingColumnMatchesVisualBrief() {
        #expect(DSSpacing.readingColumn >= 760)
        #expect(DSSpacing.readingColumn <= 840)
    }

    @MainActor
    @Test
    func sidebarListsOnlyUserVisibleNotes() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        let store = SwiftDataNoteStore(context: context)

        let kept = try store.createDraft()
        kept.title = "Keep"
        kept.body = "Visible"
        try store.save(kept)

        let draft = try store.createDraft()
        try store.discardIfEmpty(draft)

        let all = try context.fetch(FetchDescriptor<Note>())
        let visible = userVisibleNotes(all)
        #expect(visible.count == 1)
        #expect(visible[0].title == "Keep")
    }
}
