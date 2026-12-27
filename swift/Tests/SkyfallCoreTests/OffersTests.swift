import Foundation
import Testing
@testable import SkyfallCore

/// Pages in the shapes real shops have, with things nobody sells.
@Suite struct OffersTests {
    static func text(_ said: String) -> Offers.Node { Offers.Node(role: "AXStaticText", said: [said], address: nil, children: []) }
    static func link(_ said: String, _ address: String, _ children: [Offers.Node] = []) -> Offers.Node { Offers.Node(role: "AXLink", said: [said], address: address, children: children) }
    static func group(_ children: [Offers.Node], _ said: [String] = []) -> Offers.Node { Offers.Node(role: "AXGroup", said: said, address: nil, children: children) }
    static func page(_ children: [Offers.Node]) -> Offers.Node { Offers.Node(role: "AXWebArea", said: ["Une page"], address: nil, children: children) }

    /// No frame around an offer, two prices, the seller's rating in between.
    static let flat: Offers.Node = page([group((0..<6).flatMap { index -> [Offers.Node] in
        let price = "\([12, 7, 30, 9, 45, 18][index]),50 €", name = "Théière bleue numéro \(index + 1)"
        return [link("\(name), marque: Grès du Lac, état: \(index % 2 == 0 ? "Bon état" : "Neuf avec étiquette"), taille: Taille unique, \(price), 15,20 €", "https://exemple.fr/items/\(100 + index)-theiere"),
            Offers.Node(role: "AXCheckBox", said: ["Ajouter aux favoris, ajouté aux favoris par 25 utilisateurs"], address: nil, children: []), group([text("Grès du Lac")]), text(price),
            Offers.Node(role: "AXButton", said: ["15,20 €, frais inclus"], address: nil, children: [])]
    })])

    /// A frame around each, a sponsored one, a rating, a crossed-out price.
    static let framed: Offers.Node = page([
        group([link("Accueil", "https://exemple.fr/"), link("Aide", "https://exemple.fr/aide")]),
        group((0..<5).map { index in
            group([Offers.Node(role: "AXHeading", said: [(index == 0 ? "Publicité sponsorisée - " : "") + "Lampe Orion \(index + 1)"], address: nil, children: []),
                link("4,\(index + 3) sur 5 étoiles, détails de l'évaluation", "https://exemple.fr/notes/\(index)"), text("1 \(index)97 évaluations"),
                text("\([99, 45, 62, 45, 120][index]),00 €"), text("Conseillé : 199,00 €"), link("Lampe Orion \(index + 1)", "https://exemple.fr/dp/B0EXEMPL0\(index)?ref=abc")])
        })])

    /// Price in pieces, and what it costs new.
    static let pieces: Offers.Node = page([group((0..<4).map { index in
        group([Offers.Node(role: "AXHeading", said: ["Vélo Comète \(index + 1)"], address: nil, children: []), link("Vélo Comète \(index + 1)", "https://exemple.fr/p/velo-\(index)"),
            text("(2\(index) 666)"), text("\(285 + index)"), text(",00"), text("€"), text("contre 809,00 € neuf")])
    })])

    static let places: Offers.Node = page([group((0..<4).map { index in
        group([Offers.Node(role: "AXHeading", said: ["Hôtel du Phare \(index + 1) Une nouvelle fenêtre va s'ouvrir"], address: nil, children: []),
            Offers.Node(role: "AXButton", said: ["Note de l’établissement : 2 étoiles sur 5."], address: nil, children: []),
            link("Avec une note de 8,\(index + 1), Très bien, 1 08\(index) expériences vécues", "https://exemple.fr/hotel/phare-\(index).html"),
            text(index == 0 ? "Tarif initial : € 166. Tarif actuel : € 142." : "Tarif : € \(150 + index)")])
    })])

    @Test func offersWithoutAFrame() {
        let offers = Offers.offers(in: Self.flat)
        #expect(offers.count == 6)
        #expect(offers[1].name == "Théière bleue numéro 2")
        #expect(offers[1].value == 7.5)
        #expect(offers[1].address == "https://exemple.fr/items/101-theiere")
        #expect(offers[1].details.contains(Offers.Detail(name: "État", text: "Neuf avec étiquette")))
    }

    @Test func offersInFrames() {
        let offers = Offers.offers(in: Self.framed)
        #expect(offers.map(\.name) == (1...5).map { "Lampe Orion \($0)" })
        #expect(offers.compactMap(\.value) == [99, 45, 62, 45, 120])
        #expect(offers[2].rating == "4,5")
        #expect(offers[2].reviews == 1297)
        #expect(offers[0].address?.contains("ref=") == false)
    }

