import Foundation

// ---------------------------------------------------------------------------
// Intents: what a request asks for when no rule knows its wording
//
// People say one thing in countless ways, and rules written by hand passed
// 90 of the 90 phrases they were tuned on but 41 of 70 new ones. So d1 picks
// what is wanted from a closed list, and the request is put again in words the
// rules know: "je n'ai plus besoin de cet onglet, enlève-le" is "ferme
// l'onglet". The rules then act as they would for those words.
//
// Requests about one control on the screen, vague ones and questions about
// the page are "none", and go on to the choice among the controls.
// ---------------------------------------------------------------------------

/// From here on the intent is acted on.
let INTENT_THRESHOLD = 0.45
/// From here on it is acted on when nothing else fits either.
let MAYBE_INTENT_THRESHOLD = 0.35

private enum Slot: Sendable {
    /// Words the rules know.
    case said(String)
    /// The same, for what the person has to agree to.
    case asked(String)
    /// The name in the request, put into words the rules know.
    case named(@Sendable (String) -> String)
    case site, search
    case sum, text, app
}

/// A search said without a place goes to the site in front when it has one,
/// "un cours de yoga" on YouTube; a question goes to Google.
func webSearch(_ query: String, front: KnownSite?) -> String {
    let first = French.plain(query).first ?? ""
    let asks = Array(English.questionWords) + ["quel", "quelle", "quels", "quelles", "combien", "quand", "comment", "pourquoi", "ou", "a", "est", "prix", "meteo", "horaires", "horaire"]
    guard let front, front != .google, !asks.contains(first) else { return "cherche \(query) sur internet" }
    return "cherche \(query) sur \(front.rawValue)"
}

private let intents: [(means: String, slot: Slot)] = [
    ("Go to the page or article about a person, place or subject", .named { "va sur la page de \($0)" }),
    ("Go to a website given by its name", .site),
    (
        "Search the internet for something, or find out a fact that is not on this screen (news, prices, TV, opening hours, weather)",
        .search
    ),
    ("Open an application", .app),
    ("Open a folder of the Mac, such as Documents or Downloads", .named { "ouvre le dossier \($0)" }),
    ("Open a new empty tab", .said("ouvre un nouvel onglet")), ("Close this tab", .said("ferme l'onglet")),
    ("Reopen the tab that was just closed", .said("rouvre l'onglet fermé")),
    ("Switch to the next or the other tab", .said("onglet suivant")), ("Switch to the previous tab", .said("onglet précédent")),
    ("Go back to the previous page", .said("page précédente")), ("Go forward to the next page", .said("page suivante")),
    ("Reload the page", .said("recharge la page")), ("Scroll down", .said("descends")), ("Scroll up", .said("monte")),
    ("Go to the very top of the page", .said("tout en haut")), ("Go to the very bottom of the page", .said("tout en bas")),
    ("Make the text or the page bigger (zoom in)", .said("zoome")), ("Make the text or the page smaller (zoom out)", .said("dézoome")),
    ("Pause the video or the music", .said("mets pause")), ("Play or resume the video or the music", .said("lecture")),
    ("Play the next video or song", .said("vidéo suivante")), ("Play the previous video or song", .said("vidéo précédente")),
    ("Show the video on the whole screen", .said("mets la vidéo en plein écran")),
    ("Turn the volume up", .said("monte le son")), ("Turn the volume down", .said("baisse le son")),
    ("Turn the sound off completely", .said("coupe le son")), ("Minimize the window", .said("réduis la fenêtre")),
    ("Make the window full screen", .said("mets la fenêtre en plein écran")), ("Close this window", .said("ferme la fenêtre")),
    ("Hide this app", .said("cache l'application")), ("Quit this app", .asked("quitte l'application")),
    ("Undo the last change, take back a mistake", .said("annule la dernière action")), ("Redo what was undone", .said("rétablis")),
    ("Copy the selection", .said("copie")), ("Paste what was copied", .said("colle")), ("Cut the selection", .said("coupe")),
    ("Select everything", .said("sélectionne tout")), ("Save the document", .said("enregistre")), ("Print", .said("imprime")),
    ("Write a text that is given in the request", .text), ("Work out a sum, a calculation", .sum),
]

