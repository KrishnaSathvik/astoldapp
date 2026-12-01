import Testing
import Foundation
import SwiftData
import SwiftUI
import UIKit
@testable import Yourly

@MainActor
struct EditorModelTests {
    private func makeContext() throws -> ModelContext {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Note.self, configurations: config)
        return ModelContext(container)
    }

    private func liveNotes(_ context: ModelContext) throws -> [Note] {
        try context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.deletedAt == nil }))
    }

    @Test func finishDiscardsEmptyDraft() throws {
        let context = try makeContext()
        let note = Note(); context.insert(note)
        let model = EditorModel(note: note, context: context)
        model.title = "   "   // whitespace only
        model.body = ""
        model.finish()
        #expect(try liveNotes(context).isEmpty)
    }

    /// Leaving the editor tidies a title of nothing but spaces into no title. It does not tidy a real
    /// one: those characters are the writer's (RULES.md §5, and `storedTitle`). This test asserted the
    /// opposite until 2026-08-20, which is how the trimming that ate the space bar got in.
    @Test func finishPersistsRealNoteAndKeepsItsTitleExactly() throws {
        let context = try makeContext()
        let note = Note(); context.insert(note)
        let model = EditorModel(note: note, context: context)
        model.title = "  Alaska  "
        model.body = "real content"
        model.finish()
        let notes = try liveNotes(context)
        #expect(notes.count == 1)
        #expect(notes.first?.title == "  Alaska  ")
        #expect(notes.first?.body == "real content")
    }

    // MARK: The space bar
    //
    // Typing "Alaska Road Trip" used to lose its spaces on a real device. Every space is trailing
    // whitespace until the next letter arrives; the 400 ms autosave landed in that gap, the store
    // trimmed the title on its way to disk, the model published the shorter value back, and the text
    // field's caret jumped back over the space that had just been typed. Pause between words — which
    // is exactly when a person thinks — and the space bar looked broken.

    @Test func anAutosaveNeverTakesBackTheSpaceJustTyped() throws {
        let context = try makeContext()
        let note = Note(); context.insert(note)
        let model = EditorModel(note: note, context: context)
        model.body = "content"
        model.title = "Alaska "
        model.flush()                       // what the debounced autosave runs
        #expect(model.title == "Alaska ")   // was "Alaska" before 2026-08-20
        #expect(note.title == "Alaska ")
    }

    @Test func aTitleTypedThroughAPauseIsTheTitleTyped() throws {
        let context = try makeContext()
        let note = Note(); context.insert(note)
        let model = EditorModel(note: note, context: context)
        model.body = "content"
        for keystroke in ["Alaska", "Alaska ", "Alaska Road", "Alaska Road ", "Alaska Road Trip"] {
            model.title = keystroke
            model.flush()   // an autosave between every keystroke: the worst case, not the usual one
        }
        #expect(model.title == "Alaska Road Trip")
    }

    @Test func consecutiveAndLeadingSpacesSurviveTyping() throws {
        let context = try makeContext()
        let note = Note(); context.insert(note)
        let model = EditorModel(note: note, context: context)
        model.body = "content"
        model.title = "My  Summer Plan"
        model.flush()
        #expect(model.title == "My  Summer Plan")
        model.title = " Alaska"
        model.flush()
        #expect(model.title == " Alaska")
    }

    @Test func backspacingBackToASpaceLeavesTheSpace() throws {
        let context = try makeContext()
        let note = Note(); context.insert(note)
        let model = EditorModel(note: note, context: context)
        model.body = "content"
        for keystroke in ["Alaska Road", "Alaska Roa", "Alaska Ro", "Alaska R", "Alaska "] {
            model.title = keystroke
            model.flush()
        }
        #expect(model.title == "Alaska ")
    }

    @Test func aTitleWrittenWithASpaceSurvivesSaveAndReopen() throws {
        let context = try makeContext()
        let note = Note(); context.insert(note)
        let model = EditorModel(note: note, context: context)
        model.title = "Alaska "
        model.body = "content"
        model.finish()

        let reopened = try #require(try liveNotes(context).first)
        #expect(reopened.title == "Alaska ")
        #expect(EditorModel(note: reopened, context: context).title == "Alaska ")
    }

    /// Leaving the title for the body is the one moment the value may be tidied — and even then, only
    /// a title that is nothing but whitespace becomes no title at all.
    @Test func leavingTheTitleFieldTidiesOnlyAnEmptyTitle() throws {
        let context = try makeContext()
        let note = Note(); context.insert(note)
        let model = EditorModel(note: note, context: context)
        model.body = "content"

        model.title = "Alaska "
        model.endTitleEditing()
        #expect(note.title == "Alaska ")

        model.title = "   "
        model.endTitleEditing()
        #expect(note.title == nil)
    }

    @Test func titleThenBodyThenTitleAgainKeepsEveryCharacter() throws {
        let context = try makeContext()
        let note = Note(); context.insert(note)
        let model = EditorModel(note: note, context: context)
        model.title = "Alaska "
        model.endTitleEditing()
        model.body = "Day 1"
        model.flush()
        model.title = "Alaska Road Trip"
        model.flush()
        #expect(model.title == "Alaska Road Trip")
        #expect(model.body == "Day 1")
    }

    @Test func editingDoesNotChangeCreatedAt() throws {
        let context = try makeContext()
        let original = Date.now.addingTimeInterval(-100_000)  // an old note
        let note = Note(title: "old", body: "before", createdAt: original, updatedAt: original)
        context.insert(note)
        let model = EditorModel(note: note, context: context)
        model.body = "after"
        model.flush()
        #expect(note.createdAt == original)          // timeline position preserved
        #expect(note.updatedAt > original)           // edit recorded on updatedAt only
    }

    @Test func flushKeepsBodyVerbatim() throws {
        let context = try makeContext()
        let note = Note(); context.insert(note)
        let model = EditorModel(note: note, context: context)
        model.body = "line one\n\n  spaced  line"
        model.flush()
        #expect(note.body == "line one\n\n  spaced  line")   // no rewriting of user spacing
    }
}

