import Foundation

// ---------------------------------------------------------------------------
// French: the same rules for requests and labels in French
//
// The English rules stay as they are and come first. What they do not
// recognize is read here, and becomes the same commands. Three things make
// French different from a word list:
//
// - Verbs change form. "Supprime", "supprimez" and "supprimer" are one verb,
//   and a label says "Enregistrer" where a person says "enregistre".
// - Accents tell words apart: "Envoyer" sends, "Envoyés" is a mailbox.
// - Apostrophes join words: "l'onglet", "n'autorise pas".
// ---------------------------------------------------------------------------

enum French {
    // MARK: Words

    struct Word {
        /// Lowercased, without accents: "Défile" -> "defile".
        var plain: String
        /// Lowercased, as written.
        var exact: String
        var range: Range<String.Index>
    }

    static func fold(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "œ", with: "oe")
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR"))
    }

    /// Letters and digits in a row. "l'onglet" and "montre-moi" are two words.
    static func split(_ text: String) -> [Word] {
        var result: [Word] = []
        var start: String.Index?
        func close(at end: String.Index) {
            guard let from = start else { return }
            let raw = String(text[from..<end])
            result.append(Word(plain: fold(raw), exact: raw.lowercased(), range: from..<end))
            start = nil
        }
        for index in text.indices {
            if text[index].isLetter || text[index].isNumber {
                if start == nil { start = index }
            } else {
                close(at: index)
            }
        }
        close(at: text.endIndex)
        return result
    }

    static func plain(_ text: String) -> [String] { split(text).map(\.plain) }

    static let determiners: Set<String> = [
        "le", "la", "les", "l", "un", "une", "des", "d", "de", "du", "mon", "ma", "mes", "ton", "ta", "tes",
        "notre", "nos", "votre", "vos", "ce", "cet", "cette", "ces",
    ]

    private static func dropDeterminers(_ words: [String]) -> [String] {
        Array(words.drop { determiners.contains($0) })
    }

    // MARK: Verbs

    /// The forms a request or a label uses, of a regular verb in -er.
    private static func forms(_ stems: String...) -> [String] {
        stems.flatMap { stem in ["e", "es", "er", "ez", "ons"].map { stem + $0 } }
    }

    private static let regularStems: [String] = [
        "abandonn", "abonn", "accept", "accord", "activ", "actualis", "affich", "ajout", "allum", "annul",
        "approuv", "archiv", "arret", "autoris", "bascul", "bloqu", "chang", "cherch", "cliqu", "coch", "coll", "command",
        "confirm", "connect", "continu", "copi", "coup", "cre", "deconnect", "decoch", "defil", "demarr", "deplac",
        "desabonn", "desactiv", "desinstall", "dezoom", "dupliqu", "ecras", "effac", "enregistr", "entour", "epingl",
        "export", "ferm", "import", "imprim", "install", "lanc", "masqu", "mont", "montr", "navigu", "partag", "pass",
        "post", "press", "publi", "quitt", "recharg", "recherch", "recul", "redemarr", "refus",
        "reinitialis", "remont", "remplac", "renomm", "resili", "retourn", "revoqu", "sauvegard", "scroll",
        "selectionn", "sign", "soulign", "surlign", "tap", "telecharg", "touch", "transfer", "trouv", "utilis",
        "valid", "vid", "zoom", "avanc", "entr", "restaur", "jou", "ecout", "modifi", "agraf", "consult", "visit",
        "rouvr", "termin", "not", "appel", "planifi", "donn", "laiss",
    ]

    private static let irregular: [String: [String]] = [
        "ouvrir": ["ouvre", "ouvres", "ouvrez", "ouvrons", "ouvrir"],
        "aller": ["va", "vas", "allez", "allons", "aller"],
        "descendre": ["descend", "descends", "descendez", "descendons", "descendre"],
        "revenir": ["reviens", "revient", "revenez", "revenons", "revenir"],
        "ecrire": ["ecris", "ecrit", "ecrivez", "ecrivons", "ecrire"],
        "saisir": ["saisis", "saisit", "saisissez", "saisir"],
        "choisir": ["choisis", "choisit", "choisissez", "choisir"],
        "agrandir": ["agrandis", "agrandit", "agrandissez", "agrandir"],
        "reduire": ["reduis", "reduit", "reduisez", "reduire"],
        "retablir": ["retablis", "retablit", "retablissez", "retablir"],
        "refaire": ["refais", "refait", "refaites", "refaire"],
        "defaire": ["defais", "defait", "defaites", "defaire"],
        "faire": ["fais", "fait", "faites", "faire"],
        "prendre": ["prends", "prend", "prenez", "prendre"],
        "mettre": ["mets", "met", "mettez", "mettre"],
        "repondre": ["reponds", "repond", "repondez", "repondre"],
        "eteindre": ["eteins", "eteint", "eteignez", "eteindre"],
        "rafraichir": ["rafraichis", "rafraichit", "rafraichissez", "rafraichir"],
        "attendre": ["attends", "attend", "attendez", "attendre"],
        "voir": ["vois", "voyez", "voir"],
        "appuyer": ["appuie", "appuies", "appuyez", "appuyer"] + forms("appuy"),
        "envoyer": ["envoie", "envoies", "envoyez", "envoyer"] + forms("envoy"),
        "payer": ["paie", "paies"] + forms("pay"),
        "acheter": forms("achet"),
        "jeter": ["jette", "jettes"] + forms("jet"),
        "soumettre": ["soumets", "soumet", "soumettez", "soumettre"],
        "permettre": ["permets", "permet", "permettez", "permettre"],
        "supprimer": forms("supprim"),
        "rediger": ["redige", "rediges", "redigez", "rediger"],
    ]

    /// Every form, without accents, to its infinitive.
    private static let infinitives: [String: String] = {
        var table: [String: String] = [:]
        for stem in regularStems { for form in forms(stem) { table[form] = stem + "er" } }
        for (infinitive, all) in irregular { for form in all { table[form] = infinitive } }
        return table
    }()

    static func infinitive(_ word: String) -> String? { infinitives[word] }

    /// The first words of requests, for the sets that tell verbs apart.
    static let selectionVerbs = allForms([
        "ouvrir", "aller", "montrer", "afficher", "voir", "choisir", "selectionner", "cliquer", "toucher", "basculer",
        "passer", "consulter",
    ])
    static let operationVerbs = allForms([
        "envoyer", "vider", "supprimer", "effacer", "quitter", "fermer", "acheter", "payer", "soumettre", "partager",
        "deplacer", "renommer", "archiver", "transferer", "repondre", "rediger", "reinitialiser", "dupliquer", "exporter",
        "importer", "imprimer", "commander", "publier", "poster", "eteindre", "allumer", "activer", "desactiver", "jouer",
        "accepter", "valider", "confirmer", "refuser", "telecharger", "installer", "desinstaller", "resilier", "bloquer",
        "ajouter", "jeter", "autoriser", "signer",
    ])
    static let keyboardVerbs = allForms([
        "revenir", "recharger", "actualiser", "rafraichir", "retablir", "zoomer", "dezoomer", "defiler", "descendre",
        "remonter", "appuyer",
    ])

    private static func allForms(_ verbs: Set<String>) -> Set<String> {
        // As people write them and as they come without accents.
        let plain = infinitives.filter { verbs.contains($0.value) }.map(\.key)
        return Set(plain).union(["défile", "défiler", "rétablis", "déplace", "réponds", "éteins", "désactive"])
    }

    // MARK: Words around a request

    static let politeOpenings: [String] = {
        let list = [
            "s'il te plaît", "s'il vous plaît", "s'il te plait", "s'il vous plait", "stp", "svp",
            "est-ce que tu peux", "est-ce que vous pouvez", "est-ce que tu pourrais", "est-ce que vous pourriez",
            "est-ce qu'on peut", "tu peux", "tu pourrais", "vous pouvez", "vous pourriez", "peux-tu", "pourrais-tu",
            "pouvez-vous", "pourriez-vous", "peux tu", "pourrais tu", "pouvez vous", "pourriez vous", "on peut",
            "je veux", "je voudrais", "j'aimerais", "faut que tu", "faudrait que tu", "j'ai envie de", "j'ai envie d'", "je souhaite", "je souhaiterais", "j'ai besoin de", "j'ai besoin d'",
            "je veux que tu", "je voudrais que tu", "j'aimerais que tu", "il faut que tu", "il faut", "il faudrait",
            "vas-y", "allez-y", "merci de", "essaie de", "hé", "eh", "dis", "dis-moi", "bon", "bah", "ben", "euh",
            "heu", "alors", "maintenant", "ensuite", "du coup", "bonjour", "salut", "tiens", "ok nacre", "ok survole", "ok survol",
            "hey nacre", "hey survole", "dis nacre", "dis survole", "nacre", "survole", "hey survol", "dis survol", "survol", "d'accord", "c'est bon", "ok", "oui", "allez", "attends", "tu veux bien", "tu voudrais", "je voulais", "merci",
        ]
        return list + list.filter { $0.contains("'") }.map { $0.replacingOccurrences(of: "'", with: "\u{2019}") }
    }()
    /// "Tu peux m'ouvrir Notes": what "tu peux" leaves behind.
    static func withoutMe(_ request: String) -> String {
        for lead in ["m'", "m\u{2019}", "me ", "nous "] where request.lowercased().hasPrefix(lead) {
            let rest = request.dropFirst(lead.count)
            if let first = plain(String(rest)).first, infinitive(first) == first || ["dire", "conduire"].contains(first) { return String(rest) }
        }
        return request
    }

    static func sumWords(_ request: String) -> String { withoutPoliteEnding(withoutPoliteOpening(request)) }

    /// "Zoome un peu, c'est trop petit" -> "Zoome un peu".
    static func withoutReason(_ request: String) -> String {
        let pattern = "[\\s,.]+(?:c['\u{2019}]est (?:trop|un peu trop|tout|illisible|vraiment)|parce qu|car (?:je|c|il|on)|(?:il )?faut qu(?:e|['\u{2019}])|pour que |j['\u{2019}]en ai besoin|je (?:n['\u{2019}]?y )?(?:vois|lis|arrive|comprends)|j['\u{2019}](?:y vois|ai fini|ai plus|en ai)|on (?:n['\u{2019}]?y )?voit)\\b.*$"
        guard let range = request.range(of: pattern, options: [.regularExpression, .caseInsensitive]),
            range.lowerBound > request.startIndex else { return request }
        return String(request[..<range.lowerBound])
    }

    static let politeEndings: [String] = [
        "s'il te plaît", "s'il vous plaît", "s'il te plait", "s'il vous plait", "s\u{2019}il te plaît",
        "s\u{2019}il vous plaît", "s\u{2019}il te plait", "s\u{2019}il vous plait", "stp", "svp", "merci",
        "merci beaucoup", "maintenant", "tout de suite", "pour moi", "hein", "veux-tu", "tu veux bien", "si possible", "voilà", "en fait", "du coup", "s'il te plaît merci",
    ]

    // MARK: App names

    /// What people and a Mac in French call an app -> its name in English.
    private static let appNames: [String: String] = [
        "calculatrice": "calculator", "calculette": "calculator", "calendrier": "calendar", "agenda": "calendar",
        "reglages": "system settings", "reglages du mac": "system settings", "reglages mac": "system settings", "parametres du mac": "system settings", "reglages systeme": "system settings", "parametres": "system settings",
        "parametres systeme": "system settings", "preferences systeme": "system settings", "preferences": "system settings",
        "rappels": "reminders", "plans": "maps", "musique": "music", "meteo": "weather", "apercu": "preview",
        "dictionnaire": "dictionary", "horloge": "clock", "livres": "books", "bourse": "stocks",
        "mots de passe": "passwords", "raccourcis": "shortcuts", "dictaphone": "voicememos", "localiser": "findmy",
        "maison": "home", "livre des polices": "font book", "moniteur d activite": "activity monitor",
        "capture d ecran": "screenshot", "echecs": "chess", "aide memoire": "stickies", "journal": "journal",
        "navigateur": "safari", "navigateur web": "safari", "courriel": "mail", "courriels": "mail", "mails": "mail",
        "e mail": "mail", "e mails": "mail", "boite mail": "mail", "messagerie": "mail", "sms": "messages",
        "textos": "messages", "telephone": "phone", "notes": "notes", "photos": "photos", "carnet d adresses": "contacts",
        "astuces": "tips", "transfert d images": "image capture", "recopie de l iphone": "iphone mirroring",
        "app store": "app store", "magasin d applications": "app store", "jeux": "games", "utilitaire de disque": "disk utility",
    ]
    private static let appKinds = ["application ", "appli ", "app ", "logiciel ", "programme "]

    /// The name to look an app up by: "l'appli Calculatrice" -> "calculator".
    static func appName(_ said: String) -> String {
        var words = split(said).drop { determiners.contains($0.plain) }
        var name = words.map(\.plain).joined(separator: " ")
        if let kind = appKinds.first(where: { name.hasPrefix($0) }) {
            name = String(name.dropFirst(kind.count))
            words = words.dropFirst()
        }
        if let known = appNames[name] { return known }
        if let shown = AppIndex.shared.shown(as: name) { return shown.name.lowercased() }
        guard let first = words.first else { return "" }
        return String(said[first.range.lowerBound...]).lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: " .,!?"))
    }

    private static func isApp(_ said: String) -> Bool {
        AppIndex.shared.resolve(appName(said)).singleApp != nil
    }

    // MARK: Requests

    /// The commands a French request asks for; `nil` when nothing matches.
    static func parse(_ text: String) -> InstantParse? {
        if let whole = parseWhole(text) { return whole }
        // "Reviens en arrière, je me suis trompé" is about the text.
        if let regret = text.range(of: "[\\s,.]+(?:je me suis tromp|j['\u{2019}]ai fait une (?:erreur|bêtise)|c['\u{2019}]est une erreur).*$", options: [.regularExpression, .caseInsensitive]) {
            if case .single(.back)? = parseWhole(String(text[..<regret.lowerBound])) { return .single(.undo) }
        }
        let bare = withoutReason(text)
        if bare != text { return parseWhole(bare) }
        // "Va sur Wikipedia.org. Or": the start of a word that was cut off.
        let parts = connected(text)
        guard parts.count == 2, let last = plain(parts[1]).first, plain(parts[1]).count == 1, last.count <= 3, text.contains(". ")
        else { return nil }
        return parseWhole(parts[0])
    }

    /// "Le dossier Documents, tu peux me l'ouvrir": the thing first.
    static func verbFirst(_ task: String) -> String {
        let pattern = "^(.+?),? (?:(?:tu peux|tu pourrais|on peut|il faut|je veux) (?:me |nous )?(?:l['\u{2019}] ?|la |le |les )(\\p{L}+r)|(\\p{L}+)[- ](?:moi[- ])?(?:le|la|les)(?:[- ]moi)?)[ .!?]*$"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
            let match = regex.firstMatch(in: task, range: NSRange(task.startIndex..., in: task)),
            let thing = Range(match.range(at: 1), in: task), let verb = Range(match.range(at: 2), in: task) ?? Range(match.range(at: 3), in: task),
            let known = infinitive(fold(String(task[verb]))),
            ["ouvrir", "fermer", "lancer", "montrer", "afficher", "supprimer", "copier", "imprimer", "chercher", "calculer"].contains(known),
            plain(String(task[thing])).first.flatMap(infinitive) == nil, !plain(String(task[thing])).contains("besoin")
        else { return task }
        return "\(task[verb]) \(task[thing])"
    }

    private static func parseWhole(_ text: String) -> InstantParse? {
        let request = verbFirst(withoutPoliteEnding(withoutPoliteOpening(text)))
            .replacingOccurrences(of: "un petit peu", with: "un peu", options: .caseInsensitive)
        guard !request.isEmpty else { return nil }
        let parts = connected(request)
        let first = command(request)
        let several = parts.count > 1 ? compound(parts) : nil
        // "Ouvre Configuration audio et MIDI": "et" can be in a name.
        if parts.count > 1, let verb = split(request).first, ["ouvre", "ouvrir", "lance", "lancer"].contains(verb.plain),
            let app = AppIndex.shared.shown(as: String(request[verb.range.upperBound...])) {
            return .openList(names: [app.name.lowercased()])
        }
        if case .open(let names)? = first {
            // "Ouvre un onglet et va sur wikipedia.org" is two commands, and
            // "ouvre Mail et Notes" is one list.
            if let several, !several.contains(where: { if case .open = $0 { true } else { false } }) {
                return .compound(several)
            }
            return .openList(names: names)
        }
        // "Tape bonjour et appuie sur Entrée": the end is not text.
        if case .type? = first, let several, case .type? = several.first, case .press? = several.last {
            return .compound(several)
        }
        if let first { return .single(first) }
        if let keys = keyList(request) { return .compound(keys) }
        return several.map { .compound($0) }
    }

    private static func compound(_ parts: [String]) -> [Command]? {
        var commands: [Command] = []
        for part in parts {
            let part = withoutPoliteEnding(withoutPoliteOpening(part))
            if let one = command(part) {
                commands.append(one)
            } else if let keys = keyList(part) {
                commands.append(contentsOf: keys)
            } else {
                return nil
            }
        }
        return commands
    }

    /// The parts between "et", "puis", commas and sentence ends.
    private static func connected(_ text: String) -> [String] {
        let pattern = "(?:\\s*,)?\\s+(?:et puis|et ensuite|et après|puis|ensuite|et)\\s+|\\s*,\\s+|[.!?]\\s+"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [text] }
        var parts: [String] = []
        var start = text.startIndex
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            parts.append(String(text[start..<range.lowerBound]))
            start = range.upperBound
        }
        parts.append(String(text[start...]))
        return parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private static let here: Set<String> = ["", "ca", "cela", "ici", "tout ca"]
    private static let session: [String: String] = [
        "stop": "stop", "arreter": "stop", "arreter ca": "stop", "arreter toi": "stop", "arreter tout": "stop",
        "annuler": "cancel", "annuler ca": "cancel", "annuler tout": "cancel", "laisse tomber": "cancel",
        "laissez tomber": "cancel", "oublie": "cancel", "oublie ca": "cancel", "tant pis": "cancel",
        "attendre": "wait", "attendre un peu": "wait", "attendre une seconde": "wait",
    ]
    private static let again: Set<String> = [
        "encore", "encore un peu", "encore une fois", "continuer", "un peu plus", "encore plus", "plus loin",
    ]
    private static let scrollWords: Set<String> = [
        "le", "la", "les", "l", "un", "une", "d", "de", "du", "page", "liste", "vers", "en", "bas", "haut", "dans", "sur",
        "peu", "beaucoup", "plus", "encore", "legerement", "loin", "fois", "cran", "crans", "tout", "petit", "ecran", "coup",
        "jusqu", "jusque", "fin", "debut", "au", "a", "cette",
    ]
    private static let zoomIn: Set<String> = [
        "zoomer", "zoom", "zoom un peu", "zoom plus", "zoom avant", "zoomer un peu", "zoomer plus", "zoomer avant", "agrandir", "agrandir la page",
        "agrandir un peu", "agrandir le texte", "plus grand", "plus gros", "faire un zoom", "faire un zoom avant",
        "zoomer sur la page", "zoomer dans la page",
    ]
    private static let zoomOut: Set<String> = [
        "dezoomer", "zoom arriere", "dezoomer un peu", "dezoomer plus", "zoomer arriere", "plus petit", "reduire le zoom",
        "faire un zoom arriere", "reduire la page", "reduire le texte", "dezoomer la page",
    ]
    private static let actualSize: Set<String> = [
        "taille reelle", "taille normale", "zoom normal", "mettre le zoom a 100", "zoom a 100", "zoomer a 100",
        "revenir a la taille normale", "revenir a la taille reelle", "revenir au zoom normal", "remettre le zoom a 100",
        "afficher en taille reelle", "taille d origine",
    ]
    private static let movers: Set<String> = [
        "aller", "passer", "basculer", "revenir", "retourner", "montrer", "afficher", "changer",
    ]
    private static let nextTab: Set<String> = [
        "onglet suivant", "prochain onglet", "onglet d apres", "onglet de droite", "onglet a droite", "suivant onglet",
    ]
    private static let previousTab: Set<String> = [
        "onglet precedent", "dernier onglet", "onglet d avant", "onglet de gauche", "onglet a gauche",
    ]
    private static let current: Set<String> = ["", " actuel", " actuelle", " courant", " courante", " en cours", " active", " actif", " ouvert"]
    private static let frontApp: Set<String> = ["application", "appli", "app", "logiciel", "programme"]
    private static let fieldWords: Set<String> = ["champ", "barre", "adresse", "case", "zone", "recherche", "formulaire"]

    private static func said(_ noun: String, _ object: String) -> Bool {
        object.hasPrefix(noun) && current.contains(String(object.dropFirst(noun.count)))
    }

    /// The rest of the request as it was said, from word `index` on.
    private static func tail(_ text: String, _ words: [Word], from index: Int) -> String {
        guard index < words.count else { return "" }
        var start = words[index].range.lowerBound
        // Opening quotes belong to what follows.
        while start > text.startIndex, "\"\u{201C}\u{00AB} \u{00A0}".contains(text[text.index(before: start)]) {
            start = text.index(before: start)
        }
        return String(text[start...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func unquoted(_ text: String) -> String {
        text.trimmingCharacters(in: CharacterSet(charactersIn: "\"\u{201C}\u{201D}\u{00AB}\u{00BB} \u{00A0}.!?"))
    }

    private static func command(_ text: String) -> Command? {
        var all = split(text)
        // "Ouvre un nouvel onglet ici".
        if all.count > 2, all.last?.plain == "ici" { all.removeLast() }
        guard let head = all.first else { return nil }
        let verb = infinitive(head.plain) ?? head.plain
        // "Montre-moi", "ferme-le".
        var skip = 1
        while skip < all.count, ["moi", "nous", "y"].contains(all[skip].plain) { skip += 1 }
        let rest = all.dropFirst(skip).map(\.plain)
        let phrase = ([verb] + rest).joined(separator: " ")
        let object = dropDeterminers(rest).joined(separator: " ")

        if let word = session[phrase] { return .sessionControl(verb: word) }
        if again.contains(phrase) { return .repeatLast }
        if let scroll = scroll(verb, rest) { return scroll }
        if zoomIn.contains(phrase) { return .zoomIn }
        if zoomOut.contains(phrase) { return .zoomOut }
        if actualSize.contains(phrase) { return .actualSize }
        if fullScreen(verb, rest) { return .press(KeyCombo(modifiers: ["command", "control"], key: "f")) }
        if ["faire", "prendre"].contains(verb), ["capture", "capture d ecran", "capture de tout l ecran", "capture de l ecran"]
            .contains(object) { return .press(KeyCombo(modifiers: ["command", "shift"], key: "3")) }

        // Tabs, windows and pages, with or without a verb of moving.
        var place = object
        if movers.contains(verb) {
            place = dropDeterminers(Array(rest.drop { ["a", "au", "sur", "vers", "dans", "d"].contains($0) }))
                .joined(separator: " ")
        } else if verb != "ouvrir", verb != "creer", verb != "fermer", verb != "faire" {
            place = dropDeterminers([head.plain] + rest).joined(separator: " ")
        }
        if verb != "fermer" {
            if nextTab.contains(place) { return .nextTab }
            if previousTab.contains(place) { return .prevTab }
            if place == "autre onglet", movers.contains(verb) { return .nextTab }
            if ["nouvel onglet", "autre onglet", "nouveau onglet"].contains(place) { return .newTab }
            if place == "onglet", ["ouvrir", "creer"].contains(verb) { return .newTab }
            if ["nouvelle fenetre", "autre fenetre"].contains(place) { return .newWindow }
            if ["page precedente", "page d avant", "arriere", "en arriere"].contains(place), !["zoomer"].contains(verb) {
                return .back
            }
            if place == "page suivante" || place == "page d apres" { return .forward }
        }

        switch verb {
        case "fermer":
            if said("onglet", object) || said("page", object) { return .closeTab }
            if said("fenetre", object) { return .closeWindow(name: nil) }
            if frontApp.contains(where: { said($0, object) }) { return .quitApp(name: "") }
            return object.isEmpty || here.contains(object) ? nil : .quitApp(name: appName(tail(text, all, from: skip)))
        case "quitter":
            if here.contains(object) || frontApp.contains(where: { said($0, object) }) { return .quitApp(name: "") }
            return .quitApp(name: appName(tail(text, all, from: skip)))
        case "retour", "revenir", "retourner", "reculer":
            if ["", "arriere", "en arriere", "d une page", "une page", "page"].contains(rest.joined(separator: " ")) { return .back }
        case "avancer":
            if ["", "d une page", "une page"].contains(rest.joined(separator: " ")) { return .forward }
        case "recharger", "actualiser", "rafraichir":
            if here.contains(object) || ["page", "page web", "site"].contains(object) { return .reload }
        case "defaire":
            if here.contains(object) || object.range(of: "^(?:ce que je viens d(?:e faire| ecrire| effacer)|(?:ma |la )?derniere (?:action|modification|modif))$", options: .regularExpression) != nil { return .undo }
        case "annuler":
            if [
                "derniere action", "derniere modification", "derniere operation", "derniere frappe", "frappe",
                "action precedente", "que je viens de faire", "modification",
            ].contains(object) { return .undo }
        case "retablir", "refaire":
            // "Refais la lettre avec tu" is no key to press.
            if here.contains(object) && !(verb == "refaire" && rest.count > 2) || ["derniere action", "derniere modification", "action", "modification", "action annulee"]
                .contains(object) || object == "que je viens d annuler" { return .redo }
        case "copier":
            if isSelected(rest) { return .copy }
            if here.contains(object) || ["selection", "texte selectionne"].contains(object) { return .copy }
        case "coller":
            if object.hasSuffix("j ai copie") || object.hasSuffix("je viens de copier") { return .paste }
            if here.contains(object) || ["la dedans"].contains(object) { return .paste }
        case "couper":
            if isSelected(rest) { return .cut }
            if here.contains(object) || ["selection", "texte selectionne"].contains(object) { return .cut }
        case "selectionner", "tout":
            if ["tout", "tout le texte", "tout selectionner", "selectionner"].contains(rest.joined(separator: " ")) {
                return .selectAll
            }
            // "Tous les messages", but not "tous les messages de Paul".
            if rest.count == 3, ["tous", "toutes"].contains(rest[0]), rest[1] == "les" { return .selectAll }
        case "enregistrer", "sauvegarder":
            if here.contains(object) || ["fichier", "document"].contains(object) { return .save }
        case "imprimer":
            if here.contains(object) || ["page", "document"].contains(object) { return .print }
        case "ou", "montrer", "c", "entourer", "il", "elle", "ils", "elles", "je":
            if let place = placeAsked(verb, rest) {
                let name = tail(text, all, from: skip + place)
                return name.isEmpty ? nil : .point(target: unquoted(name).lowercased())
            }
        case "surligner", "souligner":
            let start = all.dropFirst(skip).prefix { determiners.contains($0.plain) || ["mot", "phrase", "passage"].contains($0.plain) }
            let passage = unquoted(tail(text, all, from: skip + start.count))
            return passage.isEmpty ? nil : .highlight(text: passage)
        case "chercher", "rechercher", "trouver":
            if let found = find(verb, text, all, skip) { return .find(text: found) }
            if let url = search(verb, tail(text, all, from: skip)) { return url }
        case "taper", "saisir":
            if let combo = key(rest) { return .press(combo) }
            guard rest.first != "sur", Set(rest).isDisjoint(with: fieldWords) else { break }
            let payload = tail(text, all, from: skip)
            return payload.isEmpty ? nil : .type(text: payload)
        default:
            break
        }
        if let combo = pressed(verb, rest) { return .press(combo) }
        return open(verb, rest, tail(text, all, from: skip))
    }

    /// "Le fichier sélectionné", "ces éléments sélectionnés".
    private static func isSelected(_ rest: [String]) -> Bool {
        (2...3).contains(rest.count) && ["selectionne", "selectionnee", "selectionnes", "selectionnees"].contains(rest.last ?? "")
    }

    /// "Mets la fenêtre en plein écran".
    private static func fullScreen(_ verb: String, _ rest: [String]) -> Bool {
        guard rest.suffix(2) == ["plein", "ecran"] || (verb == "plein" && rest == ["ecran"]) else { return false }
        let known: Set<String> = ["la", "le", "l", "cette", "ca", "fenetre", "application", "app", "page", "en", "mode", "plein", "ecran"]
        return ["mettre", "passer", "plein", "afficher"].contains(verb) && rest.allSatisfy(known.contains)
    }

    private static func scroll(_ verb: String, _ rest: [String]) -> Command? {
        var words = rest
        let direction: Direction?
        switch verb {
        case "descendre": direction = .down
        case "monter", "remonter": direction = .up
        case "defiler", "scroller", "scroll": direction = nil
        case "faire":
            guard let index = words.firstIndex(where: { infinitive($0) == "defiler" }), index <= 2 else { return nil }
            words.remove(at: index)
            direction = nil
        case "continuer":
            guard words.count >= 2, ["a", "de"].contains(words[0]), let next = infinitive(words[1]),
                ["descendre", "defiler", "remonter", "monter"].contains(next)
            else { return nil }
            words.removeFirst(2)
            direction = next == "descendre" ? .down : next == "defiler" ? nil : .up
        case "aller", "plus", "vers", "tout":
            // "Va plus bas", "tout en bas", but not "va en bas de la liste des courses".
            guard words.contains("bas") || words.contains("haut") else { return nil }
            direction = nil
        default: return nil
        }
        var amount = 1
        for word in words {
            if let count = Int(word) { amount = max(1, min(count, 20)); continue }
            guard scrollWords.contains(word) else { return nil }
            if ["beaucoup", "loin", "fin", "debut", "tout"].contains(word) { amount = 5 }
        }
        if verb == "tout" { amount = 5 }
        let up = words.contains("haut") || words.contains("debut")
        let down = words.contains("bas") || words.contains("fin")
        return .scroll(up ? .up : down ? .down : direction ?? .down, amount: amount)
    }

    /// What "où est la barre de recherche ?" looks for; nil for another request.
    static func placeWanted(_ task: String) -> String? {
        if Tongue.current == .english { return English.placeWanted(task) }
        guard case .point(let target)? = command(task),
            // "Où est né Teddy Riner".
            Set(plain(task)).isDisjoint(with: ["ne", "nee", "nes", "mort", "morte", "enterre", "enterree"]) else { return nil }
        return target
    }

    /// "Cherche des recettes sur internet": what to look for, and whether the
    /// web is named.
    static func webSearch(_ task: String) -> (query: String, namesWeb: Bool)? {
        guard let query = searched(task) else { return nil }
        let bare = query.trimmingCharacters(in: CharacterSet(charactersIn: " .?!"))
        for web in ["sur internet", "sur le web", "sur google", "dans google", "sur le net"]
        where bare.lowercased().hasSuffix(" " + web) {
            return (String(bare.dropLast(web.count)).trimmingCharacters(in: .whitespaces), true)
        }
        return (query, false)
    }

    /// "Annule", "tu peux annuler ?": not "laisse tomber" or "annule tout".
    static func undoes(_ task: String) -> Bool {
        let words = plain(task).filter { !["ca", "cela"].contains($0) }
        return words.last.map { ["annule", "annuler", "annulez"].contains($0) } ?? false
    }

    /// "Qui s'occupe des tables", a question without its mark.
    static func asks(_ task: String) -> Bool {
        if Tongue.current == .english { return English.asks(task) }
        let words = plain(task)
        guard words.count >= 3, let last = task.last, last != "?" else { return false }
        let start = words.prefix(3).joined(separator: " ")
        return ["qui", "que", "quel", "quels", "quelle", "quelles", "quand", "combien", "comment", "pourquoi", "ou"].contains(words[0])
            || start == "est ce que" || start == "qu est ce" || start.hasPrefix("c est quoi") || start.hasPrefix("c est quand")
    }

    static let searchBoxNames: Set<String> = [
        "barre de recherche", "champ de recherche", "zone de recherche", "case de recherche", "boite de recherche",
    ]

    /// How many words of "où est", "montre-moi où se trouve" come before the
    /// name; nil when the request does not ask where something is.
    private static func placeAsked(_ verb: String, _ rest: [String]) -> Int? {
        var count = 0
        // "Je trouve pas le bouton Partager".
        if verb == "je" {
            let after = rest.drop { ["ne", "n", "arrive", "pas", "a"].contains($0) }
            guard rest.contains("pas"), let next = after.first, ["trouve", "vois", "trouver", "voir"].contains(next) else { return nil }
            let words = after.dropFirst().drop { ["pas", "plus", "ou", "est", "se", "sont"].contains($0) || determiners.contains($0) }
            return words.isEmpty ? nil : rest.count - words.count
        }
        // "Il est où le bouton Partager".
        if ["il", "elle", "ils", "elles"].contains(verb) {
            guard rest.count > 2, ["est", "sont"].contains(rest[0]), rest[1] == "ou" else { return nil }
            return 2 + rest.dropFirst(2).prefix { determiners.contains($0) }.count
        }
        switch verb {
        case "entourer": break
        case "ou": break
        case "montrer", "c":
            let lead = verb == "c" ? ["est", "ou"] : ["ou"]
            guard Array(rest.prefix(lead.count)) == lead else { return nil }
            count = lead.count
        default: return nil
        }
        if verb == "ou" || verb == "montrer" {
            let after = rest.dropFirst(count)
            // "Montre-moi où c'est, le menu Apple" too.
            if [["se", "trouve"], ["se", "trouvent"], ["c", "est"]].contains(Array(after.prefix(2))) {
                count += 2
            } else if let next = after.first, ["est", "sont"].contains(next) {
                count += 1
            } else {
                return nil
            }
        }
        return count + rest.dropFirst(count).prefix { determiners.contains($0) }.count
    }

    /// "Cherche facture dans la page" -> "facture"; nil when the page is not
    /// named, because "cherche" is also how one searches a site.
    private static func find(_ verb: String, _ text: String, _ all: [Word], _ skip: Int) -> String? {
        let rest = all.dropFirst(skip)
        if rest.isEmpty { return verb == "trouver" ? nil : "" }
        guard rest.count >= 3, let last = rest.last, last.plain == "page" else { return nil }
        let ending = rest.suffix(3).map(\.plain)
        guard ["dans", "sur"].contains(ending[0]), ["la", "cette"].contains(ending[1]) else { return nil }
        let named = rest.dropLast(3).drop { determiners.contains($0.plain) || $0.plain == "mot" }
        guard let from = named.first, let to = named.last else { return "" }
        return String(text[from.range.lowerBound..<to.range.upperBound])
    }

    // MARK: Keys

    private static let keys: [String: String] = [
        "entree": "return", "echap": "escape", "echappement": "escape", "esc": "escape", "escape": "escape",
        "espace": "space", "barre d espace": "space", "barre espace": "space", "tabulation": "tab", "tab": "tab",
        "retour arriere": "delete", "effacement": "delete", "retour chariot": "return", "enter": "return",
        "fleche haut": "up", "fleche bas": "down", "fleche gauche": "left", "fleche droite": "right",
        "fleche du haut": "up", "fleche du bas": "down", "fleche de gauche": "left", "fleche de droite": "right",
        "zero": "0", "deux": "2", "trois": "3", "quatre": "4", "cinq": "5", "six": "6", "sept": "7", "huit": "8", "neuf": "9",
    ]
    /// Names of buttons as often as of keys: only "la touche Retour" is a key.
    private static let keysWhenNamed: [String: String] = [
        "retour": "return", "supprimer": "delete", "suppression": "delete", "haut": "up", "bas": "down",
        "gauche": "left", "droite": "right",
    ]
    private static let modifiers: [String: String] = [
        "commande": "cmd", "cmd": "cmd", "command": "cmd", "majuscule": "shift", "maj": "shift", "shift": "shift",
        "option": "opt", "alt": "opt", "controle": "ctrl", "ctrl": "ctrl", "control": "ctrl",
    ]

    /// The key or combination these words name.
    static func key(_ words: [String]) -> KeyCombo? {
        var words = words
        while let first = words.first, ["sur", "la", "les", "le", "l"].contains(first) { words.removeFirst() }
        let named = words.first == "touche" || words.first == "touches"
        if named { words.removeFirst() }
        var held: [String] = []
        while let first = words.first, let modifier = modifiers[first] {
            held.append(modifier)
            words.removeFirst()
            if words.first == "plus" || words.first == "et" { words.removeFirst() }
        }
        let name = words.joined(separator: " ")
        guard !name.isEmpty else { return nil }
        let single = name.count == 1 && name.allSatisfy { $0.isASCII } ? name : nil
        guard let key = keys[name] ?? (named || !held.isEmpty ? keysWhenNamed[name] : nil) ?? single else { return nil }
        return KeyCombo(machine: (held + [key]).joined(separator: "+")).flatMap { $0.isPressable ? $0 : nil }
    }

    private static func pressed(_ verb: String, _ rest: [String]) -> KeyCombo? {
        switch verb {
        case "appuyer", "presser": return key(rest)
        // "Fais Entrée", "fais commande S".
        case "faire", "commande", "cmd", "controle", "ctrl":
            let words = verb == "faire" ? rest : [verb] + rest
            guard let first = words.first, modifiers[first] != nil || ["entree", "echap"].contains(first) else { return nil }
            return key(words)
        case "entree", "echap": return rest.isEmpty ? key([verb]) : nil
        default: return nil
        }
    }

    /// The key a part of a request asks for, like `keyRequest`.
    static func keyRequest(_ part: String) -> KeyCombo? {
        let words = plain(withoutPoliteEnding(withoutPoliteOpening(part)))
        guard let verb = words.first.flatMap(infinitive), ["appuyer", "presser"].contains(verb) else { return nil }
        return key(Array(words.dropFirst()))
    }

    /// "Appuie sur 7, 8 et 9".
    private static func keyList(_ text: String) -> [Command]? {
        let words = plain(text)
        guard let verb = words.first.flatMap(infinitive), ["appuyer", "presser"].contains(verb) else { return nil }
        var names = words.dropFirst().filter { !["et", "puis", "sur", "la", "le", "les", "l", "touche", "touches"].contains($0) }
        names = names.flatMap { $0.allSatisfy { $0.isASCII && $0.isNumber } ? $0.map { String($0) } : [$0] }
        let combos = names.compactMap { key([$0]) }
        guard combos.count >= 2, combos.count == names.count else { return nil }
        return combos.map { .press($0) }
    }

    // MARK: Opening

    private static let sites: [String: String] = [
        "doctolib": "doctolib.fr", "vinted": "vinted.fr", "sncf": "sncf-connect.com", "sncf connect": "sncf-connect.com",
        "google maps": "google.com/maps", "maps": "google.com/maps", "google traduction": "translate.google.com", "deepl": "deepl.com/fr/translator",
        "airbnb": "airbnb.fr", "booking": "booking.com", "ebay": "ebay.fr", "fnac": "fnac.com", "la fnac": "fnac.com", "ikea": "ikea.com/fr/fr",
        "allocine": "allocine.fr", "boulanger": "boulanger.com", "darty": "darty.com", "decathlon": "decathlon.fr", "cdiscount": "cdiscount.com", "leroy merlin": "leroymerlin.fr", "carrefour": "carrefour.fr", "leclerc": "e.leclerc", "castorama": "castorama.fr", "zalando": "zalando.fr", "sephora": "sephora.fr", "aliexpress": "fr.aliexpress.com", "temu": "temu.com", "shein": "fr.shein.com", "ratp": "ratp.fr", "la ratp": "ratp.fr", "waze": "waze.com/fr/live-map", "tripadvisor": "tripadvisor.fr", "thefork": "thefork.fr", "la fourchette": "thefork.fr", "uber eats": "ubereats.com/fr", "deliveroo": "deliveroo.fr", "le parisien": "leparisien.fr", "bfm": "bfmtv.com", "radio france": "radiofrance.fr", "france inter": "radiofrance.fr/franceinter", "pole emploi": "francetravail.fr", "france travail": "francetravail.fr", "indeed": "fr.indeed.com", "backmarket": "backmarket.fr", "back market": "backmarket.fr", "marmiton": "marmiton.org", "l equipe": "lequipe.fr", "lequipe": "lequipe.fr", "le figaro": "lefigaro.fr",
        "liberation": "liberation.fr", "mediapart": "mediapart.fr", "france info": "francetvinfo.fr", "franceinfo": "francetvinfo.fr",
        "ameli": "ameli.fr", "ouest france": "ouest-france.fr", "sud ouest": "sudouest.fr", "la voix du nord": "lavoixdunord.fr", "20 minutes": "20minutes.fr", "les echos": "lesechos.fr", "courrier international": "courrierinternational.com", "le point": "lepoint.fr", "l express": "lexpress.fr", "bfmtv": "bfmtv.com", "m6": "m6.fr", "molotov": "molotov.tv", "soundcloud": "soundcloud.com", "bandcamp": "bandcamp.com", "duolingo": "duolingo.com", "notion": "notion.so", "figma": "figma.com", "canva": "canva.com", "drive": "drive.google.com", "google drive": "drive.google.com", "google docs": "docs.google.com", "google agenda": "calendar.google.com", "legifrance": "legifrance.gouv.fr", "ants": "ants.gouv.fr", "larousse": "larousse.fr", "cnrtl": "cnrtl.fr", "yuka": "yuka.io", "too good to go": "toogoodtogo.com/fr", "hellowork": "hellowork.com", "pap": "pap.fr", "bienici": "bienici.com", "impots": "impots.gouv.fr", "les impots": "impots.gouv.fr", "caf": "caf.fr", "la caf": "caf.fr", "la poste": "laposte.fr",
        "service public": "service-public.fr", "meteo france": "meteofrance.com", "pages jaunes": "pagesjaunes.fr", "seloger": "seloger.com",
        "blablacar": "blablacar.fr", "pinterest": "pinterest.fr", "chatgpt": "chatgpt.com", "claude": "claude.ai", "outlook": "outlook.com",
        "tf1": "tf1.fr", "france tv": "france.tv", "arte": "arte.tv/fr", "canal plus": "canalplus.com", "disney plus": "disneyplus.com",
        "prime video": "primevideo.com", "deezer": "deezer.com", "spotify": "open.spotify.com", "strava": "strava.com", "whatsapp": "web.whatsapp.com",
        "twitter": "x.com", "tiktok": "tiktok.com", "reddit": "reddit.com", "twitch": "twitch.tv",
        "google": "google.com", "gmail": "mail.google.com", "amazon": "amazon.fr", "leboncoin": "leboncoin.fr",
        "le bon coin": "leboncoin.fr", "le monde": "lemonde.fr", "netflix": "netflix.com", "facebook": "facebook.com",
        "instagram": "instagram.com", "linkedin": "linkedin.com", "wikipedia": "fr.wikipedia.org",
        "youtube": "youtube.com", "github": "github.com",
    ]
    private static let browsers: Set<String> = ["safari", "chrome", "google chrome", "firefox", "brave", "edge", "arc"]

    private static func open(_ verb: String, _ rest: [String], _ tail: String) -> Command? {
        guard !tail.isEmpty else { return nil }
        let sure = ["ouvrir", "lancer", "demarrer"].contains(verb)
        guard sure || movers.contains(verb) || ["naviguer", "visiter", "mettre", "voir"].contains(verb) else { return nil }
        var target = tail
        if !sure {
            let lead = split(target).prefix { ["sur", "a", "au", "aux", "dans", "vers"].contains($0.plain) }
            // "Change le jour" is about a text, not about Journal.
            if verb == "changer", lead.isEmpty { return nil }
            if let last = lead.last {
                target = String(target[last.range.upperBound...])
                    .trimmingCharacters(in: CharacterSet(charactersIn: " '\u{2019}"))
            }
            // "Mets Safari au premier plan".
            if verb == "mettre" {
                // "Mets-moi YouTube".
                if case .openURL(let url, let browser)? = address(target) { return .openURL(url: url, browser: browser) }
                guard let range = target.range(of: " au premier plan", options: .caseInsensitive) else { return nil }
                target = String(target[..<range.lowerBound])
            }
        }
        if let url = address(target) { return url }
        let names = connected(target).map { index -> String in
            let name = appName(index)
            return name.isEmpty ? index.lowercased() : name
        }
        guard let first = names.first else { return nil }
        // "Va dans les brouillons" is about the screen; "va dans Notes" is not.
        guard sure || AppIndex.shared.resolve(first).singleApp != nil else { return nil }
        return .open(names: names)
    }

    static func siteAddress(_ name: String) -> String? {
        site(plain(name).joined(separator: " ")).flatMap(validateHTTPURL)
    }

    /// Also when one letter was heard wrong: "doctolibe".
    private static func site(_ name: String) -> String? {
        if let known = sites[name] ?? sites["le " + name] { return known }
        guard name.count >= 6 else { return nil }
        let near = Set(sites.filter { $0.key.count >= 6 && $0.key.first == name.first && editDistance(name, $0.key) == 1 }.values)
        return near.count == 1 ? near.first : nil
    }

    private static func address(_ said: String) -> Command? {
        var target = fold(said).trimmingCharacters(in: CharacterSet(charactersIn: " .,!?"))
            .replacingOccurrences(of: " point ", with: ".")
        var browser: String?
        for link in [" dans ", " sur ", " avec "] {
            guard let range = target.range(of: link) else { continue }
            let name = String(target[range.upperBound...])
            if browsers.contains(name) {
                browser = name == "google chrome" ? "chrome" : name
                target = String(target[..<range.lowerBound])
            }
        }
        for lead in ["le site internet ", "le site web ", "le site ", "la page ", "l'adresse "] where target.hasPrefix(lead) {
            target = String(target.dropFirst(lead.count))
        }
        // "Service public point fr".
        if target.contains(" "), let dot = target.lastIndex(of: "."), ["fr", "com", "org", "net"].contains(String(target[target.index(after: dot)...])),
            sites[String(target[..<dot])] != nil { target = String(target[..<dot]) }
        // "Le site du Monde" is that of "Le Monde".
        if target.hasPrefix("du "), sites["le " + target.dropFirst(3)] != nil { target = "le " + target.dropFirst(3) }
        for lead in ["de ", "du ", "d'"] where target.hasPrefix(lead)
            && (target.contains(".") || sites[String(target.dropFirst(lead.count))] != nil) {
            target = String(target.dropFirst(lead.count))
        }
        if let site = site(target), AppIndex.shared.resolve(target).singleApp == nil {
            return validateHTTPURL(site).map { .openURL(url: $0, browser: browser) }
        }
        guard target.contains("."), !target.contains(" "), let url = validateHTTPURL(target) else { return nil }
        return .openURL(url: url, browser: browser)
    }

    /// "Ouvre un nouvel onglet avec Wikipédia", "dans cet onglet, ouvre
    /// YouTube": the site, and whether it replaces the page in front.
    static func siteInTab(_ task: String) -> (url: String, isThisOne: Bool)? {
        let text = plain(withoutPoliteEnding(withoutPoliteOpening(task))).joined(separator: " ")
        let new = "(?:un )?(?:nouvel |nouveau |autre )?onglet", this = "(?:cet|ce|l)(?: meme)? onglet(?: ci| la)?"
        let verb = "(?:ouvre|ouvrir|va|aller|mets|lance|affiche|charge)(?: moi)?(?: sur| a)?"
        for (pattern, isThisOne) in [
            ("^(?:ouvre|ouvrir|cree)(?: moi)? \(new) (?:avec|sur|pour|vers) (.+)$", false),
            ("^(?:dans|sur) \(this) \(verb) (.+)$", true), ("^\(verb) (.+) (?:dans|sur) \(this)$", true),
            ("^dans \(new) \(verb) (.+)$", false), ("^\(verb) (.+) dans \(new)$", false),
        ] {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                let range = Range(match.range(at: 1), in: text)
            else { continue }
            // plain() takes the dots out of an address.
            let named = String(text[range])
            let site = task.split(separator: " ").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,!?")) }
                .first { $0.contains(".") && plain($0).joined(separator: " ") == named } ?? named
            if case .openURL(let url, _)? = address(site) { return (url, isThisOne) }
        }
        return nil
    }

    /// "Cherche des vols pour Lisbonne sur Google" opens the results.
    private static func search(_ verb: String, _ tail: String) -> Command? {
        guard verb != "trouver" else { return nil }
        let names = [
            "google": "google", "internet": "google", "le web": "google", "youtube": "youtube", "wikipédia": "wikipedia",
            "wikipedia": "wikipedia", "github": "github",
        ]
        let lowered = tail.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .,!?"))
        for (name, engine) in names {
            var query: String?
            if lowered.hasSuffix(" sur \(name)") { query = String(lowered.dropLast(name.count + 5)) }
            if lowered.hasPrefix("sur \(name) ") { query = String(lowered.dropFirst(name.count + 5)) }
            guard let query, !query.isEmpty,
                let request = parseOpenURL("search for \(searchQuery(query)) on \(engine)")
            else { continue }
            return .openURL(
                url: request.url.replacingOccurrences(of: "https://en.wikipedia.org", with: "https://fr.wikipedia.org"),
                browser: nil
            )
        }
        return nil
    }

    // MARK: Controls on screen

    private static let clickVerbs: Set<String> = [
        "cliquer", "appuyer", "presser", "toucher", "taper", "choisir", "selectionner", "ouvrir", "aller", "passer", "cocher",
        "decocher", "afficher", "montrer", "voir", "consulter",
    ]
    private static let kinds: Set<String> = [
        "bouton", "lien", "onglet", "menu", "champ", "case", "dossier", "rubrique", "section", "icone", "option", "entree",
    ]
    private static let toControl: Set<String> = ["sur", "dans", "a", "au", "aux", "vers", "en"]

    /// Words of a name without the articles.
    private static func name(_ words: [String]) -> String {
        words.filter { !determiners.contains($0) }.joined(separator: " ")
    }

    /// A request as a label would put it: "enregistre les modifications" is
    /// "Enregistrer les modifications". Only the first word is a verb: "mes
    /// commandes" is not "Commander".
    private static func asLabel(_ words: [String]) -> String {
        guard let first = words.first, let verb = infinitive(first) else { return name(words) }
        return name([verb] + words.dropFirst())
    }

    /// The names a request may be giving a control, the most literal first.
    private static func controlNames(_ task: String) -> [String] {
        let words = plain(withoutPoliteEnding(withoutPoliteOpening(task)))
        guard let first = words.first else { return [] }
        var names: [[String]] = []
        if let verb = infinitive(first), clickVerbs.contains(verb), words.count > 1 {
            var rest = Array(words.dropFirst().drop { $0 == "moi" || $0 == "nous" })
            if rest.first == "tout" { names.append(rest) }
            rest = Array(rest.drop { toControl.contains($0) || determiners.contains($0) })
            names.append(rest)
            if let kind = rest.first, kinds.contains(kind), rest.count > 1 {
                names.append(Array(rest.dropFirst().drop { determiners.contains($0) }))
            }
        }
        // "Le lien Linge de maison".
        let noun = dropDeterminers(words)
        if let kind = noun.first, kinds.contains(kind), noun.count > 1 { names.append(Array(noun.dropFirst())) }
        return (names.map(name) + [asLabel(words)]).filter { !$0.isEmpty }
    }

    /// The controls whose own name the request says.
    static func matches(_ elements: [Element], task: String) -> [Int] {
        let quoted = quotedString(task).map { [name(plain($0))] } ?? []
        let first = plain(withoutPoliteOpening(task)).first.flatMap(infinitive)
        // The labels do not change from one name to the next.
        let labels = elements.map { element -> (whole: String, head: String?)? in
            guard element.enabled else { return nil }
            // Ticking what is ticked would untick it.
            if first == "cocher", element.on == true { return nil }
            if first == "decocher", element.on != true { return nil }
            return (name(plain(element.label)), labelHead(element.label).map { name(plain($0)) })
        }
        for said in quoted + controlNames(task) where !said.isEmpty {
            let whole = labels.indices.filter { labels[$0]?.whole == said }
            if !whole.isEmpty { return whole }
            let head = labels.indices.filter { labels[$0]?.head == said }
            if !head.isEmpty { return head }
        }
        return []
    }

    /// "Clique sur Laylow en tendance": the one control called "Laylow", or the
    /// one link with that name among its words. What follows says where it is,
    /// and tells two of the same name apart.
    static func partlyNamed(_ elements: [Element], task: String) -> Int? {
        let words = plain(withoutPoliteEnding(withoutPoliteOpening(task)))
        guard let verb = words.first.flatMap(infinitive),
            ["cliquer", "appuyer", "presser", "toucher", "taper", "choisir", "selectionner"].contains(verb)
        else { return nil }
        let isSmall = { (word: String) in determiners.contains(word) || toControl.contains(word) }
        var said = Array(words.dropFirst().drop { $0 == "moi" || isSmall($0) })
        if let kind = said.first, kinds.contains(kind) { said = Array(said.dropFirst().drop(while: isSmall)) }
        guard !said.isEmpty else { return nil }
        // The whole of it, then what comes before each "en", "dans", "de"…
        let cuts = [said.count] + said.indices.dropFirst().reversed().filter {
            (isSmall(said[$0]) || said[$0] == "parmi") && !isSmall(said[$0 - 1])
        }
        let labels = elements.map { $0.enabled ? plain($0.label).filter { !determiners.contains($0) } : [] }
        for cut in cuts {
            let wanted = said[..<cut].filter { !determiners.contains($0) }
            let place = said[cut...].filter { $0.count > 3 && !isSmall($0) }
            guard wanted.joined().count > 2 else { continue }
            var found = cut == said.count ? [] : labels.indices.filter { labels[$0] == wanted }
            if found.isEmpty {
                // Among the words of a link only: "Ne pas supprimer" is not "supprimer".
                found = labels.indices.filter { index in
                    ["AXLink", "AXRow", "AXCell"].contains(elements[index].role) && labels[index].count >= wanted.count
                        && (0...(labels[index].count - wanted.count)).contains { labels[index][$0..<($0 + wanted.count)].elementsEqual(wanted) }
                }
            }
            if found.count > 1, !place.isEmpty {
                let there = found.filter { index in
                    place.contains { word in labels[index].contains { $0.hasPrefix(word) || ($0.count > 3 && word.hasPrefix($0)) } }
                }
                if !there.isEmpty { found = there }
            }
            // A text and the link around it are one thing to click.
            if let outer = found.first(where: { index in found.allSatisfy { elements[index].holds(elements[$0]) } }) { return outer }
            if !found.isEmpty { return nil }
        }
        return nil
    }

    /// True when a control on screen is called just what was said. "Annule"
    /// with an "Annuler" button in front means that button.
    static func namesButton(_ task: String, in elements: [Element]) -> Bool {
        let words = plain(withoutPoliteEnding(withoutPoliteOpening(task)))
        let said = asLabel(words)
        guard !said.isEmpty, infinitive(words[0]) != nil || said.hasPrefix("page ") || said == "retour" else { return false }
        return elements.filter {
            $0.enabled && ["AXButton", "AXLink"].contains($0.role) && name(plain($0.label)) == said
        }.count == 1
    }

    /// "Montre-moi la facture" -> "facture"; nil for an app, which is opened.
    static func displayTarget(_ task: String) -> String? {
        let text = withoutPoliteEnding(withoutPoliteOpening(task))
        let words = split(text)
        guard let verb = words.first.flatMap({ infinitive($0.plain) }) else { return nil }
        var index = 1
        if verb == "faire" {
            guard words.count > 1, words[1].plain == "voir" else { return nil }
            index = 2
        } else if !["montrer", "afficher"].contains(verb) {
            return nil
        }
        while index < words.count, words[index].plain == "moi" { index += 1 }
        guard index < words.count, ["le", "la", "les", "l"].contains(words[index].plain), index + 1 < words.count else { return nil }
        let rest = String(text[words[index + 1].range.lowerBound...])
        return isApp(rest) ? nil : rest
    }

    private static let creationSynonyms: [Set<String>] = [
        ["message", "mail", "e mail", "email", "courriel"], ["evenement", "rendez vous", "rdv", "reunion"],
        ["document", "fichier"],
    ]

    /// The one "Nouveau …" control a request to create something names.
    static func creationMatch(_ elements: [Element], task: String) -> Int? {
        let words = plain(withoutPoliteEnding(withoutPoliteOpening(task)))
        guard let verb = words.first.flatMap(infinitive),
            ["creer", "ecrire", "rediger", "faire", "ajouter", "commencer", "ouvrir", "preparer"].contains(verb)
        else { return nil }
        let object = words.dropFirst()
        guard let article = object.first, ["un", "une"].contains(article) else { return nil }
        var rest = Array(object.dropFirst())
        let new: Set<String> = ["nouveau", "nouvel", "nouvelle"]
        if let next = rest.first, new.contains(next) { rest.removeFirst() } else if verb == "ouvrir" { return nil }
        guard !rest.isEmpty else { return nil }
        let thing = rest.joined(separator: " ")
        let things = creationSynonyms.first { $0.contains(thing) } ?? [thing]
        let hits = elements.indices.filter { index in
            guard elements[index].enabled else { return false }
            let label = plain(elements[index].label)
            guard let first = label.first, new.contains(first) || ["creer", "ajouter", "rediger"].contains(first) else { return false }
            return things.contains(dropDeterminers(Array(label.dropFirst())).joined(separator: " "))
        }
        return hits.count == 1 ? hits[0] : nil
    }

    // MARK: Searching and typing

    static let addressBars: Set<String> = [
        "champ de recherche intelligent", "champ de recherche intelligente", "champ de recherche et d adresse",
        "barre d adresse et de recherche", "barre d adresse", "rechercher avec google ou saisir une adresse",
        "rechercher ou saisir une adresse", "rechercher ou saisir le nom d un site web", "adresse et recherche",
    ]

    /// What a search request looks for; nil when it is none, or is about the
    /// page itself.
    static func searched(_ task: String) -> String? {
        let text = withoutPoliteEnding(withoutPoliteOpening(task))
        let words = split(text)
        guard words.count > 1, let verb = infinitive(words[0].plain) else { return nil }
        guard ["chercher", "rechercher"].contains(verb) || (verb == "faire" && words.dropFirst().prefix(2).map(\.plain) == ["une", "recherche"])
        else { return nil }
        var index = verb == "faire" ? 3 : 1
        while index < words.count, ["moi", "sur", "pour"].contains(words[index].plain) { index += 1 }
        guard index < words.count else { return nil }
        // Where to look is not what to look for: "casque dans la boutique".
        let query = tail(text, words, from: index)
        let place = query.range(of: "^.+?(?= (?:dans|sur) (?:la|le|cette|ce|cet) (?:boutique|magasin|site|page|catalogue|liste)$)", options: [.regularExpression, .caseInsensitive])
        // Quotes around the whole query are not part of it.
        return unquoted(place.map { String(query[$0]) } ?? query)
    }

    /// The text after "écris" or "saisis"; nil when the request names a thing
    /// to write ("écris un mail à Paul") or only a field.
    static func typed(_ task: String) -> String? {
        if Tongue.current == .english, let text = English.typed(task) { return text }
        let text = withoutPoliteOpening(task)
        // "Ajoute à la suite : à demain".
        if let colon = text.range(of: ":"), ["ajoute a la suite", "ajoute a la fin", "ajoute", "ajoutez a la suite", "ajoutez a la fin"]
            .contains(plain(String(text[..<colon.lowerBound])).joined(separator: " ")) {
            let added = text[colon.upperBound...].trimmingCharacters(in: .whitespaces)
            return added.isEmpty ? nil : added
        }
        // "Ajoute le texte merci beaucoup": the words after say they are text.
        if let lead = text.range(
            of: "^(?:ajoute|rajoute|écris|ecris|tape|mets|note|saisis|insère|insere)(?:[- ]moi)? (?:le texte|la phrase|le mot|les mots|ce texte|cette phrase)(?: suivante?)? ",
            options: [.regularExpression, .caseInsensitive]
        ) {
            let given = text[lead.upperBound...].trimmingCharacters(in: .whitespaces)
            // "Mets le texte en gras" is about text that is there.
            if let first = plain(given).first, !["en", "dans", "sur", "a", "au", "plus", "de", "du", "ici"].contains(first) { return given }
        }
        let words = split(text)
        guard words.count > 1, let verb = infinitive(words[0].plain), ["taper", "ecrire", "saisir", "entrer"].contains(verb),
            words[1].plain != "sur", key(words.dropFirst().map(\.plain)) == nil
        else { return nil }
        if ["un", "une", "a", "au"].contains(words[1].plain), verb == "ecrire" { return nil }
        var rest = tail(text, words, from: 1)
        for field in [" dans le ", " dans la ", " dans l'", " dans l\u{2019}", " dans "] {
            // "J'arrive dans 5 minutes" is all text.
            guard let range = rest.range(of: field, options: .caseInsensitive) else { continue }
            let place = String(rest[range.upperBound...])
            let nouns = fieldWords.union(["note", "notes", "document", "message", "mail", "fichier", "corps", "objet", "texte", "titre", "page", "fenetre"])
            if !Set(plain(place)).isDisjoint(with: nouns) || isApp(place) { rest = String(rest[..<range.lowerBound]) }
        }
        let first = plain(rest)
        guard !first.isEmpty, !["dans", "le champ", "la barre"].contains(first[0]),
            dropDeterminers(first).first.map(fieldWords.contains) != true
        else { return nil }
        return rest.trimmingCharacters(in: .whitespaces)
    }

    // MARK: Switches

    static func switchRequest(_ part: String) -> (name: [String], on: Bool)? {
        let words = plain(withoutPoliteEnding(withoutPoliteOpening(part)))
        guard words.count > 1, let verb = infinitive(words[0]) else { return nil }
        let on: Bool
        switch verb {
        case "activer", "allumer": on = true
        case "desactiver", "eteindre": on = false
        default: return nil
        }
        let filler = determiners.union(["mode", "option", "reglage", "fonction", "pour", "dans"])
        let name = words.dropFirst().filter { !filler.contains($0) }
        // Turning off the Mac is no switch.
        guard !name.isEmpty, Set(name).isDisjoint(with: ["mac", "ordinateur", "ordi", "machine"]) else { return nil }
        return (Array(name), on)
    }

    // MARK: Risk

    /// Verbs that delete, send, pay, publish or end something. As written:
    /// "Envoyés" is a mailbox and "Supprimés récemment" an album.
    private static let riskyForms: Set<String> = Set(
        forms(
            "supprim", "effac", "envoy", "pay", "achet", "valid", "confirm", "publi", "désinstall", "desinstall",
            "réinitialis", "reinitialis", "format", "déconnect", "deconnect", "quitt", "écras", "ecras", "résili", "resili",
            "désabonn", "desabonn", "révoqu", "revoqu", "abandonn", "jet", "sign", "clôtur", "clotur", "command", "post",
            "bloqu", "raccroch", "signal"
        ) + [
            "envoie", "envoies", "paie", "paies", "achète", "achètes", "jette", "jettes", "soumettre", "soumets", "soumettez",
            "soumet", "redémarrer", "redémarrez", "redemarrer",
        ]
    )
    /// Nouns or adjectives as often as verbs: "ma commande", "le poste", "une
    /// carte valide". They count only where a request starts.
    private static let riskyOnlyFirst: Set<String> = [
        "commande", "commandes", "poste", "postes", "poster", "valide", "valides", "paie", "paies", "paye", "payes", "signe", "signes",
        "formate", "formates", "confirme", "publie", "quitte", "quittes", "abandonne",
        // "Fecha de validez" is Spanish for how long something is valid.
        "validez",
    ]
    /// Without accents. A space at the end asks for more words.
    private static let riskyPhrases: [String] = [
        "a la corbeille", "a la poubelle", "dans la corbeille", "dans la poubelle", "passer commande", "passe commande",
        "passez commande", "passer la commande", "passe la commande", "passer ma commande", "proceder au paiement",
        "finaliser la commande", "finaliser ma commande", "regler la commande", "regler ma commande", "fermer la session",
        "ferme la session", "fermer ma session", "ferme ma session", "fermer le compte", "fermer mon compte",
        "ferme mon compte", "ne pas enregistrer", "ne pas sauvegarder", "n enregistre pas", "ignorer les modifications",
        "revenir a la version", "forcer a quitter", "tout supprimer", "effectuer le virement", "faire un virement",
        "fais un virement", "faire le virement", "se desabonner", "arreter le partage", "arrete le partage", "arretez le partage", "arreter de partager", "arrete de partager", "retirer l acces", "retire l acces", "retirer les acces", "se deconnecter", "me deconnecter", "deconnecte moi",
        "deconnexion", "eteindre l ordinateur", "eteins l ordinateur", "eteindre le mac", "eteins le mac", "eteindre mon mac",
        "eteins mon mac", "partager mon ecran", "partage mon ecran", "partager l ecran", "partage l ecran", "partager votre ecran",
        "partage d ecran", "accepter l invitation", "accepte l invitation", "decliner l invitation", "decline l invitation",
        "refuser l invitation", "refuse l invitation", "terminer l appel", "termine l appel", "mettre fin a", "mets fin a",
        "rendre public", "rends public", "mettre en ligne", "mets en ligne", "passer en direct", "sans enregistrer",
        "donner le controle", "donne le controle", "sur mon profil public",
        "partager ma position", "partage ma position", "partager mon emplacement", "partager ma localisation",
        "se desinscrire", "desinscris moi", "me desinscrire", "faire un don", "souscrire", "desactiver le compte",
        "desactiver mon compte", "desactive mon compte",
    ]
    private static let emptied: Set<String> = ["corbeille", "poubelle", "panier", "cache", "historique", "indesirables", "dossier"]
    /// Calling these off cannot be undone; "Annuler" alone backs out.
    private static let calledOff: Set<String> = [
        "commande", "reservation", "abonnement", "inscription", "virement", "evenement", "vol", "billet", "compte",
        "rendez", "rdv", "reunion", "paiement", "livraison", "invitation",
    ]

    private static func isRisky(_ words: [Word], starts: Set<Int>) -> Bool {
        for (index, word) in words.enumerated() {
            let next = index + 1 < words.count ? words[index + 1].plain : ""
            if riskyForms.contains(word.exact) {
                // "Quitter le mode plein écran" ends nothing.
                if infinitive(word.plain) == "quitter", words.contains(where: { ["mode", "plein"].contains($0.plain) }) { continue }
                // Clearing a filter or a search deletes nothing.
                if ["supprimer", "effacer"].contains(infinitive(word.plain) ?? ""),
                    !Set(words.dropFirst(index + 1).map(\.plain)).isDisjoint(with: ["filtre", "filtres", "recherche"]),
                    words.count - index <= 4 { continue }
                // "Exporter au format PDF".
                if word.plain == "format" { continue }
                // "Jette un œil à ce mail".
                if ["jette", "jetez", "jeter"].contains(word.plain),
                    text(words.dropFirst(index + 1)).hasPrefix("un ") && ["oeil", "œil", "coup"].contains(words.dropFirst(index + 2).first?.plain) { continue }
                // A headset or a screen comes back when it is plugged in.
                if infinitive(word.plain) == "deconnecter",
                    !Set(words.dropFirst(index + 1).map(\.plain)).isDisjoint(with: gear) { continue }
                // "Commande S" is a shortcut.
                if word.plain == "commande", next.count == 1 { continue }
                if !riskyOnlyFirst.contains(word.exact) || starts.contains(index) { return true }
            }
            // Dictation writes "supprimé ce message" for "supprimer".
            if starts.contains(index), index + 1 < words.count, determiners.contains(next),
                ["supprime", "efface", "envoye", "achete"].contains(word.plain) { return true }
            let verb = infinitive(word.plain)
            let named = Set(words.dropFirst(index + 1).prefix(4).map(\.plain))
            if verb == "vider", !named.isDisjoint(with: emptied) { return true }
            if verb == "annuler", !named.isDisjoint(with: calledOff) { return true }
            if verb == "transferer", !named.isDisjoint(with: ["euros", "euro", "argent", "fonds"]) || Int(next) != nil { return true }
        }
        let said = " " + text(words[...]) + " "
        return riskyPhrases.contains { phrase in
            guard said.contains(" \(phrase) ") else { return false }
            // "Montre ce qu'il y a dans la corbeille" looks into it.
            return !(phrase.hasPrefix("dans la ") && looksInto.contains { said.contains(" \($0) \(phrase) ") })
        }
    }

    private static let gear: Set<String> = ["casque", "ecouteurs", "enceinte", "souris", "clavier", "manette", "ecran", "imprimante"]
    private static let looksInto = ["y a", "va", "regarde", "cherche", "est", "sont"]

    private static func text(_ words: ArraySlice<Word>) -> String { words.map(\.plain).joined(separator: " ") }

    /// True when a request asks for something that cannot be taken back.
    static func isRisky(request: String) -> Bool {
        connected(request).contains { part in
            let words = split(withoutPoliteOpening(part))
            return isRisky(words, starts: [0]) || givesAccess(words.map(\.plain))
        }
    }

    /// "Laisse Zoom enregistrer mon écran", "donne l'accès à OBS". The control
    /// it leads to is often called just "Zoom".
    private static func givesAccess(_ words: [String]) -> Bool {
        guard let verb = words.first.flatMap(infinitive) else { return false }
        let rest = Set(words.dropFirst())
        guard !refuses(words) else { return false }
        switch verb {
        case "autoriser", "accorder": return true
        case "donner": return !rest.isDisjoint(with: ["autorisation", "acces", "permission", "droit"])
        case "laisser": return !rest.isDisjoint(with: ["acceder", "enregistrer", "utiliser", "controler", "lire", "voir"])
        default: return false
        }
    }

    /// What the rules of every language are asked about, less the French that
    /// only looks risky: "Exporter au format PDF" formats nothing, "Comment
    /// supprimer mon compte ?" is a page to read, clearing a filter deletes
    /// nothing, "Ne pas envoyer" keeps it, and "envie" is Spanish for "send".
    static func withoutFalseRisks(_ label: String) -> String {
        let words = plain(label)
        if ["comment", "pourquoi"].contains(words.first) { return "" }
        if words.starts(with: ["ne", "pas"]), words.count <= 4, !words.contains("enregistrer"), !words.contains("sauvegarder") { return "" }
        if ["supprimer", "effacer"].contains(words.first.flatMap(infinitive) ?? ""), words.count <= 4,
            !Set(words.dropFirst()).isDisjoint(with: ["filtre", "filtres", "recherche"]) { return "" }
        return label.replacingOccurrences(of: "au format|\\benvies? (?=de |d['\u{2019}])", with: "", options: [.caseInsensitive, .regularExpression])
    }

    /// True when a control's own name says so. A long one is a title or a
    /// message, where "Commande n° 12" and "Merci de confirmer" are only text.
    static func isRisky(label: String) -> Bool {
        let words = split(label)
        // "Comment supprimer mon compte ?" is a page to read.
        if ["comment", "pourquoi"].contains(words.first?.plain) { return false }
        // "Éteindre…" and "Redémarrer…" stand alone in the Apple menu.
        if words.count == 1, ["eteindre", "redemarrer"].contains(words[0].plain) { return true }
        // "Ne pas supprimer" keeps it; "Ne pas enregistrer" loses the work.
        if words.first?.plain == "ne", !words.contains(where: { ["enregistrer", "sauvegarder"].contains($0.plain) }) { return false }
        return isRisky(words, starts: [])
    }

    static let harmlessLabels: Set<String> = [
        "annuler", "fermer", "termine", "plus tard", "pas maintenant", "ignorer", "passer", "retour", "suivant", "continuer",
        "rechercher", "compris", "j ai compris", "precedent", "d accord",
    ]

    static let dialogRisks: [String] = [
        "supprimer", "supprime", "supprimee", "supprimes", "supprimees", "supprimera", "suppression", "effacer", "efface",
        "effacee", "effaces", "effacees", "effacera", "definitivement", "irreversible", "ne peut pas etre annulee",
        "ne pouvez pas annuler", "ne pourrez pas annuler", "perdu", "perdue", "perdus", "perdues", "perdre", "perdrez",
        "corbeille", "remplacer", "remplace", "remplacera", "remplacee", "ecraser", "ecrase", "ecrasera", "desinstaller",
        "reinitialiser", "reinitialise", "envoyer", "sera envoye", "sera envoyee", "payer", "paiement", "acheter", "achat", "virement",
        "publier", "redemarrer", "redemarrera", "eteindre", "eteindra", "deconnecter", "deconnecte", "fermer la session",
        "mettre fin", "mettra fin", "resilier", "resiliation", "debite", "debitee", "facture", "facturee",
    ]
    private static let backingOut: Set<String> = [
        "annuler", "non", "ne", "n", "garder", "conserver", "retour", "plus", "enregistrer", "aide", "afficher", "revenir",
        "refuser", "fermer", "jamais",
    ]

    /// Whether a dialog's button leaves things as they are; nil when its name
    /// is no French one.
    static func backsOut(_ label: String) -> Bool {
        let words = plain(label)
        guard let first = words.first else { return false }
        if isRisky(label: label) { return false }
        if words == ["ignorer"] || words.starts(with: ["en", "savoir", "plus"]) || words.starts(with: ["pas", "maintenant"]) { return true }
        // "Non-refundable" is English.
        if first == "non" { return words.count == 1 || words[1] == "merci" }
        // "Annuler la commande" is what the dialog warns about.
        return backingOut.contains(first)
    }

    private static let permissionLabels = allForms(["autoriser", "accorder", "permettre"])
    private static let permissionAsked = allForms(["autoriser", "accorder", "permettre", "accepter", "approuver"])
        .union(["autorisation", "permission", "acces"])
    private static let installLabels = allForms(["installer"])
    private static let installAsked = allForms(["installer", "telecharger"]).union(["installation", "mise", "maj"])
    private static let grants = allForms(["autoriser", "accorder", "permettre", "accepter", "approuver"])
        .union(["confiance"])

    private static func refuses(_ words: [String]) -> Bool {
        !Set(words).isDisjoint(with: ["ne", "n", "pas", "refuser", "refuse", "refusez", "jamais", "non", "interdire"])
    }

    /// The French half of `isUnaskedChange`, for a button's name.
    static func isUnaskedChange(task: String, label: String) -> Bool {
        let name = plain(label)
        guard name.count <= 6, !refuses(name) else { return false }
        let request = plain(task)
        // "N'autorise pas" asks for the opposite of "Autoriser".
        let said = refuses(request) ? [] : Set(request)
        if name.contains("defaut"), !said.contains("defaut") { return true }
        if infinitive(name.first ?? "") == "utiliser", name.count > 1, said.isDisjoint(with: ["utilise", "utiliser", "defaut"]),
            AppIndex.shared.named(appName(name.dropFirst().joined(separator: " "))) != nil {
            return true
        }
        if !permissionLabels.isDisjoint(with: name), permissionAsked.isDisjoint(with: said) { return true }
        // Not "Installés", a list, nor "Download Installer", an English name.
        let installs = split(label).enumerated().contains { index, word in
            installLabels.contains(word.exact) && !(index > 0 && name[index - 1] == "download")
        }
        return installs && installAsked.isDisjoint(with: said)
    }

    static func givesPermission(_ label: String, isLink: Bool) -> Bool {
        let name = plain(label)
        guard let first = name.first, name.count <= 6, !refuses(name) else { return false }
        return isLink ? grants.contains(first) : !grants.isDisjoint(with: name)
    }

    /// "Supprime ce message" names "Supprimer": the same verb.
    static func sameVerb(task: String, label: String) -> Bool {
        let said = Set(plain(task).compactMap(infinitive))
        return plain(label).compactMap(infinitive).contains { said.contains($0) }
    }

    static func isClosing(_ task: String) -> Bool {
        plain(withoutPoliteOpening(task)).first.flatMap(infinitive) == "fermer"
    }

    /// "Appuie sur Entrée" is the person's own yes to what Return does.
    static func asksForReturn(_ task: String) -> Bool {
        connected(task).contains { keyRequest($0)?.key == "return" }
    }

    static let visibleNouns: Set<String> = [
        "photo", "image", "icone", "icône", "banniere", "bannière", "video", "vidéo", "miniature", "logo", "graphique",
        "bouton", "capture", "menu",
    ]
    /// Words that carry nothing of what a request is about.
    static let rankingWords: Set<String> = [
        "le", "la", "les", "l", "un", "une", "des", "du", "de", "d", "mon", "ma", "mes", "ce", "cette", "ces", "sur", "dans",
        "au", "aux", "et", "pour", "moi", "s", "il", "te", "plaît", "bouton", "lien", "onglet", "clique", "cliquer", "appuie",
    ]
}

extension Element {
    func holds(_ other: Element) -> Bool {
        let (x, y) = other.center
        return x >= self.x && x <= self.x + width && y >= self.y && y <= self.y + height && other.height <= height
    }
}