    @Test func pricesInPiecesAndFormerPrices() {
        let bikes = Offers.offers(in: Self.pieces)
        #expect(bikes.compactMap(\.value) == [285, 286, 287, 288])
        #expect(bikes.first?.reviews == 20666)
        let hotels = Offers.offers(in: Self.places)
        #expect(hotels.compactMap(\.value) == [142, 151, 152, 153])
        #expect(hotels.map(\.rating) == ["8,1", "8,2", "8,3", "8,4"])
        #expect(hotels.first?.name == "Hôtel du Phare 1")
        #expect(hotels.first?.reviews == 1080)
    }

    @Test func aPageThatListsNothing() {
        #expect(Offers.offers(in: Self.page([Self.group([Self.text("Un article de journal, à 2 € au kiosque.")]), Self.text("La suite")])).isEmpty)
    }

    @Test func whatIsAsked() {
        #expect(Offers.read("Quel est le moins cher ?") == .pick(.cheapest, count: 1, among: []))
        #expect(Offers.read("C'est lequel le moins cher ?") == .pick(.cheapest, count: 1, among: []))
        #expect(Offers.read("Quelle est l'annonce la plus chère ?") == .pick(.dearest, count: 1, among: []))
        #expect(Offers.read("Donne-moi les trois mieux notés") == .pick(.bestRated, count: 3, among: []))
        #expect(Offers.read("Quel est le Sony le moins cher ?") == .pick(.cheapest, count: 1, among: ["sony"]))
        #expect(Offers.read("Fais un tableau de ces annonces") == .table(things: "annonces", columns: nil, app: "Numbers", order: nil))
        #expect(Offers.read("Fais un tableau de ces casques avec leur prix et leur note") == .table(things: "casques", columns: PageTable.columns("Fais un tableau de ces casques avec leur prix et leur note").map { Array($0.dropFirst()) }, app: "Numbers", order: nil))
        #expect(PageTable.columns("Fais un tableau de ces casques avec leur prix et leur note")?.count == 3)
        #expect(Offers.read("Mets ces annonces dans Excel, du moins cher au plus cher") == .table(things: "annonces", columns: nil, app: "Excel", order: .cheapest))
        // Other people's work.
        #expect(Offers.read("Mets ce tableau dans Numbers") == nil)
        #expect(Offers.read("Fais un tableau de mes dépenses") == nil)
        #expect(Offers.read("Quel temps fait-il ?") == nil)
        #expect(Offers.read("Range mes téléchargements") == nil)
        #expect(Offers.opens("Ouvre-le"))
        #expect(!Offers.opens("Ouvre le dossier Photos"))
    }

    @Test func whatIsAnswered() {
        let lamps = Offers.offers(in: Self.framed)
        #expect(Offers.told(.pick(.cheapest, count: 1, among: []), of: lamps)?.text == "Le moins cher des 5 : « Lampe Orion 2 », 45,00 €, noté 4,4 (1\u{202F}197 avis). Ils sont 2 à ce prix.")
        #expect(Offers.told(.pick(.bestRated, count: 1, among: []), of: lamps)?.first.name == "Lampe Orion 5")
        #expect(Offers.told(.within(50), of: lamps)?.text.hasPrefix("2 sur 5 à 50 € ou moins") == true)
        #expect(Offers.told(.within(10), of: lamps)?.text.hasPrefix("Rien à 10 €") == true)
    }

    @Test func aTable() {
        let made = Offers.table(of: Offers.offers(in: Self.flat), things: "théières", columns: ["prix", "état", "couleur"], order: .cheapest)
        #expect(made.table.rows.first == ["Théière", "Prix", "État", "Lien"])
        #expect(made.table.rows[1][1] == "7,50 €")
        #expect(made.table.rows.count == 7)
        #expect(made.missing == ["couleur"])
    }

    // MARK: Around them