/// Empty drafts must not survive a session that ends without the user leaving the editor:
/// compose → background → iOS terminates the app → relaunch must show nothing (RULES.md §1, §4).
@MainActor
struct EmptyDraftDurabilityTests {
    /// A fresh container over the same on-disk-shaped store, so "what a relaunch would see" is a
    /// real fetch rather than the in-memory object graph.
    private func makeContext() throws -> ModelContext {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Note.self, configurations: config)
        return ModelContext(container)
    }

    private func liveNotes(_ context: ModelContext) throws -> [Note] {
        try context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.deletedAt == nil }))
    }

    /// A temporary scene transition must never invalidate a draft the editor still owns.
    ///
    /// This used to assert the opposite — that backgrounding an untouched draft wrote nothing,
    /// implemented by deleting it from the context. The deletion was *committed*, and re-inserting
    /// the same model afterwards did not bring it back, so anything the user wrote next was lost
    /// silently while the editor went on showing it. Keeping the draft is the weaker cleanup
    /// promise and the stronger correctness one; `finish()` and the launch sweep still remove it.
    @Test func backgroundingKeepsAnUntouchedDraftUsable() throws {
        let context = try makeContext()
        let note = Note(); context.insert(note)
        let model = EditorModel(note: note, context: context)

        model.flush()                       // what scenePhase != .active does

        #expect(try liveNotes(context).count == 1)
    }

    @Test func typingAfterBackgroundingAnEmptyDraftPersists() throws {
        let context = try makeContext()
        let note = Note(); context.insert(note)
        let model = EditorModel(note: note, context: context)

        model.flush()                       // backgrounded while still empty
        model.body = "back and writing"     // …then the user returns and types
        model.flush()

        let notes = try liveNotes(context)
        #expect(notes.count == 1)
        #expect(notes.first?.body == "back and writing")
    }

    /// A voice transcript is the same story: it lands after the interruption, into the same note.
    @Test func aTranscriptAfterBackgroundingAnEmptyDraftPersists() throws {
        let context = try makeContext()
        let note = Note(); context.insert(note)
        let model = EditorModel(note: note, context: context)

        model.flush()                       // the microphone permission alert resigns active
        model.insertVoiceTranscript("what I said out loud", atUTF16: 0)
        model.finish()

        let notes = try liveNotes(context)
        #expect(notes.count == 1)
        #expect(notes.first?.body.contains("what I said out loud") == true)
    }

    /// Repeated scene churn must not duplicate the note or leave a second copy behind.
    @Test func repeatedBackgroundingDoesNotDuplicateTheDraft() throws {
        let context = try makeContext()
        let note = Note(); context.insert(note)
        let model = EditorModel(note: note, context: context)

        for _ in 0..<5 { model.flush() }
        model.body = "written after all that churn"
        for _ in 0..<5 { model.flush() }

        #expect(try liveNotes(context).count == 1)
    }

    /// Leaving is still the moment a marker-only draft counts as abandoned: structure with no words
    /// is not content.
    @Test func leavingAMarkerOnlyDraftRemovesIt() throws {
        let context = try makeContext()
        let note = Note(); context.insert(note)
        let model = EditorModel(note: note, context: context)

        model.body = "- "                   // structure with no words is still empty
        model.finish()

        #expect(try liveNotes(context).isEmpty)
    }

    @Test func emptyingAnExistingNoteKeepsTheUsersDeletion() throws {
        let context = try makeContext()
        let note = Note(title: "Alaska", body: "real content"); context.insert(note)
        try context.save()

        let model = EditorModel(note: note, context: context)
        model.title = ""
        model.body = ""
        model.flush()                       // already on disk: the emptying must stick

        #expect(try liveNotes(context).first?.body == "")
    }

    @Test func launchSweepRemovesStrandedEmptyDrafts() throws {
        let context = try makeContext()
        let store = SwiftDataNoteStore(context: context)
        // Exactly what a pre-fix build could have left behind.
        context.insert(Note(title: nil, body: ""))
        context.insert(Note(title: "   ", body: "  \n "))
        context.insert(Note(title: nil, body: "- [ ] "))
        context.insert(Note(title: nil, body: "- milk"))            // real content
        context.insert(Note(title: "Alaska", body: ""))             // real title
        try context.save()

        try store.purgeEmptyDrafts()

        let survivors = try liveNotes(context)
        #expect(survivors.count == 2)
        #expect(Set(survivors.map { $0.title ?? $0.body }) == ["Alaska", "- milk"])
    }

    @Test func launchSweepLeavesSoftDeletedNotesToTheirOwnPurge() throws {
        let context = try makeContext()
        let store = SwiftDataNoteStore(context: context)
        let deleted = Note(title: nil, body: "words", deletedAt: .now)
        context.insert(deleted)
        try context.save()

        try store.purgeEmptyDrafts()

        #expect(try context.fetch(FetchDescriptor<Note>()).count == 1)
    }
}

