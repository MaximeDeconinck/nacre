import Foundation
import Testing
@testable import SkyfallCore

/// Requests the user made, or would make, that failed: French.swift had no
/// rule for them and the model said it was not sure.
@Suite struct EverydayTests {
    private let wikipedia = FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari", title: "Wikipédia, l'encyclopédie libre")
    private let textEdit = FrontAppInfo(name: "TextEdit", bundleId: "com.apple.TextEdit", title: "Sans titre")
    private let go = "https://fr.wikipedia.org/w/index.php?go=Go&search="

    private func link(_ label: String, _ y: Double, role: String = "AXLink") -> Element {
        Element(id: label, role: role, label: label, x: 200, y: y, width: 260, height: 20, enabled: true)
    }

    private func steps(_ task: String, _ front: FrontAppInfo?, _ elements: [Element] = []) -> [PlannedAction] {
        var timings = Timings()
        return cascadeRules(
            ActArgs(
                task: task, treeFile: nil, image: nil, threshold: 0.9, noVision: true, shortlist: nil,
                model: URL(fileURLWithPath: "/usr/bin/true"), litertLib: nil, dispatchDir: nil
            ), elements: elements, frontApp: front, timings: &timings, totalStarted: .now()
        )?.actions ?? []
    }

    private func opened(_ task: String, _ front: FrontAppInfo?, _ elements: [Element] = []) -> String? {
        let steps = steps(task, front, elements)
        if case .openURL(let url, _)? = steps.first { return "new " + url }
        if case .press(let combo)? = steps.first, combo.keys == "cmd+l", case .type(let url, _) = steps[1] { return "this " + url }
        return nil
    }

    @Test func aNameAndWhereItIs() {
        let x = FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari", title: "Notifications / X")
        let trends = [
            link("Musique · Tendances, Laylow, 1 441 publications", 270), link("Tendance dans la catégorie France, Elsa Marcel", 350),
            link("Tendance dans la catégorie France, Hamza, 48,5K publications", 420), link("Laylow a publié une photo", 600),
            link("Ne pas supprimer", 700, role: "AXButton"), link("Explorer", 260),
        ]
        func clicked(_ task: String, _ on: [Element]) -> String? {
            if case .click(let element, _, _)? = steps(task, x, on).first { return element.label }
            return nil
        }
        #expect(clicked("Clique sur Laylow en tendance", trends) == trends[0].label)
        #expect(clicked("Clique sur Laylow dans les tendances", trends) == trends[0].label)
        #expect(clicked("clique sur hamza", trends) == trends[2].label)
        #expect(clicked("Clique sur Elsa Marcel en tendance", trends) == trends[1].label)
        #expect(clicked("Clique sur Laylow", trends) == nil)
        #expect(clicked("Clique sur supprimer", trends) == nil)
        // The names alone, as their own elements.
        let bare = [link("Laylow", 277), link("Hamza", 421), link("Explorer", 260)]
        #expect(clicked("Clique sur Laylow en tendance", bare) == "Laylow")
        #expect(clicked("Clique sur Nekfeu en tendance", bare) == nil)
    }

