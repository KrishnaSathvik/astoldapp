import Foundation
import AppKit
import SwiftUI
import SwiftData
import Testing
@testable import AsToldMac

/// Shared-store smoke coverage. The title regressions below also reopen a fresh disk container.
@Suite
struct MacNotePersistenceTests {
    @MainActor
    @Test
    func createEditSaveAndReopenPreservesContent() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        let store = SwiftDataNoteStore(context: context)

        let note = try store.createDraft()
        let id = note.id
        note.title = "Architecture"
        note.body = "Two panels only. Sidebar and workspace."
        try store.save(note)

        let reloaded = try context.fetch(
            FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })
        )
        #expect(reloaded.count == 1)
        #expect(reloaded[0].title == "Architecture")
        #expect(reloaded[0].body == "Two panels only. Sidebar and workspace.")
        #expect(reloaded[0].deletedAt == nil)
    }

    @MainActor
    @Test
    func emptyDraftIsDiscarded() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        let store = SwiftDataNoteStore(context: context)

        let note = try store.createDraft()
        let id = note.id
        try store.discardIfEmpty(note)

        let remaining = try context.fetch(
            FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })
        )
        #expect(remaining.isEmpty)
    }
}

/// Calls the same persistence function as MacNoteEditorContent's debounce and leave flush.
/// These are persistence-path tests, not SwiftUI lifecycle/keyboard tests. No CloudKit engine runs.
@MainActor
@Suite
struct MacEditorTitlePersistenceTests {
    private static let originalDate = Date(timeIntervalSince1970: 1_700_000_000)
    private static let noteID = UUID(uuidString: "00000000-0000-0000-0000-000000000101")!
    private static let titles: [String?] = [
        nil, "", "   ", "\t\n ", "  Alaska  ", "My  Summer Plan",
        "  నమస్తే తెలుగు  ", "  नमस्ते हिन्दी  ", "  👩🏽‍💻 family 👨‍👩‍👧‍👦  "
    ]

    @Test
    func untouchedOpenAndLeavePreserveTitleAndTimestamp() throws {
        for title in Self.titles {
            try withReopenedNote(title: title) { note, context, session in
                let before = note.syncSnapshot
                let editorTitle = note.title ?? ""
                // Display formatting is read-only, even for legacy whitespace-only titles.
                _ = normalizedTitle(note.title)
                MacNoteEditorPersistence.persist(session, titleText: editorTitle,
                                                      bodyText: note.body)
                // A later leave flush must also remain a no-op.
                MacNoteEditorPersistence.persist(session, titleText: editorTitle,
                                                      bodyText: note.body)
                #expect(note.syncSnapshot == before)
                #expect(note.title.map { Array($0.utf8) } == title.map { Array($0.utf8) })
                #expect(!context.hasChanges)
            }
        }
    }

    @Test
    func bodyOnlyEditPreservesOriginalTitleIncludingLegacyBlankValues() throws {
        for title in Self.titles {
            try withReopenedNote(title: title) { note, context, session in
                MacNoteEditorPersistence.persist(session, titleText: note.title ?? "",
                                                      bodyText: "Changed body — మాట / शब्द")
                #expect(note.title.map { Array($0.utf8) } == title.map { Array($0.utf8) })
                #expect(note.body == "Changed body — మాట / शब्द")
                #expect(note.createdAt == Self.originalDate)
                #expect(note.updatedAt > Self.originalDate)
                #expect(!context.hasChanges)
            }
        }
    }

