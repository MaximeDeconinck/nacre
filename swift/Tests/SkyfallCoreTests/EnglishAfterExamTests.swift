import Foundation
import Testing
@testable import SkyfallCore

/// What the first blind English exam missed, said here in other words.
@Suite struct EnglishAfterExamTests {
    private func english<T>(_ body: () throws -> T) rethrows -> T { try Tongue.$fixed.withValue(.english, operation: body) }
    private func task(_ said: String, _ place: FieldTask.Place = .other) -> FieldTask? { english { FieldTask.read(said, place: place, labels: []) } }
    private func plan(_ said: String, in app: String = "com.apple.finder", now: Date = Date()) -> InstantPlan? {
        english { Everyday.instant(said, elements: [], front: FrontAppInfo(name: app, bundleId: app, title: ""), now: now) }
    }
    private func steps(_ said: String, in app: String = "com.apple.finder") -> [String]? { plan(said, in: app)?.steps.map { "\($0)" } }
    private func answer(_ said: String, now: Date = Date()) -> String? {
        if case .answer(let text)? = plan(said, now: now)?.steps.first { text } else { nil }
    }

    // MARK: Pages

    @Test("What is compared, and which end", arguments: [
        ("what's my largest payment this month?", "payments", false), ("and which one's the lowest?", "items", true), ("what's the smallest bill", "bills", true), ("and the cheapest?", "items", true),
        ("so what about the most expensive one?", "items", false), ("which is my highest bill", "bills", false),
    ]) func extremes(said: String, things: String, isLeast: Bool) {
        let wish = english { English.extreme(said) }
        #expect(wish?.things == things, "\(said)")
        #expect(wish?.isLeast == isLeast, "\(said)")
    }
    @Test("Sizes that are no price", arguments: ["what's the biggest city in Spain", "which room is the largest?", "and the best?", "the smallest town in the county"])
    func noPrice(said: String) { #expect(english { English.extreme(said) } == nil, "\(said)") }

    @Test func theSmallestBillIsNoFee() throws {
        let page = "Your bills\nNorth Power £88.10 due 3 May\nWater £41.00 due 9 May\nCharge for paper bills £2.00"
        let rows: (String, String) throws -> PictureText.Table? = { _, _ in PictureText.Table(rows: [["Bill", "Price"], ["North Power", "£88.10"], ["Water", "£41.00"], ["Charge for paper bills", "£2.00"]], unread: 0) }
        let said = try english { try English.extreme("which one's the smallest?", page: page, table: rows) }
        #expect(said?.hasPrefix("Smallest") == true && said?.contains("“Water”, £41.00") == true)
        #expect(try english { try English.extreme("which one's the smallest?", page: stays, table: rows) } == nil)
    }

    private let stays = "Stays in Ludlow\nMill House\n8.4 · 210 reviews\n£90 per night\nThe Old Forge\n9.3 · 88 reviews\n£120 per night\nCastle View\n9.1 · 340 reviews\n£110 per night"
    private func marks(_ rows: [[String]]) -> (String, String) throws -> PictureText.Table? { { _, _ in PictureText.Table(rows: [["Item", "Rating"]] + rows, unread: 0) } }
    @Test func theBestRatedOfAPage() throws {
        let all = marks([["Mill House", "8.4"], ["The Old Forge", "9.3"], ["Castle View", "9.1"]])
        for said in ["which one has the best rating?", "which has got the highest score", "which hotel is best rated?"] {
            #expect(try english { try English.extreme(said, page: stays, table: all) } == "Best rating: “The Old Forge”, 9.3.", "\(said)")
        }
        #expect(try english { try English.extreme("which one has the worst reviews?", page: stays, table: all) } == "Lowest rating: “Mill House”, 8.4.")
        // One of them was left out: it may be the best.
        #expect(try english { try English.extreme("which one has the best rating?", page: stays, table: marks([["Mill House", "8.4"], ["Castle View", "9.1"]])) } == nil)
    }

    @Test("For how many, and what of it", arguments: [
        ("what if it's only three of us?", 3, nil), ("what if there's ten of us", 10, nil), ("how much sugar if there's six of us?", 6, "sugar"), ("how many eggs do i need for eight people", 8, "eggs"), ("how much butter for five?", 5, "butter"),
    ] as [(String, Int, String?)]) func recipes(said: String, people: Int, thing: String?) {
        #expect(english { English.recipeWish(said) } == Recipe.Wish(people: people, thing: thing), "\(said)")
    }
    @Test func oneIngredient() throws {
        let page = "Scones\nServes 4\nIngredients\n2 cups flour\n1 cup sugar\n2 eggs\n4 tbsp butter\nMethod\nMix."
        let none: (String, String) throws -> PictureText.Table? = { _, _ in nil }
        #expect(try english { try English.recipe("how much flour for eight people?", page: { page }, table: none) } == "For 8 people: 4 cups flour.")
        #expect(try english { try English.recipe("how much saffron for eight people?", page: { page }, table: none) } == nil)
    }

    // MARK: Fields

    @Test("Reminders, lists and dates", arguments: [
        ("in twenty minutes remind me to take the cake out", FieldTask.Kind.reminder, "take the cake out", "in twenty minutes"), ("add washing powder to my shopping list", .reminder, "washing powder", nil),
        ("stick loo roll on the grocery list", .reminder, "loo roll", nil), ("new note with rope, a torch and matches", .note, "rope, a torch and matches", nil),
        ("add a check-up on friday at half two to my calendar", .event, "check-up", "on friday at half two"), ("block out tuesday afternoon in my calendar for the electrician", .event, "electrician", "tuesday afternoon"),
    ] as [(String, FieldTask.Kind, String, String?)]) func entries(said: String, kind: FieldTask.Kind, title: String, when: String?) {
        let found = task(said)
        #expect(found?.kind == kind, "\(said)")
        #expect(found?.title == title, "\(said)")
        #expect(found?.when == when, "\(said)")
    }
    @Test("What the list is to take from the page", arguments: ["add this to my shopping list", "put the ingredients on my shopping list"]) func shown(said: String) { #expect(task(said)?.kind != .reminder, "\(said)") }

    @Test func aMailThatEndsWithWhoGetsIt() throws {
        let mail = try #require(task("write an email, the subject is new keys, the text is the spare set is under the mat, and send it to Rosa"))
        #expect(mail.kind == .mail && mail.to == ["Rosa"] && mail.sends)
        #expect(mail.subject == "new keys")
        #expect(mail.body == "the spare set is under the mat")
    }
    @Test func aTextThatSoundsLikeAnOrder() throws {
        let mail = try #require(task("do me an email, the subject is the shed, the text is open the side gate first, and send it to Joan"))
        #expect(mail.to == ["Joan"] && mail.subject == "the shed" && mail.body == "open the side gate first" && mail.sends)
        #expect(task("send Paul an email saying hello, then open Calendar") == nil)
    }
    @Test func theReplyThatStaysThere() throws {
        let reply = try #require(task("for the reply put thursday works for us, and leave it there so I can read it again", .mail))
        #expect(reply.kind == .reply && !reply.sends)
        #expect(reply.body == "thursday works for us")
        #expect(task("tell her to park behind the shed and leave it there", .chat)?.brief?.contains("leave it there") != false)
    }
    @Test func aLineInAChat() throws {
        let named = try #require(task("Send Yusuf this on WhatsApp: the boiler is fixed"))
        #expect(named.to == ["Yusuf"] && named.body == "the boiler is fixed" && named.sends)
        let here = try #require(task("put see you at the pool in this chat and send it", .chat))
        #expect(here.kind == .chat && here.body == "see you at the pool" && here.sends)
    }
    @Test func aFormKeepsItsFirstField() {
        #expect(task("fill in the page with town Leeds, county Yorkshire, postcode LS1 4AP")?.fields.map(\.text) == ["Leeds", "Yorkshire", "LS1 4AP"])
    }

    // MARK: Several steps

    @Test("One thing to do", arguments: ["remind me on monday to drop off the form and take a photo", "add at the end of the note ring the vet, then tidy the loft and buy bread", "put this window on the left and make it fill half the screen"])
    func oneStep(said: String) { #expect(english { Relay.read(said) } == nil, "\(said)") }
    @Test func aPlaylistIsShuffled() { #expect(english { Relay.read("open Music, find my running playlist and shuffle it") }?.parts.count == 3) }

    @Test func whatIsAddedToANoteCallsNobody() {
        #expect(english { Relay.needed("add at the end of the note ring the vet, then tidy the loft", on: "Vet: 01632 960 114") } == nil)
    }

    // MARK: Every day

    @Test func howToIsAQuestion() {
        #expect(english { instantPlan(ActArgs(task: "how do I get the side gate open", treeFile: nil, image: nil, threshold: 0.9, noVision: true, shortlist: nil, model: URL(fileURLWithPath: "/model.gguf"), litertLib: nil, dispatchDir: nil, front: nil, noSafetyCheck: false, routeThreshold: 0.8), elements: [], keymap: nil, frontApp: nil) } == nil)
    }

    private let winter = Date(timeIntervalSince1970: 1_798_286_400)
    @Test func pagesBack() {
        #expect(steps("go back three pages", in: "com.apple.safari") == Array(repeating: "\(PlannedAction.press(KeyCombo(machine: "cmd+[")!))", count: 3))
        #expect(plan("take me back two pages", in: "com.apple.safari")?.steps.count == 2)
        #expect(plan("go back a couple of pages", in: "com.apple.safari")?.steps.count == 2)
    }
    @Test func theReaderAndTheSoundOfATab() {
        #expect(steps("open this page in reader mode", in: "com.apple.safari") == ["\(PlannedAction.press(KeyCombo(machine: "cmd+shift+r")!))"])
        #expect(steps("reader view", in: "com.apple.safari") == ["\(PlannedAction.press(KeyCombo(machine: "cmd+shift+r")!))"])
        #expect(plan("silence this tab", in: "com.apple.safari")?.note == "the sound of this tab")
    }
    @Test func halvesInAConversion() {
        #expect(answer("how many ounces in a pound and a half")?.contains("24 ounces") == true)
        #expect(answer("how many grams in two and a half kilos")?.contains("2500") == true || answer("how many grams in two and a half kilos")?.contains("2,500") == true || answer("how many grams in two and a half kilos")?.contains("2 500") == true)
    }
    @Test func theDayAFeastFallsOn() {
        #expect(answer("what day does valentine's day fall on next", now: winter)?.contains("Sunday") == true)
        #expect(answer("which day is christmas on this year", now: Date(timeIntervalSince1970: 1_780_000_000))?.contains("Friday") == true)
    }
    @Test func theHourOfArrival() {
        #expect(answer("if we set off at ten past nine and it takes two hours and twenty, when do we get there") == "That's 11:30.")
        #expect(answer("if i leave at half six and the drive takes 45 minutes what time will i be home") == "That's 7:15.")
    }
    @Test func quietAndSpeakers() {
        #expect(steps("mute my notifications for two hours") == steps("turn on do not disturb") && steps("turn on do not disturb") != nil)
        guard case .openURL(let url, _)? = plan("connect my wireless headphones")?.steps.first else { Issue.record("no settings"); return }
        #expect(url.contains("Bluetooth"))
    }

    // MARK: Papers and spelling

    @Test func aGapIsAComparison() {
        #expect(english { Pile.read("what's the difference between the most expensive roof and the cheapest one") } == .compare)
        #expect(english { Pile.read("what's the difference between the highest bill and the lowest one") } != .compare)
        #expect(english { ToolPick.spentOn("add up the three Westmoor bills") } == "Westmoor")
    }
    @Test("What a sum is about", arguments: [
        ("how much was the roofer, vat and everything?", "roofer"), ("the sofa and cushions, how much was that all in, with delivery and tax?", "sofa and cushions"), ("how much council tax did I pay", "council tax"), ("what did the fridge cost including shipping", "fridge"),
    ]) func sums(said: String, about: String) { #expect(english { ToolPick.spentOn(said) } == about, "\(said)") }
    @Test("What a sum is about, in French", arguments: [
        ("combien m'a coûté le couvreur, TVA et main d'œuvre comprises ?", "couvreur"), ("combien j'ai payé le frigo avec la livraison ?", "frigo"), ("combien j'ai payé de taxe foncière ?", "taxe foncière"),
    ]) func frenchSums(said: String, about: String) { #expect(Tongue.$fixed.withValue(.french) { ToolPick.spentOn(said) } == about, "\(said)") }
    @Test func howLongTheWorkTakes() {
        #expect(English.length(in: "Kerr Roofing\nTotal £4,200.00\nAbout 2 weeks on site\nGuaranteed for 10 years", isWarranty: false) == "2 weeks")
        #expect(English.length(in: "Kerr Roofing\nTotal £4,200.00\n9 working days\nGuaranteed for 10 years", isWarranty: false) == "9 working days")
        #expect(English.length(in: "Quote valid for 30 working days\nTotal £4,200.00", isWarranty: false) == nil)
    }
    @Test("What is wrong wherever it stands", arguments: [
        ("Their leaving at six.", "They're leaving at six."), ("Put it over their by the sink.", "Put it over there by the sink."), ("I think their are two left.", "I think there are two left."), ("They sold there house in May.", "They sold their house in May."),
        ("Your the best neighbour.", "You're the best neighbour."), ("Thanks for you're message.", "Thanks for your message."), ("My son don't eat fish.", "My son doesn't eat fish."), ("I left the the bag at home.", "I left the bag at home."),
        // These are right.
        ("Are there children in the pool?", nil), ("Bring your A game.", nil), ("My son and my daughter don't eat fish.", nil), ("If you break it don't worry.", nil), ("Their going rate is fair.", nil), ("There are two left.", nil), ("Is it going to be there on Friday?", nil),
    ] as [(String, String?)]) func spelling(said: String, right: String?) {
        let changes = english { Proofread.changes(in: said, from: said) }
        #expect(changes.reversed().reduce(said) { ($0 as NSString).replacingCharacters(in: $1.range, with: $1.new) } == right ?? said)
    }
}
