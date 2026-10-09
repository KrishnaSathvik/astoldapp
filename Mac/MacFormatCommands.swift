import SwiftUI

/// The open note's editor, published to the menu bar while a note is in the workspace.
struct MacEditorActionsKey: FocusedValueKey {
    typealias Value = MacBodyEditorActions
}

extension FocusedValues {
    var macEditorActions: MacBodyEditorActions? {
        get { self[MacEditorActionsKey.self] }
        set { self[MacEditorActionsKey.self] = newValue }
    }
}

/// Format menu — the same six `BlockStyle`s as the toolbar and the iPhone Style menu, with keyboard
/// equivalents. Shortcuts follow Apple Notes where they don't collide with the app's own
/// (⇧⌘L is Calendar here, so Checklist takes ⇧⌘K). Disabled when no note is open.
struct MacFormatCommands: Commands {
    @FocusedValue(\.macEditorActions) private var actions

    static let shortcuts: [(style: BlockStyle, key: KeyEquivalent)] = [
        (.heading, "h"),
        (.subheading, "j"),
        (.paragraph, "b"),
        (.bullet, "7"),
        (.numbered, "9"),
        (.checklist, "k")
    ]

    var body: some Commands {
        CommandMenu("Format") {
            ForEach(Self.shortcuts, id: \.style) { entry in
                Button(entry.style.name) { actions?.apply(entry.style) }
                    .keyboardShortcut(entry.key, modifiers: [.command, .shift])
                    .disabled(actions == nil)
                if entry.style == .paragraph { Divider() }
            }
        }
    }
}
