import Foundation

// A link inside a note.
//
// `body` is one String and stays one String (RULES.md §5). A link is not a new model, a second field,
// an attributed string, or a migration — it is ordinary characters that happen to name a destination.
// There are exactly two spellings, and which one a note holds depends on where the link came from:
//
//   Booking is at https://astold.app
//   └─ a bare URL, exactly as it was typed or spoken. Nothing rewrites it.
//
//   Booking is at [Open reservation](https://astold.app/r/8fa2)
//   └─ a *labelled* link. Only paste writes this, and only when the clipboard stated a hyperlink
//      whose text differs from its href (RULES.md §7, links exception). The bracket and the
//      destination are hidden at the glyph layer; "Open reservation" is what the reader sees.
//
// Like `TableBlock`, this type only *reads*. It never rewrites a note, so a URL someone typed stays
// the characters they typed.
//
// Parsing is deliberately strict, for the same reason a table row must open with a pipe: a note that
// turned words into links because they resembled one would be worse than a note that linked nothing.
//   - A bare URL must carry an explicit `http://` or `https://` scheme. Prose that mentions
//     `apple.com` is prose.
//   - An email is a link only when it is already written as an address (`ada@astold.app`).
//   - A phone number is a link only when it is written as one: a leading `+` with 8–15 digits, or a
//     grouped number such as `(415) 555-2671` or `415-555-2671`. A bare run of digits stays words.
//   - `[text](dest)` is a link only when `dest` is a web, mail, or phone destination As Told will
//     open. Someone writing "[see](this)" in a note keeps their brackets as words.
//   - `javascript:` and `file:` are never links. That allowlist is a security rule (RULES.md §3).
//
// All offsets/ranges are UTF-16 (NSString) units, in source coordinates.

/// One link found in a note's source.
struct LinkSpan: Equatable {
    /// Where the link goes.
    var destination: String
    /// The whole construct in the source, hidden syntax included — what a tap has to hit and what a
    /// delete has to take.
    var sourceRange: NSRange
    /// The part of the source the reader actually sees, and the only part a caret may enter.
    var displayRange: NSRange
    /// Source runs whose glyphs are hidden. Empty for a bare URL, which is visible in full.
    var hiddenRuns: [NSRange]

    /// Whether this link carries a label distinct from its destination.
    var isLabelled: Bool { !hiddenRuns.isEmpty }

    /// What VoiceOver calls this destination. Colour is never the only signal (RULES.md §4).
    var spokenName: String {
        switch Self.kind(of: destination) {
        case .web: return "Link"
        case .email: return "Email"
        case .phone: return "Phone"
        }
    }

    /// The address a pointer tooltip shows: the web URL, the mailbox, or the number.
    var tooltip: String { Self.tooltip(for: destination) }

    /// The words the reader sees, with any escaping backslashes resolved.
    func displayText(in source: String) -> String {
        let ns = source as NSString
        guard displayRange.location + displayRange.length <= ns.length else { return "" }
        var out = ""
        var index = displayRange.location
        let end = displayRange.location + displayRange.length
        let hidden = Set(hiddenRuns.flatMap { $0.location..<($0.location + $0.length) })
        while index < end {
            if !hidden.contains(index) { out += ns.substring(with: NSRange(location: index, length: 1)) }
            index += 1
        }
        return out
    }
}

extension LinkSpan {

    // MARK: Writing

    /// The canonical source for a hyperlink a clipboard stated.
    ///
    /// A link whose text is already its destination is written as the bare URL — the labelled form
    /// exists to carry a label, and `[https://x](https://x)` would be the app inventing syntax around
    /// words the user never wrote.
    static func source(label: String, destination: String) -> String {
        let trimmed = label.trimmingCharacters(in: .whitespaces)
        guard let canonical = canonicalDestination(destination) else { return label }
        // A label that already is the address keeps those characters. Writing
        // `[hi@astold.app](mailto:hi@astold.app)` would invent syntax around words nobody wrote.
        guard !trimmed.isEmpty, !statesTheSameDestination(trimmed, canonical) else {
            return trimmed.isEmpty ? canonical : (trimmed == canonical ? canonical : trimmed)
        }
        return "[\(escapingLabel(label))](\(escapingDestination(canonical)))"
    }

