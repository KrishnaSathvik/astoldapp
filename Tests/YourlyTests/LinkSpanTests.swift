import Testing
import Foundation
@testable import Yourly

/// Reading a link back out of `body`. Strict on purpose, for the reason `TableBlock` is strict: a note
/// that turned words into links because they resembled one would be worse than a note that linked
/// nothing at all.
struct LinkSpanDetectionTests {

    private func links(_ line: String) -> [LinkSpan] {
        LinkSpan.links(inLineContent: line, offset: 0)
    }

    // MARK: Bare URLs

    @Test func aBareURLIsALink() {
        let found = links("Booking is at https://astold.app")
        #expect(found.count == 1)
        #expect(found.first?.destination == "https://astold.app")
        #expect(found.first?.isLabelled == false)
        #expect(found.first?.hiddenRuns.isEmpty == true)
    }

    @Test func aBareURLShowsEveryCharacterItHas() {
        let line = "See https://astold.app/privacy now"
        let link = links(line).first
        #expect(link?.displayText(in: line) == "https://astold.app/privacy")
        // Nothing is hidden, so what the reader sees is the source.
        #expect(link?.displayRange == link?.sourceRange)
    }

    @Test func proseThatMentionsADomainIsProse() {
        #expect(links("I bought it from apple.com yesterday").isEmpty)
        #expect(links("Ask about www.example.org").isEmpty)
    }

    @Test func onlyWebSchemesAreLinks() {
        // The allowlist is the safety rule, not a formality: `body` is text a note can receive from a
        // clipboard, and a tappable `javascript:` in someone's notes is a hazard. Mail and phone are
        // opened separately, and only when the address itself is written out.
        #expect(links("javascript:alert(1)").isEmpty)
        #expect(links("file:///etc/passwd").isEmpty)
        #expect(links("ftp://files.example.com").isEmpty)
        #expect(links("mailto:not-an-email").isEmpty)
    }

    @Test func aSchemeInsideAWordIsNotALink() {
        #expect(links("xhttps://astold.app").isEmpty)
    }

    @Test func sentencePunctuationIsNotPartOfTheAddress() {
        #expect(links("Read https://astold.app.").first?.destination == "https://astold.app")
        #expect(links("Read https://astold.app, then go").first?.destination == "https://astold.app")
        #expect(links("Really? https://astold.app!").first?.destination == "https://astold.app")
    }

    @Test func aURLKeepsABracketItOpenedItself() {
        let link = links("see https://en.wikipedia.org/wiki/Foo_(bar) now").first
        #expect(link?.destination == "https://en.wikipedia.org/wiki/Foo_(bar)")
    }

    @Test func aURLLosesABracketItNeverOpened() {
        let link = links("(see https://astold.app)").first
        #expect(link?.destination == "https://astold.app")
    }

    @Test func twoBareURLsOnOneLineAreTwoLinks() {
        let found = links("https://a.example.com and https://b.example.com")
        #expect(found.count == 2)
        #expect(found.map(\.destination) == ["https://a.example.com", "https://b.example.com"])
    }

    // MARK: Labelled links

    @Test func aLabelledLinkHidesItsSyntaxAndShowsItsWords() {
        let line = "Booking is at [Open reservation](https://astold.app/r/8fa2)"
        let link = links(line).first
        #expect(link?.destination == "https://astold.app/r/8fa2")
        #expect(link?.isLabelled == true)
        #expect(link?.displayText(in: line) == "Open reservation")
    }

    @Test func onlyAnOpenableDestinationMakesBracketsALink() {
        // Someone writing "[see](this)" in a note keeps their brackets as words.
        #expect(links("[see](this)").isEmpty)
        #expect(links("[docs](/local/path)").isEmpty)
        #expect(links("[click](javascript:alert(1))").isEmpty)
    }

    @Test func aLabelledMailOrPhoneLinkHidesItsSyntax() {
        let mail = "Write to [Ada](mailto:hi@astold.app)"
        #expect(links(mail).first?.destination == "mailto:hi@astold.app")
        #expect(links(mail).first?.displayText(in: mail) == "Ada")
        let phone = "Call [Ada](tel:+14155552671)"
        #expect(links(phone).first?.destination == "tel:+14155552671")
        #expect(links(phone).first?.displayText(in: phone) == "Ada")
    }

    // MARK: Email and phone

    @Test func aWrittenEmailAddressOpensMail() {
        let found = links("Write to ada@astold.app today")
        #expect(found.count == 1)
        #expect(found.first?.destination == "mailto:ada@astold.app")
        #expect(found.first?.isLabelled == false)
        #expect(found.first?.displayText(in: "Write to ada@astold.app today") == "ada@astold.app")
        #expect(LinkSpan.openURL(for: found.first?.destination ?? "")?.scheme == "mailto")
    }

    @Test func anEmailKeepsTheSentencePunctuationOutsideIt() {
        #expect(links("Write ada@astold.app.").first?.destination == "mailto:ada@astold.app")
        #expect(links("Write ada@astold.app, please").first?.destination == "mailto:ada@astold.app")
    }

    @Test func aSchemeThatAlreadySaysMailIsOneLink() {
        let found = links("mailto:hi@astold.app")
        #expect(found.count == 1)
        #expect(found.first?.destination == "mailto:hi@astold.app")
        #expect(found.first?.displayText(in: "mailto:hi@astold.app") == "mailto:hi@astold.app")
    }

    @Test func proseThatOnlyLooksALittleLikeAnEmailStaysProse() {
        #expect(links("ada@astold").isEmpty)
        #expect(links("ada@").isEmpty)
        #expect(links("@astold.app").isEmpty)
        #expect(links("not an address").isEmpty)
    }

