import Foundation
import Testing
@testable import SkyfallCore

/// The parts of ToolPick the code does; what d1 does is measured by
/// `skyfall bench route`.
@Suite struct ToolPickTests {
    @Test func whatTheMoneyWentTo() {
        #expect(ToolPick.spentOn("L'électricité m'a coûté combien cette année ?") == "électricité")
        #expect(ToolPick.spentOn("J'en ai eu pour combien chez le garagiste ?") == "garagiste")
        // The example of the "Comment ça marche" page, with a typed apostrophe.
        #expect(ToolPick.spentOn("J’en ai eu pour combien d’électricité cette année ?") == "électricité")
        #expect(ToolPick.spentOn("Ça fait quel budget, le chauffage ?") == "chauffage")
        #expect(ToolPick.spentOn("Je dépense combien en téléphone à peu près ?") == "téléphone")
        #expect(ToolPick.spentOn("Tu peux additionner tout ça") == nil || ToolPick.spentOn("Tu peux additionner tout ça") == "additionner")
    }

    @Test func theSameQuestionAgain() {
        #expect(ToolPick.next("Et la fibre ?") == "fibre")
        #expect(ToolPick.next("Et pour le dentiste") == "dentiste")
        #expect(ToolPick.next("Et chez le garagiste ?") == "garagiste")
        #expect(ToolPick.next("La fibre ?") == nil)
        #expect(ToolPick.next("Et maintenant range tous ces fichiers par thème") == nil)
    }

    @Test func whichEnd() {
        #expect(ToolPick.end("Quelle est la facture la plus chère ?") == .most)
        #expect(ToolPick.end("C'est laquelle la moins chère") == .least)
        #expect(ToolPick.end("La dernière en date, c'est laquelle ?") == .latest)
        #expect(ToolPick.end("C'est quoi le plus vieux papier là-dedans") == .oldest)
    }

    @Test func whenItWas() {
        let now = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 25))!
        #expect(ToolPick.when("L'électricité m'a coûté combien cette année ?", now: now) == Pile.When(year: 2026, month: nil))
        #expect(ToolPick.when("Et en mars ?", now: now) == Pile.When(year: 2026, month: 3))
        #expect(ToolPick.when("L'électricité m'a coûté combien ?", now: now) == nil)
    }

    @Test func forHowMany() {
        #expect(Recipe.people(in: "On sera six à table, adapte les quantités") == 6)
        #expect(Recipe.people(in: "Et si je le fais pour deux ?") == 2)
        #expect(Recipe.people(in: "Adapte la recette") == nil)
    }

    @Test func aDayOfTheWeek() {
        func said(_ text: String) -> String? {
            guard case .answer(let answer)? = Everyday.instant(text, elements: [], front: nil)?.steps.first else { return nil }
            return answer
        }
        #expect(said("Quel jour tombe le 14 juillet 2027 ?") == "C’est un mercredi : le mercredi 14 juillet 2027.")
        #expect(said("Le 1er mai 2027 tombe quel jour ?") == "C’est un samedi : le samedi 1er mai 2027.")
        #expect(said("Quel jour est le 31 juin 2027 ?") == nil)
        #expect(Arithmetic("Ça fait combien, 15 % de 84 ?")?.answer.contains("12,6") == true)
        #expect(said("Quel jour on est ?")?.hasPrefix("Nous sommes") == true)
    }
}

