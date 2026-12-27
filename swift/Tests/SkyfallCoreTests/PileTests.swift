import Foundation
import Testing
@testable import SkyfallCore

@Suite struct PileTests {
    private let now = ISO8601DateFormatter().date(from: "2026-12-25T10:00:00Z")!

    @Test func whatIsAsked() {
        func read(_ said: String) -> Pile.Wish? { Pile.read(said, now: now) }
        #expect(read("Fais un tableau de toutes ces factures") == .table(.bills, about: nil, when: nil, app: "Numbers"))
        #expect(read("Fais-moi un tableau de mes factures de 2026 avec le total") == .table(.bills, about: nil, when: .init(year: 2026), app: "Numbers"))
        #expect(read("Mets toutes ces factures dans un tableau") == .table(.bills, about: nil, when: nil, app: "Numbers"))
        #expect(read("Mets ces tickets de caisse dans Excel") == .table(.bills, about: nil, when: nil, app: "Excel"))
        #expect(read("Fais un tableau de mes factures d'électricité") == .table(.bills, about: "électricité", when: nil, app: "Numbers"))
        #expect(read("Compare ces trois devis dans un tableau") == .table(.quotes, about: nil, when: nil, app: "Numbers"))
        #expect(read("Combien j'ai payé d'électricité cette année ?") == .total(about: "électricité", when: .init(year: 2026)))
        #expect(read("Combien j'ai dépensé en essence en octobre ?") == .total(about: "essence", when: .init(year: 2026, month: 10)))
        #expect(read("Combien est-ce que j'ai payé chez le garagiste l'année dernière ?") == .total(about: "garagiste", when: .init(year: 2025)))
        #expect(read("Combien j'ai dépensé cette année ?") == .total(about: nil, when: .init(year: 2026)))
        #expect(read("Fais le total de ces factures") == .total(about: nil, when: nil))
        #expect(read("Ça fait combien en tout ces factures ?") == .total(about: nil, when: nil))
        #expect(read("Compare ces trois devis") == .compare)
        #expect(read("Quel est le devis le moins cher ?") == .compare)
    }

    @Test func whatIsSomethingElse() {
        for said in [
            "Fais un tableau de ces lampes avec leur prix", "Mets ce tableau dans Numbers", "Ouvre ma facture d'électricité", "Range ces factures", "Combien coûte le casque ?", "Combien j'ai de factures ?",
            "Compare les prix", "Compare ces deux téléphones", "Quel est le moins cher ?", "Fais un tableau des factures de cette page", "Combien de temps j'ai passé sur YouTube ?", "Ouvre mes factures dans Numbers", "Supprime ces factures",
        ] { #expect(Pile.read(said, now: now) == nil, "\(said)") }
    }

    @Test func theAmountIsWhatIsPaidInAll() {
        #expect(Pile.amount(in: "Total HT 1 136,27 €\nTVA 10 % 113,63 €\nTotal TTC 1 249,90 €\nAcompte versé 400,00 €\nReste à payer 849,90 €") == 124_990)
        // As a PDF may give it: one line, or the figure under its label.
        #expect(Pile.amount(in: "Total HT 27,49 € TVA 20 % 5,50 € Total à payer 32,99 € Prélèvement le 18 février") == 3_299)
        #expect(Pile.amount(in: "TOTAL TTC\n50,70\nPayé par carte") == 5_070)
        #expect(Pile.amount(in: "Ensemble des travaux 8 420,00 € TTC\nAcompte 2 000,00 €") == 842_000)
        #expect(Pile.amount(in: "TOTAL            14,60\nESPECES          20,00\nRENDU             5,40") == 1_460)
        #expect(Pile.amount(in: "Total prélevé le 10 mars 2026 19,99 €") == 1_999)
        #expect(Pile.amount(in: "Ouvert de 9 h à 18 h, 12 rue du Port") == nil)
    }

    @Test func theDayIsThatOfThePaper() {
        #expect(Pile.day(in: "Période du 10 novembre 2025 au 9 janvier 2026\nPrélevé le 28 janvier 2026\nVotre facture du 14 janvier 2026", now: now)?.written == "14/01/2026")
        #expect(Pile.day(in: "18/04/26 08:31\n2 TRADITION 2,60", now: now)?.written == "18/04/2026")
        #expect(Pile.day(in: "Achat du 3 juin 2026\nRennes - Marseille, voyage du 11 juillet 2026", now: now)?.written == "03/06/2026")
    }

    @Test func sortsAndNamesInOneGo() {
        #expect(PaperTask.read("Range tous ces fichiers et donne-leur un vrai nom") == .sort(own: false, named: true))
        #expect(PaperTask.read("Trie ces documents et renomme-les") == .sort(own: false, named: true))
        #expect(PaperTask.read("Range ces fichiers") == .sort(own: false))
        let folder = URL(fileURLWithPath: "/x", isDirectory: true), a = folder.appendingPathComponent("scan003.pdf"), b = folder.appendingPathComponent("b.pdf")
        let plan = Tidy.sorted([(a, "Factures"), (b, "Factures")], names: [a: "Facture plombier", b: "Facture plombier"], in: folder) { _ in false }
        #expect(plan.moves.map { $0.to.path } == ["/x/Factures/Facture plombier.pdf", "/x/Factures/Facture plombier 2.pdf"])
        #expect(plan.question.hasPrefix("Ranger et renommer 2 fichiers :\nFactures : 2\nscan003.pdf → Facture plombier.pdf"))
        #expect(plan.done.hasPrefix("2 fichiers rangés et renommés"))
    }

    /// Every sentence written for the benches: these parts take only theirs.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["PHRASES"] != nil)) func takesNothingElse() throws {
        let all = try String(contentsOfFile: ProcessInfo.processInfo.environment["PHRASES"]!, encoding: .utf8).split(separator: "\n").map(String.init)
        for said in all { if let wish = Pile.read(said, now: now) { print("PILE \(said) -> \(wish)") }; if let wish = OpenTabs.read(said) { print("TABS \(said) -> \(wish)") } }
        print("PHRASES \(all.count)")
    }