    @Test
    func deliberateTitleEditsPreserveNonemptyTextAndNormalizeOnlyBlankEdits() throws {
        let edits: [(String, String?)] = [
            (" leading", " leading"), ("trailing ", "trailing "),
            ("My  Summer Plan", "My  Summer Plan"), ("  Alaska  ", "  Alaska  "),
            ("  నమస్తే తెలుగు  ", "  నమస్తే తెలుగు  "),
            ("  नमस्ते हिन्दी  ", "  नमस्ते हिन्दी  "),
            ("  👩🏽‍💻 family 👨‍👩‍👧‍👦  ", "  👩🏽‍💻 family 👨‍👩‍👧‍👦  "),
            ("", nil), ("   ", nil), ("\t\n ", nil)
        ]
        for (edited, expected) in edits {
            try withReopenedNote(title: "Original title") { note, context, session in
                MacNoteEditorPersistence.persist(session, titleText: edited,
                                                      bodyText: note.body)
                #expect(note.title.map { Array($0.utf8) } == expected.map { Array($0.utf8) })
                #expect(note.createdAt == Self.originalDate)
                #expect(note.updatedAt > Self.originalDate)
                #expect(!context.hasChanges)
                let savedAt = note.updatedAt
                MacNoteEditorPersistence.persist(session, titleText: edited,
                                                      bodyText: note.body)
                #expect(note.updatedAt == savedAt)
            }
        }
    }

    @Test
    func forcedMetadataSaveDoesNotNormalizeUntouchedTitle() throws {
        try withReopenedNote(title: " \t ") { note, context, session in
            note.conflictOf = Self.noteID
            try context.save()
            note.conflictOf = nil
            MacNoteEditorPersistence.persist(session, titleText: note.title ?? "",
                                                  bodyText: note.body, force: true)
            #expect(note.title == " \t ")
            #expect(note.conflictOf == nil)
            #expect(!context.hasChanges)
        }
    }

    /// The first container/context/model die before the second opens; context autosave is disabled
    /// so a missing explicit save cannot be hidden by a later automatic save. Nonempty body keeps
    /// blank-title fixtures distinct from abandoned empty drafts.
    private func withReopenedNote(title: String?,
                                  edit: (Note, ModelContext, EditorSaveSession) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AsTold-M1-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("library.store")

        let saved: NoteSnapshot = try autoreleasepool {
            let container = try NoteStoreContainer.make(inMemory: false, url: url)
            let context = ModelContext(container)
            context.autosaveEnabled = false
            let note = Note(id: Self.noteID, title: title, body: "Synthetic body",
                            createdAt: Self.originalDate, updatedAt: Self.originalDate)
            context.insert(note)
            try context.save()
            try edit(note, context, EditorSaveSession(note: note, context: context))
            return note.syncSnapshot
        }

        try autoreleasepool {
            let container = try NoteStoreContainer.make(inMemory: false, url: url)
            let context = ModelContext(container)
            context.autosaveEnabled = false
            let notes = try context.fetch(FetchDescriptor<Note>())
            #expect(notes.count == 1)
            let reopened = try #require(notes.first)
            #expect(reopened.syncSnapshot == saved)
            #expect(reopened.title.map { Array($0.utf8) } == saved.title.map { Array($0.utf8) })
            // Encoding/decoding a local CKRecord is pure transfer validation, not a cloud operation.
            let record = SyncRecordCoding.baseRecord(type: SyncRecordCoding.noteType,
                                                     id: reopened.id, systemFields: nil)
            try SyncRecordCoding.write(reopened.syncSnapshot, into: record, assetDirectory: directory)
            let decoded = try #require(SyncRecordCoding.noteSnapshot(from: record))
            #expect(decoded == saved)
            #expect(decoded.title.map { Array($0.utf8) } == saved.title.map { Array($0.utf8) })
        }
    }
}

/// Drives the actual SwiftUI editor through native controls and removes it from its host to leave.
/// No direct persistence calls: the view must flush its own buffer on disappearance.
@MainActor
@Suite(.serialized)
struct MacEditorTitleLifecycleTests {
    @Test
    func openEditLeaveAndReopen() async throws {
        for title in ["   ", "  Alaska  "] {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("AsTold-M1-Lifecycle-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // SwiftUI may retain the hosting graph after removal. Leave these synthetic-only
            // stores in the test process's temporary directory; remove them after the host exits,
            // never unlink SQLite files while a delayed view release still holds a connection.
            let url = directory.appendingPathComponent("library.store")
            let expected = try await exerciseEditor(title: title, url: url)
            // Reopen a separate disk container after the editor has left its hosting window.
            try autoreleasepool {
                let container = try NoteStoreContainer.make(inMemory: false, url: url)
                let context = ModelContext(container)
                context.autosaveEnabled = false
                let reopened = try #require(context.fetch(FetchDescriptor<Note>()).first)
                #expect(reopened.syncSnapshot == expected)
                #expect(reopened.title == "  New  title 👩🏽‍💻  ")
                #expect(reopened.body == "Changed synthetic body")
            }
        }
    }

    private func exerciseEditor(title: String, url: URL) async throws -> NoteSnapshot {
        let container = try NoteStoreContainer.make(inMemory: false, url: url)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let note = Note(id: UUID(uuidString: "00000000-0000-0000-0000-000000000102")!,
                        title: title, body: "Synthetic body", createdAt: date, updatedAt: date)
        context.insert(note)
        try context.save()
        let before = note.syncSnapshot
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 700),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: AnyView(Text("Library")))
        window.contentView = host
        defer { window.orderOut(nil); window.contentView = nil }
        window.makeKeyAndOrderFront(nil)