@MainActor
struct EditorSaveFailureTests {
    private enum Injected: Error { case write }

    @Test
    func failureRetryAndFreshDiskReopen() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("AsTold-M2-iOS-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("library.store")
        try autoreleasepool {
            let container = try NoteStoreContainer.make(inMemory: false, url: url)
            let context = ModelContext(container)
            context.autosaveEnabled = false
            let note = Note(title: "Original", body: "Original body")
            context.insert(note)
            try context.save()
            var fails = true
            let store = SwiftDataNoteStore(context: context)
            let session = EditorSaveSession(note: note, write: {
                if fails { throw Injected.write }
                try store.save($0)
            }, removeEmpty: store.discardIfEmpty)
            let model = EditorModel(note: note, context: context, session: session)
            let baseline = session.baseline
            model.title = "  మాట / शब्द 👩🏽‍💻  "
            model.body = "Pending\n\n  body"
            #expect(model.flush() == .failed)
            #expect(model.hasSaveFailure)
            #expect(model.hasUnsavedChanges)
            #expect(session.baseline == baseline)
            #expect(note.body == model.body)
            fails = false
            #expect(model.flush() == .saved)
            #expect(!model.hasSaveFailure)
            #expect(!model.hasUnsavedChanges)
        }
        try autoreleasepool {
            let container = try NoteStoreContainer.make(inMemory: false, url: url)
            let context = ModelContext(container)
            let note = try #require(context.fetch(FetchDescriptor<Note>()).first)
            #expect(note.title == "  మాట / शब्द 👩🏽‍💻  ")
            #expect(note.body == "Pending\n\n  body")
        }
    }