/// The request in words the rules know, and how sure d1 is; nil when none of
/// the intents fits.
func intent(
    _ task: String, elements: [Element], frontApp: FrontAppInfo?, model: any ChoosingModel
) throws -> (task: String, p: Double, needsYes: Bool)? {
    let title = frontApp?.title.map { " showing \"\($0.prefix(120))\"" } ?? ""
    let picked = try model.choose(
        "What does the user want the Mac to do?",
        about: "The user of a Mac, in the app \(frontApp?.name ?? "in front")\(title), said in \(Tongue.current.name): \"\(task)\"",
        options: intents.map(\.means),
        none: "None of these: it is unclear, a question about the text on the screen, or about one button or item of this screen"
    )
    guard let index = picked.index, picked.p >= MAYBE_INTENT_THRESHOLD else { return nil }
    // "Le virement, tu peux le faire partir" closed the tab: what is about a
    // tab or a window names it, and what cannot be seen again is certain.
    let means = intents[index].means, said0 = Set(French.plain(task))
    if means.contains(" tab"), said0.isDisjoint(with: ["onglet", "onglets", "page", "tab", "tabs"]) { return nil }
    if ["Close", "Quit", "Cut", "Hide"].contains(where: means.hasPrefix), picked.p < 0.7 { return nil }
    if Tongue.current == .english, means.hasPrefix("Undo"), picked.p < 0.7, !English.saysUndo(task) { return nil }
    // "Ouvre le ticket sur l'imprimante" names a thing to open, not to print.
    if ["Print", "Save", "Select everything"].contains(where: means.hasPrefix), ["ouvre", "ouvrir", "clique", "cliquer", "coche", "choisis", "va", "open", "click", "tick", "choose", "pick", "go"].contains(French.plain(withoutPoliteOpening(task)).first ?? "") { return nil }
    let said: String?, needsYes: Bool
    switch intents[index].slot {
    case .said(let words): (said, needsYes) = (words, false)
    case .asked(let words): (said, needsYes) = (words, true)
    case .named(let words): (said, needsYes) = (French.subject(task).map(words), false)
    case .search: (said, needsYes) = (French.subject(task).map { webSearch($0, front: .inFront(frontApp, elements: elements)) }, false)
    case .site:
        // "Get Wikipedia up for my homework": the site is the name that is known.
        if Tongue.current == .english {
            let words = French.split(task)
            for length in [3, 2, 1] where length <= words.count {
                for start in 0...(words.count - length) {
                    if let address = English.siteAddress(String(task[words[start].range.lowerBound..<words[start + length - 1].range.upperBound])) { return ("go to \(address)", picked.p, false) }
                }
            }
        }
        (said, needsYes) = (French.subject(task).map { name in
            // A name without a known address is a subject on the site in front.
            French.siteAddress(name) == nil && KnownSite.inFront(frontApp, elements: elements) != nil
                ? "va sur la page de \(name)" : "va sur le site de \(name)"
        }, false)
    case .app: (said, needsYes) = (French.subject(task).map { "ouvre \($0)" }, false)
    case .text: (said, needsYes) = (French.dictated(task).map { "écris \($0)" }, false)
    case .sum: (said, needsYes) = (French.sum(task).map { "calcule \($0)" }, false)
    }
    return said.map { ($0, picked.p, needsYes) }
}

