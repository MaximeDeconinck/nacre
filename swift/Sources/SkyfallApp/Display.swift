import Foundation
import SkyfallCore
import SkyfallL10n
import SkyfallSession

// ---------------------------------------------------------------------------
// Display: the session's words in the language of the request, only where a
// person sees or hears them. The snapshot keeps the original English: the
// app's logic, the action log and the coding agents work with that. What is
// not in here is shown as it is, so an answer or the name of a button stays.
// ---------------------------------------------------------------------------

enum Display {
    /// Of the request at hand, else of the app.
    static var l10n: L10n { isFrench ? .french : .english }
    static var isFrench: Bool { Tongue.current == .french }
    static func say(_ french: @autoclosure () -> String, _ english: @autoclosure () -> String) -> String { isFrench ? french() : english() }

    /// An address as people read it: "Documents", "« Teddy Riner » sur
    /// fr.wikipedia.org", "youtube.com". Anything else stays as it is.
    static func place(_ raw: String) -> String {
        if let control = MacControl(address: raw) { return control.name }
        guard raw.contains("://"), let parts = URLComponents(string: raw) else { return raw }
        if parts.scheme == "file" { return inline(URL(string: raw)?.lastPathComponent ?? raw) }
        guard var host = parts.host else { return raw }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        let names = ["q", "search", "search_query", "k", "text", "search_text"]
        if let query = parts.queryItems?.first(where: { names.contains($0.name) })?.value, !query.isEmpty { return inline(query) + say(" sur ", " on ") + host }
        return host
    }

    /// "Ouvrir youtube.com", or what a control of Nacre's own does.
    static func opening(_ raw: String) -> String { MacControl(address: raw)?.act ?? say("Ouvrir ", "Open ") + place(raw) }

    /// A status, an error, a question, a reason or the title of a step.
    static func text(_ raw: String) -> String {
        guard isFrench else { return english(raw) }
        if let whole = wholes[raw] { return whole }
        for rule in rules {
            guard let match = try? rule.pattern.wholeMatch(in: raw) else { continue }
            let parts = (1..<match.count).map { match[$0].substring.map(String.init) ?? "" }
            return rule.words(parts)
        }
        // What Skyfall words itself.
        return SessionDisplay(.french).question(raw)
    }

    /// The session's own words, with the addresses as people read them.
    private static func english(_ raw: String) -> String {
        func rest(_ start: String, _ end: String = "") -> String? { raw.hasPrefix(start) && raw.hasSuffix(end) && raw.count > start.count + end.count ? String(raw.dropFirst(start.count).dropLast(end.count)) : nil }
        if let said = rest("Answer: ") { return said }
        if let said = rest("Declined: ") { return english(said) }
        if let said = rest("Continuing: ") { return "Going on: " + english(said) }
        if let said = rest("Did you mean ", "? Reply yes or no.") { return "Did you mean “\(said)”?" }
        if let address = rest("Proposed: open ") { return "Proposed: " + (MacControl(address: address)?.act ?? "open " + place(address)) }
        if let address = rest("Opening ", "…") { return (MacControl(address: address)?.act ?? "Opening " + place(address)) + "…" }
        if let address = rest("Open ") { return opening(address) }
        // Said of the app, never inside somebody's own words.
        for own in ["Skyfall is not sure", "Skyfall can't click", "Skyfall clicks only", "through Skyfall.", "Skyfall is set to never", "Let Skyfall "] where raw.contains(own) {
            return raw.replacing(own, with: own.replacing("Skyfall", with: "Nacre"), maxReplacements: 1)
        }
        return raw
    }