        func open() async throws {
            host.rootView = AnyView(MacNoteEditorView(note: note, onDeleteNote: { _ in })
                .environment(\.modelContext, context))
            try await settle(host)
            #expect(!descendants(MacStructuredTextView.self, in: host).isEmpty)
        }
        func leave() async throws {
            host.rootView = AnyView(Text("Library"))
            try await settle(host)
        }

        try await open()
        try await leave()
        #expect(note.syncSnapshot == before)
        #expect(!context.hasChanges)

        try await open()
        let body = try #require(descendants(MacStructuredTextView.self, in: host).first)
        window.makeFirstResponder(body)
        body.setSelectedRange(NSRange(location: 0, length: body.string.utf16.count))
        body.insertText("Changed synthetic body", replacementRange: body.selectedRange())
        try await leave()
        #expect(note.body == "Changed synthetic body")
        #expect(note.title == title)
        #expect(!context.hasChanges)

        try await open()
        let titles = descendants(NSTextField.self, in: host)
        let field = try #require(titles.first { $0.isEditable })
        window.makeFirstResponder(field)
        let titleEditor = try #require(field.currentEditor() as? NSTextView)
        titleEditor.selectAll(nil)
        titleEditor.insertText("  New  title 👩🏽‍💻  ", replacementRange: titleEditor.selectedRange())
        try await leave()
        #expect(note.title == "  New  title 👩🏽‍💻  ")
        #expect(!context.hasChanges)
        let saved = note.syncSnapshot
        try await open()
        #expect(descendants(MacStructuredTextView.self, in: host).first?.string == "Changed synthetic body")
        try await leave()
        #expect(note.syncSnapshot == saved)
        return saved
    }

    private func settle(_ host: NSView) async throws {
        for _ in 0..<5 {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
        }
    }

    private func descendants<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        ((view as? T).map { [$0] } ?? [])
            + view.subviews.flatMap { descendants(type, in: $0) }
    }
}

@MainActor
@Suite
struct MacSaveFailureReproductionTests {
    @Test
    func failedWriteMustNotMakeRetryLookClean() throws {
        enum Injected: Error { case write }
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let note = Note(title: "Original", body: "Original body")
        context.insert(note)
        try context.save()
        var attempts = 0
        let session = EditorSaveSession(note: note, write: { _ in
            attempts += 1
            if attempts == 1 { throw Injected.write }
            try context.save()
        }, removeEmpty: { _ in Issue.record("Must not discard pending content") })
        let baseline = session.baseline
        #expect(MacNoteEditorPersistence.persist(session, titleText: " Pending ",
                bodyText: "Pending body") == .failed)
        #expect(note.body == "Pending body")
        #expect(session.baseline == baseline)
        #expect(session.hasUnsavedChanges)
        #expect(MacNoteEditorPersistence.persist(session, titleText: " Pending ",
                bodyText: "Pending body") == .saved)
        #expect(attempts == 2)
        #expect(!session.hasUnsavedChanges)
        #expect(!context.hasChanges)
    }
}

@MainActor
@Suite(.serialized)
struct MacSaveDurabilityTests {
    private enum Injected: Error { case write }