    @Test func lettersDrawnAsOneComeApart() {
        #expect(PaperNames.apart("Chau\u{FB00}age, \u{FB01}ltre, sou\u{FB04}e") == "Chauffage, filtre, souffle")
    }

    @Test func tabsToCompare() {
        #expect(OpenTabs.read("Compare les quatre hôtels que j'ai ouverts") == .init(things: "hôtels", columns: [], app: nil))
        #expect(OpenTabs.read("Compare mes onglets") == .init(things: nil, columns: [], app: nil))
        #expect(OpenTabs.read("Fais un tableau de mes onglets avec le prix et la note") == .init(things: nil, columns: ["Prix", "Note"], app: "Numbers"))
        for said in ["Compare les prix", "Compare ces trois devis", "Ferme mes onglets", "Compare ces deux casques"] { #expect(OpenTabs.read(said) == nil, "\(said)") }
        // Only what the page says.
        #expect(OpenTabs.read("Compare les quatre hôtels dans mes onglets") == .init(things: "hôtels", columns: [], app: nil))
        #expect(OpenTabs.row(["Hôtel", "Annulation"], #"{"Hôtel":"du Quai Rouge","Annulation":"gratuite"}"#, page: "Nuits à Bordeaux\nHôtel du Quai Rouge\nAnnulation gratuite") == ["Hôtel du Quai Rouge", "gratuite"])
        #expect(OpenTabs.row(["Hôtel", "Prix", "Note"], #"{"Hôtel":"Hôtel du Quai","Prix":"98 €","Note":"9,9"}"#, page: "Hôtel du Quai\n98 € la nuit\n8,7 / 10") == ["Hôtel du Quai", "98 €", ""])
    }

    @Test func aFormAsksEachPaperForItsOwn() {
        func places(_ label: String) -> [String] { PaperForm.sources.filter { PaperForm.isFor(label, $0) }.map(\.name) }
        #expect(places("Salaire net mensuel") == ["fiche de paie"])
        #expect(places("Revenu fiscal de référence") == ["avis d’impôt"])
        #expect(places("Adresse actuelle").first == "facture d’énergie" && !places("Adresse actuelle").contains("fiche de paie"))
        #expect(places("Couleur préférée").isEmpty)
        let names = PaperForm.values(#"{"Nom":"Camille","Prénom":"Aubert"}"#, labels: ["Nom", "Prénom"], text: "Titulaire Mme Camille Aubert")
        #expect(names.map(\.value) == ["Aubert", "Camille"])
        // The company is not the person, and a town goes with its code.
        let bill = PaperForm.values(#"{"Nom":"Énergie","Prénom":"Voltéa","Code postal":"37000","Ville":""}"#, labels: ["Nom", "Prénom", "Code postal", "Ville"], text: "Voltéa Énergie\nMme Camille Aubert\n8 rue du Port\n37000 Tours\nDésignation")
        #expect(bill.map(\.value) == ["Aubert", "Camille", "37000", "Tours"])
        #expect(PaperForm.person(in: "Bailleur M. Hervé Tassin\nLocataire Mme Camille Aubert") == nil)
        #expect(PaperForm.person(in: "M. BENALI Karim, 35200 Rennes")! == ("Karim", "BENALI"))
        #expect(PaperForm.isAll("mes documents") && !PaperForm.isAll("ma facture d'eau"))
        #expect(PaperForm.read("Remplis ce dossier avec mes documents") == "mes documents")
    }

    @Test func lengthsGoWithTheirWords() {
        let line = "Délai de réalisation 12 jours Travaux garantis 10 ans Devis valable 2 mois"
        #expect(Pile.length(in: line, of: Pile.work) == "12 jours")
        #expect(Pile.length(in: line, of: "garanti") == "10 ans")
        #expect(Pile.length(in: "Devis valable 2 mois", of: Pile.work) == nil)
    }

    @Test func sumsAndComparesInCode() {
        func entry(_ from: String, _ cents: Int?, _ day: Pile.Day?, _ time: String? = nil) -> Pile.Entry { Pile.Entry(url: URL(fileURLWithPath: "/\(from).pdf"), from: from, sort: "Énergie", day: day, cents: cents, time: time, warranty: nil) }
        let june = entry("Voltéa", 9_615, .init(year: 2026, month: 6, day: 1)), march = entry("Voltéa", 14_208, .init(year: 2026, month: 3, day: 1)), old = entry("Voltéa", 100, .init(year: 2025, month: 3, day: 1))
        let list = Pile.sorted([(june, "a"), (march, "b"), (june, "a"), (old, "c")], when: .init(year: 2026))
        #expect(list.entries == [march, june] && list.twice == 1)
        #expect(Pile.total(list.entries, about: nil, when: .init(year: 2026), twice: 0, undated: 0).hasPrefix("238,23 € en 2026, sur 2 factures"))
        let table = Pile.table(list.entries, .bills)
        #expect(table.rows.last == ["", "Total", "", "238,23 €", ""])
        let said = Pile.compared([entry("Marchand", 910_000, nil, "3 semaines"), entry("Loiseau", 784_000, nil, "12 jours")])
        #expect(said.contains("Le moins cher : Loiseau, 1\u{202F}260 € de moins que Marchand."))
        #expect(said.contains("Le plus rapide : Loiseau, 12 jours."))
    }
}
