import Foundation
import Testing
@testable import SkyfallCore

/// A list, and a page with a button for each thing.
struct ShownEachTests {
    private func page(_ names: [String], role: String = "AXButton") -> [Element] {
        names.enumerated().map { Element(id: "\($0.offset)", role: role, label: $0.element, x: 10, y: Double($0.offset) * 40, width: 100, height: 20, enabled: true) }
    }
    private func step(_ act: Shown.Step.Act, _ app: String = "com.apple.Safari", page: String? = nil) -> Shown.Step { Shown.Step(act, app: app, appName: app, page: page) }
    private static let frozen = ["Voir le panier, 0 produits dans le panier", "Ajouter au panier 4 tranches de saumon fumé bio", "Ajouter au panier 2 millefeuilles de saumon fumé", "Ajouter au panier 4 paniers saumon fumé, saumon", "Ajouter au panier 8 tranches saumon fumé Norvège ASC"]
    private static let lamps = ["Rechercher", "Ajouter \"FADO Lampe de table\" au panier", "Ajouter \"VARMBLIXT Lampe de table/applique LED\" au panier", "Ajouter \"ÅRSTID Lampe de table\" au panier", "Ajouter \"ÅRSTID Lampadaire\" au panier", "Ajouter \"TERTIAL Lampe de bureau\" au panier"]

    @Test func whatTheButtonsAllSay() {
        let shop = page(Self.frozen), each = Shown.Each.of(shop[1], in: shop)
        #expect(each == Shown.Each(role: "AXButton", before: "Ajouter au panier", after: ""))
        #expect(each?.things(in: shop).map(\.name) == ["4 tranches de saumon fumé bio", "2 millefeuilles de saumon fumé", "4 paniers saumon fumé, saumon", "8 tranches saumon fumé Norvège ASC"])
        let store = page(Self.lamps), lamp = Shown.Each.of(store[1], in: store)
        #expect(lamp == Shown.Each(role: "AXButton", before: "Ajouter", after: "au panier"))
        #expect(lamp?.things(in: store).map(\.name).first == "FADO Lampe de table" && lamp?.things(in: store).count == 5)
    }

    @Test func aPageWithOneThing() {
        let one = page(["Rechercher", "Ajouter au panier 20 mini blinis, cuits"]), other = page(["Rechercher", "Ajouter \"BILLY Bibliothèque\" au panier"])
        #expect(Shown.Each.of(one[1], in: one)?.before == "Ajouter au panier")
        #expect(Shown.Each.of(other[1], in: other)?.thing("Ajouter \"KALLAX Étagère\" au panier") == "KALLAX Étagère")
    }

    @Test func anotherButtonForEachIsNotMistakenForIt() {
        let both = page(Self.frozen.dropFirst().flatMap { [$0, $0.replacingOccurrences(of: "au panier", with: "au comparateur")] })
        #expect(Shown.Each.of(both[0], in: both)?.before == "Ajouter au panier")
    }