    @Test
    func insertedContentHasNoAcknowledgedBaseline() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let note = Note(title: "Pending title", body: "Already in memory")
        context.insert(note)
        let session = EditorSaveSession(note: note, context: context)
        #expect(session.baseline == nil)
        #expect(session.hasUnsavedChanges)
        #expect(MacNoteEditorPersistence.persist(session, titleText: "Pending title",
            bodyText: "Already in memory") == .saved)
        #expect(session.baseline != nil)
        #expect(!context.hasChanges)
    }

    @Test
    func unrelatedPendingDraftDoesNotMakeAnUntouchedNoteDirty() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let note = Note(title: "  Original  ", body: "Body", createdAt: date, updatedAt: date)
        context.insert(note)
        try context.save()
        context.insert(Note(body: "Other pending draft"))
        let session = EditorSaveSession(note: note, context: context)
        #expect(session.baseline != nil)
        #expect(MacNoteEditorPersistence.persist(session, titleText: "  Original  ", bodyText: "Body") == .unchanged)
        #expect(note.updatedAt == date)
    }

    @Test
    func canonicallyEquivalentEditsPreserveTheirExactSource() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let note = Note(title: "é", body: "é")
        context.insert(note)
        try context.save()
        let session = EditorSaveSession(note: note, context: context)
        let edited = "e\u{301}"
        #expect(MacNoteEditorPersistence.persist(session, titleText: edited, bodyText: edited) == .saved)
        #expect(note.title.map { Array($0.utf8) } == Array(edited.utf8))
        #expect(note.body.utf8.elementsEqual(edited.utf8))
    }

    @Test
    func failureRetryAndFreshDiskReopen() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("AsTold-M2-\(UUID())")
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
            let baseline = session.baseline
            #expect(MacNoteEditorPersistence.persist(session, titleText: "  మాట / शब्द 👩🏽‍💻  ",
                bodyText: "Pending\n\n  body") == .failed)
            #expect(session.baseline == baseline)
            #expect(session.hasSaveFailure)
            fails = false
            #expect(MacNoteEditorPersistence.persist(session, titleText: "  మాట / शब्द 👩🏽‍💻  ",
                bodyText: "Pending\n\n  body") == .saved)
            #expect(!session.hasUnsavedChanges)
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
    func olderAcknowledgementCannotClearNewerEditsOrFailure() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let note = Note(title: "Original", body: "Original body")
        context.insert(note)
        try context.save()
        weak var reference: EditorSaveSession?
        var calls = 0
        let session = EditorSaveSession(note: note, write: { _ in
            calls += 1
            if calls == 1 {
                try context.save()
                #expect(reference?.save(title: "Newer", body: "Newer body") == .failed)
            } else if calls == 2 {
                throw Injected.write
            } else {
                try context.save()
            }
        }, removeEmpty: { _ in })
        reference = session
        let baseline = session.baseline
        #expect(session.save(title: "Older", body: "Older body") == .superseded)
        #expect(session.baseline == baseline)
        #expect(session.hasSaveFailure)
        #expect(note.body == "Newer body")
        #expect(session.retry() == .saved)
        #expect(session.baseline?.body == "Newer body")
        #expect(!session.hasUnsavedChanges)
    }

    @Test
    func failedSessionSurvivesClaimHandoffAndDetachedRetry() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let note = Note(title: "   ", body: "Original")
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
        let claims = MacEditorClaims()
        let first = UUID(), second = UUID()
        #expect(claims.claim(note.id, token: first, window: nil))
        let session = registry.acquire(note, context: context)
        #expect(MacNoteEditorPersistence.persist(session, titleText: "   ", bodyText: "Pending") == .failed)
        var holdReleases = 0
        registry.release(note.id) { holdReleases += 1 }
        claims.release(note.id, token: first)
        #expect(holdReleases == 0)
        #expect(registry.hasDetachedFailures)
        #expect(claims.claim(note.id, token: second, window: nil))
        let next = registry.acquire(note, context: context)
        #expect(next === session)
        #expect(next.baseline?.body == "Original")
        #expect(next.note.body == "Pending")
        #expect(!registry.hasDetachedFailures)
        #expect(MacNoteEditorPersistence.persist(next, titleText: "   ", bodyText: "Newer pending") == .failed)
        registry.release(note.id) { holdReleases += 1 }
        claims.release(note.id, token: second)
        registry.retryDetached()
        #expect(registry.hasDetachedFailures)
        fails = false
        registry.retryDetached()
        #expect(!registry.hasSessions)
        #expect(holdReleases == 1)
        #expect(note.title == "   ")
        #expect(note.body == "Newer pending")
        #expect(!context.hasChanges)
    }

    @Test
    func failedEmptyDiscardRemainsRetryable() throws {
        let container = try NoteStoreContainer.make(inMemory: true)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let note = Note()
        context.insert(note)
        try context.save()
        let store = SwiftDataNoteStore(context: context)
        var fails = true
        let session = EditorSaveSession(note: note, write: store.save, removeEmpty: {
            if fails {
                context.delete($0)
                throw Injected.write
            }
            try store.discardIfEmpty($0)
        })
        #expect(session.discardIfEmpty() == .failed)
        #expect(!session.isDiscarded)
        #expect(session.hasSaveFailure)
        fails = false
        #expect(session.retry() == .discarded)
        #expect(session.isDiscarded)
        #expect(try context.fetchCount(FetchDescriptor<Note>()) == 0)
    }
}