extension French {
    /// "Combien il coûte ?", "elle ferme quand ?": about what was just seen, and
    /// nothing that a search engine could know.
    static func pointsBack(_ task: String) -> Bool {
        if Tongue.current == .english { return English.pointsBack(task) }
        let said = plain(task).joined(separator: " "), it = "(?:il|elle|ils|elles|ca|celui ci|celle ci|celui la|celle la)"
        let asks = "(?:combien|quand|ou|quel prix|a quelle heure|pourquoi|comment|c est quand qu|jusqu a quand|de quand)", verb = "[a-z]+"
        return said.range(of: "^(?:et |bon |alors )?(?:\(asks)(?: est ce qu\\w*)? \(it) \(verb)|\(it) \(verb) \(asks)|\(asks) \(verb) (?:t )?\(it))(?: (?:deja|encore|exactement|au juste|en tout))?$", options: .regularExpression) != nil
            && said.range(of: "\\b(?:pleut|neige|fait|faut|va)\\b", options: .regularExpression) == nil
    }

    /// "Retrouve-moi le mail de Hugo" may well start in the search field.
    static func searches(_ task: String) -> Bool {
        !Set(plain(task)).isDisjoint(with: ["cherche", "chercher", "recherche", "rechercher", "trouve", "trouver", "retrouve", "retrouver", "find", "search", "look"])
    }

    /// Words around the name in a request, wherever they stand before it.
    private static let around: Set<String> = [
        "je", "j", "on", "tu", "il", "me", "m", "moi", "nous", "y", "en", "ne", "n", "se", "s", "si", "a", "au", "aux", "sur", "dans", "vers", "pour",
        "le", "la", "les", "l", "un", "une", "des", "du", "de", "d", "ce", "cet", "cette", "celle", "celui", "ceux", "mon", "ma", "mes", "et", "puis",
        "maintenant", "ensuite", "alors", "bon", "ok", "allez", "euh", "vite", "plutot", "aussi", "encore", "juste", "peu", "bien", "ca",
        "veux", "voudrais", "voulais", "aimerais", "aurais", "aime", "envie", "besoin", "faut", "faudrait", "peux", "pourrais", "voir", "revoir", "lire",
        "savoir", "connaitre", "regarder", "regarde", "jeter", "oeil", "coup", "infos", "info", "informations", "page", "pages", "article", "fiche", "site",
        "internet", "web", "google", "dossier", "application", "appli", "app", "logiciel", "direction", "quelque", "quelques", "chose", "choses", "truc", "trucs",
        "propos", "sujet", "est", "soit", "ai", "as", "avoir", "etre", "que", "qu", "qui", "parle", "parlent", "concernant", "recherche", "recherches",
        "tape", "emmene", "amene", "conduis", "dire", "dis", "trouver", "aller", "retrouver", "renseigne", "apprendre", "plus",
    ]
    private static let after: Set<String> = [
        "voila", "stp", "svp", "merci", "quoi", "hein", "la", "maintenant", "vite", "ouvre", "ouvrir", "montre", "montrer", "affiche", "lance", "mets", "va", "y",
        "moi", "le", "les", "l", "tu", "peux", "me", "s", "te", "plait", "il", "vas", "sur", "internet", "google", "wikipedia", "web", "dessus",
    ]

    /// "J'aimerais lire l'article du musée du Louvre" -> "musée du Louvre". A
    /// question keeps its words: a search engine wants them.
    static func subject(_ task: String) -> String? {
        if Tongue.current == .english { return English.subject(task) }
        let text = withoutPoliteEnding(withoutReason(withoutPoliteOpening(task)))
        let all = split(text)
        guard !all.isEmpty else { return nil }
        let asks: Set<String> = ["quel", "quelle", "quels", "quelles", "combien", "quand", "comment", "pourquoi", "ou"]
        if let start = all.prefix(3).firstIndex(where: { asks.contains($0.plain) }) {
            return String(text[all[start == 1 && all[0].plain == "a" ? 0 : start].range.lowerBound...])
        }
        // "Il est né où": nobody but the page in front knows who that is.
        if all.contains(where: { asks.contains($0.plain) && $0.plain != "ou" || $0.exact == "où" }) {
            return ["il", "elle", "ils", "elles"].contains(all[0].plain) ? nil : text
        }
        let isName: (Word) -> Bool = { text[$0.range.lowerBound].isUppercase }
        var words = all[...]
        // The first word has a capital anyway.
        while let first = words.first, words.count > 1, around.contains(first.plain) || infinitive(first.plain) != nil,
            words.startIndex == 0 || !isName(first) { words.removeFirst() }
        while let last = words.last, words.count > 1, after.contains(last.plain), !isName(last) || ["internet", "google", "wikipedia", "web"].contains(last.plain) {
            words.removeLast()
        }
        guard let from = words.first, let to = words.last, words.count > 1 || !around.contains(from.plain) else { return nil }
        return String(text[from.range.lowerBound..<to.range.upperBound])
    }

