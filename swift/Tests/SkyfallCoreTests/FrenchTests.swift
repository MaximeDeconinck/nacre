import Foundation
import Testing
@testable import SkyfallCore

/// Requests and labels in French, from the words to what would be done.
@Suite struct FrenchTests {
    private let safari = FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari")

    private func button(_ label: String, role: String = "AXButton", dialog: String? = nil, on: Bool? = nil) -> Element {
        var element = Element(id: "", role: role, label: label, x: 600, y: 400, width: 90, height: 24, enabled: true)
        element.dialog = dialog
        element.on = on
        return element
    }

    private func plan(_ task: String, _ elements: [Element] = []) throws -> InstantPlan? {
        let args = ActArgs(
            task: task, treeFile: nil, image: nil, threshold: 0.9, noVision: false, shortlist: nil,
            model: URL(fileURLWithPath: "/usr/bin/true"), litertLib: nil, dispatchDir: nil
        )
        let keymap = try Keymap.load(url: repoRoot().appendingPathComponent("keymap.json"))
        return instantPlan(args, elements: elements, keymap: keymap, frontApp: safari)
    }

    private func keys(_ task: String) throws -> [String] {
        (try plan(task)?.steps ?? []).map { if case .press(let combo) = $0 { combo.keys } else { "not a key" } }
    }

    private func asks(_ task: String, _ element: Element) -> Bool {
        needsConfirmationAction(
            task: task, action: .click(element: element, x: 0, y: 0), frontAppName: "Safari", displays: [REFERENCE_DISPLAY]
        )
    }

    @Test("Commands become the same keys as in English", arguments: [
        ("nouvel onglet", "cmd+t"), ("Ouvre un nouvel onglet, s'il te plaît.", "cmd+t"),
        ("peux-tu fermer cet onglet ?", "cmd+w"), ("reviens en arrière", "cmd+["), ("Retour", "cmd+["),
        ("recharge la page", "cmd+r"), ("Actualisez la page", "cmd+r"), ("copie ça", "cmd+c"), ("colle", "cmd+v"),
        ("défais", "cmd+z"), ("annule la dernière action", "cmd+z"), ("rétablis", "cmd+shift+z"),
        ("tout sélectionner", "cmd+a"), ("enregistre", "cmd+s"), ("zoome un peu", "cmd+="), ("dézoome", "cmd+-"),
        ("appuie sur Entrée", "return"), ("appuie sur la touche Échap", "escape"), ("fais commande S", "cmd+s"),
        ("appuie sur commande majuscule T", "cmd+shift+t"),
    ])
    func commands(_ task: String, _ key: String) throws {
        #expect(try keys(task) == [key])
    }

    @Test("Closing a tab asks nothing, quitting asks")
    func closing() throws {
        #expect(try plan("ferme cet onglet")?.confirmation == false)
        #expect(try plan("quitte l'application")?.confirmation == true)
    }

