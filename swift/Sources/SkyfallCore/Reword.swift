import Foundation

/// The last try before Nacre says it did not understand: LFM3 says the
/// request again as one of a few commands, and the rules carry that out.
///
/// It never acts by itself: what it writes must be one of these commands, with
/// words of the request in it, and only something that changes nothing here
/// comes of it (an app, a page, a sum, a control d1 is asked about).
enum Reword {
    enum Command: Equatable {
        case open(String), site(String), search(String, on: String?), click(String), type(String), sum(String)

        /// In words the rules know.
        var said: String {
            switch self {
            case .open(let name): Everyday.isFolder(name) ? "ouvre le dossier \(name)" : "ouvre \(name)"
            case .site(let name): "va sur \(name)"
            case .search(let query, let site): "cherche \(query) sur \(site ?? "internet")"
            case .click(let name): "clique sur \(name)"
            case .type(let text): "écris \(text)"
            case .sum(let sum): "calcule \(sum)"
            }
        }
    }

    static let prompt = """
    Tu traduis ce qu'une personne dit à son Mac en UNE commande. Réponds par une seule ligne, sans rien d'autre, avec un de ces modèles :
    OUVRIR <application ou dossier>
    SITE <nom du site>
    CHERCHER <mots de la recherche> | <site, ou internet>
    CLIQUER <nom de l'élément à l'écran>
    ÉCRIRE <texte à écrire>
    CALCULER <calcul en chiffres>
    RIEN

    Reprends les mots de la personne, sans en ajouter. Les fautes de la dictée se corrigent (« you tube » : YouTube).
    CHERCHER sert à trouver une information, une vidéo, un produit, un lieu ou un fait qui n'est pas à l'écran.
    RIEN quand la phrase ne s'adresse pas au Mac, reste vague, ou ne demande rien de précis.

    Exemples :
    Ça te dérange de me sortir Excel ? -> OUVRIR Excel
    j'aurais besoin du dossier des téléchargements -> OUVRIR Téléchargements
    file chez Decathlon je dois voir les vélos -> SITE Decathlon
    balance-moi des vidéos de guitare -> CHERCHER vidéos de guitare | YouTube
    y a des chaussures de rando sur vinted -> CHERCHER chaussures de rando | Vinted
    J'aimerais en apprendre plus sur les volcans -> CHERCHER volcans | internet
    La piscine de Nantes ferme à quelle heure le dimanche ? -> CHERCHER horaires piscine de Nantes dimanche | internet
    Il sort quand le nouveau Mario ? -> CHERCHER date de sortie nouveau Mario | internet
    prends le dossier du syndic -> CLIQUER dossier du syndic
    mets dedans on se retrouve à midi -> ÉCRIRE on se retrouve à midi
    quarante divisé par huit -> CALCULER 40 / 8
    Chéri, tu as pensé au pain ? -> RIEN
    Attends, je réfléchis -> RIEN
    Fais le truc comme hier -> RIEN
    """

    static let englishPrompt = """
    You turn what a person says to their Mac into ONE command. "do" is one of:
    OPEN: "what" is an app or a folder
    SITE: "what" is the name of a site
    SEARCH: "what" is the words to search for, "where" the site, or internet
    CLICK: "what" is the name of the item on the screen
    TYPE: "what" is the text to write
    SUM: "what" is the calculation in figures
    NOTHING

    Use the person's own words and add none. Correct what dictation got wrong ("you tube": YouTube).
    SEARCH is for finding a fact, a video, a product or a place that is not on the screen.
    NOTHING when the sentence is not meant for the Mac, stays vague, or asks for nothing in particular.

    """

