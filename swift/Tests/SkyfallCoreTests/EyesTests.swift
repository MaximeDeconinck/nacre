import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import SkyfallCore

@Suite struct EyesTests {
    @Test("A question about a picture is told from one about the text", arguments: [
        "c'est quoi cette image ?", "de quelle couleur est le 7", "décris cette photo", "que dit ce graphique ?", "tu vois quoi là ?",
        "c'est quoi ce logo",
    ])
    func aboutAPicture(_ said: String) { #expect(Eyes.isAboutAPicture(said)) }

    @Test("Questions about words stay with the text", arguments: [
        "c'est quoi le total de la facture ?", "résume cette page", "il ferme à quelle heure ?", "qui a écrit cet article ?",
    ])
    func aboutText(_ said: String) { #expect(!Eyes.isAboutAPicture(said)) }

    @Test("What points at the screen is not looked up on the web")
    func atTheScreen() {
        #expect(Eyes.pointsAtTheScreen("Ça fait combien la somme de tous ces chiffre ?"))
        #expect(!Eyes.pointsAtTheScreen("quelle est la capitale de l'Australie ?"))
    }

    @Test("A window that shows a picture file, and an answer that is none")
    func pictureWindow() {
        #expect(Eyes.isPicture(window: "chiffres.jpg"))
        #expect(!Eyes.isPicture(window: "facture.pdf"))
        #expect(!Eyes.isPicture(window: nil))
        #expect(Eyes.missedIt("Le texte affiché ne contient pas d'information sur les ventes."))
        #expect(!Eyes.missedIt("Le meilleur mois est avril."))
    }

    @Test("A point is read from what the model writes, and placed in the window")
    func pointing() {
        let point = Eyes.point(in: "[{\"point_2d\": [981, 150], \"label\": \"zoom\"}]")
        #expect(point == CGPoint(x: 0.981, y: 0.15))
        #expect(Eyes.point(in: "[]") == nil)
        #expect(Eyes.point(in: "{\"point_2d\": [1200, 3]}") == nil)
        #expect(Eyes.point(in: "{\"point_2d\": [12") == nil)
        #expect(Eyes.named("chat", in: "où est le chat ?") == "le chat")
        #expect(Eyes.named("horloge", in: "montre-moi l’horloge") == "l’horloge")
        #expect(Eyes.named("bouton rouge", in: "clique à côté du bouton rouge") == "le bouton rouge")
        #expect(Eyes.named("Paris", in: "où est Paris") == "Paris")
        let window = CGRect(x: 200, y: 100, width: 1000, height: 500)
        #expect(Eyes.place(CGRect(x: 0.5, y: 0.5, width: 0, height: 0), in: window) == CGRect(x: 678, y: 328, width: 44, height: 44))
        #expect(Eyes.place(CGRect(x: 0.1, y: 0.2, width: 0.1, height: 0.1), in: window) == CGRect(x: 300, y: 200, width: 100, height: 50))
    }

    @Test("The missing permission is said with what makes it count")
    func permission() {
        #expect(Eyes.needsPermission.contains("relance-moi"))
        #expect(Eyes.needsPermission.contains("retire-le avec −"))
    }

    @Test("A picture is made smaller, never larger")
    func size() throws {
        let context = try #require(CGContext(
            data: nil, width: 2000, height: 1000, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        let image = try #require(context.makeImage())
        func width(_ side: Double) throws -> Int {
            let source = try #require(CGImageSourceCreateWithData(try Eyes.jpeg(image, maxSide: side) as CFData, nil))
            return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)).width
        }
        #expect(try width(1000) == 1000)
        #expect(try width(4000) == 2000)
    }
}

@Suite struct SumTests {
    @Test("the words of a sum", arguments: [
        "avec la carte, la place revient à combien ?", "et pour deux personnes sans la carte ça fait combien ?", "On n'est que trois ce soir, je mets combien de grammes de lentilles ?",
        "il nous reste combien à dépenser ?", "j'ai payé combien de plus que la dernière fois ?", "quel est le total en tout ?",
    ])
    func sums(_ said: String) { #expect(Writer.soundsLikeSum(said)) }

    @Test("a number to read is no sum", arguments: ["combien coûte le parking ?", "c'est combien la livraison ?", "le train part à quelle heure ?", "quel est le prix du menu ?", "combien de temps dure le film ?"])
    func plain(_ said: String) { #expect(!Writer.soundsLikeSum(said)) }
}