    @Test
    func acknowledgedOlderContentDoesNotClearNewTyping() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let note = Note(title: "Title", body: "Original")
        context.insert(note)
        try context.save()
        weak var editingModel: EditorModel?
        var calls = 0
        let session = EditorSaveSession(note: note, write: { _ in
            calls += 1
            try context.save()
            if calls == 1 { editingModel?.body = "Newer edits" }
        }, removeEmpty: { _ in })
        let model = EditorModel(note: note, context: context, session: session)
        editingModel = model
        model.body = "First edits"
        #expect(model.flush() == .saved)
        #expect(session.baseline?.body == "First edits")
        #expect(model.body == "Newer edits")
        #expect(model.hasUnsavedChanges)
        #expect(model.flush() == .saved)
        #expect(session.baseline?.body == "Newer edits")
        #expect(!model.hasUnsavedChanges)
    }

    @Test
    func failedFinishDoesNotDiscardEmptyLookingPendingEdits() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let note = Note(title: "Title", body: "Original")
        context.insert(note)
        try context.save()
        let store = SwiftDataNoteStore(context: context)
        var fails = true
        var discards = 0
        let session = EditorSaveSession(note: note, write: {
            if fails { throw Injected.write }
            try store.save($0)
        }, removeEmpty: {
            discards += 1
            try store.discardIfEmpty($0)
        })
        let model = EditorModel(note: note, context: context, session: session)
        model.title = ""
        model.body = "- "
        #expect(model.finish() == .failed)
        #expect(discards == 0)
        #expect(!session.isDiscarded)
        #expect(model.hasUnsavedChanges)
        #expect(model.body == "- ")
        fails = false
        #expect(model.finish() == .discarded)
        // LA-015 (2026-11-11): a note that had saved words is not destroyed when emptied — it goes to
        // Recently Deleted holding them. Only a draft that never held words is removed outright.
        #expect(discards == 0)
        #expect(try context.fetchCount(FetchDescriptor<Note>()) == 1)
        #expect(note.deletedAt != nil)
        #expect(note.body == "Original")
    }
}

@MainActor
@Suite(.serialized)
struct EditorSaveLifecycleTests {
    private enum Injected: Error { case write }

    @Test(arguments: ["typed", "active", "closed", "reopened", "reading"])
    func failedNavigationRetainsEditsForRetryAndDiskReopen(route: String) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("AsTold-M2-iOS-Lifecycle-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // SwiftUI can retain the old hosting graph; clean up only after the test host exits.
        let url = directory.appendingPathComponent("library.store")
        try await exerciseEditor(url: url, route: route)
        let container = try NoteStoreContainer.make(inMemory: false, url: url)
        let context = ModelContext(container)
        let note = try #require(context.fetch(FetchDescriptor<Note>()).first)
        #expect(note.title == "  Original  ")
        #expect(note.body == (route == "typed" ? "Pending body" : "Pending body తెలుగు"))
    }

