import Foundation
import Testing

@testable import SkyfallCore

/// A model that answers what the test tells it, by the words of the options.
private final class Steering: ChoosingModel, @unchecked Sendable {
    var name: String { "steering" }
    var done = 0.0, next: [String: Double] = [:], thing: [String: Double] = [:], none = 0.05, sureness: [String: Double] = [:], words: String?
    private(set) var offered: [String] = []
    func ensureReady() throws -> Double { 0 }
    var loadMs: Double { 0 }
    func prepare(_ elements: [ModelElement]) throws -> Double { 0 }
    func decide(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision { ModelDecision(index: nil, p: 0) }
    func ground(image: URL, target: String) throws -> GroundPoint { throw SkyfallError("no picture") }
    func choose(_ question: String, about state: String, options: [String], none: String) throws -> (index: Int?, p: Double) { (nil, 0) }
    func pilot(_ state: String, options: [String], things: [String]) throws -> Pilot.Answer {
        offered = options
        func p(_ from: [String: Double], _ text: String) -> Double { from.first { text.contains($0.key) }?.value ?? 0 }
        return Pilot.Answer(done: done, next: options.map { p(next, $0) }, none: none, things: things.map { p(thing, $0) })
    }
    func wording(_ goal: String, field: String) throws -> String? { words.flatMap { Pilot.wording($0, in: goal) } }
    func sure(_ questions: [String], about state: String) throws -> [Double] { questions.map { question in sureness.first { question.contains($0.key) }?.value ?? 0 } }
}

struct PilotTests {
    private func element(_ role: String, _ label: String, y: Double = 0, on: Bool? = nil, x: Double = 0) -> Element {
        var element = Element(id: label, role: role, label: label, x: x, y: y, width: 100, height: 20, enabled: true)
        element.on = on
        return element
    }
    private func label(_ move: Pilot.Move) -> String {
        switch move {
        case .click(let element): "click \(element.label)"
        case .choose(let element): "choose \(element.label)"
        case .type(let text, let field): "type \(text) in \(field?.label ?? "-")"
        case .press(let key): "press \(key)"
        case .scroll(let way, _): "scroll \(way.rawValue)"
        case .open(let app): "open \(app.name)"
        case .back: "back"
        case .finished: "finished"
        case .lost: "lost"
        }
    }

    @Test("The parts of a request keep their verb")
    func parts() {
        #expect(Pilot.parts("désactive le Wi-Fi et le Bluetooth") == ["désactive le Wi-Fi", "désactive le Bluetooth"])
        #expect(Pilot.parts("choisis la livraison express puis clique sur Continuer") == ["choisis la livraison express", "clique sur Continuer"])
        #expect(Pilot.parts("archive ce mail") == ["archive ce mail"])
    }

    @Test("Only words of the request are ever written")
    func wording() {
        #expect(Pilot.wording("Lucie.", in: "écris un mail à lucie") == "lucie")
        #expect(Pilot.wording("rien", in: "ne dis rien à Paul") == nil)
        #expect(Pilot.wording("virement de 300 €", in: "écris un mail à Lucie") == nil)
    }

