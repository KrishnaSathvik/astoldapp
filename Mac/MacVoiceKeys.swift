import AppKit

/// Keyboard control of an **in-note** recording, without stealing keys from text.
///
/// The in-note panel sits inside the main window, beside other places a person can type: the sidebar's
/// project rename, Search, a sheet. Window-wide shortcuts for Space / Return / Escape would fire there
/// too — Space would pause a recording instead of typing a space, Return would end it. So the panel's
/// keys are handled here, and only when **no text input has focus** and no modifier is held. Anything
/// else passes through untouched. (The Quick Voice sheet is modal and has no text fields, so it keeps
/// the standard SwiftUI shortcuts.)
enum MacVoiceKeys {
    enum Action: Equatable {
        case togglePause
        case done
        case cancel
    }

    static let space: UInt16 = 49
    static let returnKey: UInt16 = 36
    static let keypadEnter: UInt16 = 76
    static let escape: UInt16 = 53

    /// The whole decision, kept pure so it is testable without a window.
    static func action(keyCode: UInt16,
                       modifiers: NSEvent.ModifierFlags,
                       textInputHasFocus: Bool) -> Action? {
        guard !textInputHasFocus else { return nil }
        let relevant = modifiers.intersection([.command, .option, .control, .shift])
        guard relevant.isEmpty else { return nil }
        switch keyCode {
        case space: return .togglePause
        case returnKey, keypadEnter: return .done
        case escape: return .cancel
        default: return nil
        }
    }

    /// Whether the key window's first responder is something a person types into. Covers text fields
    /// (whose editing happens in the window's field editor, an `NSTextView`) and editable text views.
    @MainActor
    static func textInputHasFocus(in window: NSWindow?) -> Bool {
        guard let responder = window?.firstResponder else { return false }
        if let textView = responder as? NSTextView { return textView.isEditable }
        return responder is NSTextField
    }
}

/// Installs the in-note key handling for as long as the recording panel is on screen.
@MainActor
final class MacVoiceKeyMonitor {
    private var monitor: Any?

    func start(_ handle: @escaping @MainActor (MacVoiceKeys.Action) -> Bool) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let focused = MacVoiceKeys.textInputHasFocus(in: event.window ?? NSApp.keyWindow)
            guard let action = MacVoiceKeys.action(keyCode: event.keyCode,
                                                   modifiers: event.modifierFlags,
                                                   textInputHasFocus: focused),
                  handle(action) else { return event }
            return nil   // consumed
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