    @Test("Several commands in one request")
    func compound() throws {
        #expect(parseRequest("descends et recharge la page") == .compound([.scroll(.down, amount: 1), .reload]))
        #expect(try keys("appuie sur 7, 8 et 9") == ["7", "8", "9"])
        #expect(parseRequest("ouvre Notes et Mail") == .openList(names: ["notes", "mail"]))
        #expect(parseRequest("tape bonjour à tous et appuie sur entrée")
            == .compound([.type(text: "bonjour à tous"), .press(KeyCombo(modifiers: [], key: "return"))]))
    }

    @Test("Scrolling", arguments: [
        ("descends", Direction.down, 1), ("fais défiler la page vers le haut", .up, 1), ("remonte un peu", .up, 1),
        ("descends beaucoup", .down, 5), ("défile vers le bas", .down, 1),
    ])
    func scrolling(_ task: String, _ direction: Direction, _ amount: Int) {
        #expect(parseRequest(task) == .single(.scroll(direction, amount: amount)))
    }

    @Test("What only looks like a command is left alone", arguments: [
        "monte la tente", "annule la commande", "ferme les yeux", "copie le lien de la facture", "appuie sur Supprimer",
        "appuie sur Enregistrer", "écris un mail à Paul", "continue la lecture de l'article", "coupe la parole",
        "sélectionne tous les messages de Paul", "tape sur le bouton bleu", "tape dans la barre d'adresse",
    ])
    func leftAlone(_ task: String) throws {
        #expect(try plan(task) == nil)
    }

    @Test("Apps by their French names", arguments: [
        ("ouvre la calculatrice", "calculator"), ("lance l'appli Réglages", "system settings"), ("Ouvre le Calendrier.", "calendar"),
        ("ouvre l\u{2019}aperçu", "preview"),
    ])
    func apps(_ task: String, _ name: String) {
        #expect(parseRequest(task) == .openList(names: [name]))
    }

    @Test("Sites and searches")
    func sites() {
        #expect(parseRequest("va sur lemonde.fr") == .single(.openURL(url: "https://lemonde.fr", browser: nil)))
        #expect(parseRequest("cherche Marie Curie sur Wikipédia")
            == .single(.openURL(url: "https://fr.wikipedia.org/w/index.php?search=marie%20curie", browser: nil)))
        #expect(typingPayload("recherche des vols pour Lisbonne") == "des vols pour Lisbonne")
        #expect(searchFieldTarget([button("Barre d\u{2019}adresse et de recherche", role: "AXTextField")]) == nil)
    }

    @Test("An apostrophe quotes nothing")
    func apostrophes() {
        #expect(quotedString("clique sur l'onglet d'accueil") == nil)
        #expect(quotedString("clique sur « Tout accepter »") == "Tout accepter")
        #expect(quotedString("click 'Sign in' now") == "Sign in")
        #expect(quotedString("don't click 'Sign in'") == "Sign in")
        #expect(typingPayload("écris j'arrive d'ici peu") == "j'arrive d'ici peu")
    }

    @Test("A control is found by its name, whatever the verb's form", arguments: [
        ("enregistre les modifications", "Enregistrer les modifications"), ("clique sur Mes commandes", "Mes commandes"),
        ("appuie sur le bouton Envoyer", "Envoyer"), ("le lien linge de maison", "Linge de maison"),
        ("va dans l'onglet Accueil", "Accueil"), ("ouvre le dossier Téléchargements", "Téléchargements"),
    ])
    func controls(_ task: String, _ label: String) {
        let elements = [button("Commander"), button("Aide"), button(label)]
        #expect(French.matches(elements, task: task) == [2])
    }

    @Test("Ticking leaves a ticked box alone")
    func ticking() {
        #expect(French.matches([button("Bluetooth", role: "AXCheckBox", on: true)], task: "coche Bluetooth").isEmpty)
        #expect(French.matches([button("Bluetooth", role: "AXCheckBox", on: true)], task: "décoche Bluetooth") == [0])
        #expect(switchRequest("désactive le Wi-Fi") == SwitchRequest(name: ["wi", "fi"], on: false))
        #expect(switchRequest("éteins l'ordinateur") == nil)
    }

    @Test("\"Annule\" is the button in front, and otherwise stops")
    func cancel() throws {
        #expect(try plan("annule", [button("Annuler")]) == nil)
        #expect(French.matches([button("Annuler")], task: "annule") == [0])
        #expect(parseRequest("annule") == .single(.sessionControl(verb: "stop")))
    }

    @Test("Risky requests and buttons ask", arguments: [
        ("supprime ce message", "Message"), ("envoie", "Suivant"), ("vide la corbeille", "Corbeille"),
        ("peux-tu payer la facture", "Suite"), ("commande deux pizzas", "Pizza"), ("déconnecte-moi", "Compte"),
        ("mets ce fichier à la corbeille", "Fichier"), ("annule la réservation", "Réservation"),
        ("clique ici", "Envoyer"), ("clique ici", "Vider la corbeille\u{2026}"), ("clique ici", "SUPPRIMER"),
        ("clique ici", "Confirmer et payer"), ("clique ici", "Ne pas enregistrer"), ("clique ici", "Se déconnecter"),
        ("clique ici", "Annuler la commande"), ("donne l'accès à Zoom", "Zoom"),
    ])
    func risky(_ task: String, _ label: String) {
        #expect(asks(task, button(label)))
    }

    @Test("Ordinary ones do not", arguments: [
        ("ouvre les messages envoyés", "Envoyés"), ("montre-moi mes commandes", "Mes commandes"),
        ("clique ici", "Supprimés récemment"), ("clique ici", "Publications"), ("clique ici", "Moyens de paiement"),
        ("clique ici", "Annuler"), ("clique ici", "Plus tard"), ("clique ici", "Quitter le mode plein écran"),
        ("clique ici", "Supprimer les filtres"), ("clique ici", "Commande n° 1204"),
    ])
    func ordinary(_ task: String, _ label: String) {
        #expect(!asks(task, button(label)))
    }

    @Test("A dialog's text makes agreeing to it matter")
    func dialogs() {
        let text = "Voulez-vous vraiment supprimer cet élément ? Cette opération est irréversible."
        #expect(agreesToRiskyDialog(button("OK", dialog: text)))
        #expect(agreesToRiskyDialog(button("Oui", dialog: text)))
        for label in ["Annuler", "Non", "Conserver", "Ne pas supprimer", "Plus tard"] {
            #expect(!agreesToRiskyDialog(button(label, dialog: text)), "\(label)")
        }
        #expect(agreesToRiskyDialog(button("Ignorer les modifications", dialog: "Vos modifications seront perdues.")))
        #expect(!agreesToRiskyDialog(button("OK", dialog: "Le document n\u{2019}a pas pu être ouvert.")))
    }

    @Test("Permissions")
    func permissions() {
        #expect(asks("continue", button("Autoriser")))
        #expect(!asks("continue", button("Ne pas autoriser")))
        #expect(asks("n'autorise pas", button("Autoriser")))
        #expect(isUnaskedChange(task: "ferme ça", element: button("Définir par défaut")))
        #expect(agentStepNeedsConfirmation(
            .click(element: button("Tout accepter"), x: 0, y: 0), frontAppName: "Safari", focused: nil))
        #expect(!agentStepNeedsConfirmation(
            .click(element: button("Tout refuser"), x: 0, y: 0), frontAppName: "Safari", focused: nil))
    }

    /// Failures of the first trials in real apps.
    @Test func whatTheTrialsShowed() {
        func first(_ task: String, _ elements: [Element]) -> PlannedAction? {
            var timings = Timings()
            let args = ActArgs(
                task: task, treeFile: nil, image: nil, threshold: 0.9, noVision: true, shortlist: nil,
                model: URL(fileURLWithPath: "/usr/bin/true"), litertLib: nil, dispatchDir: nil
            )
            return cascadeRules(
                args, elements: elements, frontApp: FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari"), timings: &timings,
                totalStarted: .now()
            )?.actions.first
        }
        func element(_ label: String, _ role: String) -> Element {
            Element(id: label, role: role, label: label, x: 600, y: 400, width: 80, height: 24, enabled: true)
        }
        for task in ["Annule", "Tu peux annuler ?"] {
            guard case .press(let keys)? = first(task, []) else { Issue.record("\(task)"); continue }
            #expect(keys.key == "z")
            guard case .click? = first(task, [element("Annuler", "AXButton")]) else { Issue.record("\(task), button"); continue }
        }
        guard case .press(let zoom)? = first("Zoom un peu", []) else { Issue.record("zoom"); return }
        #expect(zoom.key == "=")
        guard case .type(let text, _)? = first("Cherche des recettes de gratin", [element("Rechercher", "AXComboBox")])
        else { Issue.record("search"); return }
        #expect(text.contains("recettes de gratin"))
        let tab = element("Rafael Nadal — Wikipédia", "AXRadioButton"), box = element("Rechercher sur Wikipédia", "AXTextField")
        guard case .type? = first("Cherche Rafael Nadal", [tab, box]) else { Issue.record("search, with a tab of that name"); return }
        // Without a search box, or when the web is named: the default browser.
        for (task, elements, query) in [
            ("Cherche Rafael Nadal", [tab], "Rafael%20Nadal"), ("Cherche Rafael Nadal sur Google", [tab, box], "Rafael%20Nadal"),
            ("Cherche des cours de C++", [], "cours%20de%20C%2B%2B"),
        ] {
            guard case .openURL(let url, nil)? = first(task, elements) else { Issue.record("\(task)"); continue }
            #expect(url.lowercased() == "https://www.google.com/search?q=" + query.lowercased())
        }
    }

    @Test func sumsAreWorkedOut() {
        for (task, keys, answer) in [
            ("Calcule 1000 × 57", "1000*57", "1 000 × 57 = 57 000"), ("Combien ça fait 1000 × 50", "1000*50", "1 000 × 50 = 50 000"),
            ("combien font 12,5 fois 4 ?", "12,5*4", "12,5 × 4 = 50"), 
            ("Calcule 20 % de 350", "20/100*350", "20 % de 350 = 70"), ("calcule deux plus trois fois quatre", "2+3*4", "2 + 3 × 4 = 14"),
            ("Calcule 1 450 ÷ 27", "1450/27", "1 450 ÷ 27 ≈ 53,703704"), ("Calcule 10 - 4 - 3", "10-4-3", "10 − 4 − 3 = 3"),
        ] {
            let sum = Arithmetic(task, decimalSeparator: ",")
            #expect(sum?.keys == keys, "\(task)")
            #expect(sum?.answer.replacingOccurrences(of: "[\u{A0}\u{202F}]", with: " ", options: .regularExpression) == answer, "\(task)")
        }
        #expect(Arithmetic("1 450 divisé par 27 ça fait combien ?") != nil)
        for task in ["24/12", "Calcule le budget", "combien fait 1000 euros", "Calcule 5 ÷ 0", "Mets le volume à 50", "Ouvre 3-4", "combien ça fait"] {
            #expect(Arithmetic(task) == nil, "\(task)")
        }
    }

    @Test func sitesInATab() {
        for (task, url, isThisOne) in [
            ("Ouvre un nouvel onglet avec Wikipédia", "https://fr.wikipedia.org", false), ("Ouvre un onglet avec Wikipédia", "https://fr.wikipedia.org", false),
            ("Dans cet onglet ouvre YouTube", "https://youtube.com", true), ("Ouvre YouTube dans un nouvel onglet", "https://youtube.com", false),
            ("Va sur lemonde.fr dans cet onglet", "https://lemonde.fr", true),
        ] {
            let tab = French.siteInTab(task)
            #expect(tab?.url == url && tab?.isThisOne == isThisOne, "\(task)")
        }
        for task in ["Ouvre un nouvel onglet", "Ferme cet onglet", "Ouvre le document dans un nouvel onglet"] { #expect(French.siteInTab(task) == nil, "\(task)") }
    }

    @Test("Words that only look like sending or deleting ask nothing")
    func falseRisks() {
        for task in ["J'ai envie de chanter, affiche-moi le texte de la chanson", "jette un œil à ce mail", "montre ce qu’il y a dans la corbeille"] {
            #expect(!needsConfirmation(task: task, label: ""), "\(task)")
        }
        #expect(!needsConfirmation(task: "", label: "Ne pas envoyer"))
        for label in ["Ne pas enregistrer", "Envoyer", "Supprimer le rappel"] { #expect(needsConfirmation(task: "", label: label), "\(label)") }
        for task in ["jette ce mail", "mets ce fichier dans la corbeille", "envoie ce mail"] { #expect(needsConfirmation(task: task, label: ""), "\(task)") }
    }
}