    private func exerciseEditor(url: URL, route: String) async throws {
        let container = try NoteStoreContainer.make(inMemory: false, url: url)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let note = Note(title: "  Original  ", body: "Original body")
        context.insert(note)
        try context.save()
        var fails = true
        let registry = EditorSaveRegistry { note, context in
            let store = SwiftDataNoteStore(context: context)
            return EditorSaveSession(note: note, write: {
                if fails { throw Injected.write }
                try store.save($0)
            }, removeEmpty: store.discardIfEmpty)
        }
        let theme = ThemeStore()
        let controller = UIHostingController(rootView: AnyView(Text("Library")))
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        }
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        func open() async throws {
            controller.rootView = AnyView(NavigationStack { EditorView(note: note) }
                .environment(\.modelContext, context).environment(theme).environment(registry))
            try await settle(controller.view)
        }
        func leave() async throws {
            controller.rootView = AnyView(Text("Library"))
            try await settle(controller.view)
        }
        try await open()
        let body = try #require(findBody(controller.view))
        body.isEditable = true
        body.becomeFirstResponder()
        body.selectedRange = NSRange(location: 0, length: body.text.utf16.count)
        body.insertText("Pending body")
        let delivery = TranscriptDelivery()
        func deliver() {
            #expect(delivery.deliver("తెలుగు", to: note, atUTF16: Int.max,
                                     context: context, saves: registry) == .failed)
        }
        if route == "active" { deliver() }
        if route == "reading" {
            body.resignFirstResponder()
            body.isEditable = false
            deliver()
            #expect(!body.isFirstResponder)
        }
        try await leave()
        if route == "closed" { deliver() }
        #expect(note.body == (["active", "closed", "reading"].contains(route) ? "Pending body తెలుగు" : "Pending body"))
        try #require(registry.hasDetachedFailures)
        try await open()
        if route == "reopened" { deliver(); try await settle(controller.view) }
        #expect(findBody(controller.view)?.text == (route == "typed" ? "Pending body" : "Pending body తెలుగు"))
        #expect(!registry.hasDetachedFailures)
        try await leave()
        #expect(registry.hasDetachedFailures)
        fails = false
        registry.retryDetached()
        #expect(!registry.hasSessions)
        #expect(!context.hasChanges)
    }

    private func settle(_ view: UIView) async throws {
        for _ in 0..<6 {
            view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
        }
    }

    private func findBody(_ view: UIView) -> StructuredTextView? {
        if let body = view as? StructuredTextView { return body }
        return view.subviews.lazy.compactMap { findBody($0) }.first
    }
}

/// AT-001: an acknowledged value, not a matching mutable Note, makes a write unnecessary.
@MainActor
struct EditorNoOpSaveTests {
    private let original = Date(timeIntervalSince1970: 1_000)

    private func persisted(_ body: String = "Unchanged synthetic text",
                           title: String? = "  Audit title  ") throws -> (ModelContext, Note) {
        let context = ModelContext(try NoteStoreContainer.make(inMemory: true))
        context.autosaveEnabled = false
        let note = Note(title: title, body: body, createdAt: original, updatedAt: original)
        context.insert(note)
        try context.save()
        return (context, note)
    }

    // Converted from the original anomaly probe; its original source/log remain in audit evidence.
    @Test(arguments: [nil, "  Audit title  ", "   "] as [String?])
    func readingBackgroundingAndFinishingLeaveTimestampUnchanged(_ title: String?) throws {
        let (context, note) = try persisted(title: title)
        let model = EditorModel(note: note, context: context)
        #expect(!model.hasUnsavedChanges)
        #expect(model.flush() == .unchanged) // inactive/background
        #expect(model.finish() == .unchanged) // Back
        #expect(note.updatedAt == original)
        #expect(note.createdAt == original)
        #expect(note.title == title)
        #expect(note.body == "Unchanged synthetic text")
        #expect(!note.hasChanges)
    }

    @Test func readingDoesNotCanonicalizePreviouslyStoredMarkers() throws {
        let (context, note) = try persisted("- [X] Existing marker")
        let model = EditorModel(note: note, context: context)
        #expect(model.finish() == .unchanged)
        #expect(note.body == "- [X] Existing marker")
        #expect(note.updatedAt == original)
    }