    @Test(arguments: [["Envoyer", "Annuler"], ["Ajouter", "Modifier la fiche"], ["Valider ma demande", "Annuler ma demande"], ["Page suivante", "Page précédente"]])
    func anOrdinaryButtonIsNone(names: [String]) { #expect(Shown.Each.of(page(names)[0], in: page(names)) == nil) }

    @Test func readsAList() {
        #expect(Shown.items(of: "saumon fumé\nblinis\n\nfoie gras") == ["saumon fumé", "blinis", "foie gras"])
        #expect(Shown.items(of: "Courses du réveillon\n\n- saumon fumé\n- blinis\n") == ["saumon fumé", "blinis"])
        #expect(Shown.items(of: "Courses :\n• saumon fumé\n☐ blinis\n[ ] bûche\n1. marrons") == ["saumon fumé", "blinis", "bûche", "marrons"])
        #expect(Shown.items(of: "").isEmpty)
    }

    private var shown: Shown {
        var add = step(.press(role: "AXButton", name: Self.frozen[1], rank: nil), page: "https://shop.example/recherche?q=saumon")
        add.each = Shown.Each(role: "AXButton", before: "Ajouter au panier", after: "")
        return Shown(name: "faire mes courses", steps: [step(.open, page: "https://shop.example/"), step(.write("saumon fumé", field: "Rechercher"), page: "https://shop.example/"), step(.keys("return")), add, step(.press(role: "AXButton", name: "Choisir plus tard", rank: nil))])
    }

    @Test(arguments: [["saumon fumé", "blinis", "foie gras"], ["blinis", "saumon fumé", "foie gras"]])
    func goesThroughTheList(items: [String]) throws {
        let list = items.map { [$0] }, read = try #require(shown.read(from: list, list: "com.apple.TextEdit"))
        let left = read.lines(of: list).filter { read.done?.contains($0.mark) != true }
        #expect(left.map(\.name) == items.filter { $0 != "saumon fumé" })
        let steps = read.filled(left[0], in: list).steps
        #expect(steps.first { $0.each != nil }?.wants == left[0].name && steps.last?.mayBeAbsent == true && steps.first?.mayBeAbsent == nil)
        #expect(read.lines == ["Ouvrir com.apple.Safari", "Écrire dans « Rechercher » ce que dit la liste", "Appuyer sur ↩", "Cliquer sur « Ajouter au panier » au bon résultat", "Cliquer sur « Choisir plus tard »"])
        #expect(read.goOn(2) == "Je continue avec les 2 autres lignes ?")
        // The second time, the search field that is there will do.
        guard case .redo(let open)? = Shown.run([steps, steps]).dropFirst(steps.count).first else { Issue.record("no second line"); return }
        let safari = FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari"), field = page(["Rechercher"], role: "AXTextField")
        if case .nothing = Shown.move(open, screen: field, app: safari, page: "https://shop.example/recherche?q=saumon", holds: { _ in nil }) {} else { Issue.record("went back to the first page") }
        // The first line stays in the tab it was shown in: in a private window, another tab is another basket.
        guard case .redo(let start)? = Shown.run([steps, steps]).first else { Issue.record("no first line"); return }
        if case .nothing = Shown.move(start, screen: field, app: safari, page: "https://shop.example/recherche?q=saumon", holds: { _ in nil }) {} else { Issue.record("opened another tab") }
        if case .act = Shown.move(open, screen: field, app: safari, page: "https://elsewhere.example/", holds: { _ in nil }) {} else { Issue.record("stayed on another site") }
    }

    @Test func aListThatDoesNotHoldIt() { #expect(shown.read(from: [["beurre"], ["farine"]], list: "com.apple.TextEdit") == nil) }

    @Test func aFormKeepsItsButton() throws {
        var press = step(.press(role: "AXButton", name: "Ajouter un trajet", rank: nil))
        press.each = Shown.Each(role: "AXButton", before: "Ajouter un", after: "")
        let trips = [["Date", "Km"], ["14/01/2026", "51"], ["28/01/2026", "39"]]
        let form = Shown(name: "x", steps: [press, step(.write("14/01/2026", field: "Date")), step(.write("51", field: "Km"))])
        #expect(try #require(form.read(from: trips)).steps.allSatisfy { $0.each == nil })
    }

    @Test func picksByTheWords() throws {
        let things = ["2 millefeuilles de saumon fumé", "20 mini blinis, cuits", "Épinards hachés à la crème"]
        #expect(try Shown.pick("blinis", among: things, model: nil) == 1)
        #expect(try Shown.pick("épinard haché", among: things, model: nil) == 2)
        #expect(try Shown.pick("bûche", among: things, model: nil) == nil)
    }

    @Test func anItemInTheBasketNeedsNoYes() {
        for name in [Self.frozen[1], Self.lamps[1]] {
            let button = page([name])[0]
            #expect(!needsConfirmationAction(task: "« Ajouter au panier » : saumon fumé", action: .click(element: button, x: 0, y: 0), frontAppName: "Safari"))
        }
    }
}