@Suite struct PaidAmountTests {
    @Test func whichFieldIsWhatWasPaid() {
        for label in ["Montant prélevé", "Montant total TTC", "Total à payer", "Montant de la facture"] { #expect(PaperForm.isWhatIsPaid(label), "\(label)") }
        for label in ["Montant du loyer", "Total des revenus", "Montant HT", "Abonnement"] { #expect(!PaperForm.isWhatIsPaid(label), "\(label)") }
    }
}

/// Words as a voice leaves them, from the blind day of 2026-12-25.
@Suite struct SaidLooselyTests {
    @Test func whatOnlyHoldsTheFloor() {
        #expect(Heard.cleaned("tiens remplis ça avec ma facture") == "remplis ça avec ma facture")
        #expect(Heard.cleaned("j'ai consommé combien de kilowattheures au fait") == "j'ai consommé combien de kilowattheures")
        #expect(Heard.cleaned("c'est combien déjà mon loyer") == "c'est combien mon loyer")
        #expect(Heard.cleaned("maintenant trouve moi ses chansons sur YouTube") == "trouve moi ses chansons sur YouTube")
        // Said for what they mean.
        #expect(Heard.cleaned("Ça veut dire quoi") == "Ça veut dire quoi")
        #expect(Heard.cleaned("Et le troisième mail, il dit quoi") == "Et le troisième mail, il dit quoi")
        #expect(Heard.cleaned("Et maintenant Teddy Riner") == "Et maintenant Teddy Riner")
        #expect(Heard.cleaned("Bon anniversaire Paul") == "Bon anniversaire Paul")
        #expect(Heard.cleaned("Écris tiens je suis là") == "Écris tiens je suis là")
        #expect(Heard.cleaned("Maintenant") == "Maintenant")
    }

    @Test func whatSoundsTheSame() {
        #expect(Heard.cleaned("tu peux m'entourer ça date de naissance").hasSuffix("sa date de naissance"))
        #expect(Heard.cleaned("le quel est le plus prêt de la gare") == "lequel est le plus près de la gare")
        #expect(Heard.cleaned("le 8 mai 2027 sa tombe quel jour") == "le 8 mai 2027 ça tombe quel jour")
        #expect(Heard.cleaned("entoure ça en rouge") == "entoure ça en rouge")
        #expect(Heard.cleaned("entoure sa date de naissance") == "entoure sa date de naissance")
        #expect(Heard.cleaned("cherche sa tombe") == "cherche sa tombe")
    }

    @Test func whoseItIs() {
        let brel = Conversation(request: "va voir Jacques Brel sur Wikipédia", answer: nil, at: 0)
        #expect(brel.complete("trouve moi ses chansons sur YouTube", now: 1_000)?.contains("chansons Jacques Brel sur YouTube") == true)
        #expect(Plainly.said("elle date de quand ma vidange") == "ma vidange date de quand")
        #expect(brel.complete("ma vidange date de quand", now: 1_000) == nil)
    }

    @Test func computedByTheCode() {
        func said(_ text: String) -> String? {
            switch Everyday.instant(text, elements: [], front: nil)?.steps.first { case .answer(let answer)?: answer; case .openURL(let url, _)?: url; default: nil }
        }
        #expect(said("quand il est 18h ici, il est quelle heure à Montréal ?")?.contains("12 h 00 à Montréal") == true)
        #expect(said("le 8 mai 2027 ça tombe quel jour")?.contains("samedi") == true)
        #expect(said("montre moi la route de Tours à Chambord")?.contains("origin=Tours&destination=Chambord") == true)
    }

    @Test func oneThingChangedInAText() {
        let text = "Est-ce que vous seriez disponible le dimanche 17 janvier ?"
        #expect(ToolPick.moment("finalement c'est samedi 16, change le jour", in: text).map { [$0.old, $0.new] } == ["dimanche 17", "samedi 16"])
        #expect(ToolPick.moment("mets plutôt le 3 février", in: text).map { [$0.old, $0.new] } == ["dimanche 17 janvier", "3 février"])
        #expect(ToolPick.moment("l'apéro est à 18 h 30 maintenant", in: "Vendredi 20 mars à 19 h dans la cour").map { [$0.old, $0.new] } == ["19 h", "18 h 30"])
        #expect(ToolPick.moment("on est au 4e étage", in: "Les Morin, 3e étage") == nil)
        func made(_ old: String, _ new: String, _ request: String) -> [String]? { ToolPick.change(from: "{\"avant\":\"\(old)\",\"apres\":\"\(new)\"}", request: request, text: text).map { [$0.old, $0.new] } }
        #expect(made("disponible", "libre", "mets libre plutôt que disponible") == ["disponible", "libre"])
        // Not in the text, or never said.
        #expect(made("occupé", "libre", "mets libre plutôt que disponible") == nil)
        #expect(made("disponible", "présent", "mets libre plutôt que disponible") == nil)
    }

    @Test func changingIsNoOpening() {
        #expect(French.parse("change le jour") == nil)
        #expect(French.parse("passe à Safari") != nil)
    }

    @Test func theLineThatSaysIt() {
        let papers = (0..<12).map { Paper(url: URL(fileURLWithPath: "/\($0).pdf"), text: $0 == 4 ? "Garage Perrin\nVidange et filtre 89 €" : "Facture \($0)\nTotal 12 €", picture: nil) }
        #expect(PaperSearch.lines(of: "ma vidange date de quand", in: papers) == [4: "Vidange et filtre 89 €"])
    }
}

/// From the second blind day.
@Suite struct SecondDayTests {
    @Test func aQuestionOrdersNothing() {
        for text in ["J'ai emménagé quand dans mon appart de maintenant", "C'est quoi mon loyer ?", "Lequel est le moins cher ?"] { #expect(ToolPick.onlyAsks(text), "\(text)") }
        for text in ["Envoie le dossier quand tu veux", "Ouvre celui qui coûte combien", "Reviens sur celui qui a la meilleure note"] { #expect(!ToolPick.onlyAsks(text), "\(text)") }
    }

    @Test func whoIsMeant() {
        let veil = Conversation(request: "va sur la page Wikipédia de Simone Veil", answer: nil, at: 0)
        #expect(veil.subject == "Simone Veil")
        #expect(veil.complete("et son mari, il s'appelait comment ?", now: 1_000) == "Le mari de Simone Veil s'appelait comment ?")
        #expect(veil.complete("trouve des vidéos d'elle sur YouTube", now: 1_000) == "trouve des vidéos de Simone Veil sur YouTube")
    }

    @Test func theTabWithThatName() {
        let titles = ["Hôtel des Capucins", "Hôtel du Quai Rouge", "Maison Garonne", "Le Petit Chartrons"]
        #expect(OpenTabs.named(in: "deux nuits à la Maison Garonne, ça revient à quel prix", titles: titles, front: titles[0]) == 2)
        #expect(OpenTabs.named(in: "deux nuits ici ça revient à combien", titles: titles, front: titles[0]) == nil)
        #expect(OpenTabs.named(in: "Le Petit Chartrons a la meilleure note", titles: titles, front: nil) == 3)
    }

    @Test func whatACompareSays() {
        #expect(Pile.compares("quel écart de prix entre le plus cher et le moins cher"))
        #expect(!Pile.compares("Y en a un qui veut un acompte ? ça ferait combien"))
        #expect(ToolPick.spentOn("dentiste plus lunettes, j'en suis à combien cet année") == "dentiste plus lunettes")
        #expect(French.parse("refais la lettre avec tu") == nil)
        #expect(French.parse("refais") != nil)
    }
}

/// From the third blind day.
@Suite struct ThirdDayTests {
    @Test func sheIsNamedAfter() {
        let trip = Conversation(request: "j'embarque à quelle heure pour Lisbonne", answer: "À 8 h 40.", at: 0)
        #expect(trip.complete("elle est où la photo du perroquet", now: 1_000) == nil)
        let museum = Conversation(request: "va sur la page Wikipédia de Simone Veil", answer: nil, at: 0)
        #expect(museum.complete("elle est née où ?", now: 1_000) == "Simone Veil est née où ?")
    }

    @Test func partOfWhatIsTheirs() {
        let funes = Conversation(request: "trouve-moi la page de Louis de Funès", answer: nil, at: 0)
        #expect(funes.complete("cherche des extraits de ses films sur YouTube", now: 1_000) == "cherche des extraits de films Louis de Funès sur YouTube")
    }

    @Test func heardOrTypedWrong() {
        #expect(Heard.cleaned("en cadre moi le prix du bois") == "encadre moi le prix du bois")
        #expect(Heard.cleaned("faut donner un à compte à un des trois ?").contains("un acompte à un des trois"))
        #expect(Heard.cleaned("et sur YouTube, y aurait pas des extraits de ses films ?") == "cherche des extraits de ses films sur YouTube")
    }

    @Test func movedWithoutAModel() {
        let letter = "Cher Paul, je t'attends dimanche 17 janvier à midi."
        #expect(ToolPick.moved("finalement décale au dimanche 24, je suis pas là le 17", in: letter)?.new == "dimanche 24")
        #expect(ToolPick.moved("c'est quoi le dimanche 24", in: letter) == nil)
    }

    @Test func thePaperAfterWith() {
        #expect(ToolPick.with("j'ai la flemme, complète tout ça avec ma dernière facture d'élec")?.contains("électricité") == true)
        #expect(ToolPick.with("tu peux tout remplir avec les papiers que j'ai dans mon dossier ?") == nil)
        #expect(ToolPick.spentOn("toutes ces factures mises bout à bout, ça fait combien") == nil)
    }

    @Test func oneOfTheTabs() {
        #expect(ToolPick.meansOneOfThem("y en a où le petit déj est compris dans le prix ?"))
        #expect(!ToolPick.meansOneOfThem("il ferme à quelle heure le musée ?"))
        #expect(ToolPick.wantsToldOnly("fais-moi le calcul pour les deux nuits au Petit Chartrons"))
        #expect(!ToolPick.wantsToldOnly("envoie le total à Paul"))
    }

    @Test func severalInTheBasket() {
        #expect(Pilot.parts("mets le vase et deux bougies dans mon panier") == ["mets le vase dans mon panier", "mets 1 bougie dans mon panier", "mets 1 bougie dans mon panier"])
        #expect(Pilot.parts("Mets la bougie et aussi le vase dans le panier").last == "Mets le vase dans le panier")
    }

    @Test func foreignMeasures() {
        guard case .answer(let said)? = Daily.read(Everyday.Said("ma recette dit 350 Fahrenheit, ça fait quoi chez nous"), now: Date()) else { Issue.record("no answer"); return }
        #expect(said.contains("176"))
    }
}

@Suite struct OneByOneTests {
    @Test func theLineThatSpeaksOfIt() {
        let quotes = ["Toitures Marchand\nDélai : 3 semaines.\nAcompte à la commande : 30 %.", "Couverture Loiseau\nDélai de réalisation : 12 jours.", "Les Artisans du Toit\nSans acompte."]
        #expect(OneByOne.lines("faut donner un acompte à un des trois ?", quotes) == ["Acompte à la commande : 30 %.", nil, "Sans acompte."])
        let hotels = ["Petit déjeuner compris\nÀ 400 m de la gare Saint-Jean", "Petit déjeuner 11 €\nÀ 1,2 km de la gare Saint-Jean"]
        #expect(OneByOne.lines("y en a où le petit déj est compris dans le prix ?", hotels) == ["Petit déjeuner compris", "Petit déjeuner 11 €"])
    }

    @Test func comparedByTheCode() {
        #expect(OneByOne.measure("À 1,2 km de la gare")! == (1200, "m"))
        #expect(OneByOne.measure("À 400 m de la gare")! == (400, "m"))
        #expect(OneByOne.measure("2 semaines")!.value > OneByOne.measure("12 jours")!.value)
        #expect(OneByOne.wantsLeast("va sur l'onglet de celui qu'est le plus près de la gare") == true)
        #expect(OneByOne.wantsLeast("celui qui a la meilleure note") == false)
        #expect(OneByOne.wantsLeast("y en a un qui veut un acompte ?") == nil)
    }

    @Test func namesNoBill() {
        #expect(ToolPick.saysNothing("toutes les factures"))
        #expect(!ToolPick.saysNothing("le vélo"))
        #expect(Conversation(request: "trouve-moi la page de Louis de Funès", answer: nil, at: 0).complete("il avait quel âge quand il est mort", now: 1_000)?.hasPrefix("Louis de Funès avait") == true)
    }
}

/// From the fourth blind day.
@Suite struct FourthDayTests {
    @Test func aBillSharedAndSharedAgain() {
        guard case .answer(let said)? = Daily.read(Everyday.Said("l'addition fait 163 euros 80, on est sept, ça fait combien chacun"), now: Date()) else { Issue.record("no answer"); return }
        #expect(said.contains("23,40"))
        let bill = Conversation(request: "l'addition fait 163 euros 80, on est sept, ça fait combien chacun", answer: said, at: 0)
        #expect(bill.complete("et si on est que six ?", now: 1_000) == "l'addition fait 163 euros 80, on est six, ça fait combien chacun")
    }

    @Test func whatAQuestionMayPress() {
        func made(_ role: String, _ label: String) -> Element { Element(id: "1", role: role, label: label, x: 0, y: 0, width: 80, height: 20, enabled: true) }
        for (role, label) in [("AXLink", "Livraison"), ("AXButton", "Semaine suivante"), ("AXRow", "Message de Sonia")] { #expect(ToolPick.mayPress(made(role, label)), "\(label)") }
        for (role, label) in [("AXButton", "Répondre"), ("AXButton", "Envoyer mon dossier"), ("AXLink", "Supprimer mon compte"), ("AXTextField", "Salaire net mensuel"), ("AXHeading", "Votre dossier")] { #expect(!ToolPick.mayPress(made(role, label)), "\(label)") }
    }

    @Test func theThingThenTheOrder() {
        #expect(Heard.cleaned("le bouton pour répondre, entoure-le, je le vois pas") == "entoure le bouton pour répondre")
        #expect(Heard.cleaned("et le plus chair c'est quoi").contains("plus cher"))
    }

    @Test func whichBill() {
        #expect(ToolPick.billFor("c'est quel mois que j'ai eu la plus grosse facture d'électricité") == "électricité")
        #expect(ToolPick.billFor("la facture internet la plus récente, tu peux l'afficher") == "internet")
        #expect(ToolPick.billFor("la facture la plus chère") == nil)
        #expect(ToolPick.wantsItOpen("ouvre le moins cher des trois"))
        #expect(!ToolPick.wantsItOpen("c'est lequel le moins cher"))
    }

    @Test func twoTabsByName() {
        let titles = ["Hôtel des Capucins", "Hôtel du Quai Rouge", "Maison Garonne", "Le Petit Chartrons"]
        #expect(OpenTabs.allNamed(in: "le Quai Rouge, il est plus cher que les Capucins de combien par nuit", titles: titles) == [0, 1])
        #expect(ToolPick.meansOneOfThem("bon, passe sur l'hôtel qu'a la meilleure note"))
        #expect(!ToolPick.meansOneOfThem("passe sur la page d'accueil"))
    }

    @Test func whatFitsTheBudget() {
        let page = "Théière en fonte\n49 €\nLampe de bureau\n35 €\nVase bleu\n28 €\nBougie à la figue\n16 €"
        let table = PictureText.Table(rows: [["Article", "Prix"], ["Théière en fonte", "49 €"], ["Lampe de bureau", "35 €"], ["Vase bleu", "28 €"], ["Bougie à la figue", "16 €"]])
        #expect(Counting.budget("j'ai 30 euros max, je peux offrir quoi") == 30)
        #expect(Counting.budget("mets-moi un rappel pour payer 30 euros") == nil)
        #expect(Counting.within("y a quoi à moins de trente euros", page: { page }, table: { _, _ in table }) == "À 30 € ou moins : « Bougie à la figue », 16 € ; « Vase bleu », 28 €.")
        #expect(Counting.within("j'ai 10 € max, je peux offrir quoi", page: { page }, table: { _, _ in table })?.hasPrefix("Rien à 10 €") == true)
    }

    @Test func inThreeTimes() {
        let bill = "Facture\nTotal HT 675,00 €\nTVA 67,50 €\nTotal TTC 742,50 €"
        #expect(Counting.instalments("si je le règle en trois foi, ça fait combien à chaque échéance", page: { bill })?.contains("247,50") == true)
        #expect(Counting.instalments("il est venu en trois fois", page: { bill }) == nil)
    }

    @Test func theWeekEnd() {
        guard case .answer(let said)? = Everyday.instant("le 8 mai 2027 ça tombe un week-end ?", elements: [], front: nil)?.steps.first else { Issue.record("no answer"); return }
        #expect(said.contains("samedi"))
    }
}

/// From the fifth blind day.
@Suite struct FifthDayTests {
    @Test func heardOneWayForAnother() {
        #expect(Heard.cleaned("et du coût, en fromage râpé ?") == "et en fromage râpé ?")
        #expect(Heard.cleaned("le détail du coût, c'est où") == "le détail du coût, c'est où")
        #expect(Heard.cleaned("vas-y mets-moi les deux dans le panier, la théière et la bougie") == "mets-moi la théière et la bougie dans le panier")
        #expect(Pilot.parts("mets-moi la théière et la bougie dans le panier").count == 2)
        #expect(Heard.cleaned("mets les deux fenêtres côte à côte") == "mets les deux fenêtres côte à côte")
    }

    @Test func fahrenheitIsNeverWanted() {
        guard case .answer(let said)? = Daily.read(Everyday.Said("ma recette américaine dit 350 Fahrenheit, je mets le four à combien moi"), now: Date()) else { Issue.record("no answer"); return }
        #expect(said.contains("176"))
    }

    @Test func aDayInTwoGoes() {
        let letter = "Bonjour Paul,\n\nMerci pour samedi. Tu viens le dimanche 17 janvier ?\n\nCamille"
        #expect(ToolPick.moved("finalement décale au dimanche d'après, le 24", in: letter)! == ("dimanche 17", "dimanche 24"))
    }

    @Test func theGreetingMakesWay() {
        let letter = "Bonjour Paul,\n\nMerci pour samedi.\n\nCamille"
        for said in ["au début mets Cher Paul, ça fait moins froid", "commence plutôt par cher Paul", "mets au début Cher Paul"] { #expect(ToolPick.greeting(said, in: letter)! == ("Bonjour Paul", "Cher Paul"), "\(said)") }
        #expect(ToolPick.greeting("au début mets la date", in: letter) == nil)
        #expect(ToolPick.greeting("au début mets Cher Paul", in: "Compte rendu\nBonjour à tous") == nil)
        #expect(ToolPick.greeting("dis bonjour à Paul", in: letter) == nil)
    }

    @Test func anotherPaperThanTheLast() {
        let boiler = "Lefort Plomberie. Remplacement du circulateur de la chaudière, solde 849,90 €. Garantie 2 ans"
        #expect(!ToolPick.isStillAbout(boiler, "et le garage, c'est quoi qu'il m'a changé sur la voiture"))
        #expect(!ToolPick.isStillAbout(boiler, "et niveau garantie, c'est qui le mieux"))
        #expect(ToolPick.isStillAbout(boiler, "et ils me prennent combien par mois ?"))
        #expect(ToolPick.isStillAbout(boiler, "et la chaudière, elle est garantie combien de temps ?"))
    }

    @Test func thingsOfTheShopAddedUp() {
        let page = "La Maison claire\nLivraison sous trois jours\nThéière en fonte\n49 €\nAjouter au panier\nBougie à la figue\n16 €\nAjouter au panier\nVase bleu\n32 €\nLampe de bureau 58,50 €\nPanier : 0 €"
        func told(_ said: String) -> String? { Counting.basket(said, page: { page })?.replacingOccurrences(of: "\u{202F}", with: " ") }
        #expect(told("la théière avec la bougie, j'en aurais pour combien")?.hasPrefix("65 €") == true)
        #expect(told("deux bougies et le vase, ça fait combien")?.hasPrefix("64 €") == true)
        #expect(told("la lampe plus la théière ça me fait combien")?.hasPrefix("107,50 €") == true)
        #expect(told("elle coûte combien la théière") == nil)
        #expect(told("mets la théière et la bougie dans le panier") == nil)
        let two = page + "\nBougie au cèdre\n18 €"
        #expect(Counting.basket("la théière et la bougie, ça fait combien", page: { two }) == nil)
        #expect(Counting.basket("la théière et la bougie au cèdre, ça fait combien", page: { two })?.contains("cèdre") == true)
    }

    @Test func aPageByItsPrice() {
        #expect(OpenTabs.pricedAt("montre-moi plutôt celui à 94 euros") == 94)
        #expect(OpenTabs.pricedAt("remets l'hôtel à quatre-vingt-quatorze euros") == 94)
        #expect(OpenTabs.pricedAt("c'est lequel à 94 euros") == nil)
        #expect(OpenTabs.pricedAt("mets un rappel pour payer 94 euros") == nil)
        #expect(OpenTabs.withPrice(94, in: ["Capucins 79 €", "Garonne, 94 € la nuit", "Quai Rouge 112 €"]) == 1)
        #expect(OpenTabs.withPrice(94, in: ["94 €", "Garonne, 94 € la nuit"]) == nil)
    }

    @Test func someOfTheFields() {
        let first = PaperForm.part("remplis que le fournisseur et la période, regarde ma dernière facture d'électricité")
        #expect(first?.only == "le fournisseur et la période" && first?.words == "ma dernière facture d'électricité" && first?.isStrict == true)
        let second = PaperForm.part("complète juste le premier bloc, nom, adresse et compagnie, tu trouveras tout dans mes papiers")
        #expect(second?.only == "le premier bloc, nom, adresse et compagnie" && second?.words == "mes papiers")
        #expect(PaperForm.part("remplis ce formulaire avec ma facture d'électricité") == nil)
        #expect(PaperForm.part("remplis tout avec mes papiers") == nil)
        func element(_ role: String, _ label: String, _ y: Double) -> Element { Element(id: "\(label)-\(y)", role: role, label: label, x: 0, y: y, width: 100, height: 20, enabled: true) }
        let form = [element("AXHeading", "Vous", 0), element("AXTextField", "Nom", 30), element("AXTextField", "Adresse actuelle", 60), element("AXHeading", "Votre travail", 90), element("AXTextField", "Employeur", 120), element("AXTextField", "Période de la facture", 150)]
        #expect(PaperForm.chosen("le premier bloc, nom, adresse et compagnie", in: form) == ["Nom", "Adresse actuelle"])
        #expect(PaperForm.chosen("la partie travail", in: form) == ["Employeur", "Période de la facture"])
        #expect(PaperForm.chosen("l'employeur et la période", in: form) == ["Employeur", "Période de la facture"])
        #expect(PaperForm.chosen("le numéro de sécu", in: form) == nil)
    }

    @Test func aDraftForWhoWrote() {
        #expect(FieldTask.read("fais-moi un petit brouillon pour lui dire que c'est 640 euros, mais envoie rien", place: .mail)?.kind == .reply)
        #expect(FieldTask.read("fais-moi un brouillon pour Paul", place: .mail)?.kind == .mail)
    }

    @Test func whenTheDishIsReady() {
        let page = "Gratin\nPréparation : 15 min, cuisson : 30 min\nIngrédients pour 4 personnes\n4 pommes de terre\nplongez-les 15 minutes dans le lait, puis au four à 180 °C"
        func told(_ said: String, _ page: String = page) -> String? { Recipe.ready(said, page: { page }) }
        #expect(told("si je m'y mets à 19 heures, ça sort du four à quelle heure")?.hasPrefix("Vers 19 h 45") == true)
        #expect(told("je l'enfourne à 19 h 30, c'est prêt quand")?.hasPrefix("Vers 20 h :") == true)
        #expect(told("pour manger à vingt heures, je commence à quelle heure")?.hasPrefix("Commence vers 19 h 15") == true)
        #expect(told("je commence à 18h, c'est cuit à quelle heure", "Temps total : 2 h Préparation : 20 min Repos : - Cuisson : 1 h 30")?.hasPrefix("Vers 19 h 50") == true)
        #expect(told("le film commence à 20 heures, il finit à quelle heure", "Séance de 20 h, durée 1 h 52") == nil)
        #expect(told("ça cuit combien de temps") == nil)
        #expect(Eyes.wouldReckon("si je pars à 19 heures, j'arrive à quelle heure") && !Eyes.wouldReckon("il est quelle heure sur cette photo"))
    }

    @Test func waterIsNotThePlumber() throws {
        var sort = [Double](repeating: 0.01, count: 11)
        (sort[6], sort[1]) = (0.9, 0.03)
        #expect(try !Pile.isFor("eau", paper: "Lefort Plomberie, fuite d'eau", sort: sort, model: Silent()))
    }
}

private final class Silent: ChoosingModel, @unchecked Sendable {
    var name: String { "silent" }
    func ensureReady() throws -> Double { 0 }
    var loadMs: Double { 0 }
    func prepare(_ elements: [ModelElement]) throws -> Double { 0 }
    func decide(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision { ModelDecision(index: nil, p: 0) }
    func ground(image: URL, target: String) throws -> GroundPoint { throw SkyfallError("no picture") }
    func choose(_ question: String, about state: String, options: [String], none: String) throws -> (index: Int?, p: Double) { (nil, 0) }
}