    /// An answer. The model writes it in the person's language; only what
    /// Skyfall says about the control under the mouse is English.
    static func reply(_ raw: String) -> String {
        guard !raw.hasPrefix("This ") else { return text(raw) }
        // "7,99 €" stays on one line.
        return raw.replacingOccurrences(of: #"(?<=\d) (?=[€%])"#, with: "\u{00A0}", options: .regularExpression)
    }

    /// `text` for one line of the bar: the middle of a long one is left out.
    static func line(_ raw: String, limit: Int = 58) -> String {
        let text = text(raw)
        guard text.count > limit else { return text }
        // The end says why or where to: "Réglages › Voix".
        return text.prefix(limit * 2 / 3).trimmingCharacters(in: .whitespaces) + "\u{2026}"
            + text.suffix(limit / 3 - 1).trimmingCharacters(in: .whitespaces)
    }

    /// How an entry of the history ended.
    static func result(_ raw: String) -> String {
        guard isFrench else { return raw.hasPrefix("failed: ") ? "failed: " + text(String(raw.dropFirst("failed: ".count))) : raw }
        if raw.hasPrefix("failed: ") { return "échec : \(text(String(raw.dropFirst("failed: ".count))))" }
        if raw.hasPrefix("stopped (") { return "arrêté" }
        if raw.hasPrefix("paused (") { return "en pause" }
        return [
            "done": "fait", "done (no visible change)": "fait, sans changement visible", "stopped": "arrêté",
            "paused": "en pause", "undone": "annulé",
        ][raw] ?? raw
    }

    // MARK: Pieces

    /// A direction inside a sentence.
    static func direction(_ raw: String) -> String {
        guard isFrench else { return raw }
        return ["up": "vers le haut", "down": "vers le bas", "left": "vers la gauche", "right": "vers la droite"][raw] ?? raw
    }

    static func policy(_ policy: ActingPolicy) -> String {
        switch policy {
        case .ask: say("Demander pour chaque app", "Ask for each app")
        case .showOnly: say("Seulement me montrer", "Only show me")
        case .always: say("Autoriser dans toutes les apps", "Allow in all apps")
        case .neverAsk: say("Ne jamais demander, même avant d’envoyer ou de supprimer", "Never ask, not even before sending or deleting")
        }
    }

    static func permission(_ app: AppPermissionRequest) -> String {
        guard isFrench else { return app.opens ? "May Nacre open and use \(app.name)?" : "May Nacre click and type in \(app.name)?" }
        return app.opens ? "Nacre peut-il ouvrir et utiliser \(app.name) ?" : "Nacre peut-il cliquer et écrire dans \(app.name) ?"
    }

    /// What a confirmation is about: "cliquer sur « Envoyer »".
    static func act(_ details: ConfirmationDetails) -> String {
        let target = quotes(details.target)
        guard isFrench else {
            if details.action == "Open" { let words = opening(details.target); return words.prefix(1).lowercased() + words.dropFirst() }
            return details.action == "Complete" ? "finish the request" : details.action.prefix(1).lowercased() + details.action.dropFirst() + " " + target
        }
        switch details.action {
        case "Click": return "cliquer sur \(target)"
        case "Choose": return "choisir \(target)"
        case "Press": return "appuyer sur \(target)"
        case "Type": return "écrire \(target)"
        case "Open":
            let words = opening(details.target)
            return words.prefix(1).lowercased() + words.dropFirst()
        case "Point": return "montrer \(target)"
        case "Highlight": return "surligner \(target)"
        case "Draw": return "dessiner " + target.replacing("in ", with: "dans ", maxReplacements: 1)
        case "Complete": return "terminer la demande"
        default:
            let words = details.action.split(separator: " ").map(String.init)
            guard words.first == "Scroll", words.count > 1 else { return "\(details.action) \(target)" }
            return "faire défiler \(direction(words[1]))"
        }
    }

    static func app(_ name: String) -> String { name == "the front app" ? say("l’app au premier plan", name) : name }

    /// "Send" and “Send” as « Send ».
    static func quotes(_ text: String) -> String {
        guard text.count > 1, let first = text.first, let last = text.last,
              (first == "\"" && last == "\"") || (first == "\u{201C}" && last == "\u{201D}") else { return text }
        return named(text.dropFirst().dropLast())
    }
    private static func inline(_ name: String) -> String { say("« \(name) »", "“\(name)”") }
    private static func named(_ name: some StringProtocol) -> String { say("«\u{A0}\(name)\u{A0}»", "“\(name)”") }

    private static func reason(_ raw: String) -> String {
        if let known = reasons[raw] { return known }
        if raw.hasSuffix(". Look again.") { return reason(String(raw.dropLast(" Look again.".count + 1))) }
        return text(raw)
    }

    // MARK: Words

    private static let reasons = [
        "you took over": "tu as repris la main",
        "you are typing": "tu écris",
        "you are using the mouse. The agent goes on when you leave it":
            "tu utilises la souris. L’agent reprend quand tu la lâches",
        "the address did not reach the field": "l’adresse n’est pas arrivée dans le champ",
        "the text did not reach the field": "le texte n’est pas arrivé dans le champ",
        "the address field did not open": "la barre d’adresse ne s’est pas ouverte",
        "refused to type that command": "cette commande n’est pas écrite, par sécurité",
        "interrupted": "interrompu",
        "could not read the current screen": "l’écran n’a pas pu être lu",
        "a dialog opened in the meantime": "une fenêtre de dialogue s’est ouverte entre-temps",
    ]

    private static let wholes: [String: String] = reasons.merging([
        "Listening…": "J’écoute…",
        "Hold ⌥Space to talk": "Maintiens ⌥Espace pour parler",
        "Finding target…": "Je cherche où agir…",
        "Acting…": "J’agis…",
        "Answering…": "Je réponds…",
        "Finishing…": "Je termine…",
        "Drawing…": "Je dessine…",
        "Looking at the screen…": "Je regarde l’écran…",
        "Done": "C’est fait",
        "Resumed": "C’est reparti",
        "Stopped": "Arrêté",
        "No action proposed": "Aucune action trouvée",
        "Confirmation needs a physical click or key press": "Confirme avec un vrai clic ou une touche",
        "Confirmation refused: hardware input required": "Confirmation refusée : il faut un vrai clic",
        "Irreversible actions need a click or key press": "Une action irréversible demande un clic ou une touche",
        "No answer, so nothing was done": "Pas de réponse, donc rien n’a été fait",
        "Confirmation timed out": "Pas de confirmation à temps",
        "Waiting until you leave the mouse alone": "J’attends que tu lâches la souris",
        "That click came from a program. Use the mouse or trackpad itself.":
            "Ce clic vient d’un programme. Utilise la souris ou le trackpad.",
        "Type passwords yourself; voice is not used for password fields.":
            "Écris toi-même les mots de passe : la voix n’y sert pas.",
        "Type passwords yourself.": "Écris toi-même les mots de passe.",
        "This app is reading a password. Type that yourself.":
            "Cette app lit un mot de passe. Écris-le toi-même.",
        "Say the name next to the one you mean.": "Dis le nom affiché à côté du bon.",
        "Loading voice model…": "Chargement du modèle vocal…",
        "Starting Apple speech…": "Démarrage de la reconnaissance vocale…",
        "A coding agent asked for this. Click the button to allow it.":
            "Un agent de code le demande. Clique sur le bouton pour l’autoriser.",
        "Okay, cancelled. Say the request again.": "D’accord, annulé. Redis ta demande.",
        "Say the whole request again, for example \u{201C}open Safari\u{201D}.":
            "Redis toute la demande, par exemple « ouvre Safari ».",
        "Skyfall is not sure this step is harmless. It may spend, send, delete or change something.":
            "Nacre n’est pas sûr que cette étape soit sans risque. Elle peut dépenser, envoyer, supprimer ou modifier quelque chose.",
        "Skyfall can't click or type yet: it needs Input Monitoring (System Settings › Privacy & Security) to notice when you take over.":
            "Nacre ne peut pas encore cliquer ni écrire : autorise-le dans Réglages Système › Confidentialité et sécurité › Surveillance de l’entrée.",
        "There is no page to go back to in this tab.": "Il n’y a pas de page précédente dans cet onglet.",
        "There is no next page in this tab.": "Il n’y a pas de page suivante dans cet onglet.",
        "I could not read the screen.": "Je n’ai pas pu lire l’écran.",
        "I can't tell what comes next. Check whether it is finished.": "Je ne vois pas la suite. Vérifie si c’est terminé.",
        "I looked further down and did not find it.": "J’ai cherché plus bas et je ne l’ai pas trouvé.",
        "The model is not available.": "Le modèle n’est pas disponible.",
        "I could not plan the next step.": "Je n’ai pas trouvé l’étape suivante.",
        "I won't type that command.": "Je n’écris pas cette commande.",
        "I don't see a field to type in.": "Je ne vois pas de champ où écrire.",
        "I don't see that on this screen.": "Je ne le vois pas à l’écran.",
        "Which element did you mean?": "De quel élément parles-tu ?",
        "Which field did you mean?": "De quel champ parles-tu ?",
        "Which app did you mean?": "De quelle app parles-tu ?",
        "Which keys?": "Quelles touches ?",
        "Screen capture failed": "La capture de l’écran a échoué",
        // Steps.
        "Understand": "Comprendre",
        "Find target": "Trouver",
        "Find files": "Trouver les fichiers",
        "Create folder": "Créer le dossier",
        "Ask": "Demander",
        "Answer": "Répondre",
        "Decline": "Refuser",
        "Draw": "Dessiner",
        "Next step after this one runs": "La suite",
        "rule": "règle", "model": "modèle", "vision": "vision",
        // Undo.
        "Undo typing": "Annuler la saisie",
        "Reopen tab": "Rouvrir l’onglet",
        "Put Back": "Remettre en place",
    ]) { $1 }

    private struct Rule {
        let pattern: Regex<AnyRegexOutput>
        let words: ([String]) -> String

        init(_ pattern: String, _ words: @escaping ([String]) -> String) {
            // Written below and covered by DisplayTests: a mistake shows there.
            self.pattern = try! Regex(pattern).dotMatchesNewlines()
            self.words = words
        }
    }

    /// The first that fits the whole text counts.
    nonisolated(unsafe) private static let rules: [Rule] = [
        Rule("Paused — (.+) is not in front\\. The agent (?:goes on|draws the rest) when you go back to it") {
            "En pause : \($0[0]) n’est plus au premier plan. L’agent reprend quand tu y reviens"
        },
        Rule("Paused — (.+)") { "En pause : \(reason($0[0]))" },
        Rule("Stopped — released \\d+ held input\\(s\\)") { _ in "Arrêté, touches relâchées" },
        Rule("Stopped — limit of (\\d+) actions per request\\. Please make a new request\\.") {
            "Arrêté : limite de \($0[0]) actions par demande. Fais une nouvelle demande."
        },
        Rule("Stopped — (.+)\\. Try again\\?") { "Arrêté : \(reason($0[0])). On réessaie ?" },
        Rule("Stopped — (.+)") { "Arrêté : \(reason($0[0]))" },
        Rule("Proposed: press (.+)") { "Proposé : appuyer sur \($0[0])" },
        Rule("Proposed: type \"(.*)\"") { "Proposé : écrire « \($0[0]) »" },
        Rule("Proposed: scroll (.+)") { "Proposé : défiler \(direction($0[0]))" },
        Rule("Proposed: draw") { _ in "Proposé : dessiner" },
        Rule("Proposed: open (.+)") { MacControl(address: $0[0])?.act.map { "Proposé : \($0)" } ?? "Proposé : ouvrir \(place($0[0]))" },
        Rule("Proposed: point at (.+)") { "Proposé : montrer \($0[0])" },
        Rule("Proposed: highlight (.+)") { "Proposé : surligner \($0[0])" },
        Rule("Proposed: (.+)") { "Proposé : \($0[0])" },
        Rule("Answer: (.+)") { $0[0] },
        Rule("Declined: (.+)") { text($0[0]) },
        Rule("Confirm: (.+)") { "Confirme : \(summary($0[0]))" },
        Rule("Continuing: (.+)") { "Je continue : \(text($0[0]))" },
        Rule("Pressing (.+)…") { "J’appuie sur \($0[0])…" },
        Rule("Typing \"(.*)\"…") { "J’écris « \($0[0]) »…" },
        Rule("Clicking (.+)…") { "Je clique sur \($0[0])…" },
        Rule("Choosing (.+)…") { "Je choisis \($0[0])…" },
        Rule("Scrolling (.+)…") { "Je fais défiler \(direction($0[0]))…" },
        Rule("Opening (.+)…") { MacControl(address: $0[0])?.act.map { "\($0)…" } ?? "J’ouvre \(place($0[0]))…" },
        Rule("Pointing at (.+)…") { "Je montre \($0[0])…" },
        Rule("Highlighting (.+)…") { "Je surligne \($0[0])…" },
        Rule("Switch back to (.+) to undo") { "Reviens à \($0[0]) pour annuler" },
        Rule("(Undo typing|Reopen tab|Put Back) — (.+)") { "\(text($0[0])) : \($0[1])" },
        // Steps.
        Rule("Type \"(.*)\"") { "Écrire « \($0[0]) »" },
        Rule("Scroll (up|down|left|right)") { "Défiler \(direction($0[0]))" },
        Rule("Open (.+)") { opening($0[0]) },
        Rule("Click (.+)") { "Cliquer sur \($0[0])" },
        Rule("Point at (.+)") { "Montrer \($0[0])" },
        Rule("Highlight (.+)") { "Surligner \($0[0])" },
        // Questions and reasons.
        Rule("Did you mean (.+)\\? Reply yes or no\\.") { "Voulais-tu dire « \($0[0]) » ?" },
        Rule("I'm not sure what to do about “(.+)”\\. Can you say it another way\\?") {
            "Je ne sais pas quoi faire pour « \($0[0]) ». Peux-tu le dire autrement ?"
        },
        Rule("The screen changed \\((.+)\\)\\. Say the request again to retry\\.") {
            "L’écran a changé : \(reason($0[0])). Redis ta demande pour réessayer."
        },
        Rule("I reached the limit of (\\d+) actions for one request\\. Please make a new request\\.") {
            "J’ai atteint la limite de \($0[0]) actions par demande. Fais une nouvelle demande."
        },
        Rule("There are (\\d+) controls called “(.+)”\\. Say the name next to the one you mean\\.") {
            "Il y a \($0[0]) éléments nommés « \($0[1]) ». Dis le nom affiché à côté du bon."
        },
        Rule("I could not find (.+) on this (?:page|screen)\\.") { "Je n’ai pas trouvé \($0[0]) à l’écran." },
        Rule("I don't see one field called (.+)\\. Which field did you mean\\?") {
            "Je ne vois pas de champ nommé « \($0[0]) ». De quel champ parles-tu ?"
        },
        Rule("Which (.+) did you mean\\?") { "Quel élément « \($0[0]) » veux-tu dire ?" },
        Rule("Nothing on this screen matches (.+)\\.") { "Rien à l’écran ne correspond à \($0[0])." },
        Rule("(.+) is already on\\.") { "\($0[0]) est déjà activé." },
        Rule("(.+) is already off\\.") { "\($0[0]) est déjà désactivé." },
        Rule("(.+) has nothing to [a-z ]+\\.") { "\($0[0]) ne propose pas cette commande." },
        Rule("“(.+)” is no longer on screen\\. Say the whole request again\\.") {
            "« \($0[0]) » n’est plus à l’écran. Redis toute la demande."
        },
        Rule("I did “(.+)” and can't tell what comes next\\. Check whether it is finished\\.") {
            "J’ai fait « \(text($0[0])) », mais je ne vois pas la suite. Vérifie si c’est terminé."
        },
        Rule("I did “(.+)”, but the screen did not change\\.") {
            "J’ai fait « \(text($0[0])) », mais l’écran n’a pas changé."
        },
        Rule("That is in (.+)\\. Skyfall clicks only in the app in front\\.") {
            "C’est dans \($0[0]). Nacre ne clique que dans l’app au premier plan."
        },
        Rule("Coding agents can’t use (.+) through Skyfall\\.") {
            "Les agents de code ne peuvent pas utiliser \($0[0]) avec Nacre."
        },
        Rule("Skyfall is set to never act in (.+)\\. You can change that in Settings › Actions\\.") {
            "Nacre n’agit jamais dans \($0[0]). Cela se change dans Réglages › Actions."
        },
        Rule("Let Skyfall open and use (.+)\\?") { "Nacre peut-il ouvrir et utiliser \($0[0]) ?" },
        Rule("Let Skyfall click and type in (.+)\\?") { "Nacre peut-il cliquer et écrire dans \($0[0]) ?" },
        Rule("This is “(.+)”, an? .+ in (.+?)\\.(.*)") { "C’est « \($0[0]) », dans \($0[1]).\(state($0[2]))" },
        Rule("This .+ in (.+) has no name, so I can’t say what it does\\.(.*)") {
            "Cet élément de \($0[0]) n’a pas de nom : je ne peux pas dire ce qu’il fait.\(state($0[1]))"
        },
        // Errors.
        Rule("could not open (.+)") { "impossible d’ouvrir \($0[0])" },
        Rule("(.+) changed in the meantime") { "« \($0[0]) » a changé entre-temps" },
        Rule("Could not plan the next step: (.+)") { "Je n’ai pas trouvé l’étape suivante : \($0[0])" },
        Rule("Did you mean (.+)\\?") { "Voulais-tu dire « \($0[0]) » ?" },
        Rule("(?:screen walk|cascade) failed \\((.+)\\)") { "Je n’ai pas pu lire l’écran (\($0[0]))" },
        Rule("microphone failed to start \\((.+)\\)") { "Le micro n’a pas démarré (\($0[0]))" },
        Rule("Apple speech unavailable \\((.+)\\)") { "Reconnaissance vocale indisponible (\($0[0]))" },
    ]

    /// "Click "Send" in Mail", as `ConfirmationDetails.summary` puts it.
    private static func summary(_ raw: String) -> String {
        guard let split = raw.range(of: " in ", options: .backwards),
              let space = raw.firstIndex(of: " "), space < split.lowerBound else { return raw }
        let details = ConfirmationDetails(
            action: String(raw[..<space]), target: String(raw[raw.index(after: space)..<split.lowerBound]),
            app: String(raw[split.upperBound...])
        )
        return "\(act(details)) dans \(app(details.app))"
    }

    private static func state(_ raw: String) -> String {
        raw.replacing("It is on.", with: "C’est activé.").replacing("It is off.", with: "C’est désactivé.")
            .replacing("It can’t be used right now.", with: "Il ne peut pas servir pour l’instant.")
    }
}
