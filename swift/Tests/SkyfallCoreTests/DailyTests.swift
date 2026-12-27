import Foundation
import Testing
@testable import SkyfallCore

/// What people ask on an ordinary day.
@Suite struct DailyTests {
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 10))!
    private func plan(_ text: String, _ app: String? = nil) -> InstantPlan? { Everyday.instant(text, elements: [], front: app.map { FrontAppInfo(name: $0, bundleId: $0) }, now: now) }

    @Test("The Mac itself", arguments: [
        ("passe en mode sombre", MacControl.dark(true)), ("désactive le mode sombre", .dark(false)), ("mets le thème clair", .dark(false)), ("mets le volume à trente pour cent", .volume(30)),
        ("mets le son à 50 %", .volume(50)), ("désactive le wifi", .wifi(false)), ("rallume le Wi-Fi", .wifi(true)), ("redémarre le Mac s'il te plaît", .restart), ("éteins l'ordinateur", .shutDown),
        ("mets un minuteur de douze minutes pour les pâtes", .timer(seconds: 720)), ("lance un minuteur d'une heure et demie", .timer(seconds: 5400)), ("préviens-moi dans vingt minutes", .timer(seconds: 1200)),
        ("mets-moi un minuteur de trois quarts d'heure", .timer(seconds: 2700)), ("lance un minuteur d'une demi-heure", .timer(seconds: 1800)), ("mets un minuteur de 90 secondes", .timer(seconds: 90)), ("lance un minuteur de 1h30", .timer(seconds: 5400)),
        ("mets un minuteur d'une minute trente", .timer(seconds: 90)), ("change le minuteur pour 1 heure et 20 minutes", .changeTimer(seconds: 4800)),
        ("mets un minuteur de vingt minutes, je fais une sieste", .timer(seconds: 1200)), ("arrête le minuteur", .stopTimers),
    ])
    func control(_ said: String, _ wanted: MacControl) {
        guard case .openURL(let url, _)? = plan(said)?.steps.first else { return #expect(Bool(false), "\(String(describing: plan(said)))") }
        #expect(MacControl(address: url) == wanted, "\(url)")
        #expect(plan(said)?.confirmation == [.restart, .shutDown, .wifi(false)].contains(wanted))
    }

    @Test("Closing the Mac asks first whoever sends the address") func asks() {
        #expect(needsConfirmationAction(task: "", action: .openURL(url: MacControl.restart.address, browser: nil), frontAppName: "Finder"))
        #expect(!needsConfirmationAction(task: "", action: .openURL(url: MacControl.dark(true).address, browser: nil), frontAppName: "Finder"))
        #expect(MacControl(address: "survole://timer/999999999") == nil && MacControl(address: "https://volume/3") == nil)
    }

    @Test("Worked out here", arguments: [
        ("deux cents degrés Celsius en Fahrenheit", "200 °C = 392 °F"), ("cinq miles ça fait combien en kilomètres", "5 miles = 8,05 kilomètres"), ("combien de grammes dans une livre", "1 livre = 500 grammes"),
        ("trois heures et quart plus cinquante minutes ça fait quelle heure", "Ça fait 4 h 05."), ("dans combien de jours c'est Noël ?", "Noël, c’est dans 5 jours."), ("comment on écrit accueil ?", "« accueil » : a - c - c - u - e - i - l"),
    ])
    func answers(_ said: String, _ wanted: String) {
        guard case .answer(let text)? = plan(said)?.steps.first else { return #expect(Bool(false), "\(String(describing: plan(said)))") }
        #expect(text.replacingOccurrences(of: "\u{202F}", with: " ") == wanted)
    }

    @Test("Sums as people say them", arguments: [("quinze pour cent de quatre-vingts euros", "12"), ("si on divise cent vingt-six euros à quatre, ça fait combien chacun", "31,5"), ("20 % de 60 euros", "12"), ("divise 90 par 3", "30")])
    func sums(_ said: String, _ wanted: String) { #expect(Arithmetic(said, decimalSeparator: ",")?.answer.hasSuffix("= \(wanted)") == true, "\(String(describing: Arithmetic(said, decimalSeparator: ",")))") }

    @Test("Light and lock are keys", arguments: [("baisse la luminosité", "brightnessdown"), ("c'est trop lumineux là, baisse la luminosité", "brightnessdown"), ("mets l'écran plus lumineux", "brightnessup"), ("verrouille l'écran je vais manger", "q")])
    func keys(_ said: String, _ key: String) {
        guard case .press(let combo)? = plan(said)?.steps.first else { return #expect(Bool(false), "\(String(describing: plan(said)))") }
        #expect(combo.key == key)
    }

    @Test("Found, made and planned in the right app") func apps() {
        func typed(_ said: String) -> String? { plan(said)?.steps.compactMap { if case .type(let text, _) = $0 { text } else { nil } }.first }
        #expect(typed("retrouve la note où j'avais mis le code de la porte") == "code de la porte")
        #expect(typed("crée un dossier qui s'appelle vacances sur le bureau") == "Vacances")
        #expect(typed("mets-moi un rendez-vous chez le coiffeur vendredi à quinze heures")?.contains("coiffeur vendredi à quinze heures") == true)
    }

    @Test("Other requests are not taken for these", arguments: [
        "mets le son de la vidéo", "active le mode lecture", "éteins la télé", "mets la chanson suivante", "ferme la session de travail dans l'onglet", "combien coûte un vélo", "mets une heure de réunion",
        "dans combien de temps arrive le colis", "crée un dossier partagé", "trouve des photos de chatons", "comment s'écrit ce mot",
    ])
    func others(_ said: String) {
        for step in plan(said)?.steps ?? [] {
            if case .openURL(let url, _) = step { #expect(MacControl(address: url) == nil && !url.hasPrefix("file"), "\(url)") }
            if case .type = step { #expect(Bool(false), "\(step)") }
        }
    }

    @Test("What must not be done is no step") func refused() {
        #expect(Relay.read("accepte pas les cookies, refuse tout")?.parts == [.step("refuse tout")])
    }

    @Test("A drawing changes with the next words") func changed() {
        let heart = Drawing.read("dessine un cœur")
        let green = heart?.changed(by: "refais-le mais plus gros et en vert")
        #expect(green?.color == "vert" && (green?.size ?? 0) > 200)
        #expect(heart?.changed(by: "en haut à droite")?.target == .spot(x: 0.8, y: 0.25))
        #expect(heart?.changed(by: "écris plus gros") == nil && heart?.changed(by: "baisse le son") == nil)
        #expect(Drawing.read("euh dessine un cœur, enfin un grand cœur rose").map { ($0.size, $0.color) }.map { $0 == (300, "rose") } == true)
        #expect(Drawing.read("fais-moi une maison avec un toit rouge et une porte")?.shape == .house)
        #expect(Drawing.read("tu peux me faire un petit bonhomme en bas à droite ?")?.shape == .person)
        #expect(Drawing.read("dessine un soleil en haut à gauche et un nuage à côté")?.also.map(\.shape) == [.cloud])
        #expect(Drawing.read("efface tout ce que t'as dessiné")?.target == .nothing)
        for other in ["fais un café", "fais une croix dans la case", "fais une maison dans Minecraft", "trace un itinéraire", "fais une fleur à Paul"] { #expect(Drawing.read(other) == nil, "\(other)") }
    }

    @Test func drawsDespiteSpellingAndKeepsPages() {
        #expect(Drawing.read("fait un caré bleu")?.shape == .box)
        #expect(plan("ajoute cette page à mes favoris", "com.apple.Safari")?.note == "bookmark")
    }
}
