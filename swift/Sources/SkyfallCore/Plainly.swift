import Foundation

/// "Bon tant pis, retourne en arrière", "ferme cet onglet, juste celui-là":
/// people talk around what they want. The words around it go, and a few
/// everyday turns become the request the rules know.
public enum Plainly {
    private static let before: Set<String> = [
        "euh", "bon", "ben", "bah", "hop", "allez", "tant pis", "alors", "ah", "oh", "ouh", "la la", "oula", "bonjour", "bonsoir", "salut", "dis", "dis donc", "ecoute", "tiens", "voila",
        "du coup", "ok", "d accord", "merci", "super", "parfait", "c est bon", "bon ben", "finalement", "en fait", "au fait", "ah ben", "ah oui", "oh la la", "non mais", "attends",
    ]
    private static let after: Set<String> = [
        "c est bon", "juste celui la", "juste celle la", "juste ca", "quand meme", "du coup", "hein", "merci", "s il te plait", "s il vous plait", "stp", "svp", "pour voir", "si tu peux", "si possible",
        "c est le bazar", "la c est le bazar", "elle a l air bien", "il a l air bien", "ca a l air bien", "je rigole", "je sais plus ou c est", "tu veux bien", "vite fait", "mais court hein", "enfin je crois", "quoi", "deja",
    ]
    /// Their words are for someone else, down to the last one.
    private static let writes: Set<String> = ["ecris", "ecrire", "tape", "taper", "note", "envoie", "reponds", "dis", "redige", "dicte", "message", "mail", "rappelle", "ajoute", "colle", "cree"]

    /// Without what is said around it; the text itself when nothing is.
    static func tidied(_ text: String) -> String {
        if Tongue.current == .english { return englishTidied(text) }
        var words = French.split(text)[...]
        guard words.count > 2 else { return text }
        func drop(_ said: Set<String>, atEnd: Bool) -> Bool {
            for length in stride(from: min(8, words.count - 1), through: 1, by: -1) {
                let part = atEnd ? words.suffix(length) : words.prefix(length)
                guard said.contains(part.map(\.plain).joined(separator: " ")) else { continue }
                let rest = atEnd ? words.dropLast(length) : words.dropFirst(length)
                // Set apart by a comma, or no part of what is asked for.
                let edge = atEnd ? text[rest.last!.range.upperBound..<part.first!.range.lowerBound] : text[part.last!.range.upperBound..<rest.first!.range.lowerBound]
                guard edge.contains(where: { ",.!?;:…".contains($0) }) || !atEnd && length <= 3 && ["euh", "bon", "ben", "bah", "hop", "allez", "du coup", "tant pis", "bon ben"].contains(part.map(\.plain).joined(separator: " ")) || atEnd && ["s il te plait", "s il vous plait", "stp", "svp", "quand meme", "du coup", "hein", "pour voir", "deja", "mais court hein"].contains(part.map(\.plain).joined(separator: " ")) else { continue }
                words = rest
                return true
            }
            return false
        }
        while words.count > 1, drop(before, atEnd: false) {}
        // "C'est bon coupe, merci".
        if words.count > 3, words.prefix(3).map(\.plain) == ["c", "est", "bon"], ["coupe", "arrete", "stop", "ferme", "enleve", "efface"].contains(words.dropFirst(3).first?.plain ?? "") { words = words.dropFirst(3) }
        if Set(words.map(\.plain)).isDisjoint(with: writes) { while words.count > 1, drop(after, atEnd: true) {} }
        // "Avance un peu, il parle trop": why it is wanted.
        let simple: Set<String> = ["avance", "recule", "baisse", "monte", "descends", "remonte", "ferme", "zoome", "dezoome", "arrete", "coupe", "lis", "agrandis", "enleve", "augmente", "diminue", "encore", "plus", "moins"]
        if simple.contains(words.first?.plain ?? "") {
            for index in words.indices.dropFirst() where ["il", "elle", "on", "ca", "c", "j", "je", "y"].contains(words[index].plain) {
                guard text[words[index - 1].range.upperBound..<words[index].range.lowerBound].contains(",") else { continue }
                words = words[words.startIndex..<index]
                break
            }
        }
        guard words.count < French.split(text).count, let first = words.first, let last = words.last else { return text }
        let tail = text[last.range.upperBound...].contains("?") ? " ?" : ""
        return String(text[first.range.lowerBound..<last.range.upperBound]) + tail
    }

