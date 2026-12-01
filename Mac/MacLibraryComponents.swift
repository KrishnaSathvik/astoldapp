import AppKit
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Dragging a note

extension UTType {
    /// A note being dragged inside As Told. Never a text type, so dropping it in an editor inserts
    /// nothing — it only lands on a folder (or Notes) in the sidebar.
    static let asToldNoteReference = UTType(exportedAs: "com.astold.app.note-reference")
}

struct MacNoteReference: Codable, Transferable {
    let id: UUID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .asToldNoteReference)
    }
}

// MARK: - Note text for lists

/// How a note reads in a list: its title (or first line) and a short excerpt, without structure markers.
struct MacNoteSummary {
    let title: String
    let excerpt: String?

    init(_ note: Note) {
        let visible = StructuredTextExport.previewText(note.body)
        let lines = visible
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if let title = normalizedTitle(note.title) {
            self.title = title
            excerpt = lines.isEmpty ? nil : lines.joined(separator: " ")
        } else if let first = lines.first {
            title = first
            let rest = lines.dropFirst().joined(separator: " ")
            excerpt = rest.isEmpty ? nil : rest
        } else {
            title = "New Note"
            excerpt = nil
        }
    }
}

enum MacNoteDates {
    /// Today: the time. This week: the weekday. Earlier: the date, with the year only when it differs.
    static func short(_ date: Date, now: Date = AppClock.now, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        if let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                              to: calendar.startOfDay(for: now)).day,
           days > 0, days < 7 {
            return date.formatted(.dateTime.weekday(.wide))
        }
        if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
            return date.formatted(.dateTime.month(.abbreviated).day())
        }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}

// MARK: - Note row

/// A note in a workspace list (folder, calendar day, search results): title, a restrained excerpt, a
/// quiet date, and the folder it is in when that helps.
struct MacNoteListRow: View {
    let note: Note
    var folderName: String? = nil
    var isHighlighted: Bool = false
    var isSelected: Bool = false
    var showsDate: Bool = true

    @State private var hovering = false

    var body: some View {
        let summary = MacNoteSummary(note)
        let titleInk = isSelected ? Color.ds.onAccent : Color.ds.textPrimary
        let supportingInk = isSelected ? Color.ds.onAccent.opacity(0.72) : Color.ds.textSecondary
        HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s4) {
            VStack(alignment: .leading, spacing: 3) {
                Text(summary.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(titleInk)
                    .lineLimit(1)
                if let excerpt = summary.excerpt {
                    Text(excerpt)
                        .font(.system(size: 13))
                        .foregroundStyle(supportingInk)
                        .lineLimit(2)
                }
                if let folderName {
                    Label(folderName, systemImage: "folder")
                        .labelStyle(MacInlineLabelStyle())
                        .font(.ds.preview)
                        .foregroundStyle(supportingInk)
                        .padding(.top, 1)
                }
            }
            Spacer(minLength: 0)
            if showsDate {
                Text(MacNoteDates.short(note.updatedAt))
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(supportingInk)
            }
        }
        .padding(.horizontal, DSSpacing.s3)
        .padding(.vertical, DSSpacing.s3 - 1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isHighlighted ? Color.ds.selection : (hovering ? Color.ds.selection.opacity(0.5) : Color.clear),
            in: RoundedRectangle(cornerRadius: DSRadius.small, style: .continuous)
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(summary))
        .accessibilityAddTraits(.isButton)
    }

    private func accessibilityText(_ summary: MacNoteSummary) -> String {
        var parts = [StructuredTextExport.spokenRow(title: normalizedTitle(note.title), body: note.body)]
        if let folderName { parts.append("in \(folderName)") }
        if showsDate { parts.append(MacNoteDates.short(note.updatedAt)) }
        return parts.joined(separator: ", ")
    }
}

/// Icon and title close together, at the label's own size — for small folder context under a row.
struct MacInlineLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
    }
}

// MARK: - Row press

