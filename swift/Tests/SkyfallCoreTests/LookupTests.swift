import Foundation
import Testing
@testable import SkyfallCore

@Suite struct LookupTests {
    @Test func whatIsAsked() {
        #expect(Lookup.read("Cherche le prix de chaque jeu sur Vinted") == Lookup.Wish(site: .vinted, wanted: [], app: "Numbers"))
        #expect(Lookup.read("À combien se vend chaque livre sur Vinted ?")?.site == .vinted)
        #expect(Lookup.read("Trouve le prix de chaque article sur Amazon, dans Excel")?.app == "Excel")
        #expect(Lookup.read("Complète ce tableau avec le réalisateur, l'année de sortie et la durée, sur Wikipédia")?.wanted == ["Réalisateur", "Année de sortie", "Durée"])
        #expect(Lookup.read("Trouve la capitale et la population de chaque pays sur Wikipédia")?.wanted == ["Capitale", "Population"])
        #expect(Lookup.read("Cherche chaque film sur Wikipédia et note l'année de sortie")?.wanted == ["Année de sortie"])
        #expect(Lookup.read("Fill in this table with the director and the running time from Wikipedia")?.wanted == ["Director", "Running time"])
        // One thing, or nothing to look up.
        #expect(Lookup.read("Cherche une théière sur Vinted") == nil)
        #expect(Lookup.read("Ouvre Vinted") == nil)
        #expect(Lookup.read("Mets ce tableau dans Numbers") == nil)
        #expect(Lookup.read("Ferme tous les onglets de Wikipédia") == nil)
    }

    static let table = [["Jeux", "État", ""], ["Lac Brumeux", "Bon", ""], ["Les Tisserands 2", "Neuf", ""], ["Total", "2", ""], ["", "", ""]]

    @Test func theLines() {
        let plan = Lookup.plan(Self.table, on: .vinted)
        #expect(plan?.lines.map(\.name) == ["Lac Brumeux", "Les Tisserands 2"])
        #expect(plan?.lines.map(\.search) == ["Lac Brumeux jeu", "Les Tisserands 2 jeu"])
        #expect(plan?.lines.first?.cells == ["Lac Brumeux", "Bon"])
        #expect(plan?.kind == "jeu")
        #expect(Lookup.plan(Self.table, on: .wikipedia)?.lines.first?.search == "Lac Brumeux")
        // By its author too.
        let books = Lookup.plan([["Titre", "Auteur", "Pages"], ["La Dune", "Anne Vasseur", "210"], ["Le Phare", "Jean Morel", "180"]], on: .vinted)
        #expect(books?.lines.map(\.query) == ["La Dune Anne Vasseur", "Le Phare Jean Morel"])
        #expect(books?.kind == nil)
        // No head at all.
        #expect(Lookup.plan([["Lac Brumeux", "12"], ["Les Tisserands", "15"]], on: .amazon)?.lines.count == 2)
    }

    @Test func whichOffersAreIt() {
        #expect(Lookup.fits("Jeu de société Lac brumeux complet", "Lac Brumeux"))
        #expect(!Lookup.fits("Jeu Les Tisserands 3", "Les Tisserands 2"))
        #expect(!Lookup.fits("Robe bleue taille S", "Lac Brumeux"))
        #expect(!Lookup.fits("Bouilloire Silvo HD9318/20", "Bouilloire Silvo HD9350"))
        #expect(Lookup.fits("Bouilloire Silvo HD9350/90", "Bouilloire Silvo HD9350"))
        #expect(!Lookup.fits("Silvo 3 joints et 1 filtre pour cafetière italienne 6 tasses", "Cafetière italienne Silvo 6 tasses"))
        #expect(Lookup.fits("Silvo cafetière italienne pour 6 tasses", "Cafetière italienne Silvo 6 tasses"))
        #expect(!Lookup.fits("Housse pour Silvo X20", "Silvo X20"))
        #expect(Lookup.fits("Housse Silvo", "housse Silvo"))
        let offers = [12.0, 8, 10, 40, 9].enumerated().map { Offers.Offer(name: "Lac brumeux \($0.offset)", price: "\($0.element) €", value: $0.element) } + [Offers.Offer(name: "Robe", price: "1 €", value: 1)]
        let line = Lookup.plan(Self.table, on: .vinted)!.lines[0], figures = Lookup.figures(line, in: offers)
        #expect(figures?.count == 5 && figures?.median == 10 && figures?.low == 9 && figures?.high == 12)
    }