    /// "Ajoute le texte merci beaucoup" -> "merci beaucoup".
    static func dictated(_ task: String) -> String? {
        if Tongue.current == .english { return English.dictated(task) }
        let text = withoutPoliteOpening(task)
        if let colon = text.range(of: ":") {
            let rest = text[colon.upperBound...].trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { return rest }
        }
        let words = split(text)
        guard let verb = words.first.flatMap({ infinitive($0.plain) }),
            ["ajouter", "ecrire", "noter", "mettre", "taper", "saisir", "entrer", "rediger", "inserer"].contains(verb) else { return nil }
        let lead: Set<String> = ["moi", "le", "la", "les", "ce", "cette", "texte", "phrase", "mot", "mots", "ici", "dedans", "que", "en", "dessous", "a", "suite", "fin", "y"]
        guard let first = words.dropFirst().first(where: { !lead.contains($0.plain) }) else { return nil }
        return String(text[first.range.lowerBound...])
    }

    /// The sum in "combien il reste si j'enlève 37 à 200".
    static func sum(_ task: String) -> String? {
        if Tongue.current == .english { return English.sum(task) }
        let folded = fold(task).replacingOccurrences(of: "['\u{2019}]", with: " ", options: .regularExpression)
        let number = "([0-9]+(?:[.,][0-9]+)?)"
        func find(_ pattern: String, in text: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: pattern), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
            else { return nil }
            return (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
        }
        let unit = "(?: ?(?:euros?|€|%|personnes?|minutes?|heures?|kilos?|kg|km|g))?"
        for (pattern, write) in [
            ("(?:enleve|retire|ote|soustrais|deduis)\\w* \(number)\(unit) (?:a|de|sur) \(number)", { "\($0[1]) - \($0[0])" }),
            ("(?:ajoute|additionne|rajoute)\\w* \(number)\(unit) (?:a|et|avec) \(number)", { "\($0[1]) + \($0[0])" }),
            ("(?:partage|divise|separe)\\w* \(number)\(unit) (?:en|par|entre|a) \(number)", { "\($0[0]) / \($0[1])" }),
            ("\(number)\(unit) (?:partages?|divises?|repartis?) (?:en|par|entre|a) \(number)", { "\($0[0]) / \($0[1])" }),
            ("multiplie\\w* \(number)\(unit) par \(number)", { "\($0[0]) * \($0[1])" }),
            ("moitie de \(number)", { "\($0[0]) / 2" }), ("tiers de \(number)", { "\($0[0]) / 3" }), ("quart de \(number)", { "\($0[0]) / 4" }),
            ("double de \(number)", { "\($0[0]) * 2" }), ("triple de \(number)", { "\($0[0]) * 3" }),
            ("\(number) ?(?:%|pour ?cent) (?:de |sur |a )\(number)", { "\($0[0]) % de \($0[1])" }),
        ] as [(String, ([String]) -> String)] {
            if let found = find(pattern, in: folded), !found.isEmpty { return write(found) }
        }
        // The numbers and signs alone, in the order they were said.
        let sign = "(?: ?[-+*/x×÷:] ?| fois | plus | moins | divise par | multiplie par | sur )"
        if let range = folded.range(of: "[0-9][0-9 ]*(?:[.,][0-9]+)?(?:\(sign)[0-9][0-9 ]*(?:[.,][0-9]+)?)+", options: .regularExpression) {
            return String(folded[range]).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }
}
