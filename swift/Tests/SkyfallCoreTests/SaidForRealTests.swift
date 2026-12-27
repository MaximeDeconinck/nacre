import Foundation
import Testing
@testable import SkyfallCore

/// Requests that went wrong on a real Mac, in the words they were heard in.
@Suite struct SaidForRealTests {
    let nadal = FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari", title: "Rafael Nadal — Wikipédia")

    private func url(_ said: String, elements: [Element] = []) -> String? {
        guard case .openURL(let url, _)? = Everyday.instant(said, elements: elements, front: FrontAppInfo(name: "Finder", bundleId: "com.apple.finder"))?.steps.first else { return nil }
        return url
    }

    @Test func aNameOnASite() {
        #expect(url("Va sur Rafael Nadal sur Wikipédia") == "https://fr.wikipedia.org/w/index.php?go=Go&search=Rafael%20Nadal")
        #expect(url("Ouvre Marie Curie sur Wikipédia") == "https://fr.wikipedia.org/w/index.php?go=Go&search=Marie%20Curie")
        #expect(url("Va sur Squeezie sur YouTube") == "https://www.youtube.com/results?search_query=Squeezie")
        #expect(KnownSite.wikipedia.address(of: "Rafael Nadal sur Wikipédia") == KnownSite.wikipedia.address(of: "Rafael Nadal"))
        #expect(KnownSite.google.address(of: "article sur Wikipédia")?.hasSuffix("article%20sur%20Wikip%C3%A9dia") == true)
        // Places of a site and other sites are no names.
        for said in ["Va sur mon profil sur Twitter", "Va sur YouTube sur Google", "Ouvre un nouvel onglet sur Wikipédia"] { #expect(url(said)?.contains("search") != true, "\(said)") }
    }

    @Test func theNameSaidLast() {
        #expect(Plainly.said("Il est né quand Rafael Nadal") == "Rafael Nadal est né quand")
        #expect(Plainly.said("Elle a quel âge, Céline Dion ?") == "Céline Dion a quel âge")
        #expect(Plainly.said("Il mesure combien Teddy Riner") == "Teddy Riner mesure combien")
        for said in ["Il est où Partager", "Il est quelle heure à Tokyo", "Il est né quand", "Il fait quel temps à Paris"] { #expect(Plainly.nameFirst(said) == nil, "\(said)") }
        // Not "Rafael Nadal est né quand Rafael Nadal", nor a subject "quand Rafael Nadal".
        let before = Conversation(request: "Cherche Rafael Nadal", answer: nil, at: 0)
        #expect(before.complete("Il est né quand Rafael Nadal", now: 1_000, title: "Rafael Nadal — Wikipédia") == nil)
        #expect(before.complete("Il est né quand", now: 1_000, title: "Rafael Nadal — Wikipédia") == "Rafael Nadal est né quand")
        #expect(Conversation.subject(of: "Il est né quand Rafael Nadal") == "Rafael Nadal")
        #expect(Conversation.subject(of: "Rafael Nadal est né quand") == "Rafael Nadal")
        // Whole words: "ffiche-moi France Info" and "our Lyon" once.
        #expect(Conversation.subject(of: "Affiche-moi France Info") == "France Info")
        #expect(Conversation.subject(of: "Affiche mon billet pour Lyon") == "Lyon")
        #expect(Conversation.subject(of: "Attends, plutôt la page Wikipédia de Céline Dion") == "Céline Dion")
        #expect(Conversation.subject(of: "comment est mort Pierre Curie ?") == "Pierre Curie")
    }

    /// What is asked is answered, never carried elsewhere.
    @Test func aQuestionTakesNothing() {
        for said in ["Rafael Nadal est né quand", "Rafael Nadal est né quand Rafael Nadal", "Le musée ferme à quelle heure le dimanche", "Ils ont payé combien pour la maison"] {
            #expect(Relay.isAsked(said) && !Relay.mayBeAny(said) && !Relay.mayTake(said), "\(said)")
        }
        for said in ["Mets l'adresse du restaurant dans Plans", "Envoie l'adresse à Paul", "Regarde combien coûte ce vol et note-le", "Il est à combien aujourd'hui, l'aspi ? Mets le prix dans ma note Électroménager",
            "Dis, le jour où ils vont me prélever l'électricité, tu pourrais l'inscrire dans mon agenda ?", "J'ai un mariage samedi, cherche sur Google comment faire un nœud de cravate"] { #expect(!Relay.isAsked(said), "\(said)") }
    }

    @Test func circled() {
        #expect(Drawing.read(Heard.cleaned("Entour sa date de naissance"))?.target == .named("sa date de naissance"))
        #expect(Heard.cleaned("Entour ses mots") == "Entoure ses mots")
    }

    @Test func aTabInFullScreen() {
        func steps(_ said: String, _ elements: [Element] = []) -> [String] {
            (Everyday.instant(said, elements: elements, front: nadal)?.steps ?? []).map {
                switch $0 {
                case .press(let combo): combo.keys
                case .click(let element, _, _): "click " + element.label
                case .answer: "answer"
                default: "other"
                }
            }
        }
        let whole = KeyCombo(machine: "cmd+ctrl+f")!.keys
        #expect(steps("Mets l'onglet Wikipédia en plein écran") == [whole])
        let tab = Element(id: "t", role: "AXRadioButton", label: "Accueil - YouTube", x: 200, y: 40, width: 180, height: 28, enabled: true)
        #expect(steps("Mets l'onglet YouTube en plein écran", [tab]) == ["click Accueil - YouTube", whole])
        #expect(steps("Mets l'onglet Deezer en plein écran", [tab]) == ["answer"])
    }

    @Test func fromTheDaysBefore() {
        // "Ça" is what was spoken of, and never the word looked for.
        let before = Conversation(request: "Cherche Rafael Nadal", answer: nil, at: 0)
        #expect(before.complete("Cherche ça sur YouTube", now: 1_000, title: nil) == "Cherche Rafael Nadal sur YouTube")
        #expect(url("Cherche ça sur YouTube") == nil)
        #expect(url("Il est né où") == nil)
        #expect(French.siteInTab("Ouvre YouTube dans ce même onglet")?.isThisOne == true)
        #expect(!Relay.mayTake("Va sur YouTube dans ce même onglet"))
        #expect(Lesson.read("Comment ouvrir un nouvel onglet sur Safari ?") == "ouvrir un nouvel onglet")
        for said in ["Comment faire un nœud de cravate ?", "Comment aller à Rennes ?", "Comment ça marche ?", "Comment ouvrir un compte bancaire ?"] { #expect(Lesson.read(said) == nil, "\(said)") }
        #expect(Drawing.read("Dessine un petit :-)")?.shape == Drawing.read("Dessine un petit smiley")?.shape)
        #expect(url("Combien de temps entre ma position et Paris ?")?.contains("maps/dir/?api=1&destination=Paris") == true)
        #expect(url("Combien de temps pour aller à Rennes")?.contains("destination=Rennes") == true)
        #expect(url("Combien de temps il faut pour aller à Lyon en train")?.hasSuffix("destination=Lyon&travelmode=transit") == true)
        // The writer speaks for the person, never of what it cannot do.
        #expect(FieldTask.text(from: "Bonjour,\n\nJe suis désolé, je ne peux pas accéder à mon email via Safari. Pourriez-vous me fournir le contenu du message ?\n\nCordialement") == nil)
        #expect(FieldTask.text(from: "Bonjour,\n\nJe ne peux pas venir samedi.\n\nBonne journée") != nil)
    }

    @Test func oneSpokenOf() {
        let before = Conversation(request: "Il est né quand Rafael Nadal", answer: "Le 3 juin 1986", at: 0)
        #expect(before.owned("sa date de naissance") == "la date de naissance de Rafael Nadal")
        #expect(before.owned("ses titres") == "les titres de Rafael Nadal")
        #expect(before.owned("son âge") == "l'âge de Rafael Nadal")
        #expect(before.owned("le total") == "le total")
        // A rule knows these: no model is asked first.
        for said in ["Va sur Rafael Nadal sur Wikipédia", "Mets l'onglet Wikipédia en plein écran"] { #expect(!Relay.mayTake(said), "\(said)") }
        for said in ["Ouvre l'adresse du restaurant dans Plans", "Mets le numéro de Paul dans Notes"] { #expect(Relay.mayTake(said), "\(said)") }
    }
}