    @Test func whatIsHandedOver() {
        let wish = Lookup.read("Cherche le prix de chaque jeu sur Vinted")!, plan = Lookup.plan(Self.table, on: .vinted)!
        let figures = Lookup.Figures(median: 12.5, low: 9.4, high: 15, count: 30, first: Offers.Offer(name: "x"))
        let answers = [Lookup.Answer(figures: figures, address: "https://exemple.fr", read: 96), Lookup.Answer(address: "https://exemple.fr/2", read: 1_000)]
        #expect(Lookup.table(wish, plan, answers).rows == [["Jeux", "État", "Prix médian", "Fourchette", "Annonces", "Lien"], ["Lac Brumeux", "Bon", "12,50 €", "9 à 15 €", "30", "https://exemple.fr"], ["Les Tisserands 2", "Neuf", "", "", "0", "https://exemple.fr/2"]])
        #expect(Lookup.told(wish, plan, answers) == "2 lignes cherchées sur Vinted, 1\u{202F}096 annonces lues. Au prix médian, le tout fait 12,50 €. Rien trouvé pour « Les Tisserands 2 ».")
    }

    @Test func articles() {
        #expect(Lookup.isList("Lac Brumeux\nCette page d’homonymie répertorie les différents sujets"))
        #expect(!Lookup.isList("Lac Brumeux est un film de 1998."))
        #expect(Lookup.facts("Menu\nRechercher\nLac Brumeux\nDonnées clés\nRéalisation\tAnne Vasseur\nSortie\t1998").hasPrefix("Lac Brumeux\nDonnées clés"))
        #expect(!Lookup.isAbout("film", "Le Phare est une pièce de théâtre en un acte d'Anne Vasseur, créée en 1993."))
        #expect(Lookup.isAbout("film", "Le Phare est un film français réalisé par Anne Vasseur."))
        #expect(Lookup.isAbout("livre", "Le Phare est un roman d'Anne Vasseur."))
        #expect(Lookup.isAbout("pays", "Le Lac est un hameau."))
        #expect(Lookup.told(["Réalisateur", "Durée"], #"{"Réalisateur":"Anne Vasseur et Jean Morel","Durée":"99 minutes"}"#, "Réalisation Anne Vasseur\nJean Morel\nDurée 98 minutes") == ["Anne Vasseur et Jean Morel", ""])
        #expect(Everyday.refusesCookies("Cookies requis uniquement"))
        #expect(!Everyday.refusesCookies("Tout accepter"))
    }