    /// The day and the hour as Rappels and Calendrier read them: "demain matin
    /// à 9:00" -> "demain à 9:00", "dans une heure" -> "aujourd'hui à 15:40".
    static func dated(_ text: String, now: Date = Date()) -> String {
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        var text = hours(text)
        if let hit = text.range(of: "\\bdans (?:.{1,25}?)(?:heures?|minutes?)(?: et demie?| et quart)?\\b", options: options),
            let left = Daily.seconds(SpokenNumber.digits(in: " " + French.plain(String(text[hit].dropFirst(5))).joined(separator: " ") + " ").trimmingCharacters(in: .whitespaces)) {
            let then = now.addingTimeInterval(Double(left)), calendar = Calendar.current
            let day = calendar.isDate(then, inSameDayAs: now) ? "aujourd'hui" : "demain"
            return text.replacingCharacters(in: hit, with: String(format: "\(day) à %d:%02d", calendar.component(.hour, from: then), calendar.component(.minute, from: then)))
        }
        // "Ce soir à 8:00" is 20:00.
        if let hit = text.range(of: "(?<=\\bsoir à )\\d{1,2}(?=:)", options: options), let hour = Int(text[hit]), hour < 12 { text = text.replacingCharacters(in: hit, with: "\(hour + 12)") }
        return text.replacingOccurrences(of: "\\b(demain|lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche) (?:matin|soir|midi) (?=à \\d)", with: "$1 ", options: options)
            .replacingOccurrences(of: "\\bce (?:soir|matin) (?=à \\d)", with: "aujourd'hui ", options: options)
    }

    /// "À quinze heures trente" -> "à 15:30".
    static func hours(_ text: String) -> String {
        let numbers = ["une", "deux", "trois", "quatre", "cinq", "six", "sept", "huit", "neuf", "dix", "onze", "douze", "treize", "quatorze", "quinze", "seize", "dix-sept", "dix-huit", "dix-neuf", "vingt", "vingt-et-une", "vingt-deux", "vingt-trois"]
        let minutes = ["et quart": 15, "et demie": 30, "trente": 30, "quinze": 15, "vingt": 20, "quarante-cinq": 45, "dix": 10, "moins le quart": -15]
        let spoken = numbers.reversed().joined(separator: "|"), after = minutes.keys.sorted { $0.count > $1.count }.joined(separator: "|")
        guard let regex = try? NSRegularExpression(pattern: "\\bà (?:(\\d{1,2})|(\(spoken))) ?(?:h|heures?)\\b(?: ?(\\d{2})\\b| (\(after))\\b)?", options: .caseInsensitive),
            let hit = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let whole = Range(hit.range, in: text) else { return text }
        func part(_ index: Int) -> String? { Range(hit.range(at: index), in: text).map { String(text[$0]).lowercased() } }
        guard let hour = part(1).flatMap({ Int($0) }) ?? part(2).flatMap({ numbers.firstIndex(of: $0) }).map({ $0 + 1 }) else { return text }
        let total = hour * 60 + (part(3).flatMap { Int($0) } ?? part(4).flatMap { minutes[$0] } ?? 0)
        return text.replacingCharacters(in: whole, with: "à \(total / 60):\(String(format: "%02d", total % 60))")
    }

    /// The request in the words the rules know.
    /// "Il est né quand, Rafael Nadal ?": the name said last is the one meant
    /// by the first word. "Il est où Partager" looks for a button.
    static func nameFirst(_ request: String) -> String? { mineFirst(request) ?? someoneFirst(request) }

