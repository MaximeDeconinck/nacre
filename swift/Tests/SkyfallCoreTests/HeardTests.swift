import Testing
@testable import SkyfallCore

@Suite struct HeardTests {
    @Test func hesitationsAndDoubledWordsGo() {
        for (heard, meant) in [
            ("euh lance lance les réglages", "lance les réglages"), ("il il me faudrait le calendrier", "il me faudrait le calendrier"),
            ("un hôtel pas cher à à strasbourg", "un hôtel pas cher à strasbourg"), ("douze fois euh fois quinze", "douze fois quinze"),
            ("tape euh cordialement julien", "tape cordialement julien"), ("va sur, euh, YouTube", "va sur, YouTube"),
            ("mets mets la vidéo", "mets la vidéo"), ("tape c'est très très beau beau", "tape c'est très très beau beau"),
            ("cherche Duran Duran", "cherche Duran Duran"), ("on se voit où nous nous sommes vus", "on se voit où nous nous sommes vus"),
            ("euh", "euh"), ("heureusement", "heureusement"), ("ouvre \"euh euh\"", "ouvre \"euh euh\""), ("Clique sur Cha Cha", "Clique sur Cha Cha"),
        ] { #expect(Heard.cleaned(heard) == meant) }
    }

    @Test func numbersInWords() {
        for (words, value) in [
            ("quinze", 15), ("deux cent vingt trois", 223), ("quatre vingt dix sept", 97), ("quatre vingts", 80), ("soixante et onze", 71),
            ("mille neuf cent quatre vingt quatre", 1984), ("vingt et un", 21), ("cent", 100), ("trois mille", 3000), ("dix sept", 17),
        ] { #expect(SpokenNumber.value(words.split(separator: " ").map(String.init)) == value, "\(words)") }
        #expect(SpokenNumber.value(["trois", "quatre"]) == nil)
        #expect(Arithmetic("douze fois quinze ça fait combien")?.answer.hasSuffix("180") == true)
        #expect(Arithmetic("combien font vingt-trois plus dix-neuf")?.answer.hasSuffix("42") == true)
    }

    private func first(_ task: String, front: FrontAppInfo? = nil, elements: [Element] = []) -> String {
        guard let step = Everyday.instant(task, elements: elements, front: front)?.steps.first else { return "" }
        switch step {
        case .openURL(let url, _): return url
        case .open(let app): return app.name
        case .press(let combo): return "\(combo)"
        case .type(let text, _): return text
        default: return "\(step)"
        }
    }

    @Test func wishesOpenWhatTheyName() {
        #expect(first("Amène-moi sur Marmiton").contains("marmiton.org"))
        #expect(first("J'ai envie d'écouter du Goldman").contains("youtube.com/results?search_query=Goldman"))
        #expect(first("Fais voir un itinéraire pour aller à Rennes en voiture").contains("destination=Rennes&travelmode=driving"))
        #expect(first("Où est né Teddy Riner ?").contains("google"))
        #expect(first("Elle est née quand, Simone Veil ?").contains("google"))
        #expect(first("Compare les prix des lave-vaisselle sur Boulanger").contains("Boulanger"))
        #expect(first("qu'est-ce que wikipédia dit sur napoléon").contains("wikipedia"))
        #expect(French.siteAddress("doctolibe")?.contains("doctolib.fr") == true)
    }

    @Test func aWishAboutThisScreenIsLeftToIt() {
        for task in ["J'aimerais voir la suite", "Je veux regarder cette vidéo", "Je voudrais avoir le prix", "Il me faut la facture", "Ajoute un article", "Note 5 étoiles"] {
            #expect(first(task) == "", "\(task)")
        }
    }

    @Test func pointingInFrench() {
        for task in ["Clique là", "clique ici", "Clique là-dessus", "Tu peux cliquer sur ce bouton ?"] { #expect(pointerRequest(task) == .click, "\(task)") }
        for task in ["C'est quoi ça ?", "c'est quoi ce bouton", "À quoi ça sert ?", "ça fait quoi ce truc", "À quoi sert cette icône ?"] { #expect(pointerRequest(task) == .describe, "\(task)") }
        for task in ["Clique sur Envoyer", "C'est quoi la capitale du Pérou", "À quoi sert un pare-feu ?", "Clique là où il y a le prix"] { #expect(pointerRequest(task) == nil, "\(task)") }
    }

    @Test func itsNameWakesIt() {
        #expect(afterWakePhrase("Dis Nacre, ouvre Safari") == "ouvre Safari")
        #expect(afterWakePhrase("Hey survol ouvre Notes") == "ouvre Notes")
        #expect(afterWakePhrase("Nacre, ouvre Safari", nameAlone: true) == "ouvre Safari")
        #expect(afterWakePhrase("L'avion survole la ville") == nil)
        #expect(afterWakePhrase("Dis surtout bonjour") == nil)
    }

    @Test func whatIsOnesOwnIsNotLookedUp() {
        for task in ["je ne veux plus que le site garde mon numéro de carte", "appuie sur le bouton Vérifier les citations", "zappe, chanson d'après", "le week-end à Lyon c'est mort, fais sauter le billet"] { #expect(!Reword.mayLookUp(task), "\(task)") }
        for task in ["balance-moi des vidéos de guitare", "J'aimerais en apprendre plus sur les volcans", "Il sort quand le nouveau Mario ?"] { #expect(Reword.mayLookUp(task), "\(task)") }
    }

    @Test func ordersThatSoundLikeAnotherWord() {
        for (heard, meant) in [
            ("Rempli ce formulaire avec ma facture d'électricité", "Remplis ce formulaire avec ma facture d'électricité"),
            ("joint mon CV à ce mail", "joins mon CV à ce mail"), ("Juin mon CV à ce mail", "Joins mon CV à ce mail"),
            ("Range ses fichiers", "Range ces fichiers"), ("Renomme ses fichiers selon leur contenu", "Renomme ces fichiers selon leur contenu"),
            ("Mais ce tableau dans Numbers", "Mets ce tableau dans Numbers"), ("Mais un minuteur de 12 minutes", "Mets un minuteur de 12 minutes"),
            ("Fait un tableau et mais le dans Numbers", "Fais un tableau et mets le dans Numbers"), ("Entour le prix de la lampe", "Entoure le prix de la lampe"),
            ("Baise le volume", "Baisse le volume"), ("Mais la fenêtre à gauche", "Mets la fenêtre à gauche"),
        ] { #expect(Heard.cleaned(heard) == meant) }
        // Left alone.
        for text in [
            "Mais le prix est trop haut sur cette page", "Mais la gare est où ?", "Écris je range ses fichiers et mais un mot", "Le formulaire rempli ce matin", "Juin 2026", "Ouvre ses messages",
            "Écris qu'il a fait un tableau", "En juin mon loyer augmente", "Mais non", "Le tour de France",
        ] { #expect(Heard.cleaned(text) == text) }
    }
}