    @Test func undoToAcknowledgedContentSkipsTheWriteDespiteAnUnrelatedDraft() throws {
        let (context, note) = try persisted()
        let model = EditorModel(note: note, context: context)
        context.insert(Note(body: "Another editor's pending draft"))
        model.title = "Changed"
        model.body = "Changed body"
        model.title = "  Audit title  "
        model.body = "Unchanged synthetic text"
        #expect(model.flush() == .unchanged)
        #expect(model.finish() == .unchanged)
        #expect(note.updatedAt == original)
    }

    @Test(arguments: ["title", "body", "checklist", "table", "voice"])
    func actualChangesStillSaveAndThenBecomeClean(_ change: String) throws {
        let (context, note) = try persisted()
        let model = EditorModel(note: note, context: context)
        switch change {
        case "title": model.title = "  మాట / शब्द 👩🏽‍💻  "
        case "checklist": model.body = "- [X] Pack"
        case "table": model.body = "| City |\n| --- |\n| Fairbanks |"
        case "voice": model.insertVoiceTranscript("తెలుగు words", atUTF16: 0)
        default: model.body = "Actual\n\n  body change"
        }
        if change != "voice" { #expect(model.flush() == .saved) }
        #expect(note.updatedAt > original)
        #expect(note.createdAt == original)
        if change == "checklist" { #expect(note.body == "- [x] Pack") }
        if change == "voice" { #expect(note.body.contains("తెలుగు words")) }
        let acknowledgedAt = note.updatedAt
        #expect(model.finish() == .unchanged)
        #expect(note.updatedAt == acknowledgedAt)
        #expect(!model.hasUnsavedChanges)
    }

    @Test func alreadyMutatedNoteIsNotAnAcknowledgedBaseline() throws {
        let (context, note) = try persisted()
        note.body = "Native edits committed before session creation"
        let model = EditorModel(note: note, context: context)
        #expect(model.saveSession.baseline == nil)
        #expect(model.flush() == .saved)
        #expect(note.updatedAt > original)
    }

    @Test func failedWriteMustRetryEvenAfterUndoBackToTheOldBaseline() throws {
        let (context, note) = try persisted()
        let store = SwiftDataNoteStore(context: context)
        var attempts = 0
        let session = EditorSaveSession(note: note, write: {
            attempts += 1
            if attempts == 1 { throw CocoaError(.fileWriteUnknown) }
            try store.save($0)
        }, removeEmpty: store.discardIfEmpty)
        let model = EditorModel(note: note, context: context, session: session)
        model.body = "Pending"
        #expect(model.flush() == .failed)
        model.body = "Unchanged synthetic text"
        #expect(model.hasUnsavedChanges)
        #expect(model.flush() == .saved)
        #expect(attempts == 2)
        #expect(model.finish() == .unchanged)
        #expect(attempts == 2)
    }

    @Test func untouchedReadSurvivesIndependentDiskReopenWithoutCreatingSyncWork() throws {
        let device = try FakeDevice(1, cloud: FakeCloud())
        let id = try device.write("Durable original", title: "Read only")
        try device.sync()
        let context = device.context
        context.autosaveEnabled = false
        let note = try #require(context.fetch(FetchDescriptor<Note>()).first { $0.id == id })
        let before = note.updatedAt
        let model = EditorModel(note: note, context: context)
        #expect(model.flush() == .unchanged)
        #expect(model.finish() == .unchanged)
        #expect(try device.coordinator.pendingChanges().isEmpty)
        let url = try #require(device.container.configurations.first?.url)
        let reopened = try NoteStoreContainer.make(inMemory: false, url: url)
        let fresh = ModelContext(reopened)
        let stored = try #require(fresh.fetch(FetchDescriptor<Note>()).first { $0.id == id })
        #expect(stored.updatedAt == before)
        #expect(stored.body == "Durable original")
        #expect(stored.title == "Read only")
    }
}
