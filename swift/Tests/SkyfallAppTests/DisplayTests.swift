import SkyfallSession
@testable import SkyfallCore
import Testing
@testable import SkyfallApp

/// What the session says in English is shown in French.
struct DisplayTests {
    @Test("Session words are shown in French", arguments: [
        ("Listening…", "J’écoute…"),
        ("Done", "C’est fait"),
        ("Hold ⌥Space to talk", "Maintiens ⌥Espace pour parler"),
        ("Understand", "Comprendre"),
        ("Find target", "Trouver"),
        ("Type \"https://youtube.com\"", "Écrire « https://youtube.com »"),
        ("Did you mean Rechercher sur le Web? Reply yes or no.", "Voulais-tu dire « Rechercher sur le Web » ?"),
        ("Open file:///Users/moi/Documents/", "Ouvrir « Documents »"),
        ("Open https://www.google.com/search?q=match%20de%20foot", "Ouvrir « match de foot » sur google.com"),
        ("Open https://www.youtube.com", "Ouvrir youtube.com"),
        ("Open Safari", "Ouvrir Safari"),
        ("I did “Click Envoyer” and can't tell what comes next. Check whether it is finished.", "J’ai fait « Cliquer sur Envoyer », mais je ne vois pas la suite. Vérifie si c’est terminé."),
        ("I can't tell what comes next. Check whether it is finished.", "Je ne vois pas la suite. Vérifie si c’est terminé."),
        ("There is no page to go back to in this tab.", "Il n’y a pas de page précédente dans cet onglet."),
        ("the address did not reach the field", "l’adresse n’est pas arrivée dans le champ"),
        ("Confirm: Click \"Send\" in Mail", "Confirme : cliquer sur «\u{00A0}Send\u{00A0}» dans Mail"),
    ])
    func words(raw: String, shown: String) {
        #expect(Display.text(raw) == shown)
    }

    @Test("A step, an app and an unknown text pass through")
    func untouched() {
        for raw in ["⌘L", "Safari", "Rechercher", "No permission"] { #expect(Display.text(raw) == raw) }
    }

    @Test("The model's own answer is not translated")
    func answers() {
        #expect(Display.reply("Done is the last word.") == "Done is the last word.")
        #expect(Display.reply("Il coûte 7,99 €.") == "Il coûte 7,99\u{00A0}€.")
    }

    @Test("A long line keeps its end")
    func line() {
        let shown = Display.line(String(repeating: "a", count: 90) + " Réglages")
        #expect(shown.count <= 59)
        #expect(shown.hasSuffix("Réglages"))
    }

    /// A yes that bins a file must not read "Ouvrir".
    @Test func theBinSaysSo() {
        let url = MacControl.select("vieux brouillon", .binned).address
        #expect(Display.act(ConfirmationDetails(action: "Open", target: url, app: "Finder")) == "mettre « vieux brouillon » à la corbeille")
        #expect(Display.text("Open \(url)") == "Mettre « vieux brouillon » à la corbeille")
        #expect(Display.act(ConfirmationDetails(action: "Open", target: "https://www.youtube.com", app: "Safari")) == "ouvrir youtube.com")
    }

    @Test("Session words after a request in English", arguments: [
        ("Listening…", "Listening…"),
        ("Did you mean Search the Web? Reply yes or no.", "Did you mean “Search the Web”?"),
        ("Open file:///Users/me/Documents/", "Open “Documents”"),
        ("Open https://www.google.com/search?q=football%20tonight", "Open “football tonight” on google.com"),
        ("Opening https://www.youtube.com…", "Opening youtube.com…"),
        ("Answer: The rent is £640.", "The rent is £640."),
        ("Skyfall is not sure what you mean", "Nacre is not sure what you mean"),
        ("Type \"Skyfall trailer\"", "Type \"Skyfall trailer\""),
    ])
    func english(raw: String, shown: String) {
        Tongue.$fixed.withValue(.english) { #expect(Display.text(raw) == shown) }
    }

    @Test func englishQuestions() {
        Tongue.$fixed.withValue(.english) {
            #expect(Display.act(ConfirmationDetails(action: "Click", target: "\"Send\"", app: "Mail")) == "click “Send”")
            #expect(Display.act(ConfirmationDetails(action: "Open", target: "https://www.youtube.com", app: "Safari")) == "open youtube.com")
            #expect(Display.permission(AppPermissionRequest(bundleId: "com.apple.Safari", name: "Safari")) == "May Nacre click and type in Safari?")
        }
    }
}
