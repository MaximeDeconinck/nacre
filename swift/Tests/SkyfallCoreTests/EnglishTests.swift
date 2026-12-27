import Foundation
import Testing
@testable import SkyfallCore

/// What the code does with a request in English; what d1 does with it is
/// measured by bench/french/gestes.py on bench/english.
@Suite struct EnglishTests {
    private func element(_ role: String, _ label: String, _ at: Int = 0) -> Element {
        Element(id: "E\(at)", role: role, label: label, x: 0, y: Double(at) * 40, width: 90, height: 30, enabled: true)
    }
    private func screen(_ all: [(String, String)]) -> [Element] { all.enumerated().map { element($1.0, $1.1, $0) } }
    private func command(_ task: String, _ elements: [Element] = [], app: String = "Safari") -> String? {
        let front = FrontAppInfo(name: app, bundleId: app == "Safari" ? "com.apple.Safari" : nil)
        return Tongue.$fixed.withValue(.english) { English.command(task, elements: elements, front: front) }
    }

    @Test func whichLanguage() {
        for said in ["what time does it close", "open the calendar", "I'd like to see my photos", "play the next song please", "how much is it?"] { #expect(Tongue.of(said) == .english, "\(said)") }
        for said in ["ouvre Safari", "va sur YouTube", "lance Plans", "Daft Punk", "combien il coûte", "mets pause", "ferme l'onglet"] { #expect(Tongue.of(said) == .french, "\(said)") }
    }

    @Test func theNameInARequest() {
        #expect(English.subject("Could you pull up the Marie Curie page please") == "Marie Curie")
        #expect(English.subject("I'd like to read about the Battle of Hastings") == "Battle of Hastings")
        #expect(English.subject("find out when the pool opens on Sundays") == "when the pool opens on Sundays")
        #expect(English.subject("open it") == nil)
    }

    @Test func sums() {
        #expect(English.sum("take 37 off 200") == "200 - 37")
        #expect(English.sum("what's 20% of 64.50") == "20 % de 64.50")
        #expect(English.sum("split 1,250 pounds between 5") == "1250 / 5")
        #expect(English.sum("how old is the 2nd one") == nil)
    }

    @Test func lookedUpOnline() {
        #expect(command("look up online when the clocks go back") == "cherche when the clocks go back sur internet")
        #expect(command("look up what a second monitor costs these days") == "cherche what a second monitor costs these days sur internet")
        #expect(command("find me a video on how to bleed a radiator") == "cherche how to bleed a radiator sur youtube")
        #expect(command("never mind this, get Wikipedia up for my homework") == "go to en.wikipedia.org")
        #expect(command("google maps") == nil)
        #expect(command("see if there's a trick online for softening stiff boots") == "cherche trick for softening stiff boots sur internet")
        #expect(command("forget this, put Netflix on") == "go to netflix.com" || command("forget this, put Netflix on") == "put Netflix on")
        #expect(command("I'm low on fuel, find me a gas station") == "find me a gas station")
    }

    @Test func lookedForHere() {
        let mail = screen([("AXSearchField", "Search mailbox"), ("AXRow", "Harbour Dental: Your check-up"), ("AXButton", "Archive")])
        #expect(command("dig out that old email about the boiler warranty", mail, app: "Mail") == "cherche boiler warranty")
        // It is in the list already.
        #expect(command("find the email from Harbour Dental", mail, app: "Mail") == nil)
        #expect(command("find the ones with the dog in", screen([("AXSearchField", "Search photos")]), app: "Photos") == "cherche dog")
        let shop = screen([("AXSearchField", "Search recipes"), ("AXStaticText", "2 tins of chickpeas")])
        #expect(command("have they got anything with aubergine on this site?", shop) == "cherche aubergine")
        #expect(command("see if they've got anything on here about migraines", shop) == "cherche migraines")
        #expect(command("have they got any chickpeas in it?", shop) == nil)
        #expect(command("do they sell rain jackets?", shop) == "cherche rain jackets")
        #expect(command("find the word chickpeas on this page", shop) == nil)
    }

    @Test func writtenInTheRightField() {
        let page = screen([("AXSearchField", "Search recipes"), ("AXTextField", "Your name"), ("AXTextArea", "Write a comment")])
        func written(_ task: String) -> [String]? { Tongue.$fixed.withValue(.english) { English.written(task, elements: page).map { [$0.text, $0.field.label] } } }
        #expect(written("leave them a note saying it was lovely with a bit of lemon") == ["it was lovely with a bit of lemon", "Write a comment"])
        #expect(written("put Robin in the name field") == ["Robin", "Your name"])
        #expect(written("put the kettle on") == nil)
        let chat = screen([("AXButton", "Send"), ("AXTextField", "Message")])
        #expect(Tongue.$fixed.withValue(.english) { English.written("write back happy to help", elements: chat)?.text } == "happy to help")
        #expect(written("add it to my basket") == nil)
    }

    @Test func aMailToAnswer() {
        let mail = screen([("AXButton", "New message"), ("AXButton", "Reply"), ("AXHeading", "Your check-up"), ("AXStaticText", "From: Harbour Dental")])
        #expect(command("tell the dentist I can't make it that day", mail, app: "Mail") == "click Reply")
        #expect(command("tell my sister I'll be late", mail, app: "Mail") == nil)
    }

    @Test func doneInAList() {
        let list = screen([("AXCheckBox", "Bleed the radiators"), ("AXCheckBox", "Book the chimney sweep"), ("AXRow", "Completed")])
        #expect(English.done("that's the radiators done", elements: list)?.label == "Bleed the radiators")
        #expect(English.done("I've booked the sweep", elements: list)?.label == "Book the chimney sweep")
        #expect(English.done("is it done", elements: list) == nil)
    }

    @Test func questionsAndFacts() {
        Tongue.$fixed.withValue(.english) {
            #expect(French.asks("what time does it close"))
            #expect(!French.asks("can you close it"))
            #expect(French.pointsBack("how much is it?"))
            #expect(!French.pointsBack("how much is a new fridge?"))
            #expect(French.placeWanted("where's the basket?") == "basket")
            #expect(French.placeWanted("where is Marie Curie from?") == nil)
            #expect(!Reword.mayLookUp("hang on, the phone's ringing"))
            #expect(Reword.mayLookUp("I'm looking for a plumber in Leeds"))
            #expect(!SmallTalk.isAboutThePast("show me the stuff I've already ticked off"))
            #expect(SmallTalk.isAboutThePast("what did I do yesterday"))
            #expect(notOnScreen("what's the price?") == "I don't see that on this screen.")
        }
    }
}

/// The lowest price and the field for a code, in both languages.
@Suite struct OnOfferTests {
    private func screen(_ all: [(String, String)]) -> [Element] {
        all.enumerated().map { Element(id: "E\($0)", role: $1.0, label: $1.1, x: 0, y: Double($0) * 40, width: 90, height: 30, enabled: true) }
    }

    @Test func figures() {
        #expect(OnOffer.amount(in: "£39.90") == 39.9)
        #expect(OnOffer.amount(in: "1 284,16 €") == 1284.16)
        #expect(OnOffer.amount(in: "$1,250") == 1250)
        #expect(OnOffer.amount(in: "Fosse debout – 34 €") == 34)
        #expect(OnOffer.amount(in: "12:31 to 16:44, 2 changes") == nil)
    }

    @Test func theCheapest() {
        let trains = screen([("AXStaticText", "08:12, 1 change, £54.30"), ("AXButton", "Select the 08:12"), ("AXStaticText", "12:31, 2 changes, £39.90"), ("AXButton", "Select the 12:31"), ("AXButton", "Later trains")])
        #expect(OnOffer.cheapest("I'll take the cheapest", elements: trains)?.label == "Select the 12:31")
        #expect(OnOffer.cheapest("which one is the cheapest?", elements: trains) == nil)
        let seats = screen([("AXRadioButton", "Fosse debout – 34 €"), ("AXRadioButton", "Gradins assis – 42 €"), ("AXRadioButton", "Carré or assis – 68 €")])
        #expect(OnOffer.cheapest("prends-moi le moins cher", elements: seats)?.label == "Fosse debout – 34 €")
        #expect(OnOffer.cheapest("je prends assis, le moins cher", elements: seats)?.label == "Gradins assis – 42 €")
        #expect(OnOffer.cheapest("prends le pain le moins cher", elements: screen([("AXButton", "Acheter – 3 €"), ("AXButton", "Payer 12 €")])) == nil)
    }

    @Test func aCode() {
        let page = screen([("AXTextField", "Code promo"), ("AXTextField", "Adresse"), ("AXButton", "Appliquer")])
        #expect(OnOffer.code("j'ai une réduction, c'est HIVER10", elements: page)?.text == "HIVER10")
        #expect(OnOffer.code("I've got a voucher, it's SPRING15", elements: page)?.field.label == "Code promo")
        #expect(OnOffer.code("mon code postal c'est le 35000", elements: page) == nil)
    }
}