    @Test func aPhoneNumberWrittenAsOneOpensThePhone() {
        let international = "+1 415 555 2671"
        #expect(links("Call \(international)").first?.destination == "tel:+14155552671")
        #expect(links(international).first?.displayText(in: international) == international)

        #expect(links("Call (415) 555-2671").first?.destination == "tel:4155552671")
        #expect(links("Call 415-555-2671").first?.destination == "tel:4155552671")
        #expect(links("Call 415.555.2671").first?.destination == "tel:4155552671")
        #expect(links("Call 415 555 2671").first?.destination == "tel:4155552671")
        #expect(links("Call 1-415-555-2671").first?.destination == "tel:+14155552671")
        #expect(links("Call +44 20 7946 0958").first?.destination == "tel:+442079460958")
        #expect(links("Call +14155552671").first?.destination == "tel:+14155552671")
    }

    @Test func aBareRunOfDigitsStaysWords() {
        #expect(links("order 4155552671").isEmpty)
        #expect(links("year 2026").isEmpty)
        #expect(links("shipped 2026-12-08").isEmpty)
        #expect(links("at 192.168.0.1").isEmpty)
        #expect(links("part 991-415-555-2671").isEmpty)
        #expect(links("not +2026").isEmpty)
    }

    @Test func aPhoneInsideALongerTokenIsNotAPhone() {
        #expect(links("order-415-555-2671").isEmpty)
    }

    @Test func mailAndPhoneOnOneLineAreTwoLinks() {
        let found = links("ada@astold.app or (415) 555-2671")
        #expect(found.map(\.destination) == ["mailto:ada@astold.app", "tel:4155552671"])
    }

    @Test func voiceOverNamesMailAndPhone() {
        #expect(links("ada@astold.app").first?.spokenName == "Email")
        #expect(links("(415) 555-2671").first?.spokenName == "Phone")
        #expect(links("https://astold.app").first?.spokenName == "Link")
        #expect(links("ada@astold.app").first?.tooltip == "ada@astold.app")
        #expect(links("+1 415 555 2671").first?.tooltip == "+14155552671")
    }

    @Test func anEmptyLabelMakesNoLabelledLink() {
        // There is nothing to show, so no labelled link is formed. The address is still *visibly*
        // there in the note's own characters, so it is still read as the bare URL it looks like.
        let found = links("[](https://astold.app)")
        #expect(found.allSatisfy { !$0.isLabelled })
        #expect(found.first?.destination == "https://astold.app")
    }

    @Test func aLinkNeverSpansLines() {
        #expect(LinkSpan.links(inLineContent: "[label", offset: 0).isEmpty)
    }

    @Test func anEscapedBracketStaysInsideTheLabel() {
        let line = "[a \\] b](https://astold.app)"
        let link = links(line).first
        #expect(link?.displayText(in: line) == "a ] b")
    }

    @Test func theDestinationInsideALabelledLinkIsNotASecondLink() {
        let found = links("[Open](https://astold.app)")
        #expect(found.count == 1)
    }

    @Test func rangesAreReportedInWholeSourceCoordinates() {
        let found = LinkSpan.links(inLineContent: "go https://astold.app", offset: 100)
        #expect(found.first?.sourceRange == NSRange(location: 103, length: 18))
    }
}

/// Writing a link into `body`. Only paste ever calls this; nothing rewrites a note on its own.
struct LinkSpanWritingTests {

    @Test func aLabelDifferentFromItsDestinationBecomesALabelledLink() {
        #expect(LinkSpan.source(label: "Open reservation", destination: "https://astold.app/r/8")
                == "[Open reservation](https://astold.app/r/8)")
    }

    @Test func aLabelThatIsAlreadyTheDestinationStaysABareURL() {
        // `[https://x](https://x)` would be the app inventing syntax around words nobody wrote.
        #expect(LinkSpan.source(label: "https://astold.app", destination: "https://astold.app")
                == "https://astold.app")
    }

    @Test func aDestinationAsToldWillNotOpenKeepsOnlyTheWords() {
        #expect(LinkSpan.source(label: "click", destination: "javascript:alert(1)") == "click")
        #expect(LinkSpan.source(label: "home", destination: "/relative") == "home")
    }

    @Test func aMailOrPhoneWhoseWordsAreTheAddressStaysThoseWords() {
        #expect(LinkSpan.source(label: "hi@astold.app", destination: "mailto:hi@astold.app")
                == "hi@astold.app")
        #expect(LinkSpan.source(label: "(415) 555-2671", destination: "tel:4155552671")
                == "(415) 555-2671")
    }

    @Test func aMailOrPhoneWithItsOwnLabelKeepsBoth() {
        #expect(LinkSpan.source(label: "Ada", destination: "mailto:hi@astold.app")
                == "[Ada](mailto:hi@astold.app)")
        #expect(LinkSpan.source(label: "Ada", destination: "tel:+14155552671")
                == "[Ada](tel:+14155552671)")
    }

    @Test func aBracketInTheLabelTravelsEscaped() {
        let written = LinkSpan.source(label: "a ] b", destination: "https://astold.app")
        #expect(written == "[a \\] b](https://astold.app)")
        // …and reads back as the words it started as.
        #expect(LinkSpan.links(inLineContent: written, offset: 0)
            .first?.displayText(in: written) == "a ] b")
    }

    @Test func whatIsWrittenIsWhatIsRead() {
        for (label, destination) in [("Open reservation", "https://astold.app/r/8fa2"),
                                     ("a (b) c", "https://astold.app/x?y=1&z=2"),
                                     ("తెలుగు", "https://astold.app/te")] {
            let written = LinkSpan.source(label: label, destination: destination)
            let link = LinkSpan.links(inLineContent: written, offset: 0).first
            #expect(link?.displayText(in: written) == label)
            #expect(link?.destination == destination)
        }
    }
}
