import Testing

@testable import SkyfallCore

struct PictureTextTests {
    @Test("Asking for the words of a picture", arguments: [
        "copie le texte de cette image", "recopie le texte de la photo", "extrais-moi le texte de ce scan", "copie tout ce qui est écrit sur cette affiche", "récupère le texte de la capture d'écran s'il te plaît",
    ])
    func words(_ said: String) { #expect(PictureText.Wish.read(said, pictured: false) == .text) }

    @Test("In front of a picture it need not be named")
    func pictured() {
        #expect(PictureText.Wish.read("copie le texte", pictured: true) == .text)
        #expect(PictureText.Wish.read("copie le texte", pictured: false) == nil)
    }

    @Test("Asking for a table")
    func tables() {
        #expect(PictureText.Wish.read("copie ce tableau", pictured: false) == .table(into: nil))
        #expect(PictureText.Wish.read("mets ce tableau dans Numbers", pictured: false) == .table(into: "Numbers"))
        #expect(PictureText.Wish.read("transforme le tableau de cette photo en fichier Excel", pictured: false) == .table(into: "Excel"))
        #expect(PictureText.Wish.read("ouvre ce tableau dans un tableur", pictured: false) == .table(into: "Numbers"))
    }

    @Test("Other requests are left alone", arguments: ["copie cette image", "copie l'adresse", "ouvre Numbers", "ouvre le tableau de bord", "copie le texte de ce mail à Paul", "mets ce tableau au mur"])
    func others(_ said: String) { #expect(PictureText.Wish.read(said, pictured: true) == nil) }

    @Test("A table goes out as Numbers takes it")
    func outside() {
        let table = PictureText.Table(rows: [["Nom", "Prix"], ["Rouleau, petit", "7,50 €"], ["Dit \"grand\"", ""]])
        #expect(table.tabbed == "Nom\tPrix\nRouleau, petit\t7,50 €\nDit \"grand\"\t")
        #expect(table.commas == "\"Nom\",\"Prix\"\r\n\"Rouleau, petit\",\"7,50 €\"\r\n\"Dit \"\"grand\"\"\",\"\"\r\n")
        #expect(PictureText.tidied(" 54,90€ ") == "54,90\u{A0}€")
    }
}