    @Test("What the request dictates", arguments: [
        ("crée une note qui dit récupérer le colis", "récupérer le colis"), ("réponds au mail en disant je paierai vendredi", "je paierai vendredi"),
        ("renomme le fichier du budget en Budget 2027", "Budget 2027"), ("ajoute acheter du lait d'avoine à mes rappels", "acheter du lait d'avoine"),
        ("rappelle-moi d'arroser la pelouse", "arroser la pelouse"),
    ])
    func dictated(goal: String, text: String) { #expect(Pilot.dictated(goal)?.text == text) }

    @Test("History is told in the words d1 was measured with", arguments: [
        ("click Bluetooth (was on)", "clicked 'Bluetooth'"), ("type \"Berlin\" into Ville", "wrote 'Berlin' in 'Ville'"), ("type \"Berlin\"", "wrote 'Berlin'"),
        ("scroll down 1", "scrolled down"), ("open Rappels", "opened the app Rappels"),
    ])
    func told(step: String, said: String) { #expect(Pilot.told(step) == said) }

    @Test("The thing comes before what to do with it")
    func thingFirst() throws {
        let model = Steering()
        model.next = ["Répondre": 0.7, "Garage": 0.1]
        model.thing = ["Garage": 0.6]
        let look = Pilot.Look(goal: "réponds au mail du garage", app: "Mail", elements: [element("AXRow", "Garage Morel"), element("AXButton", "Répondre")])
        #expect(label(try Pilot.next(look, model: model).move) == "click Garage Morel")
        var then = look
        then.done = ["clicked 'Garage Morel'"]
        #expect(label(try Pilot.next(then, model: model).move) == "click Répondre")
    }

    @Test("A form is not sent off, and nothing is deleted, unless that was asked")
    func unasked() throws {
        let model = Steering()
        model.next = ["Enregistrer": 0.9, "Supprimer": 0.8]
        model.sureness = ["Enregistrer": 0.9]
        let elements = [element("AXTextField", "Rue"), element("AXButton", "Enregistrer"), element("AXButton", "Supprimer")]
        var look = Pilot.Look(goal: "écris 12 rue du Chêne dans la rue", app: "Safari", done: ["wrote '12 rue du Chêne' in 'Rue'"], elements: elements)
        #expect(label(try Pilot.next(look, model: model).move) == "lost")
        #expect(!model.offered.contains { $0.contains("Supprimer") })
        look.goal = "enregistre l'adresse"
        #expect(label(try Pilot.next(look, model: model).move) == "click Enregistrer")
    }

    @Test("A switch that is already right is left alone")
    func alreadyOn() throws {
        let model = Steering()
        model.next = ["Wi-Fi": 0.9]
        model.sureness = ["Wi-Fi": 0.95]
        var look = Pilot.Look(goal: "active le Wi-Fi", app: "Réglages Système", elements: [element("AXCheckBox", "Wi-Fi", on: true)])
        #expect(label(try Pilot.next(look, model: model).move) == "finished")
        look.elements[0].on = false
        #expect(label(try Pilot.next(look, model: model).move) == "click Wi-Fi")
    }

    @Test("Twins are told apart by what they stand beside, and what did nothing is not tried again")
    func twins() throws {
        let model = Steering()
        model.next = ["beside 'Dentiste'": 0.9]
        let look = Pilot.Look(goal: "coche le rappel du dentiste", app: "Rappels", elements: [
            element("AXRow", "Plombier", y: 0), element("AXCheckBox", "Marquer comme terminé", y: 0, on: false, x: 200),
            element("AXRow", "Dentiste", y: 40), element("AXCheckBox", "Marquer comme terminé", y: 40, on: false, x: 200),
        ])
        model.sureness = ["Marquer": 0.9]
        guard case .click(let hit) = try Pilot.next(look, model: model).move else { Issue.record("no click"); return }
        #expect(hit.y == 40)
        var again = look
        again.fruitless = ["Switch 'Marquer comme terminé', off now, beside 'Dentiste'"]
        #expect(label(try Pilot.next(again, model: model).move) == "lost")
    }

    @Test("On the page of the first thing, the second one is not there: back to the list")
    func secondThing() throws {
        #expect(Pilot.parts("mets la théière et la lampe de bureau dans le panier") == ["mets la théière dans le panier", "mets la lampe de bureau dans le panier"])
        let model = Steering()
        model.next = ["Ajouter au panier": 0.8]
        model.sureness = ["Ajouter": 0.9]
        var look = Pilot.Look(goal: "mets la lampe de bureau dans le panier", app: "Safari", elements: [element("AXLink", "Panier, 1 article"), element("AXButton", "Ajouter au panier")], before: ["mets la théière dans le panier"])
        look.canGoBack = true
        #expect(label(try Pilot.next(look, model: model).move) == "back")
        look.done = ["went back to the page before", "clicked 'Lampe de bureau'"]
        #expect(label(try Pilot.next(look, model: model).move) == "click Ajouter au panier")
    }

    @Test("The button on the line of what was named, whatever d1 thinks")
    func namedTwin() throws {
        let elements = [element("AXLink", "Théière en fonte", y: 0), element("AXButton", "Ajouter au panier", y: 0, x: 300), element("AXLink", "Lampe de bureau", y: 60), element("AXButton", "Ajouter au panier", y: 60, x: 300)]
        let look = Pilot.Look(goal: "mets la lampe de bureau dans le panier", app: "Safari", elements: elements)
        guard case .click(let hit) = try Pilot.next(look, model: Steering()).move else { Issue.record("no click"); return }
        #expect(hit.role == "AXButton" && hit.y == 60)
        var tab = element("AXRadioButton", "Lampe", y: -50)
        let page = elements.map { var one = $0; one.place = .main; return one }
        #expect(Pilot.onPage(page + [tab], goal: "ouvre la lampe").count == 4)
        #expect(Pilot.onPage(page + [tab], goal: "va sur l'onglet lampe").count == 5)
        tab.dialog = "Imprimer"
        #expect(Pilot.onPage(page + [tab], goal: "ouvre la lampe").count == 5)
    }

    @Test("Only what is put somewhere shares its place")
    func places() {
        #expect(Pilot.parts("ouvre la catégorie Travel puis le livre sur l'Himalaya") == ["ouvre la catégorie Travel", "ouvre le livre sur l'Himalaya"])
        #expect(Pilot.parts("mets la théière et la lampe de bureau dans le panier") == ["mets la théière dans le panier", "mets la lampe de bureau dans le panier"])
    }

    @Test("\"This book\" is the one with the large button, and none in a list")
    func standsOut() throws {
        var large = element("AXButton", "Add to basket", y: 100)
        (large.width, large.height) = (160, 40)
        let small = [200.0, 260, 320].map { element("AXButton", "Add to basket", y: $0) }
        let model = Steering()
        (model.next, model.sureness) = (["Add to basket": 0.2], ["Add to basket": 0.9])
        guard case .click(let hit) = try Pilot.next(Pilot.Look(goal: "ajoute ce livre au panier", app: "Safari", elements: [large] + small), model: model).move else { Issue.record("no click"); return }
        #expect(hit.y == 100)
        let list = try Pilot.next(Pilot.Look(goal: "ajoute ce livre au panier", app: "Safari", elements: small), model: model).move
        #expect(label(list) == "lost")
    }

    @Test("The link that bears the name wins over the one that means it")
    func bearer() throws {
        let look = Pilot.Look(goal: "ouvre le livre sur l'Himalaya", app: "Safari", elements: [element("AXLink", "Books", y: 0), element("AXLink", "It's Only the Himalayas", y: 60), element("AXLink", "Full Moon over Noah's Ark", y: 120)])
        guard case .click(let hit) = try Pilot.next(look, model: Steering()).move else { Issue.record("no click"); return }
        #expect(hit.label == "It's Only the Himalayas")
    }

    @Test("A question about \"il\" is for the page", arguments: [
        ("combien il coûte ?", true), ("il coûte combien ?", true), ("elle ferme à quelle heure ?", true), ("combien coûte-t-il ?", true),
        ("combien coûte un iPhone ?", false), ("il pleut quand ?", false), ("combien il y a d'habitants à Lyon ?", false), ("quand est né Mozart ?", false),
    ])
    func pointsBack(_ said: String, _ back: Bool) { #expect(French.pointsBack(said) == back) }

    @Test("The heading that was meant")
    func headings() {
        let titles = ["Grenoble", "Géographie", "Climat", "Climat et relief de l'Isère", "Voies de communication et transports", "Histoire", "Préhistoire"]
        #expect(PageHeadings.best("climat", in: titles) == 2)
        #expect(PageHeadings.best("les transports", in: titles) == 4)
        #expect(PageHeadings.best("l'histoire", in: titles) == 5)
        #expect(PageHeadings.best("la gastronomie", in: titles) == nil)
    }

    @Test("In a chat, Return would send")
    func chat() {
        #expect(!Pilot.returnOnlyConfirms("wrote 'bonjour' in 'iMessage'", app: "Messages"))
        #expect(Pilot.returnOnlyConfirms("wrote 'casque' in 'Rechercher dans la boutique'", app: "Safari"))
    }

    @Test("Where to look is not what to look for", arguments: [
        ("cherche casque dans la boutique", "casque"), ("cherche une lampe sur ce site", "une lampe"), ("cherche la vie dans les bois", "la vie dans les bois"),
    ])
    func searched(said: String, query: String) { #expect(French.searched(said) == query) }

    @Test("A new folder goes where the Finder is")
    func folder() {
        let finder = FrontAppInfo(name: "Finder", bundleId: "com.apple.finder", title: "tri")
        #expect(Everyday.instant("crée un dossier qui s'appelle Impôts", elements: [], front: finder)?.steps.count == 3)
        #expect(Everyday.instant("crée un dossier qui s'appelle Impôts sur le bureau", elements: [], front: finder)?.steps.count == 4)
        #expect(Everyday.instant("crée un dossier qui s'appelle Impôts", elements: [], front: nil)?.steps.count == 4)
    }

    @Test("The cart button of the teapot is not for the sandals", arguments: [
        ("ajoute les sandales au panier", "sandales"), ("ajoute la théière au panier", nil), ("ajoute ça au panier", nil), ("mets cet article dans le panier", nil),
    ] as [(String, String?)])
    func otherProduct(said: String, missing: String?) {
        func element(_ role: String, _ label: String) -> Element { Element(id: label, role: role, label: label, x: 0, y: 0, width: 100, height: 20, enabled: true) }
        let button = element("AXButton", "Ajouter au panier"), shown = [element("AXHeading", "Théière en fonte"), button]
        #expect(Pilot.missing(said, for: button, among: shown, page: { "En stock. Retours gratuits." }) == missing)
        #expect(Pilot.missing(said, for: button, among: shown, page: { "Vu avant : sandales bleues" }) == nil)
        #expect(Pilot.missing(said, for: element("AXButton", "Valider"), among: shown, page: { "" }) == nil)
    }

    @Test("Things on the page are counted by the code", arguments: [
        ("combien y a-t-il de casques ?", "J'en vois 2"), ("combien il y a de casques sur cette page", "J'en vois 2"), ("combien y a-t-il de casques sans fil ?", nil), ("combien y a-t-il d'habitants à Annecy ?", nil),
        ("combien y a-t-il de sandales ?", nil), ("combien coûte le casque ?", nil), ("combien y a-t-il d'avis ?", "128 avis"),
    ] as [(String, String?)])
    func counted(said: String, number: String?) {
        let shown = [("AXLink", "Casque sans fil"), ("AXHeading", "Casque sans fil"), ("AXButton", "Casque offert"), ("AXLink", "Casque de studio"), ("AXLink", "Sandales bleues"), ("AXLink", "Avis de Paul"), ("AXLink", "Avis de Lise")]
            .map { Element(id: $0.1, role: $0.0, label: $0.1, x: 0, y: 0, width: 100, height: 20, enabled: true) }
        let answer = Counting.answer(said, elements: shown, page: { "Boutique. 128 avis" })
        #expect(number.map { answer?.contains($0) == true } ?? (answer == nil))
    }

    @Test("The cheapest is compared by the code")
    func cheapest() {
        let rows = [["Livre", "Prix"], ["Himalaya", "£45.17"], ["Vagabonding", "£36.94"], ["Little Dribbling", "£23.21"], ["Provence", "1 256,88 €"]]
        let page = rows.dropFirst().map { $0.joined(separator: "\n") }.joined(separator: "\n")
        func told(_ said: String) -> String? { Counting.extreme(said, page: page) { _, _ in .init(rows: rows) } }
        #expect(told("quel est le livre le moins cher ?") == "Le moins cher : « Little Dribbling », £23.21.")
        #expect(told("c'est quoi le plus cher ?") == "Le plus cher : « Provence », 1 256,88 €.")
        #expect(told("quelle est la lampe la plus abordable sur cette page ?") == "Le moins cher : « Little Dribbling », £23.21.")
        #expect(told("et le moins cher ?") != nil)
        #expect(told("quel est le livre le plus long ?") == nil)
        #expect(told("ajoute le livre le moins cher au panier") == nil)
    }

    @Test("The first of the headsets has a name", arguments: [
        ("ajoute le premier casque au panier", "ajoute Casque sans fil au panier"), ("mets le deuxième casque dans le panier", "mets Casque de studio dans le panier"),
        ("ajoute le dernier casque au panier", "ajoute Casque de studio au panier"), ("ajoute la première lampe au panier", nil), ("ouvre le premier résultat", nil), ("ajoute le troisième casque au panier", nil),
    ] as [(String, String?)])
    func ranked(said: String, named: String?) {
        let shown = [("Casque de studio", 200.0), ("Casque sans fil", 100), ("Lampe de bureau", 300)].map { Element(id: $0.0, role: "AXLink", label: $0.0, x: 0, y: $0.1, width: 100, height: 20, enabled: true) }
        #expect(Counting.withNames(said, elements: shown) == named)
    }

    @Test("The ingredients, and for more people")
    func recipe() {
        let page = "Accueil\nIngrédients\n4 personnes\nsel\n25 cl\nde\ncrème fraîche\n1/2\néchalote\nÉtapes\nPelez."
        let rows = [["Ingrédient", "Quantité"], ["sel", "–"], ["crème fraîche", "25 cl"], ["échalote", "1/2"], ["ail", "2 gousses"]]
        func told(_ said: String, _ page: String = page) -> String? { Recipe.answer(said, page: { page }) { _, _ in .init(rows: rows) } }
        #expect(told("quels sont les ingrédients ?") == "Pour 4 personnes : sel, 25 cl de crème fraîche, 1/2 échalote, 2 gousses d’ail.")
        #expect(told("et pour huit personnes ?") == "Pour 8 personnes : sel, 50 cl de crème fraîche, 1 échalote, 4 gousses d’ail.")
        #expect(told("quels sont les ingrédients pour 6 personnes ?") == "Pour 6 personnes : sel, 37,5 cl de crème fraîche, 3/4 échalote, 3 gousses d’ail.")
        #expect(told("et pour huit personnes ?", "Hôtel du Lac\nChambre double 80 €") == nil)
        #expect(told("un hôtel pour deux personnes") == nil)
        #expect(told("ajoute les ingrédients à ma liste") == nil)
        #expect(Recipe.section(of: page) == "Ingrédients\n4 personnes\nsel\n25 cl de crème fraîche\n1/2 échalote")
        #expect(["2 poireau", "1 pommes de terre", "2 l de lait", "0,75 échalote", "2 carotte", "1/2 échalote", "3 radis"].map(Recipe.agreed) == ["2 poireaux", "1 pomme de terre", "2 l de lait", "0,75 échalote", "2 carottes", "1/2 échalote", "3 radis"])
        #expect(told("les ingrédients pour 8 personnes")?.hasPrefix("Pour 8 personnes") == true)
        let whole = [["Ingrédient", "Quantité"], ["sel", "–"], ["25 cl de crème fraîche", "–"], ["1/2 échalote", "1/2"], ["4 pommes de terre", ""]]
        #expect(Recipe.answer("et pour huit personnes ?", page: { page }) { _, _ in .init(rows: whole) } == "Pour 8 personnes : sel, 50 cl de crème fraîche, 1 échalote, 8 pommes de terre.")
    }
}