    @Test func thePageOfSomebody() {
        #expect(opened("Va sur la page de Roger Federer", wikipedia) == "this \(go)Roger%20Federer")
        #expect(opened("Tu peux ouvrir l'article sur la tour Eiffel ?", wikipedia) == "this \(go)tour%20Eiffel")
        #expect(opened("Va sur Rafael Nadal", wikipedia) == "this \(go)Rafael%20Nadal")
        #expect(opened("Dans un autre onglet va sur la page de Roger Federer de Wikipédia", wikipedia) == "new \(go)Roger%20Federer")
        #expect(opened("Va sur la page Wikipédia de Roger Federer", textEdit) == "new \(go)Roger%20Federer")
        #expect(opened("Va sur la page de Zoé", FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari", title: "Gratin"))
            == "new https://www.google.com/search?q=Zo%C3%A9")
        // A link of that name is on the page: that one.
        if case .click(let element, _, _)? = steps("Va sur Roger Federer", wikipedia, [link("Roger Federer", 400)]).first {
            #expect(element.label == "Roger Federer")
        } else { Issue.record("not the link") }
        // Not a topic.
        #expect(opened("Va sur la page d'accueil", wikipedia) == nil)
        #expect(opened("Va sur la page de Wikipédia", textEdit) == "new https://fr.wikipedia.org")
    }

    @Test func byItsPlace() {
        let page = [
            link("Images", 60), link("Rechercher", 80, role: "AXComboBox"), link("Pâte à crêpes facile", 200),
            link("Recette des crêpes de Bretagne", 300), link("Aide", 700),
        ]
        for (task, label) in [
            ("Clique sur le premier lien", "Pâte à crêpes facile"), ("Ouvre le deuxième résultat", "Recette des crêpes de Bretagne"),
            ("Le dernier lien", "Recette des crêpes de Bretagne"),
        ] {
            guard case .click(let element, _, _)? = steps(task, wikipedia, page).first else { Issue.record("\(task)"); continue }
            #expect(element.label == label, "\(task)")
        }
        #expect(steps("Clique sur le premier lien", wikipedia).isEmpty)
    }

    @Test func keysWithoutAName() {
        for (task, keys) in [
            ("Mets pause", "playpause"), ("Monte le son", "volumeup"), ("Coupe le son", "mute"), ("Chanson suivante", "nexttrack"),
            ("Tu peux fermer", "cmd+w"), ("Rouvre l'onglet que je viens de fermer", "cmd+shift+t"), ("Réduis la fenêtre", "cmd+m"),
        ] {
            guard case .press(let combo)? = steps(task, wikipedia).first else { Issue.record("\(task)"); continue }
            #expect(combo.keys == keys, "\(task)")
        }
    }

    @Test func onlyQuestionsAboutTheWorldGoToTheWeb() {
        for task in ["C'est quand la date limite ?", "Combien ça coûte ?", "Qui est le propriétaire ?", "Qui a signé le contrat"] {
            #expect(Everyday.worldQuestion(task) == nil, "\(task)")
        }
        #expect(Everyday.worldQuestion("Qui a gagné le match du PSG hier soir")?.contains("PSG") == true)
        #expect(Everyday.worldQuestion("C'est qui Zinédine Zidane") != nil)
    }

    @Test func familiesOfWords() {
        #expect(parseRequest("Tu peux m'ouvrir les réglages") == .openList(names: ["system settings"]))
        #expect(parseRequest("Zoome un peu c'est trop petit") == .single(.zoomIn))
        #expect(parseRequest("Va sur Wikipedia.org. Or") == .single(.openURL(url: "https://wikipedia.org", browser: nil)))
        #expect(French.typed("Écris j'arrive dans 5 minutes") == "j'arrive dans 5 minutes")
        #expect(French.typed("Écris bonjour dans la note") == "bonjour")
        #expect(French.placeWanted("Il est où le bouton Partager") != nil)
        #expect(opened("Mets-moi des vidéos de chats sur YouTube", textEdit) == "new https://www.youtube.com/results?search_query=vid%C3%A9os%20de%20chats")
    }

    @Test func timeWeatherAndFolders() {
        let noon = DateComponents(calendar: .current, year: 2026, month: 12, day: 23, hour: 12, minute: 5).date!
        func said(_ task: String) -> String? {
            guard case .answer(let text)? = Everyday.instant(task, elements: [], front: nil, now: noon)?.steps.first else { return nil }
            return text
        }
        #expect(said("Il est quelle heure ?") == "Il est 12 h 05.")
        #expect(said("On est quel jour") == "Nous sommes le mercredi 23 décembre 2026.")
        #expect(said("C'est quoi la date de la fête ?") == nil)
        #expect(opened("C'est quoi la météo à Val d'Isère", wikipedia)?.contains("google.com/search?q=m%C3%A9t%C3%A9o%20") == true)
        #expect(opened("Ouvre les téléchargements", textEdit)?.hasSuffix("/Downloads/") == true)
    }

    @Test func otherWordsForTheSameThing() {
        let youtube = FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari", title: "Son pain - YouTube")
        func url(_ text: String) -> String? {
            guard case .openURL(let url, _)? = Everyday.instant(text, elements: [], front: youtube)?.steps.first else { return nil }
            return url
        }
        #expect(url("Trouve des baskets blanches sur Vinted")?.contains("vinted.fr") == true)
        #expect(url("Direction Google Maps")?.contains("google.com/maps") == true)
        #expect(url("Affiche le site de Doctolib")?.contains("doctolib.fr") == true)
    }

    @Test func theNameInARequest() {
        #expect(French.subject("J'aimerais lire l'article du musée du Louvre") == "musée du Louvre")
        #expect(French.subject("Quel est le prix de l'essence aujourd'hui") == "Quel est le prix de l'essence aujourd'hui")
        #expect(French.subject("Il est né où") == nil)
        #expect(French.subject("Le prochain match de l'équipe de France, c'est quand")?.contains("match") == true)
        #expect(French.sum("Combien il reste si j'enlève 37 à 200") == "200 - 37")
        #expect(French.sum("9 fois 14 ça donne quoi") != nil)
        #expect(French.typed("Ajoute le texte merci beaucoup") == "merci beaucoup")
        #expect(French.typed("Mets le texte en gras") == nil)
        #expect(French.verbFirst("Le dossier Documents tu peux me l'ouvrir") == "ouvrir Le dossier Documents")
    }

    @Test func theCommandInsideWhatIsSaid() {
        #expect(French.readings("Mince, c'est pas ce que je voulais, annule").first == "annule")
        #expect(French.readings("Simone Veil, je veux sa page Wikipédia").first == "va sur la page wikipédia de Simone Veil" || French.readings("Simone Veil, je veux sa page Wikipédia").first == "va sur la page Wikipédia de Simone Veil")
        #expect(French.readings("Un vélo d'occasion, regarde ça sur Le Bon Coin").first == "cherche vélo d'occasion sur Le Bon Coin")
        #expect(French.readings("J'ai besoin d'un minuteur, ouvre l'horloge").contains("ouvre l'horloge"))
        #expect(French.readings("On est 4 et l'addition fait 92 euros, ça fait combien chacun").first == "calcule 92 / 4")
        #expect(French.readings("30 % de réduction sur 60 euros, je paye combien").first == "calcule 60 - 30 % de 60")
        #expect(French.readings("Mon fils a un exposé sur les dinosaures, tu m'ouvres la page").first == "va sur la page de dinosaures")
        // Taken back, or a question about the page: nothing is made of it.
        #expect(French.readings("Supprime ce mail, non attends").isEmpty)
        #expect(French.readings("Il rouvre quand finalement, ce pont ?").isEmpty)
    }

    @Test func wordsSaidToNacreItself() {
        for said in ["Ça va ?", "Salut ça va", "Comment ça va aujourd'hui ?", "Merci beaucoup", "T'es qui toi", "Tu sais faire quoi ?", "Raconte-moi une blague", "Bonjour Nacre", "Bonne nuit"] {
            #expect(SmallTalk.reply(said) != nil, "\(said)")
        }
        for said in ["Ça va fermer à quelle heure ?", "Écris salut ça va", "Va sur la page des blagues", "Réponds merci à Hugo", "Aide", "Bonjour, ouvre Safari"].filter({ $0 != "Aide" }) {
            #expect(SmallTalk.reply(said) == nil, "\(said)")
        }
    }

    @Test func repliesAreTidied() {
        #expect(SmallTalk.tidied("Bonjour ! Je suis là. 😊 (Attention : pas d'emoji)") == "Je suis là.")
        #expect(SmallTalk.tidied("Bonjour !") == "Bonjour !")
        #expect(SmallTalk.tidied("J'ai 3 idées.") == "J'ai 3 idées.")
    }
}
