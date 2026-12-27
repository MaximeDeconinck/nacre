import Foundation
import Testing
@testable import SkyfallCore

@Suite struct RelayTests {
    private let mail = """
        De : contact@exemple.fr
        Reçu le mardi 5 janvier 2027 à 10:42
        Votre table est réservée le samedi 16 janvier 2027 à 20h15.
        Le Petit Lavoir, 18 rue des Tanneurs, 44000 Nantes
        Téléphone : 02 61 91 14 27
        Référence : PLV-4471
        """

    @Test("What is taken, and where it goes")
    func takes() throws {
        let relay = try #require(Relay.read("prends l'adresse dans ce mail et ouvre-la dans Plans"))
        #expect(relay.parts == [.take(.address, said: "prends l'adresse dans ce mail"), .use("ouvre-la dans Plans")])
        #expect(Relay.single(.address, in: mail) == "18 rue des Tanneurs, 44000 Nantes")
        #expect(Relay.use("ouvre-la dans Plans", .address, "18 rue X") == .url("maps://?q=18%20rue%20X"))
        #expect(Relay.single(.phone, in: mail) == "02 61 91 14 27")
        #expect(Relay.single(.code, in: mail) == "PLV-4471")
        // When the mail came is not the date it is about.
        #expect(Relay.single(.date, in: mail) == "samedi 16 janvier 2027 à 20h15")
        #expect(Relay.use("appelle-le", .phone, "02 61 91 14 27") == .url("tel:0261911427"))
        #expect(Relay.use("ajoute-la à mon calendrier", .date, "demain") == .event("demain"))
        #expect(Relay.use("envoie-la à Paul", .address, "18 rue X") == .request("envoie un message à Paul : 18 rue X"))
    }

    @Test("A question with its word at the end takes nothing anywhere")
    func asks() {
        #expect(!Relay.mayTake("avec la carte, la place revient à combien ?"))
        #expect(!Relay.mayBeAny("le parking du soir coûte combien"))
        #expect(Relay.mayTake("mets cette adresse sur la carte pour demain"))
        #expect(!Relay.mayTake("cherche le lac Léman sur Wikipédia"))
        #expect(!Relay.mayTake("cherche Marie Curie sur Wikipédia"))
        #expect(Relay.mayTake("cherche ce livre de Zola sur Wikipédia"))
        #expect(Relay.mayTake("cherche le nom du restaurant sur Google"))
    }

    @Test("Orders are parted, the text of one is not")
    func chains() {
        #expect(Relay.read("ouvre Notes, crée une nouvelle note et écris acheter du pain")?.parts == [.step("ouvre Notes"), .step("crée une nouvelle note"), .step("écris acheter du pain")])
        for one in [
            "écris on part à 8h puis on mange là-bas", "cherche Simon et Garfunkel sur Spotify", "réponds ok et merci pour tout", "copie l'adresse",
            "ouvre Mail et Notes", "ajoute à la fin de la note prendre le tram, ensuite visiter Belém", "écris « ouvre la porte et ferme la fenêtre »",
        ] { #expect(Relay.read(one) == nil, "\(one)") }
        for one in ["envoie un mail à Karim, objet clés de l'appart, texte les clés sont chez la gardienne", "réponds à ce mail que je suis d'accord"] {
            #expect(Relay.read(one)?.takesSomething != true, "\(one)")
        }
    }

    @Test("A model's words count only when they are on the page")
    func grounded() {
        #expect(Relay.onScreen("« le petit lavoir »", in: mail) == "Le Petit Lavoir")
        #expect(Relay.onScreen("Le Grand Lavoir", in: mail) == nil)
    }

    @Test("A date becomes an event with its hour and end")
    func events() throws {
        let now = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 10)))
        let evening = try #require(Relay.event("samedi 16 janvier 2027 à 20h15", title: "Dîner, à deux", now: now))
        #expect(evening.contains("DTSTART:20270116T201500") && evening.contains("DTEND:20270116T211500") && evening.contains("SUMMARY:Dîner\\, à deux"))
        // Without a year it is the next one.
        #expect(Relay.event("3 février", title: "x", now: now)?.contains("DTSTART;VALUE=DATE:20270203") == true)
        #expect(Relay.event("bientôt", title: "x", now: now) == nil)
    }

    @Test("A thing pointed at is looked up by its name")
    func pointedAt() {
        for request in ["cherche ce restaurant sur Google", "regarde les avis de cet hôtel sur Google", "trouve ce film sur YouTube"] {
            #expect(Relay.read(request)?.parts.first.map { if case .take(.name, _) = $0 { true } else { false } } == true, "\(request)")
        }
        for request in ["cherche un restaurant sur Google", "ouvre cette page dans Safari", "cherche ce restaurant"] { #expect(Relay.read(request) == nil, "\(request)") }
    }

    @Test("A command said with its app is the command, in that app")
    func inItsApp() {
        #expect(Relay.inItsApp("créer une nouvelle fenêtre dans Safari", frontApp: "com.apple.Safari") == "créer une nouvelle fenêtre")
        #expect(Relay.inItsApp("crée une nouvelle fenêtre dans Safari", frontApp: "com.apple.finder") == "ouvre Safari puis crée une nouvelle fenêtre")
        for request in ["cherche du jazz sur YouTube", "écris bonjour dans Notes", "ouvre Safari"] { #expect(Relay.inItsApp(request, frontApp: "com.apple.Safari") == request) }
    }
}