/// A clickable note row (folder, calendar day, B6): pressing deepens the row's plate; the text never
/// dims. The Mac twin of `DSRowPressStyle`, at the Mac's row radius.
struct MacRowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Color.ds.selection : .clear,
                        in: RoundedRectangle(cornerRadius: DSRadius.small, style: .continuous))
    }
}

// MARK: - Quiet buttons

/// A small, quiet text-and-icon button for workspace headers (New Note in a folder, Today).
struct MacQuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        MacQuietButtonBody(configuration: configuration)
    }

    private struct MacQuietButtonBody: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: DSRadius.control, style: .continuous)
            configuration.label
                .font(.body.weight(.medium))
                .foregroundStyle(isEnabled ? Color.ds.textPrimary : Color.ds.controlDisabled)
                .padding(.horizontal, DSSpacing.s3)
                .frame(height: 28)
                .background(
                    Color.ds.selection.opacity(configuration.isPressed ? 1 : (hovering ? 0.75 : 0.45)),
                    in: shape
                )
                .overlay { if isFocused { shape.strokeBorder(Color.ds.accent, lineWidth: DSInteraction.focusRingWidth) } }
                .contentShape(shape)
                .onHover { hovering = $0 && isEnabled }
        }
    }
}

// MARK: - Window

/// Reports the NSWindow a view is in, once it has one.
///
/// The report is deferred and sent only when the window changes. Calling back from `updateNSView`
/// writes SwiftUI state during the update that is asking, and that update never finishes.
struct MacWindowReader: NSViewRepresentable {
    var onWindow: (NSWindow) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.scheduleReport(of: view, to: onWindow)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.scheduleReport(of: view, to: onWindow)
    }

    @MainActor
    final class Coordinator {
        private weak var reported: NSWindow?
        private var scheduled = false

        func scheduleReport(of view: NSView, to onWindow: @escaping (NSWindow) -> Void) {
            if let window = view.window, window === reported { return }
            guard !scheduled else { return }
            scheduled = true
            Task { @MainActor [weak view] in
                self.scheduled = false
                guard let view, let window = view.window, window !== self.reported else { return }
                self.reported = window
                onWindow(window)
            }
        }
    }
}

/// One page shape for the workspace's list pages — a folder, the calendar, Settings — so moving
/// between them doesn't shift the column, the margins, or the title.
enum MacPage {
    /// The same column an open note uses (`MacNoteEditorView`): the reading width plus its gutter on
    /// each side, so a page and the note opened from it share one left edge. Wider windows centre it.
    static let horizontalPadding: CGFloat = DSSpacing.s10
    static let maxWidth: CGFloat = DSSpacing.readingColumn + horizontalPadding * 2
    static let topPadding: CGFloat = DSSpacing.s8
    /// Space between the page header and what follows it.
    static let headerSpacing: CGFloat = DSSpacing.s6
}

/// A page's title: the name in `pageTitle`, one quiet line under it, and optional controls on the
/// right. B6: no tile — the old tinted square repeated the sidebar glyph in an accent colour, which
/// the accent policy forbids (RULES.md §4); the title carries the page.
struct MacPageHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    var subtitleIdentifier: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: DSSpacing.s4) {
                heading.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: DSSpacing.s3)
                trailing().fixedSize()
            }
            // Actions get their own row before either the title or a button is compressed (AT-013).
            // The fallback wraps long names at the normal font size and grows with the text.
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                heading.fixedSize(horizontal: false, vertical: true)
                trailing().fixedSize()
            }
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.ds.pageTitle)
                .foregroundStyle(Color.ds.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.body)
                .foregroundStyle(Color.ds.textSecondary)
                .accessibilityIdentifier(subtitleIdentifier ?? "")
        }
    }
}

extension MacPageHeader where Trailing == EmptyView {
    init(title: String, subtitle: String, subtitleIdentifier: String? = nil) {
        self.init(title: title, subtitle: subtitle, subtitleIdentifier: subtitleIdentifier) { EmptyView() }
    }
}
