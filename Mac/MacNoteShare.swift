import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Hands one note to the system share picker. Same payload as iPhone: plain text and HTML on one
/// item, no file written, no destination list of our own.
enum MacNoteShare {
    @MainActor
    static func present(_ payload: NoteSharePayload, from view: NSView) {
        let provider = NSItemProvider(object: payload.plainText as NSString)
        provider.suggestedName = payload.sheetTitle.isEmpty ? nil : payload.sheetTitle
        if let html = payload.html {
            provider.registerDataRepresentation(forTypeIdentifier: UTType.html.identifier, visibility: .all) { completion in
                completion(Data(html.utf8), nil)
                return nil
            }
        }
        let picker = NSSharingServicePicker(items: [provider])
        picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }
}

/// The share control itself, so the system picker opens on this button rather than the window corner.
struct MacShareButton: NSViewRepresentable {
    var enabled: Bool
    var payload: () -> NoteSharePayload?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton()
        button.bezelStyle = .inline
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        if let image = NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: "Share note") {
            let config = NSImage.SymbolConfiguration(pointSize: 16, weight: .medium)
            button.image = image.withSymbolConfiguration(config)
        }
        button.target = context.coordinator
        button.action = #selector(Coordinator.share(_:))
        button.toolTip = "Share this note"
        button.setAccessibilityLabel("Share note")
        button.setAccessibilityIdentifier("Share")
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.payload = payload
        button.isEnabled = enabled
        button.contentTintColor = NSColor(enabled ? Color.ds.textPrimary : Color.ds.controlDisabled)
    }

    @MainActor
    final class Coordinator: NSObject {
        var payload: (() -> NoteSharePayload?)?

        @objc func share(_ sender: NSButton) {
            guard let payload = payload?() else { return }
            MacNoteShare.present(payload, from: sender)
        }
    }
}