    /// `]` and `\` inside a label would end the label early or eat the next character, so they travel
    /// as their escaped spellings — the only characters this ever touches.
    static func escapingLabel(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "]", with: "\\]")
    }

    /// Same argument for `)` inside a destination.
    static func escapingDestination(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ")", with: "\\)")
    }

    /// A destination As Told will actually open: an absolute URL with a web scheme and a host.
    ///
    /// The scheme allowlist is the safety rule, not a formality. `body` is ordinary text a note can
    /// receive from a clipboard, and a tappable `javascript:` or `file:` run in someone's notes is a
    /// hazard rather than a link (RULES.md §3).
    static func isAbsoluteWebURL(_ text: String) -> Bool {
        guard !text.isEmpty, text.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              let url = URL(string: text), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host(), !host.isEmpty
        else { return false }
        return true
    }

    /// A destination a tap may open: a web URL, a mailbox, or a phone number.
    ///
    /// `javascript:` and `file:` stay refused. Mail and phone are opened because the writer already
    /// wrote the address, not because a run of text resembled one (RULES.md §7, amended 2026-12-12).
    static func openURL(for destination: String) -> URL? {
        guard let canonical = canonicalDestination(destination) else { return nil }
        return URL(string: canonical)
    }

    /// The openable form of `text`, or `nil` when As Told will not open it.
    ///
    /// Web URLs stay exactly as written. Mail becomes `mailto:`, and a phone number becomes `tel:`
    /// with its separators removed, so the URL a tap opens cannot carry a space or a header.
    static func canonicalDestination(_ text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !containsHeaderInjection(text) else { return nil }
        if isAbsoluteWebURL(text) { return text }
        if let mail = canonicalMail(text) { return mail }
        if let tel = canonicalTel(text) { return tel }
        return nil
    }

    /// Whether `label` and `destination` open the same place. Compared after canonicalizing, so
    /// `hi@astold.app` and `mailto:hi@astold.app` are one address and the note keeps the words.
    static func statesTheSameDestination(_ label: String, _ destination: String) -> Bool {
        if label == destination { return true }
        guard let left = canonicalDestination(label), let right = canonicalDestination(destination)
        else { return false }
        return left.caseInsensitiveCompare(right) == .orderedSame
    }

    /// The mailbox or number under a destination, for the hover tooltip.
    static func tooltip(for destination: String) -> String {
        let lower = destination.lowercased()
        if lower.hasPrefix("mailto:") {
            let rest = String(destination.dropFirst("mailto:".count))
            return rest.split(separator: "?", maxSplits: 1).first.map(String.init) ?? rest
        }
        if lower.hasPrefix("tel:") { return String(destination.dropFirst("tel:".count)) }
        return destination
    }

    // MARK: Reading

    /// Every link in one line's *content* — the part after any hidden block marker — with ranges
    /// reported in whole-source coordinates.
    ///
    /// Labelled links are found first and bare URLs only in the gaps between them, so the `https://`
    /// inside `[Open reservation](https://…)` is part of that link rather than a second one.
    static func links(inLineContent content: String, offset: Int) -> [LinkSpan] {
        let ns = content as NSString
        var found: [LinkSpan] = []
        var index = 0

        while index < ns.length {
            let character = ns.character(at: index)

            if character == unichar(91), !isEscaped(ns, at: index),          // "["
               let link = labelled(ns, from: index, offset: offset) {
                found.append(link)
                index = link.sourceRange.location - offset + link.sourceRange.length
                continue
            }
            if let link = bare(ns, from: index, offset: offset) {
                found.append(link)
                index = link.sourceRange.location - offset + link.sourceRange.length
                continue
            }
            if let link = bareContact(ns, from: index, offset: offset) {
                found.append(link)
                index = link.sourceRange.location - offset + link.sourceRange.length
                continue
            }
            index += 1
        }
        return found
    }

    /// `[label](destination)` starting at `start`, or `nil` when those characters are just characters.
    private static func labelled(_ ns: NSString, from start: Int, offset: Int) -> LinkSpan? {
        var escapes: [NSRange] = []
        var index = start + 1
        var closeBracket = -1

        while index < ns.length {
            let character = ns.character(at: index)
            if character == unichar(92), index + 1 < ns.length {             // "\"
                escapes.append(NSRange(location: index + offset, length: 1))
                index += 2
                continue
            }
            if character == unichar(93) { closeBracket = index; break }      // "]"
            if character == unichar(10) { return nil }                       // a link never spans lines
            index += 1
        }
        guard closeBracket > start + 1 else { return nil }                   // an empty label shows nothing
        guard closeBracket + 1 < ns.length,
              ns.character(at: closeBracket + 1) == unichar(40) else { return nil }   // "("

        var destination = ""
        var closeParen = -1
        index = closeBracket + 2
        while index < ns.length {
            let character = ns.character(at: index)
            if character == unichar(92), index + 1 < ns.length {
                destination += ns.substring(with: NSRange(location: index + 1, length: 1))
                index += 2
                continue
            }
            if character == unichar(41) { closeParen = index; break }        // ")"
            if character == unichar(10) { return nil }
            destination += ns.substring(with: NSRange(location: index, length: 1))
            index += 1
        }
        guard closeParen > 0, let destination = canonicalDestination(destination) else { return nil }

        let displayRange = NSRange(location: start + 1 + offset, length: closeBracket - start - 1)
        var hidden = [NSRange(location: start + offset, length: 1)]
        hidden.append(contentsOf: escapes)
        hidden.append(NSRange(location: closeBracket + offset, length: closeParen - closeBracket + 1))

        return LinkSpan(destination: destination,
                        sourceRange: NSRange(location: start + offset, length: closeParen - start + 1),
                        displayRange: displayRange,
                        hiddenRuns: hidden.sorted { $0.location < $1.location })
    }

    /// A bare `http(s)://…` run starting at `start`, or `nil`.
    private static func bare(_ ns: NSString, from start: Int, offset: Int) -> LinkSpan? {
        guard matchesScheme(ns, at: start) else { return nil }
        // "xhttps://y" is one word, not a link inside a word.
        if start > 0, let previous = Unicode.Scalar(ns.character(at: start - 1)),
           CharacterSet.alphanumerics.contains(previous) { return nil }

        var end = start
        while end < ns.length {
            guard let scalar = Unicode.Scalar(ns.character(at: end)),
                  !CharacterSet.whitespacesAndNewlines.contains(scalar) else { break }
            end += 1
        }
        end = trimmingTrailingPunctuation(ns, from: start, to: end)

        let text = ns.substring(with: NSRange(location: start, length: end - start))
        guard isAbsoluteWebURL(text) else { return nil }

        let range = NSRange(location: start + offset, length: end - start)
        return LinkSpan(destination: text, sourceRange: range, displayRange: range, hiddenRuns: [])
    }

    private static func matchesScheme(_ ns: NSString, at index: Int) -> Bool {
        for scheme in ["https://", "http://"] {
            let length = (scheme as NSString).length
            guard index + length <= ns.length else { continue }
            if ns.substring(with: NSRange(location: index, length: length)).lowercased() == scheme {
                return true
            }
        }
        return false
    }

    /// Pulls sentence punctuation back out of a URL.
    ///
    /// "Booking is at https://astold.app." ends a sentence; the period is not part of the address.
    /// A closing bracket is only dropped when the URL never opened one, so a Wikipedia address that
    /// legitimately ends in `)` keeps it.
    private static func trimmingTrailingPunctuation(_ ns: NSString, from start: Int, to end: Int) -> Int {
        var end = end
        let trailing: Set<unichar> = [46, 44, 59, 58, 33, 63, 34, 39]        // . , ; : ! ? " '
        let closers: [unichar: unichar] = [41: 40, 93: 91, 125: 123]         // ) ] }

        while end > start {
            let character = ns.character(at: end - 1)
            if trailing.contains(character) { end -= 1; continue }
            if let opener = closers[character] {
                let text = ns.substring(with: NSRange(location: start, length: end - start)) as NSString
                var opens = 0, closes = 0
                for i in 0..<text.length {
                    if text.character(at: i) == opener { opens += 1 }
                    if text.character(at: i) == character { closes += 1 }
                }
                if closes > opens { end -= 1; continue }
            }
            break
        }
        return end
    }

    private static func isEscaped(_ ns: NSString, at index: Int) -> Bool {
        var backslashes = 0
        var probe = index - 1
        while probe >= 0, ns.character(at: probe) == unichar(92) { backslashes += 1; probe -= 1 }
        return backslashes % 2 == 1
    }

    // MARK: Mail and phone

    private enum Kind { case web, email, phone }

    private static func kind(of destination: String) -> Kind {
        let lower = destination.lowercased()
        if lower.hasPrefix("mailto:") { return .email }
        if lower.hasPrefix("tel:") { return .phone }
        return .web
    }

    /// A bare email address or phone number starting at `start`, or `nil`.
    ///
    /// Tried only after a web URL has declined, so `https://user@host` stays one web link.
    private static func bareContact(_ ns: NSString, from start: Int, offset: Int) -> LinkSpan? {
        if let link = bareMailto(ns, from: start, offset: offset) { return link }
        if let link = bareTel(ns, from: start, offset: offset) { return link }
        if let link = bareEmail(ns, from: start, offset: offset) { return link }
        if let link = barePhone(ns, from: start, offset: offset) { return link }
        return nil
    }

    private static func bareMailto(_ ns: NSString, from start: Int, offset: Int) -> LinkSpan? {
        guard isContactStart(ns, at: start), hasPrefix(ns, "mailto:", at: start) else { return nil }
        let addressStart = start + ("mailto:" as NSString).length
        guard let addressEnd = emailEnd(ns, from: addressStart) else { return nil }
        let address = ns.substring(with: NSRange(location: addressStart, length: addressEnd - addressStart))
        guard let destination = canonicalMail(address) else { return nil }
        return contactSpan(destination, from: start, to: addressEnd, offset: offset)
    }

    private static func bareTel(_ ns: NSString, from start: Int, offset: Int) -> LinkSpan? {
        guard isContactStart(ns, at: start), hasPrefix(ns, "tel:", at: start) else { return nil }
        let bodyStart = start + ("tel:" as NSString).length
        let bodyEnd = telBodyEnd(ns, from: bodyStart)
        guard bodyEnd > bodyStart else { return nil }
        let body = ns.substring(with: NSRange(location: bodyStart, length: bodyEnd - bodyStart))
        guard let destination = telephoneDigits(body, stated: true) else { return nil }
        return contactSpan(destination, from: start, to: bodyEnd, offset: offset)
    }

    private static func bareEmail(_ ns: NSString, from start: Int, offset: Int) -> LinkSpan? {
        guard let end = emailEnd(ns, from: start) else { return nil }
        let address = ns.substring(with: NSRange(location: start, length: end - start))
        guard let destination = canonicalMail(address) else { return nil }
        return contactSpan(destination, from: start, to: end, offset: offset)
    }

    private static func barePhone(_ ns: NSString, from start: Int, offset: Int) -> LinkSpan? {
        guard let end = writtenPhoneEnd(ns, from: start) else { return nil }
        let written = ns.substring(with: NSRange(location: start, length: end - start))
        guard let destination = telephoneDigits(written, stated: false) else { return nil }
        return contactSpan(destination, from: start, to: end, offset: offset)
    }

    private static func contactSpan(_ destination: String, from start: Int, to end: Int,
                                    offset: Int) -> LinkSpan {
        let range = NSRange(location: start + offset, length: end - start)
        return LinkSpan(destination: destination, sourceRange: range, displayRange: range, hiddenRuns: [])
    }

    /// `mailto:` followed by a real address, or an address on its own.
    private static func canonicalMail(_ text: String) -> String? {
        let stated = text.lowercased().hasPrefix("mailto:")
        let rest = stated ? String(text.dropFirst("mailto:".count)) : text
        let address = rest.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
            .first.map(String.init) ?? ""
        guard isEmailAddress(address) else { return nil }
        if stated, rest.contains("?") {
            let query = rest.split(separator: "?", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
            guard !query.isEmpty, query.rangeOfCharacter(from: .whitespacesAndNewlines) == nil
            else { return nil }
            return "mailto:\(address)?\(query)"
        }
        return "mailto:\(address)"
    }

    /// `tel:` when the scheme already said so, or a number written as a phone number.
    private static func canonicalTel(_ text: String) -> String? {
        let stated = text.lowercased().hasPrefix("tel:")
        let body = stated
            ? String(text.dropFirst("tel:".count)).trimmingCharacters(in: .whitespaces)
            : text
        guard phoneBody(body) else { return nil }
        if !stated {
            let ns = body as NSString
            guard writtenPhoneEnd(ns, from: 0) == ns.length else { return nil }
        }
        return telephoneDigits(body, stated: stated)
    }

    /// Digits only, with a leading `+` kept when the writer or the `tel:` URL stated one.
    ///
    /// An unstated number has to be 10 digits, or 11 beginning with 1 — the grouped forms this
    /// parser accepts. A `tel:` URL already named itself, so any 8–15 digit number there is opened.
    private static func telephoneDigits(_ body: String, stated: Bool) -> String? {
        let hasPlus = body.contains("+")
        let digits = body.filter(\.isNumber)
        if hasPlus {
            let beforePlus = body.prefix { $0 == " " || $0 == "\t" }
            guard body.dropFirst(beforePlus.count).hasPrefix("+"),
                  (8...15).contains(digits.count), !digits.hasPrefix("0")
            else { return nil }
            return "tel:+\(digits)"
        }
        if digits.count == 11, digits.hasPrefix("1") { return "tel:+\(digits)" }
        if digits.count == 10 { return "tel:\(digits)" }
        if stated, (8...15).contains(digits.count) { return "tel:\(digits)" }
        return nil
    }

    private static func phoneBody(_ body: String) -> Bool {
        guard !body.isEmpty, body.filter(\.isNumber).count <= 15 else { return false }
        var parens = 0
        var pluses = 0
        for character in body {
            if character.isNumber { continue }
            switch character {
            case "+":
                pluses += 1
                if pluses > 1 { return false }
            case "-", ".", " ":
                break
            case "(":
                parens += 1
            case ")":
                parens -= 1
                if parens < 0 { return false }
            default:
                return false
            }
        }
        return parens == 0
    }

    private static func containsHeaderInjection(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("\n") || lower.contains("\r")
            || lower.contains("%0a") || lower.contains("%0d") || lower.contains("%00")
    }

    private static func isEmailAddress(_ address: String) -> Bool {
        guard !address.isEmpty, address.count <= 254,
              address.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              !address.contains("%0")
        else { return false }
        let parts = address.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return false }
        let local = String(parts[0])
        let domain = String(parts[1])
        guard (1...64).contains(local.count),
              local.unicodeScalars.allSatisfy(isEmailLocalScalar),
              let first = local.unicodeScalars.first, isASCIIAlphanumeric(first),
              let last = local.unicodeScalars.last, isASCIIAlphanumeric(last),
              !local.contains("..")
        else { return false }
        let labels = domain.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard labels.count >= 2, labels.allSatisfy(isDomainLabel) else { return false }
        let tld = labels[labels.count - 1]
        return tld.count >= 2 && tld.unicodeScalars.allSatisfy(isASCIILetter)
    }

    private static func isDomainLabel(_ label: String) -> Bool {
        guard (1...63).contains(label.count),
              let first = label.unicodeScalars.first, isASCIIAlphanumeric(first),
              let last = label.unicodeScalars.last, isASCIIAlphanumeric(last)
        else { return false }
        return label.unicodeScalars.allSatisfy { isASCIIAlphanumeric($0) || $0.value == 45 }
    }

    private static func emailEnd(_ ns: NSString, from start: Int) -> Int? {
        guard isEmailStart(ns, at: start) else { return nil }
        var end = start
        while end < ns.length {
            guard let scalar = Unicode.Scalar(ns.character(at: end)),
                  isEmailLocalScalar(scalar) || scalar.value == 64
            else { break }
            end += 1
        }
        end = trimmingTrailingPunctuation(ns, from: start, to: end)
        guard end > start else { return nil }
        let address = ns.substring(with: NSRange(location: start, length: end - start))
        return isEmailAddress(address) ? end : nil
    }

    /// The end of a phone number written as one, or `nil`. A bare digit run is not a phone number.
    private static func writtenPhoneEnd(_ ns: NSString, from start: Int) -> Int? {
        guard isPhoneStart(ns, at: start), start < ns.length else { return nil }
        let character = ns.character(at: start)
        if character == 43, let end = internationalEnd(ns, from: start) { return end }
        if character == 49, let end = leadingOneEnd(ns, from: start) { return end }
        if character == 40, let end = parenthesizedEnd(ns, from: start) { return end }
        if isDigit(character), let end = groupedEnd(ns, from: start) { return end }
        return nil
    }

    /// The end of a `tel:` body. The scheme already named a phone, so `tel:4155552671` counts, and a
    /// number written with spaces after the scheme does too.
    private static func telBodyEnd(_ ns: NSString, from start: Int) -> Int {
        if let end = writtenPhoneEnd(ns, from: start), end > start { return end }
        var end = start
        var digits = 0
        if end < ns.length, ns.character(at: end) == 43 { end += 1 }
        let bodyStart = end
        while end < ns.length {
            let character = ns.character(at: end)
            if isDigit(character) {
                digits += 1
                if digits > 15 { return start }
                end += 1
                continue
            }
            if character == 45 || character == 46 { end += 1; continue }
            break
        }
        while end > bodyStart, !isDigit(ns.character(at: end - 1)) { end -= 1 }
        guard (8...15).contains(digits), !continuesToken(ns, at: end) else { return start }
        return end
    }

    private static func internationalEnd(_ ns: NSString, from start: Int) -> Int? {
        guard start < ns.length, ns.character(at: start) == 43 else { return nil }
        var index = start + 1
        var digits = 0
        var parens = 0
        var lastDigit = start
        var sawDigit = false
        while index < ns.length {
            let character = ns.character(at: index)
            if isDigit(character) {
                if !sawDigit, character == 48 { return nil }
                sawDigit = true
                digits += 1
                if digits > 15 { return nil }
                lastDigit = index
                index += 1
                continue
            }
            if character == 32 || character == 45 || character == 46 {
                index += 1
                continue
            }
            if character == 40 { parens += 1; index += 1; continue }
            if character == 41 {
                parens -= 1
                if parens < 0 { return nil }
                index += 1
                continue
            }
            break
        }
        guard parens == 0, (8...15).contains(digits), !continuesToken(ns, at: lastDigit + 1)
        else { return nil }
        return lastDigit + 1
    }

    private static func leadingOneEnd(_ ns: NSString, from start: Int) -> Int? {
        guard start + 1 < ns.length, ns.character(at: start) == 49 else { return nil }
        let separator = ns.character(at: start + 1)
        guard separator == 32 || separator == 45 else { return nil }
        let rest = start + 2
        if let end = parenthesizedEnd(ns, from: rest), !continuesToken(ns, at: end) { return end }
        if let end = groupedEnd(ns, from: rest), !continuesToken(ns, at: end) { return end }
        return nil
    }

    private static func parenthesizedEnd(_ ns: NSString, from start: Int) -> Int? {
        guard start < ns.length, ns.character(at: start) == 40,
              let afterArea = readDigits(ns, from: start + 1, count: 3),
              afterArea < ns.length, ns.character(at: afterArea) == 41
        else { return nil }
        var index = afterArea + 1
        if index < ns.length, ns.character(at: index) == 32 { index += 1 }
        guard let afterExchange = readDigits(ns, from: index, count: 3),
              afterExchange < ns.length, isSeparator(ns.character(at: afterExchange)),
              let end = readDigits(ns, from: afterExchange + 1, count: 4),
              !continuesToken(ns, at: end)
        else { return nil }
        return end
    }

    private static func groupedEnd(_ ns: NSString, from start: Int) -> Int? {
        guard let afterArea = readDigits(ns, from: start, count: 3),
              afterArea < ns.length, isSeparator(ns.character(at: afterArea)),
              let afterExchange = readDigits(ns, from: afterArea + 1, count: 3),
              afterExchange < ns.length, isSeparator(ns.character(at: afterExchange)),
              let end = readDigits(ns, from: afterExchange + 1, count: 4),
              !continuesToken(ns, at: end)
        else { return nil }
        return end
    }

    private static func readDigits(_ ns: NSString, from index: Int, count: Int) -> Int? {
        guard index >= 0, index + count <= ns.length else { return nil }
        for offset in 0..<count where !isDigit(ns.character(at: index + offset)) { return nil }
        return index + count
    }

    private static func isDigit(_ character: unichar) -> Bool { character >= 48 && character <= 57 }

    private static func isSeparator(_ character: unichar) -> Bool {
        character == 32 || character == 45 || character == 46
    }

    private static func continuesToken(_ ns: NSString, at index: Int) -> Bool {
        guard index < ns.length, let scalar = Unicode.Scalar(ns.character(at: index)) else { return false }
        return CharacterSet.alphanumerics.contains(scalar)
    }

    private static func isPhoneStart(_ ns: NSString, at index: Int) -> Bool {
        guard index == 0 else {
            let previous = ns.character(at: index - 1)
            if previous == 43 || previous == 45 || previous == 46 || previous == 40 || previous == 41 {
                return false
            }
            if let scalar = Unicode.Scalar(previous), CharacterSet.alphanumerics.contains(scalar) {
                return false
            }
            return true
        }
        return true
    }

    private static func isEmailStart(_ ns: NSString, at index: Int) -> Bool {
        guard index < ns.length, let scalar = Unicode.Scalar(ns.character(at: index)),
              isASCIIAlphanumeric(scalar)
        else { return false }
        guard index > 0 else { return true }
        let previous = ns.character(at: index - 1)
        if previous == 46 || previous == 95 || previous == 37 || previous == 43
            || previous == 45 || previous == 64 { return false }
        if let scalar = Unicode.Scalar(previous), CharacterSet.alphanumerics.contains(scalar) {
            return false
        }
        return true
    }

    private static func isContactStart(_ ns: NSString, at index: Int) -> Bool {
        guard index > 0, let scalar = Unicode.Scalar(ns.character(at: index - 1)) else { return true }
        return !CharacterSet.alphanumerics.contains(scalar)
    }

    private static func hasPrefix(_ ns: NSString, _ prefix: String, at index: Int) -> Bool {
        let length = (prefix as NSString).length
        guard index + length <= ns.length else { return false }
        return ns.substring(with: NSRange(location: index, length: length)).lowercased() == prefix
    }

    private static func isEmailLocalScalar(_ scalar: Unicode.Scalar) -> Bool {
        isASCIIAlphanumeric(scalar) || "._%+-".unicodeScalars.contains(scalar)
    }

    private static func isASCIIAlphanumeric(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        return (value >= 97 && value <= 122) || (value >= 65 && value <= 90)
            || (value >= 48 && value <= 57)
    }

    private static func isASCIILetter(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        return (value >= 97 && value <= 122) || (value >= 65 && value <= 90)
    }
}
