import Foundation
import Testing
@testable import SkyfallCore

/// What a person alone at their computer asks for.
@Suite struct DeskTests {
    private let files = ["Capture d’écran 2026-12-20 à 10.12.01.png", "Capture d’écran 2026-12-22 à 18.40.33.png", "facture electricite.pdf", "lettre.txt", "photo vacances.jpg", "vieux brouillon.txt"]

    private func steps(_ said: String, in app: String = "com.apple.finder", title: String? = nil, text: Bool = false) -> [MacControl?] {
        var elements = files.enumerated().map { Element(id: "\($0)", role: "AXTextField", label: $1, x: 0, y: 0, width: 10, height: 10, enabled: true) }
        if text { elements = [Element(id: "t", role: "AXTextArea", label: "", x: 0, y: 0, width: 10, height: 10, enabled: true)] }
        return Everyday.instant(said, elements: elements, front: FrontAppInfo(name: "x", bundleId: app, title: title))?.steps.map { if case .openURL(let url, _) = $0 { MacControl(address: url) } else { nil } } ?? []
    }

    @Test func filesByTheirWords() {
        #expect(FileNames.matching("la facture d'électricité", in: files) == [2])
        #expect(FileNames.matching("captures d'écran", in: files) == [0, 1])
        #expect(FileNames.matching("photo de vacances", in: files) == [4])
        #expect(FileNames.matching("contrat", in: files).isEmpty)
        #expect(FileNames.matching("le", in: files).isEmpty)
    }

    @Test func finder() {
        #expect(steps("mets toutes les captures d'écran dans un dossier captures") == [.select("captures d'écran", .all), .group("Captures")])
        #expect(steps("renomme-la facture décembre") == [.rename("facture décembre")])
        #expect(steps("renomme la lettre en lettre au propriétaire") == [.select("lettre", .one), .rename("lettre au propriétaire")])
        #expect(steps("compresse la photo de vacances").first == .select("photo de vacances", .one))
        #expect(steps("trie par date") == [.menu(["Trier par › Date de modification", "Sort By › Date Modified"])])
        #expect(steps("mets cette facture à la poubelle") == [nil])
        // Nothing of that name here: left to the rest.
        #expect(steps("compresse le contrat").isEmpty)
    }

    @Test func theBinAsks() {
        let elements = files.enumerated().map { Element(id: "\($0)", role: "AXTextField", label: $1, x: 0, y: 0, width: 10, height: 10, enabled: true) }
        #expect(Everyday.instant("mets le vieux brouillon à la corbeille", elements: elements, front: FrontAppInfo(name: "Finder", bundleId: "com.apple.finder"))?.confirmation == true)
        // The question before it says what a yes does.
        #expect(steps("mets le vieux brouillon à la corbeille").first??.act == "Mettre « vieux brouillon » à la corbeille")
    }

    @Test func windowsPagesAndText() {
        #expect(steps("mets cette fenêtre à gauche de l'écran", in: "com.apple.Safari") == [.arrange(["": .left])])
        #expect(steps("mets Safari à gauche et Notes à droite", in: "com.apple.Safari").last == .arrange(["com.apple.Safari": .left, "com.apple.Notes": .right]))
        #expect(steps("va à la dernière page", in: "com.apple.Preview", title: "facture – Page 2 sur 4").count == 3)
        #expect(steps("corrige les fautes", in: "com.apple.TextEdit", text: true) == [.proofread])
        #expect(steps("remplace lundi par mardi", in: "com.apple.TextEdit", text: true) == [.replace("lundi", "mardi")])
    }

    @Test func addressesKeepNames() {
        for control: MacControl in [.select("a/b & c=é ?", .all), .rename("50 % + 1"), .replace("a", "b"), .menu(["Trier par › Nom"]), .arrange(["": .full]), .proofread] {
            #expect(MacControl(address: control.address) == control, "\(control.address)")
        }
    }

    @Test func onlySpellingIsKept() {
        func fixed(_ text: String, _ model: String) -> String {
            Proofread.changes(in: text, from: model).reversed().reduce(text) { ($0 as NSString).replacingCharacters(in: $1.range, with: $1.new) }
        }
        #expect(fixed("Je vous écrit pour vous demandé si le dossier et complet.", "Je vous écris pour vous demander si le dossier est complet.") == "Je vous écris pour vous demander si le dossier est complet.")
        // Rewritten, or a number changed: nothing of it.
        #expect(fixed("On se voit mardi à 14h.", "Nous nous verrons mardi à 14h.") == "On se voit mardi à 14h.")
        #expect(fixed("Rendez-vous le 12 janvier.", "Rendez-vous le 13 janvier.") == "Rendez-vous le 12 janvier.")
        #expect(fixed("Le chat mange.", "Le chien mange.") == "Le chat mange.")
    }

    @Test func aDictionaryHasTheLastWord() {
        let french = Proofread.Lexicon(
            knows: { !["chaudiere", "chaudieres", "piece", "disponnible", "Yannick", "courier", "comande"].contains($0) },
            near: { ["chaudiere": ["chaudière", "chaudières"], "piece": ["pièce", "pince"], "disponnible": ["disponible"], "courier": ["Courier", "courrier"], "Yannick": ["Yànnick"], "comande": ["commande", "comandé", "comandè"]][$0] ?? [] })
        func fixed(_ text: String, _ model: String) -> String {
            Proofread.changes(in: text, from: model, dictionary: french).reversed().reduce(text) { ($0 as NSString).replacingCharacters(in: $1.range, with: $1.new) }
        }
        // The model made another word of it.
        #expect(fixed("Ma chaudiere est froide.", "Ma chaufferie est froide.") == "Ma chaudière est froide.")
        #expect(fixed("La bonne piece.", "La bonne pince.") == "La bonne pièce.")
        #expect(fixed("Votre courier.", "Votre courrier.") == "Votre courrier.")
        // It agrees with its sentence.
        #expect(fixed("Les chaudiere sont froides.", "Les chaudières sont froides.") == "Les chaudières sont froides.")
        #expect(fixed("Je suis disponnible.", "Je suis disponible.") == "Je suis disponible.")
        // Left by the model, or lost in a sentence it wrote otherwise.
        #expect(fixed("Ma chaudiere est froide.", "Ma chaudiere est froide.") == "Ma chaudière est froide.")
        #expect(fixed("Ma chaudiere est froide.", "La vôtre aussi ?") == "Ma chaudière est froide.")
        // A name, a brand, two words possible: nobody knows better.
        #expect(fixed("Le chien de Yannick dort.", "Le chien de Yannick dort.") == "Le chien de Yannick dort.")
        #expect(fixed("Votre comande arrive.", "Votre comande arrive.") == "Votre comande arrive.")
    }

    @Test(arguments: [
        "Il y a combien de mots sur cette page ?", "combien de mots sur la page", "y a combien de mots", "cet article fait combien de mots ?",
        "compte les mots de cette page", "combien de mots contient ce texte", "le nombre de mots de cette page", "ça fait combien de mots en tout",
    ])
    func wordsAreCounted(_ said: String) { #expect(steps(said, in: "com.apple.Safari") == [.countWords]) }

    @Test(arguments: ["il y a combien de mots en français", "combien de fois le mot Paris est sur la page"])
    func otherQuestionsAboutWords(_ said: String) { #expect(steps(said, in: "com.apple.Safari") != [.countWords]) }
}