    @Test func theTableOfFactsNeedsNoModel() {
        let tower = "Tour du Lac\nArchitecte\t\nJeanne Morvan\nPaul Ker\nHauteur\t\n330 m en 2022 (avec l'antenne)\nDernier étage : 279,11 m\nSite web\t\nexemple.fr\u{FFFC}\nLocalisation\nPays\tFrance\nLa tour du Lac est une tour de fer de 330 m de hauteur, située au bord du lac, au nord-ouest de la ville et du parc.\nHauteur\tfausse"
        #expect(Lookup.stated("Hauteur", in: tower) == "330 m en 2022 (avec l'antenne)" && Lookup.stated("Architectes", in: tower) == "Jeanne Morvan, Paul Ker")
        #expect(Lookup.stated("Site web", in: tower) == "exemple.fr" && Lookup.stated("Pays", in: tower) == "France" && Lookup.stated("Couleur", in: tower) == nil)
        let painter = "Naissance\t\n14 mars 1840\nPort-Louis\nSiège\tRennes\nMort\tà Paris"
        #expect(Lookup.stated("Date de naissance", in: painter) == "14 mars 1840" && Lookup.stated("Lieu de naissance", in: painter) == nil && Lookup.stated("Siège social", in: painter) == "Rennes" && Lookup.stated("Date de mort", in: painter) == nil)
        #expect(!Lookup.isAbout("entreprise", "Le décathlon est une épreuve combinée d'athlétisme") && Lookup.isAbout("entreprise", "Decathlon est une enseigne française de sport") && Lookup.namesake("Decathlon", "entreprise") == "Decathlon (entreprise)")
        let game = "Date de sortie\t\nWii U, Nintendo Switch\nINT\u{A0}: 3 mars 2017\n\nNintendo Switch 2\nINT\u{A0}: 5 juin 2025\nGenre\t\nAction", museum = "Ouverture\t\n9 décembre 1986\nGestionnaire\t\nService des Musées"
        #expect(Lookup.stated("Date de sortie", in: game) == "3 mars 2017" && Lookup.stated("Année de sortie", in: game) == "2017")
        #expect(Lookup.stated("Année d'ouverture", in: museum) == "1986" && Lookup.stated("Date d'ouverture", in: museum) == "9 décembre 1986")
        #expect(Lookup.told(["Année d'ouverture"], #"{"Année d'ouverture": "9"}"#, "ouvert le 9 du mois") == [""] && Lookup.day("Année de création", "vers 480 av. J.-C.") == "vers 480 av. J.-C.")
        for (kind, says) in [("compositeur", "Claude Debussy est un compositeur français"), ("compositeur", "Lili Boulanger est une compositrice française"), ("peintre", "Rosa Bonheur est une peintre et sculptrice"), ("peintre", "Il est un graveur et dessinateur"), ("fleuve", "La Loire est le plus long fleuve de France"), ("ville", "Lyon est une commune française"), ("marque", "Lego est une gamme de jouets fabriqués par le groupe danois")] {
            #expect(Lookup.isAbout(kind, says), "\(kind): \(says)")
        }
        #expect(Lookup.plan([["Jeu vidéo"], ["Celeste"], ["Portal 2"]], on: .wikipedia)?.kind == "jeu vidéo" && Lookup.namesake("Celeste", "jeu vidéo") == "Celeste (jeu vidéo)")
        #expect(Lookup.day("Année d'ouverture", "1753/1759") == "1753/1759" && Lookup.day("Année de parution", "19 mai 1942") == "1942" && Lookup.day("Année", "9") == nil)
        // A motto is not what the article says of its subject.
        #expect(Lookup.isAbout("entreprise", "Slogan : Le mouvement c'est la vie\nVoltéa est une entreprise française"))
        #expect(Lookup.isAbout("film", "Le Lac est une comédie dramatique française écrite par A") && !Lookup.isAbout("film", "Le Lac est une pièce de théâtre, comédie en deux actes"))
        #expect(Lookup.saysKind("film", address: "https://fr.wikipedia.org/wiki/Avatar_(film,_2009)") && Lookup.saysKind("livre", address: "https://fr.wikipedia.org/wiki/Germinal_(roman)") && !Lookup.saysKind("film", address: "https://fr.wikipedia.org/wiki/Avatar"))
        let country = "Capitale\tLisbonne\nPopulation totale (2026[3])\t11 424 031 hab.\nMonnaie\tEuro[n 1] (EUR)"
        #expect(Lookup.stated("Population", in: country) == "11 424 031 hab." && Lookup.stated("Monnaie", in: country) == "Euro (EUR)")
    }

    @Test func theArticleBearsTheName() {
        #expect(!Lookup.isNamed("Germinal", address: "https://fr.wikipedia.org/wiki/Liste_des_monnaies_de_la_France") && Lookup.isNamed("Germinal", address: "https://fr.wikipedia.org/wiki/Germinal_(roman)"))
        #expect(Lookup.isNamed("Les Misérables", address: "https://fr.wikipedia.org/wiki/Les_Mis%C3%A9rables") && Lookup.namesake("Germinal", "livre") == "Germinal (roman)" && Lookup.namesake("Portugal", "pays") == nil)
        #expect(Lookup.wanted("Remplis ce tableau avec la capitale, la population et la monnaie de chaque pays, sur Wikipédia") == ["Capitale", "Population", "Monnaie"])
    }
}
