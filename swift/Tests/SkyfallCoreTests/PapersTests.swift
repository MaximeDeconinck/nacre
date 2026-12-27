import Foundation
import Testing

@testable import SkyfallCore

@Suite struct PapersTests {
    @Test("sorting a folder is asked in many ways", arguments: [
        "range ces fichiers", "Range-moi ce dossier", "trie tout ça", "tu peux ranger mes téléchargements ?", "mets de l'ordre dans ce dossier", "fais le ménage ici",
        "range ces fichiers par sujet", "classe ces documents selon leur contenu", "range tout dans des dossiers", "bon, range-moi ces papiers s'il te plaît",
    ])
    func sorts(_ said: String) { #expect(PaperTask.read(said) == .sort(own: false)) }

    @Test("or into the folders that are there", arguments: ["range ces fichiers dans mes dossiers", "range ces fichiers dans les bons dossiers", "trie ces documents dans les dossiers existants"])
    func sortsIntoOwn(_ said: String) { #expect(PaperTask.read(said) == .sort(own: true)) }

    @Test("naming files by what is in them", arguments: [
        "renomme ces fichiers", "renomme ces photos selon ce qu'il y a dessus", "renomme tous les fichiers correctement", "donne des noms clairs à ces fichiers", "renomme ces scans d'après leur contenu",
    ])
    func names(_ said: String) { #expect(PaperTask.read(said) == .rename) }

    @Test("finding one keeps the words as said")
    func finds() {
        #expect(PaperTask.read("trouve la facture du plombier") == .find("la facture du plombier", open: false))
        #expect(PaperTask.read("où est mon avis d'impôt ?") == .find("mon avis d'impôt", open: false))
        #expect(PaperTask.read("ouvre l'ordonnance du médecin") == .find("l'ordonnance du médecin", open: true))
        #expect(PaperTask.read("trouve ce que j'ai payé pour l'eau") == nil)
        #expect(PaperTask.read("trouve ce que j'ai payé pour l'eau", loosely: true) == .find("ce que j'ai payé pour l'eau", open: false))
        #expect(PaperTask.read("je retrouve plus la recette avec les poires") == .find("la recette avec les poires", open: false))
    }

    @Test("other requests are left to their own rules", arguments: [
        "trie par date", "range les pdf dans un dossier Factures", "renomme ce fichier en budget", "ouvre le dossier Photos", "ouvre Safari", "où est le bouton partager",
        "trouve un restaurant", "ouvre la calculatrice", "où sont les spams ?", "ouvre la note sur les vacances", "où est la poubelle ?", "ouvre le deuxième mail", "ouvre la recette, copie-la et colle-la dans une note", "range la fenêtre à gauche", "ouvre les téléchargements", "renomme ça", "mets de la musique", "supprime ces fichiers",
    ])
    func others(_ said: String) {
        let read = PaperTask.read(said)
        #expect(read == nil, "\(said): \(String(describing: read))")
    }

    @Test("a name holds words only, and nothing that is not in the text")
    func cleanNames() {
        let bill = "SARL Lefort Plomberie\nFACTURE F-2291 du 3 octobre 2026\nTotal TTC 1 185,50 €"
        #expect(PaperNames.whole("Lefort Plomberie total 185", text: bill) == "Facture Lefort Plomberie octobre 2026")
        #expect(PaperNames.clean("Notice lave-linge Orvane 700", text: "Lave-linge Orvane 700\nNotice") == "Notice lave-linge Orvane 700")
        #expect(PaperNames.clean("Recette velouté Wait, no date given", text: "Velouté de courge") == "Recette velouté")
        #expect(PaperNames.clean("../../.ssh/config") == "Ssh config")
        #expect(PaperNames.clean("...") == nil)
        #expect(PaperNames.ofPhoto("Titre : Rose rapprochée. Indice anglais : rose") == "Rose rapprochée")
    }

    @Test("a date is read, never guessed, and old ones are not the paper's")
    func dates() {
        let now = Date(timeIntervalSince1970: 1_798_000_000)
        #expect(PaperNames.date(in: "loi du 6 juillet 1989, à compter du 1er février 2025", now: now) == "février 2025")
        #expect(PaperNames.date(in: "Ticket 12/09/2026 16:42", now: now) == "septembre 2026")
        #expect(PaperNames.date(in: "Versailles, mai 1789", now: now) == nil)
        #expect(PaperNames.date(in: "Pour 6 personnes", now: now) == nil)
    }

    @Test("nothing is written over, in the folder or in the plan")
    func freeNames() {
        let folder = URL(fileURLWithPath: "/Users/x/Tri")
        let there: Set<String> = ["/Users/x/Tri/Factures/a.pdf", "/Users/x/Tri/Bail.pdf"]
        let sorted = Tidy.sorted([(folder.appendingPathComponent("a.pdf"), "Factures"), (folder.appendingPathComponent("b.pdf"), nil)], in: folder) { there.contains($0.path) }
        #expect(sorted.moves.map(\.to.lastPathComponent) == ["a 2.pdf"])
        #expect(sorted.left == 1)
        let named = Tidy.renamed([(folder.appendingPathComponent("1.pdf"), "Bail"), (folder.appendingPathComponent("2.pdf"), "Reçu"), (folder.appendingPathComponent("3.pdf"), "reçu")], in: folder) { there.contains($0.path) }
        #expect(named.moves.map(\.to.lastPathComponent) == ["Bail 2.pdf", "Reçu.pdf", "reçu 2.pdf"])
    }

    @Test("folders of apps and programs stay as they are")
    func untouched() {
        let home = URL(fileURLWithPath: "/Users/x")
        #expect(Tidy.mayTouch(URL(fileURLWithPath: "/Users/x/Downloads"), home: home, inside: ["a.pdf"]))
        #expect(!Tidy.mayTouch(home, home: home, inside: []))
        #expect(!Tidy.mayTouch(URL(fileURLWithPath: "/Users/x/Library/Mail"), home: home, inside: []))
        #expect(!Tidy.mayTouch(URL(fileURLWithPath: "/Applications"), home: home, inside: []))
        #expect(!Tidy.mayTouch(URL(fileURLWithPath: "/Users/x/projet"), home: home, inside: [".git", "main.swift"]))
    }

    @Test("the question says what goes where")
    func question() {
        let folder = URL(fileURLWithPath: "/Users/x/Tri")
        let plan = Tidy.sorted([("a", "Santé"), ("b", "Factures"), ("c", "Santé"), ("d", nil)].map { (folder.appendingPathComponent($0.0), $0.1) }, in: folder) { _ in false }
        #expect(plan.question == "Ranger 3 fichiers :\nSanté : 2\nFactures : 1\n1 fichier reste là : je ne sais pas.\nJe commence ?")
        #expect(isYesNoQuestion(plan.question))
        #expect(MacControl(address: MacControl.tidy(rename: true).address) == .tidy(rename: true))
        #expect(MacControl(address: MacControl.untidy.address) == .untidy)
    }
}