    @Test func titlesOverSeveralColumns() {
        func cell(_ text: String, _ row: Int, _ column: Int, _ rows: Int = 1, _ columns: Int = 1) -> WebTables.Cell { WebTables.Cell(text: text, element: nil, place: (row, column, rows, columns)) }
        func plain(_ texts: [String]) -> [WebTables.Cell] { texts.map { WebTables.Cell(text: $0, element: nil, place: nil) } }
        let rows = [[cell("Ville", 0, 0, 2), cell("Habitants", 0, 1, 1, 2)], [cell("2020", 1, 1), cell("2025", 1, 2)], plain(["Bourg-les-Eaux", "10", "12"]), plain(["Saint-Clair", "20", "21"])]
        #expect(WebTables.squared(rows) == [["Ville", "Habitants 2020", "Habitants 2025"], ["Bourg-les-Eaux", "10", "12"], ["Saint-Clair", "20", "21"]])
        // One region beside two towns.
        let shared = [plain(["Région", "Ville"]), [cell("Sud", 1, 0, 2), cell("Bourg-les-Eaux", 1, 1)], [cell("Saint-Clair", 2, 1)]]
        #expect(WebTables.squared(shared) == [["Région", "Ville"], ["Sud", "Bourg-les-Eaux"], ["Sud", "Saint-Clair"]])
    }

    @Test func howManyPeopleStandsInAField() {
        #expect(LongPage.counted("Ingrédients\npersonnes\n1 kg de pommes", 6) == "Ingrédients\n6 personnes\n1 kg de pommes")
        #expect(LongPage.counted("Ingrédients\n4\npersonnes\n1 kg", 6) == "Ingrédients\n4\npersonnes\n1 kg")
        #expect(LongPage.counted("Pour toutes les personnes du foyer", 6) == "Pour toutes les personnes du foyer")
    }

    @Test func aQuantityAndWhatItIsOf() {
        #expect(Recipe.joined(["Ingrédients", "sel", "100 g", "de beurre", "2 gousses", "d' ail", "3 œufs", "de la patience", "1 ½ kg", "de pommes de terre"])
            == ["Ingrédients", "sel", "100 g de beurre", "2 gousses d'ail", "3 œufs", "de la patience", "1 ½ kg de pommes de terre"])
    }

    @Test func whatClosesAWindowOfTheSite() {
        for label in ["Ignorer les infos relatives à la connexion", "Fermer", "×", "Plus tard"] { #expect(Offers.closes(label), "\(label)") }
        for label in ["Fermer et accepter les cookies", "Se connecter", "Continuer", "Accepter", "Créer un compte"] { #expect(!Offers.closes(label), "\(label)") }
    }

    @Test func refusalsOfRealSites() {
        func button(_ label: String) -> Element { Element(id: label, role: "AXButton", label: label, x: 0, y: 0, width: 80, height: 20, enabled: true) }
        for label in ["Continuer sans accepter Continuer sans accepter", "Cookies requis uniquement", "Ne pas accepter et fermer", "Je n'accepte rien: Refuser notre traitement des données et fermer"] {
            #expect(Everyday.consent(["continuer sans accepter", "cookies requis uniquement", "ne pas accepter et fermer", "je n accepte rien"], [button(label), button("Tout accepter")]) != nil, "\(label)")
        }
    }

    @Test func multipliesAsOneMeasures() {
        func by(_ amount: String, _ factor: Double) -> String { Recipe.times(amount, factor) }
        #expect(by("1/2", 2) == "1" && by("25 cl", 1.5) == "37,5 cl" && by("3 oeufs", 1) == "3 oeufs")
        #expect(by("1 ½ kg", 4.0 / 3) == "2 kg" && by("1 1/2 kg", 4.0 / 3) == "2 kg" && by("½", 3) == "1,5")
        #expect(by("100 g", 4.0 / 3) == "133 g" && by("2 gousses", 4.0 / 3) == "2,5 gousses" && by("1 oignon", 0.5) == "1/2 oignon")
        #expect(by("2 à 3 gousses", 2) == "4 à 6 gousses" && by("150-200 g", 2) == "300-400 g")
        #expect(Recipe.joined(["Ingrédients", "2 gousses", "d' ail", "100 g", "de beurre"]) == ["Ingrédients", "2 gousses d'ail", "100 g de beurre"])
        // The tin stays the size it is; a pinch does not become none.
        #expect(by("1 boîte (400 g) de tomates", 2) == "2 boîte (400 g) de tomates" && by("1 pincée", 0.1) == "1/4 pincée")
    }

    @Test func aFieldIsCalledByTheWordsAtItsSide() {
        let field = CGRect(x: 557, y: 227, width: 233, height: 47)
        #expect(isBeside(CGRect(x: 557, y: 205, width: 87, height: 16), field) && isBeside(CGRect(x: 440, y: 240, width: 100, height: 18), field))
        // Under it, far above it, or in the next column.
        #expect(!isBeside(CGRect(x: 557, y: 280, width: 87, height: 16), field) && !isBeside(CGRect(x: 557, y: 120, width: 87, height: 16), field) && !isBeside(CGRect(x: 811, y: 205, width: 87, height: 16), field))
    }
}