    /// "Elle date de quand, ma vidange": "ma vidange date de quand".
    private static func mineFirst(_ request: String) -> String? {
        let text = request.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " ?!."))
        guard let regex = try? NSRegularExpression(pattern: "^(?:ils?|elles?) ((?!est où |sont où |me |faut |reste ).*?\\b(?:quand|combien|comment|quelle heure|quelle date|quel jour))(?: déjà)?,? ((?:mon|ma|mes) \\p{L}[\\p{L} '-]*)$", options: .caseInsensitive),
            let hit = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let rest = Range(hit.range(at: 1), in: text), let what = Range(hit.range(at: 2), in: text) else { return nil }
        return "\(text[what]) \(text[rest])"
    }

    private static func someoneFirst(_ request: String) -> String? {
        let text = request.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " ?!."))
        let asked = "quand|où|combien(?: \\p{Ll}+)?|comment|pourquoi|(?:en|à|dans|depuis|de) quel(?:le)?s? \\p{Ll}+|quel(?:le)? âge"
        let name = "\\p{Lu}[\\p{L}'-]+(?: (?:de |du |des |d'|la |le )?\\p{Lu}[\\p{L}'-]+)*"
        guard let regex = try? NSRegularExpression(pattern: "^(?:[Ii]ls?|[Ee]lles?) ((?!est où |sont où ).*?\\b(?:\(asked)))(?: déjà)?,? (\(name))$"),
            let hit = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
            let rest = Range(hit.range(at: 1), in: text), let who = Range(hit.range(at: 2), in: text) else { return nil }
        return "\(text[who]) \(text[rest])"
    }

    public static func said(_ request: String, app: String? = nil) -> String {
        if Tongue.current == .english { return englishSaid(request, app: app) }
        if let named = nameFirst(request) { return named }
        if let app {
            // "Ça sert à quoi ce logiciel ?", "comment on signe là-dedans ?"
            let plain = French.plain(tidied(request)).joined(separator: " ")
            if Daily.groups("(?:ca|il|c|cela)? ?(?:sert a quoi|est quoi|fait quoi)(?: ce| cette)? ?(?:logiciel|appli|application|programme|truc|machin)(?: la)?|(?:a quoi (?:ca )?sert) (?:ce|cette|le|la) (?:logiciel|appli|application|programme|truc)", plain) != nil { return "cherche à quoi sert \(app) sur Mac sur Google" }
            if plain.hasPrefix("comment "), let here = request.range(of: "(?:là-dedans|la-dedans|dans (?:ce|cette) (?:logiciel|appli|application)|ici) *\\??$", options: [.regularExpression, .caseInsensitive]) {
                return "cherche \(request[..<here.lowerBound].trimmingCharacters(in: .whitespaces)) dans \(app) sur Mac sur Google"
            }
        }
        let text = tidied(request), plain = French.plain(text).joined(separator: " ")
        func fits(_ pattern: String) -> [String?]? { Daily.groups(pattern, plain) }
        func original(_ part: String?) -> String? {
            guard let part, !part.isEmpty else { return nil }
            let all = French.split(text), wanted = part.split(separator: " ").map(String.init)
            guard wanted.count <= all.count, let start = (0...(all.count - wanted.count)).last(where: { all[$0..<($0 + wanted.count)].map(\.plain) == wanted }) else { return nil }
            return String(text[all[start].range.lowerBound..<all[start + wanted.count - 1].range.upperBound])
        }
        // "Ça raconte quoi en deux mots": the page, never the history.
        if fits("(?:et )?(?:ca|cet article|l article|la page|cette page|ce texte|ce mail|ce document|il|elle) (?:raconte|dit|parle de|explique) quoi(?: .*)?|de quoi (?:ca|il|elle|cet article|cette page|la page) (?:parle|cause)(?: .*)?|(?:c est|il parle de) quoi (?:l idee|en gros|le sujet)(?: .*)?") != nil { return "résume la page" }
        // "C'est qui ce monsieur ?" in front of a page.
        if fits("c est qui (?:ce|cette|le|la) (?:monsieur|type|mec|homme|dame|femme|gars|bonhomme|madame|personne)(?: la)?(?: en photo)?") != nil { return "résume la page" }
        if plain.contains("cookie") {
            if fits(".*(?:refuse|refuser|rejette|sans accepter|vire|enleve|degage).*") != nil { return "refuse les cookies" }
            if fits(".*(?:accepte|accepter|ok pour|dis oui).*") != nil { return "accepte les cookies" }
        }
        if fits("(?:mets |met |passe )?(?:moi )?(?:la video |ca |le film )?en grand(?: .*ecran)?|(?:mets |met )?(?:sur )?tout l ecran") != nil { return "plein écran" }
        // "Il va pleuvoir à Nantes demain ?"
        if let hit = fits("(?:est ce qu |et )?il (?:va|risque de|pourrait) (?:pleuvoir|neiger|faire (?:beau|chaud|froid|moche|quel temps))(.*)|(?:faut|il faut|je prends|j ai besoin d)(?: que je prenne)? (?:un |mon |le )?parapluie(.*)") { return "quel temps fait-il" + (original(hit[1]?.trimmingCharacters(in: .whitespaces) ?? hit[2]?.trimmingCharacters(in: .whitespaces)).map { " " + $0 } ?? "") }
        // "Traduis-moi la première phrase en espagnol": of what is in front.
        if let hit = fits("(?:traduis|traduire|tu peux traduire)(?: moi)? (la (?:premiere|deuxieme|derniere) phrase|le (?:premier|deuxieme|dernier) paragraphe|le titre|le resume|l introduction)(?: de la page| du texte)? en (\\S+)"), let what = original(hit[1]), let into = original(hit[2]) {
            return "que donne \(what) du texte affiché, une fois traduit en \(into) ?"
        }
        // "On met combien de temps en voiture de Bordeaux à Toulouse ?"
        if let hit = fits("(?:on met|il faut|on en a pour|ca prend|c est|je mets|y a) combien (?:de temps|d heures|de kilometres|de km)(?: de route)?(?: (?:en|a) (voiture|train|pied|velo|transports?))? (?:de|entre) (.+?) (?:a|et|jusqu a) (.+?)(?: (?:en|a) (voiture|train|pied|velo|transports?))?"),
            let from = original(hit[2]), let to = original(hit[3]), from.first?.isUppercase == true {
            return "itinéraire de \(from) à \(to)" + ((hit[1] ?? hit[4]).map { $0 == "pied" || $0 == "velo" ? " à \($0 == "velo" ? "vélo" : $0)" : " en \($0)" } ?? "")
        }
        if fits("(?:lance|demarre|mets|declenche)(?: moi)? (?:le |un )?chrono(?:metre)?") != nil, app == "Horloge" { return "clique sur Chronomètre puis clique sur Démarrer" }
        if app == "Horloge", fits("(?:stop|stoppe|arrete)(?: le| la| tout| ca| le chrono(?:metre)?)?") != nil { return "clique sur Arrêter" }
        if app == "Calculatrice" {
            if let sum = original(fits("(?:tape|ecris|fais|mets|rentre)(?: moi)? (.+)")?[1]), Arithmetic("calcule " + sum) != nil { return "calcule \(sum)" }
            if fits("(?:efface|remets a zero|recommence)(?: tout)?(?: on recommence)?") != nil { return "appuie sur échap" }
            if fits(".*(?:scientifique|tous les boutons|matheux|mode complet)(?: .*)?") != nil { return "appuie sur commande 2" }
        }
        // Small pictures, in Photos or a folder.
        if fits("(?:agrandis|grossis|mets plus grand|mets en plus grand)(?: moi)?(?: un peu)? (?:les |ces )?(?:petites )?(?:images|vignettes|photos|miniatures)") != nil { return "zoome" }
        if fits("(?:reviens|retourne|va|remets|montre)(?: moi)? (?:sur |a |dans )?toutes (?:les|mes) photos") != nil { return "va dans Photothèque" }
        // "Clique sur le truc là, Gustave Eiffel".
        if let name = original(fits("(?:clique|cliquer|appuie|va)(?: moi)? sur (?:le|la) (?:truc|machin|bidule|chose|lien|bouton)(?: la)? (.+)")?[1]), text.contains(",") { return "clique sur \(name)" }
        // "Lis-moi les ingrédients": a question to the page.
        if let what = original(fits("(?:lis|lire|dis|donne|rappelle)(?: moi)? (les (?!notes|mails|messages|photos|gros titres|infos)\\S+(?: (?:de|du|des|d) .+)?)")?[1]) { return "quels sont \(what) ?" }
        // "Prends la première": a result, a recipe, a video.
        if let rank = fits("(?:prends|ouvre|choisis|clique sur|va sur|mets|lance|regarde)(?: moi)? (?:la |le |l )(premiere?|deuxieme|seconde?|troisieme|derniere?)(?: recette| video| resultat| lien| article| page)?")?[1] {
            let masculine = ["premiere": "premier", "seconde": "deuxième", "second": "deuxième", "deuxieme": "deuxième", "troisieme": "troisième", "derniere": "dernier"][rank] ?? rank
            return "ouvre le \(masculine) résultat"
        }
        let when = "(?:(?:demain|apres demain|ce soir|cet apres midi|lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche|le [0-9a-z]+ [a-z]+|dans|a)(?: .+?)?)"
        // "Rappelle-moi demain à neuf heures, sortir les poubelles", "dans une
        // heure fais-moi penser à appeler le plombier": what, then when.
        let penser = "(?:rappelle moi|fais moi penser|previens moi|mets moi un rappel|mets un rappel|ajoute un rappel)"
        if let comma = text.firstIndex(of: ","), let hit = Daily.groups("\(penser) (\(when))", French.plain(String(text[..<comma])).joined(separator: " ")), let time = original(hit[1]) {
            let what = text[text.index(after: comma)...].trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "^(?:de |d'|à |que je |qu'il faut )", with: "", options: .regularExpression)
            if !what.isEmpty { return "rappelle-moi de \(what) \(hours(time))" }
        }
        if let hit = fits("(\(when)) \(penser) (?:a |de |d )(.+)"), let time = original(hit[1]), let what = original(hit[2]) { return "rappelle-moi de \(what) \(hours(time))" }
        // "Mets-moi un rendez-vous mardi à quinze heures, dentiste": Calendar
        // reads "15:00", not "quinze heures".
        if let comma = text.firstIndex(of: ","), let hit = Daily.groups("(?:mets|ajoute|cree|prends|note|planifie|bloque)(?: moi)? (?:un )?(?:rendez vous|rdv) (\(when))", French.plain(String(text[..<comma])).joined(separator: " ")), let time = original(hit[1]) {
            let what = text[text.index(after: comma)...].trimmingCharacters(in: .whitespaces)
            if !what.isEmpty { return "mets un rendez-vous \(what) \(hours(time))" }
        }
        if fits("(?:mets|ajoute|cree|prends|note|planifie|bloque|rappelle)(?: moi)? .*(?:heures?|midi).*") != nil, hours(text) != text { return hours(text) }
        if app == nil, let hit = fits("(?:et )?(?:c est quoi|quelle est|donne moi|lis moi|dis moi)(?: donc)? la (premiere|deuxieme|troisieme|quatrieme|derniere|prochaine) etape(?: de la recette)?"), let which = original(hit[1]) {
            return "quelle est la \(which) étape de la préparation sur cette page ?"
        }
        if app == nil, fits("(?:c est |c est ecrit |la c est )?(?:beaucoup |bien )?trop petit(?: (?:j arrive pas|je n arrive pas|j y arrive pas|je peux pas) a lire)?|j arrive pas a lire(?: c est trop petit)?") != nil { return "zoome" }
        // "Je voudrais une recette de gratin".
        if let what = original(fits("(?:je (?:voudrais|veux|cherche)|j aimerais|il me (?:faut|faudrait)|donne moi|trouve moi|t as|tu as)(?: bien)? (?:une |la |des |une bonne )?(recettes? (?:de|d|du|des|avec|pour) .+)")?[1]) { return "cherche \(what)" }
        // "Cherche plutôt les chiens, dans la recherche en haut".
        if let what = original(fits("(?:cherche|recherche|trouve)(?: moi)? plutot (?:(?:le|la|les|l|un|une|des) )?(.+?)(?: (?:dans|avec|sur) la (?:barre de )?recherche(?: .*)?)?")?[1]) { return "cherche \(what)" }
        return text
    }
}