/// Real window close and a second editor owner, using the same failure-injected app-owned registry.
@MainActor
@Suite(.serialized)
struct MacSaveLifecycleTests {
    private enum Injected: Error { case write }

    @Test(arguments: [true, false])
    func failedWindowCloseHandoffRetryAndDiskReopen(closeWindow: Bool) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("AsTold-M2-Lifecycle-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Remove synthetic stores after the test host exits, not while SwiftUI retains its graph.
        let url = directory.appendingPathComponent("library.store")
        try await exerciseWindows(url: url, closeWindow: closeWindow)
        let container = try NoteStoreContainer.make(inMemory: false, url: url)
        let context = ModelContext(container)
        let note = try #require(context.fetch(FetchDescriptor<Note>()).first)
        #expect(note.title == "   ")
        #expect(note.body == "Newer pending body")
    }

    private func exerciseWindows(url: URL, closeWindow: Bool) async throws {
        let container = try NoteStoreContainer.make(inMemory: false, url: url)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let note = Note(id: UUID(uuidString: "00000000-0000-0000-0000-000000000303")!,
                        title: "   ", body: "Original body")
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
        func makeWindow() -> (NSWindow, NSHostingView<AnyView>) {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 700),
                                  styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: AnyView(MacNoteEditorView(note: note, onDeleteNote: { _ in })
                .environment(\.modelContext, context).environment(registry)))
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            return (window, host)
        }
        let (first, firstHost) = makeWindow()
        defer { firstHost.rootView = AnyView(Text("Left")); first.orderOut(nil); first.contentView = nil }
        try await settle(firstHost)
        let firstBody = try #require(findBody(firstHost))
        let (second, secondHost) = makeWindow()
        defer { secondHost.rootView = AnyView(Text("Left")); second.orderOut(nil); second.contentView = nil }
        try await settle(secondHost)
        #expect(findBody(secondHost) == nil, "A waiting window must not edit before the claim handoff")
        first.makeKeyAndOrderFront(nil)
        first.makeFirstResponder(firstBody)
        firstBody.setSelectedRange(NSRange(location: 0, length: firstBody.string.utf16.count))
        firstBody.insertText("Pending body", replacementRange: firstBody.selectedRange())
        // Close before the 400ms debounce; window close must flush, not depend on that timer.
        if closeWindow { first.close() }
        else { firstHost.rootView = AnyView(Text("Library")) }
        try await settle(firstHost)
        try await settle(secondHost)
        try #require(note.body == "Pending body")
        let secondBody = try #require(findBody(secondHost))
        #expect(secondBody.string == "Pending body")
        #expect(!registry.hasDetachedFailures)
        second.makeFirstResponder(secondBody)
        secondBody.setSelectedRange(NSRange(location: 0, length: secondBody.string.utf16.count))
        secondBody.insertText("Newer pending body", replacementRange: secondBody.selectedRange())
        second.close()
        try await settle(secondHost)
        #expect(registry.hasDetachedFailures)
        #expect(note.body == "Newer pending body")
        fails = false
        registry.retryDetached()
        #expect(!registry.hasSessions)
        #expect(!context.hasChanges)
    }

    private func settle(_ host: NSView) async throws {
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
        }
    }

    private func findBody(_ view: NSView) -> MacStructuredTextView? {
        if let body = view as? MacStructuredTextView { return body }
        return view.subviews.lazy.compactMap { findBody($0) }.first
    }
}