    /// Shown as turns: told in the instructions and free to
    /// write, LFM3 went on to explain itself.
    static let englishExamples = [
        ("Would you mind getting Excel out for me? ->", #"{"do":"OPEN","what":"Excel","where":""}"#),
        ("I could do with the downloads folder ->", #"{"do":"OPEN","what":"Downloads","where":""}"#),
        ("pop over to Etsy I need to look at rugs ->", #"{"do":"SITE","what":"Etsy","where":""}"#),
        ("get me some guitar videos ->", #"{"do":"SEARCH","what":"guitar videos","where":"YouTube"}"#),
        ("are there any hiking boots on ebay ->", #"{"do":"SEARCH","what":"hiking boots","where":"eBay"}"#),
        ("I fancy learning a bit more about volcanoes ->", #"{"do":"SEARCH","what":"volcanoes","where":"internet"}"#),
        ("What time does the pool in Leeds shut on Sundays? ->", #"{"do":"SEARCH","what":"Leeds swimming pool Sunday opening hours","where":"internet"}"#),
        ("When's the new Mario out? ->", #"{"do":"SEARCH","what":"new Mario release date","where":"internet"}"#),
        ("grab the landlord folder ->", #"{"do":"CLICK","what":"landlord folder","where":""}"#),
        ("put in there see you at noon ->", #"{"do":"TYPE","what":"see you at noon","where":""}"#),
        ("forty divided by eight ->", #"{"do":"SUM","what":"40 / 8","where":""}"#),
        ("Honey, did you get the bread? ->", #"{"do":"NOTHING","what":"","where":""}"#),
        ("Hang on, let me think ->", #"{"do":"NOTHING","what":"","where":""}"#),
        ("Do the thing like yesterday ->", #"{"do":"NOTHING","what":"","where":""}"#),
    ]

    static var schema: JSONValue { .object([
        ("type", .string("object")), ("required", .array([.string("do"), .string("what"), .string("where")])), ("additionalProperties", .bool(false)),
        ("properties", .object([
            ("do", .object([("enum", .array(["OPEN", "SITE", "SEARCH", "CLICK", "TYPE", "SUM", "NOTHING"].map { .string($0) }))])),
            ("what", .object([("type", .string("string")), ("maxLength", .int(90))])), ("where", .object([("type", .string("string")), ("maxLength", .int(24))])),
        ])),
    ]) }
    /// As the French one is written: "SEARCH volcanoes | internet".
    static func line(from reply: String) -> String {
        guard let said = JSON.parseOptional(reply), let verb = said.get("do")?.stringValue, let what = said.get("what")?.stringValue else { return "" }
        let place = said.get("where")?.stringValue ?? ""
        return "\(verb) \(what)" + (place.isEmpty ? "" : " | \(place)")
    }

    /// Paying, sending and the like are never guessed.
    static func mayGuess(_ task: String) -> Bool {
        if Tongue.current == .english { return English.mayGuess(task) }
        let bold = French.operationVerbs.subtracting(["ajoute", "ajouter", "rajoute", "joue", "jouer", "allume", "quitte", "ferme"])
        return !isForSomeoneElse(task) && Set(French.plain(task)).isDisjoint(with: bold.union(["paye", "paie", "regle", "vire", "signe", "valide", "commande"]))
    }

    /// Words go to a search engine only when a page could answer them: not
    /// what names a control or a key, not what is the person's own ("mon
    /// numéro de carte"), and not an order to do something here.
    static func mayLookUp(_ task: String) -> Bool {
        if Tongue.current == .english { return English.mayLookUp(task) }
        let words = French.plain(task), said = " " + words.joined(separator: " ") + " "
        // "Tourne-la dans l'autre sens" is about what is here.
        if words.count > 1, task.range(of: "^[\\p{L}]+-(?:la|le|les|toi)\\b", options: .regularExpression) != nil { return false }
        let here: Set<String> = [
            "panier", "favoris", "ajoute", "ajouter", "coche", "decoche",
            "clique", "cliquer", "appuie", "appuyer", "bouton", "onglet", "touche", "champ", "case", "selection", "rubrique",
            "formulaire", "compte", "session", "mon", "ma", "mes", "nos", "deja",
            "garde", "garder", "transmets", "transmettre", "envoie", "balance", "vire", "degage", "saute", "sauter", "zappe",
            "arrete", "arretent", "arreter", "laisse", "corbeille", "poubelle", "opposition", "rempli", "remplis", "remplie", "reserve", "reserves",
        ]
        if !Set(words).isDisjoint(with: here) {
            // "Balance-moi des vidéos" and "cherche mon film" ask for a search.
            let looks = ["video", "videos", "cherche", "chercher", "recherche", "google", "internet", "youtube", "recette", "recettes"]
            return !Set(words).isDisjoint(with: looks)
        }
        return ![" c est mort ", " en veux plus ", " en ai marre ", " fais sauter ", " fais partir ", " on sera ", " de cote "].contains(where: said.contains)
    }

    /// The person says themselves that it is a search.
    static func saysSearch(_ task: String) -> Bool {
        !Set(French.plain(task)).isDisjoint(with: [
            "cherche", "chercher", "cherchez", "recherche", "recherches", "rechercher", "google", "googler", "internet", "web", "net", "trouve", "trouver", "trouves",
            "search", "look", "find", "youtube", "wikipedia",
        ])
    }

    /// "Papa, t'as vu mes clés": said in the room, not to the Mac.
    static func isForSomeoneElse(_ task: String) -> Bool {
        if Tongue.current == .english { return English.isForSomeoneElse(task) }
        let words = French.plain(task).drop { ["dis", "eh", "he", "oh", "mais", "merci", "bonjour", "salut", "allo", "oui", "non", "attends"].contains($0) }
        return ["maman", "papa", "cheri", "cherie", "madame", "monsieur", "mamie", "papi", "doudou", "toi"].contains(words.first ?? "")
            || Set(words).isSuperset(of: ["les", "enfants"]) && words.contains("toi")
    }

    /// A search for one stray word of a sentence is no search: "attends, je
    /// suis au téléphone".
    private static func isWhole(_ query: String, of task: String) -> Bool {
        func matters(_ text: String) -> [String] {
            if Tongue.current == .english { return French.plain(text).filter { $0.count > 2 && !English.small.contains($0) } }
            return French.plain(text).filter { word in
                word.count > 2 && !French.determiners.contains(word) && French.infinitive(word) == nil
                    && !["autre", "autres", "chose", "truc", "deja", "combien", "encore", "attends", "suis", "pour", "avec", "dans", "sur", "cette", "enfin", "mais", "veux", "moi", "toi"].contains(word)
            }
        }
        let wanted = matters(query), said = matters(task)
        guard !wanted.isEmpty else { return false }
        let all = French.plain(task), verbs = Set(all.compactMap(French.infinitive))
        if wanted.count == 1 {
            return said == wanted && !["ca", "tu"].contains(where: all.contains)
                && (all.count <= 3 || !verbs.isDisjoint(with: ["chercher", "trouver", "vouloir", "voir", "aller", "montrer", "regarder", "ecouter", "mettre"]))
        }
        return wanted.count * 3 >= said.count
    }

    static func parse(_ reply: String, for task: String) -> Command? {
        guard let line = reply.split(separator: "\n").first.map({ $0.trimmingCharacters(in: CharacterSet(charactersIn: " .->«»\"")) }),
            let space = line.firstIndex(of: " ") else { return nil }
        let verb = French.fold(String(line[..<space])), rest = line[space...].trimmingCharacters(in: CharacterSet(charactersIn: " .«»\"<>"))
        guard !rest.isEmpty, rest.count < 200 else { return nil }
        switch verb {
        case "ouvrir", "open":
            // "Occupe-toi de cette page" is not about the app Pages.
            let vague: Set<String> = ["page", "fenetre", "onglet", "lien", "site", "ecran", "ca", "chose", "truc", "tout", "window", "tab", "link", "screen", "it", "this", "that", "thing", "everything"]
            guard !Set(French.plain(rest).filter { !French.determiners.contains($0) }).isSubset(of: vague) else { return nil }
            return isSaid(rest, in: task) ? .open(rest) : nil
        case "site": return isSaid(rest, in: task) ? .site(rest) : nil
        case "chercher", "search":
            let parts = rest.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            guard let query = parts.first, !query.isEmpty, isSaid(query, in: task), isWhole(query, of: task) else { return nil }
            let site = parts.count > 1 ? KnownSite.named(French.plain(parts[1]).joined(separator: " ")).flatMap { $0 == .google ? nil : $0.rawValue } : nil
            return .search(query, on: site)
        case "cliquer", "click": return isSaid(rest, in: task) ? .click(rest) : nil
        case "ecrire", "type": return French.fold(task).contains(French.fold(rest)) ? .type(rest) : nil
        case "calculer", "sum":
            // A sum with a number nobody said is a wrong answer with confidence.
            let known = Set(SpokenNumber.digits(in: " " + French.plain(task).joined(separator: " ") + " ").split { !$0.isNumber }.map(String.init))
            return Set(rest.split { !$0.isNumber }.map(String.init)).isSubset(of: known) ? .sum(rest) : nil
        default: return nil
        }
    }

    /// Most of the words that matter come from the request; "horaires" or
    /// "prix" may be added to a search.
    private static func isSaid(_ text: String, in task: String) -> Bool {
        let said = French.plain(task), joined = said.joined()
        let wanted = French.plain(text).filter { $0.count > 2 && !French.determiners.contains($0) }
        guard !wanted.isEmpty else { return joined.contains(French.plain(text).joined()) && !text.isEmpty }
        let known = wanted.filter { word in
            joined.contains(word) || said.contains { $0.count > 3 && ($0.hasPrefix(word.prefix(4)) || editDistance($0, word) <= 1) }
        }
        return !known.isEmpty && known.count * 2 >= wanted.count
    }
}
