import AppKit
import Observation

/// One editing window per note.
///
/// Two editors on one note would each keep their own copy of the text and autosave over each other,
/// and sync's editor hold is a set, not a count — closing either would let incoming changes land under
/// the other. So the first window to open a note edits it; any other window showing that note says
/// where it is open instead, until that editor lets go.
@MainActor
@Observable
final class MacEditorClaims {
    static let shared = MacEditorClaims()

    private struct Claim {
        let token: UUID
        weak var window: NSWindow?
        /// Whether a window was known at claim time — a nil `window` then means it closed.
        let knewWindow: Bool
    }

    private var claims: [UUID: Claim] = [:]

    /// Claims `noteID` for the editor identified by `token`. Returns whether that editor may write.
    @discardableResult
    func claim(_ noteID: UUID, token: UUID, window: NSWindow?) -> Bool {
        if let existing = claims[noteID] {
            if existing.token != token, isLive(existing) { return false }
            // Same editor, same window: writing the dictionary again wakes every view watching it.
            if existing.token == token, existing.window === window { return true }
        }
        claims[noteID] = Claim(token: token, window: window, knewWindow: window != nil)
        return true
    }

    /// Only the editor that holds the claim can let it go.
    func release(_ noteID: UUID, token: UUID) {
        if claims[noteID]?.token == token { claims[noteID] = nil }
    }

    /// Whether another editor than `token` is writing `noteID`.
    func isClaimedElsewhere(_ noteID: UUID, token: UUID) -> Bool {
        guard let existing = claims[noteID], existing.token != token else { return false }
        return isLive(existing)
    }

    /// Brings the window editing `noteID` forward.
    func showEditor(of noteID: UUID) {
        claims[noteID]?.window?.makeKeyAndOrderFront(nil)
    }

    /// A claim whose window has closed without its editor releasing it no longer blocks anyone.
    /// A claim made before its window was known stays live.
    private func isLive(_ claim: Claim) -> Bool {
        guard claim.knewWindow else { return true }
        guard let window = claim.window else { return false }
        return window.isVisible || window.isMiniaturized
    }

    #if DEBUG
    func reset() { claims = [:] }
    #endif
}