@MainActor
struct MacTranscriptLifecycleTests {
    private enum Failure: Error { case injected }

    @Test(arguments: ["delivery", "background", "navigation", "handoff"])
    func activeCellAcrossDeliveryAndLifecycle(route: String) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("AsTold-M3-Lifecycle-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Hosted graphs can outlive teardown; remove this fixture only after the test host exits.
        let url = directory.appendingPathComponent("library.store")
        try await exercise(url: url, route: route)
        let fresh = try NoteStoreContainer.make(inMemory: false, url: url)
        let note = try #require(ModelContext(fresh).fetch(FetchDescriptor<Note>()).first)
        #expect(note.body.contains("| Edited | AK |"))
        #expect(note.body.contains("తెలుగు") == ["delivery", "handoff"].contains(route))
    }

    private func exercise(url: URL, route: String) async throws {
        let container = try NoteStoreContainer.make(inMemory: false, url: url)
        let context = ModelContext(container); context.autosaveEnabled = false
        let note = Note(title: "  Cell  ", body: "Intro\n\n| Park | State |\n| --- | --- |\n| Denali | AK |")
        context.insert(note); try context.save()
        var fails = true
        let saves = EditorSaveRegistry { note, context in
            EditorSaveSession(note: note, write: {
                if fails { throw Failure.injected }
                try SwiftDataNoteStore(context: context).save($0)
            }, removeEmpty: SwiftDataNoteStore(context: context).discardIfEmpty)
        }
        func root(_ phase: ScenePhase = .active) -> AnyView {
            AnyView(MacNoteEditorView(note: note, onDeleteNote: { _ in })
                .environment(\.modelContext, context).environment(saves).environment(\.scenePhase, phase))
        }
        func window() -> (NSWindow, NSHostingView<AnyView>) {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 850, height: 750),
                                  styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: root()); window.contentView = host
            window.makeKeyAndOrderFront(nil)
            return (window, host)
        }
        let (first, host) = window()
        defer { first.close(); host.rootView = AnyView(Text("Left")); first.contentView = nil }
        try await settle(host)
        first.makeFirstResponder(nil)
        try await settle(host)
        let card = try #require(find(MacTableCardView.self, host).first)
        #expect(card.beginEditing(TableBlock.CellPosition(row: 1, column: 0)))
        let field = try #require(find(NSTextField.self, card).first { !$0.isHidden })
        field.stringValue = "Edited"
        let delivery = TranscriptDelivery()
        var retryHost = host
        var second: NSWindow?
        defer { second?.close(); second?.contentView = nil }
        if route == "handoff" {
            let (peer, peerHost) = window(); second = peer
            try await settle(peerHost)
            first.close()
            try await settle(peerHost)
            retryHost = peerHost
        }
        if ["delivery", "handoff"].contains(route) {
            #expect(delivery.deliver("తెలుగు", to: note, atUTF16: Int.max,
                                     context: context, saves: saves) == .failed)
        } else if route == "background" {
            host.rootView = root(.inactive)
        } else {
            host.rootView = AnyView(Text("Library"))
            try await settle(host)
            #expect(saves.hasDetachedFailures)
            host.rootView = root()
        }
        try await settle(retryHost)
        #expect(note.body.contains("| Edited | AK |"))
        fails = false
        #expect(saves.flushBeforeMutation(note.id).succeeded)
        try await settle(retryHost)
        #expect(!saves.sessionForDelivery(note, context: context).hasUnsavedChanges)
        #expect(!context.hasChanges)
    }

    private func settle(_ host: NSView) async throws {
        for _ in 0..<6 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(30)) }
    }
    private func find<T: NSView>(_ type: T.Type, _ view: NSView) -> [T] {
        (view as? T).map { [$0] } ?? view.subviews.flatMap { find(type, $0) }
    }
}
