import Foundation
import NaturalLanguage

// ---------------------------------------------------------------------------
// Relay: a request that goes through several apps
//
// "Prends l'adresse dans ce mail et ouvre-la dans Plans": the request is cut
// into parts, what one part finds is handed to the next, and every part is
// planned on the screen as it is by then. A value is always text that stands
// on the screen: the models only say which one, or write a summary.
// ---------------------------------------------------------------------------

public struct Relay: Sendable, Equatable {
    public enum What: String, Sendable {
        case address, phone, email, date, amount, code, link, name, title, selection, summary, page, other
    }

    public enum Part: Sendable, Equatable {
        /// Find this on the screen; `said` is how the person named it.
        case take(What, said: String)
        /// Do this, with what was found.
        case use(String)
        /// A request of its own.
        case step(String)
        /// Steps of a project, with how they are shown: open a page, write a
        /// note, put a date in the calendar.
        case visit(String, String), write(String, String), event(String, title: String, String)
        /// A step the person showed. See Shown.swift.
        case redo(Shown.Step)
    }

    public var parts: [Part]
    public init(parts: [Part]) { self.parts = parts }

    /// As the grammar of the request's language has it.
    private static func parsed(_ text: String) -> InstantParse? { Tongue.current == .english ? parseRequest(text) : French.parse(text) }

    // MARK: Cutting

    /// nil when the request is one step, or the text of one.
    public static func read(_ request: String) -> Relay? {
        if Tongue.current == .english { return readEnglish(request) }
        var text = withoutPoliteEnding(withoutPoliteOpening(request))
        // "L'adresse de l'appart, ouvre-la dans Google Maps".
        if order(text) == nil, let comma = text.firstIndex(of: ","), let second = order(String(text[text.index(after: comma)...]).trimmingCharacters(in: .whitespaces)),
            pronouns.contains(second.pronoun ?? ""), place(second.rest) != nil, named(" " + text[..<comma])?.0 != .email || text.lowercased().contains("adresse"), !text[..<comma].contains(":"),
            text[..<comma].range(of: "\\d ?h|\\b(?:demain|aujourd|lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche)\\b", options: [.regularExpression, .caseInsensitive]) == nil {
            text = "prends " + text.replacingCharacters(in: comma...comma, with: " et")
        }
        // "Accepte pas les cookies, refuse tout": what must not be done is no step.
        let wanted = clauses(text).filter { $0.range(of: "^(?:n'|ne )?\\p{L}+(?:-\\p{L}+)* (?:pas|surtout pas|jamais)\\b", options: [.regularExpression, .caseInsensitive]) == nil }
        if wanted.count == 1, wanted.count < clauses(text).count { return Relay(parts: [.step(wanted[0])]) }
        let parts = read(clauses: wanted)
        // "Copie l'adresse" alone is the app's own business.
        guard parts.count >= 2 else { return pointsAtName(text) ? taken(.name, from: request) : nil }
        return Relay(parts: parts)
    }

    /// It was asked for on the clipboard.
    public static func copies(_ clause: String) -> Bool { order(clause)?.verb == "copier" }

    /// "Ce restaurant", in the words of the request.
    static func thing(in text: String) -> String? {
        if Tongue.current == .english { return englishThing(in: text) }
        let things = "restaurant|h[oô]tel|mus[ée]e|bar|caf[ée]|magasin|boutique|ville|film|livre|roman|s[ée]rie|album|chanson|spectacle|expo|exposition|artiste|chanteur|chanteuse|acteur|actrice|auteur|autrice|produit|entreprise|soci[ée]t[ée]|marque|plat|recette|jeu|groupe|vin|mod[èe]le|podcast|magazine|lieu|endroit|appartement|salle|th[ée][âa]tre|cin[ée]ma|quartier|festival|concert|m[ée]decin|docteur"
        return text.range(of: "(?<!\\p{L})(?:ce|cet|cette) (?:\(things))(?!\\p{L})", options: [.regularExpression, .caseInsensitive]).map { text[$0].lowercased() }
    }

    /// It speaks of something without saying what it is: "la référence", "ce
    /// plat", "jusqu'à quand". Not proof, but the model's doubt weighs more.
    public static func leavesOut(_ request: String) -> Bool {
        if Tongue.current == .english { return englishLeavesOut(request) }
        let plain = " " + French.plain(request).joined(separator: " ") + " "
        let shown = "(?:ce|cet|cette|ces) (?!soir|matin|midi|semaine|week|weekend|apres|nuit|mois|annee|que|qui|n |mac|ordi|serait|sera|ete|mail|message|note|page|site|fichier|dossier|document|photo|image|onglet|fenetre|app|appli|application|texte|bouton|lien|champ|fichiers|mails|messages|photos|notes|conversation|reunion|evenement|rappel|liste|video)\\p{L}+"
        let known = "(?:le|la|l|son|sa|leur) (?:reference|date|code|numero|adresse|prix|montant|total|titre|nom|lien|creneau|horaires?|heure|dernier jour|echeance|solde|mail de|telephone)"
        return plain.range(of: " (?:\(shown)|\(known)|jusqu a quand) ", options: .regularExpression) != nil
            // "Ça coûte combien ?" is a question; "… colle ça dans l'agenda" is not.
            || destination(request) != nil && plain.range(of: " (?:quel jour|quelle heure|combien|quand (?:au|chez)) ", options: .regularExpression) != nil
    }

    /// What the place it goes to takes: a mail needs an address, the calendar a
    /// date. nil when the page has none or the request gives it itself.
    static func needed(_ request: String, on page: String) -> What? {
        if Tongue.current == .english { return englishNeeded(request, on: page) }
        let plain = " " + French.plain(request).joined(separator: " ") + " "
        let isCall = !plain.contains(" rappelle moi ") && plain.range(of: " (?<!s )(?:appelle|appeler|telephoner|telephone a|telephone au|passe un coup de fil) ", options: .regularExpression) != nil
        let what: What? = switch destination(request) {
        case .calendar?: .date
        case .maps?, .googleMaps?: .address
        case .mail?: .email
        default: isCall ? .phone : nil
        }
        guard let what, !givesIt(what, request), !candidates(what, in: page).isEmpty else { return nil }
        // "Demain midi", "lundi à 15 h": said, not to be read.
        if what == .date, frenchDate(request, now: Date()) != nil
            || plain.range(of: " (?:mets|mettre|ajoute|rajoute|note|noter|inscri\\w*|bloque|programme|rappelle|cale|garde|pose|enregistre|colle|marque|cree|reserve) ", options: .regularExpression) == nil { return nil }
        // "Entre la gare de Quimper et la cathédrale": the places are said.
        if what == .address, French.split(request).dropFirst().contains(where: { word in
            request[word.range].first?.isUppercase == true && !["plans", "google", "maps", "waze", "mac"].contains(word.plain)
        }) { return nil }
        // Someone by name: who that is, the mail app knows.
        if what == .email, request.range(of: "(?<!\\p{L})(?:à|pour) \\p{Lu}", options: .regularExpression) != nil { return nil }
        return what
    }

    /// "Cet aspirateur": whatever the page is about.
    static func anyThing(in text: String) -> String? {
        if Tongue.current == .english { return englishAnyThing(in: text) }
        return thing(in: text) ?? text.range(of: "(?<!\\p{L})(?:ce|cet|cette) (?!soir|matin|midi|semaine|week|après|nuit|mois|année|que |qui |sera|serait|mail|message|site|lien|page)\\p{Ll}{3,}", options: [.regularExpression, .caseInsensitive]).map { text[$0].lowercased() }
    }

    /// The kind the request names itself; "numéro client" is no phone number.
    static func named(kindIn request: String) -> What? {
        if Tongue.current == .english { return englishKind(in: request) }
        let plain = " " + French.plain(request).joined(separator: " ") + " "
        func says(_ words: String) -> Bool { plain.range(of: " (?:\(words))s? ", options: .regularExpression) != nil }
        if says("numero de tel(?:ephone)?|numero de portable") { return .phone }
        if says("mot de passe|identifiant|reference|code(?! de la route)|numero (?:de )?(?:client|dossier|commande|suivi|contrat|facture|reservation|serie|\\p{L}*neph|securite|billet|place|voiture|siret)|matricule") { return .code }
        return nil
    }

    /// "Cherche ce restaurant sur Google": its name stands on the screen.
    private static func pointsAtName(_ text: String) -> Bool {
        guard let order = order(text), searchers.contains(order.verb), destination(text) != nil else { return false }
        return thing(in: text) != nil
    }

    /// "Crée une nouvelle fenêtre dans Safari": the command the rules know,
    /// once Safari is in front.
    public static func inItsApp(_ request: String, frontApp: String?) -> String {
        guard parsed(request) == nil, let place = place(request), request[place.range.upperBound...].allSatisfy({ " .!?".contains($0) }),
            let app = AppIndex.shared.resolve(French.appName(place.name)).singleApp else { return request }
        let command = request[..<place.range.lowerBound].trimmingCharacters(in: .whitespaces)
        guard case .single? = parsed(command) else { return request }
        return app.bundleId.lowercased() == frontApp?.lowercased() ? command : "ouvre \(place.name) puis \(command)"
    }

    /// The app, site or kind of thing a request names, wherever it stands.
    static func destination(_ request: String) -> Tool? {
        if Tongue.current == .english { return englishDestination(request) }
        let words = French.split(request), plain = words.map(\.plain), all = " " + plain.joined(separator: " ") + " "
        func says(_ pattern: String) -> Bool { all.range(of: " (?:\(pattern)) ", options: .regularExpression) != nil }
        if says("google maps") { return .googleMaps }
        if says("google traduction|traduis|traduire|traduction") { return .translate }
        if let place = place(request), let tool = tool(place.name) { return tool }
        if says("agenda|calendrier|creneau|evenement") { return .calendar }
        if says("rappels?|liste de courses") { return .reminders }
        if says("(?:un|par) (?:(?:petit|nouveau) )?(?:e )?mail|(?:un|par) courriel|gmail") && !says("ai recu|supprime|retrouve") { return .mail }
        if says("(?:un|par) (?:message|sms|texto)|whatsapp|signal|teams|messenger|telegram|slack|imessage") { return .messages }
        if says("(?:une|ma|mes|dans la|dans une)(?: nouvelle| petite)? notes?") { return .notes }
        if says("tableau|tableur|excel|numbers") { return .app(says("excel") ? "Microsoft Excel" : "Numbers") }
        if says("itineraire|trajet") { return .maps }
        // "Sur le site de la Fnac", "sur Waze": a name after a place word.
        for (index, word) in words.enumerated().dropFirst() where ["sur", "dans", "via", "chez", "de", "d", "la"].contains(plain[index - 1]) {
            let said = String(request[word.range])
            guard said.first?.isUppercase == true else { continue }
            if let tool = tool(said) { return tool }
            if ["waze", "citymapper"].contains(word.plain) { return .maps }
            if says("(?:sur|dans|via|chez)(?: le site)?(?: de| d)?(?: la| le| l)? \(word.plain)") { return .site(word.plain) }
        }
        // "Regarde ce que Google en dit".
        for word in words where KnownSite.named(word.plain) != nil { return .site(word.plain) }
        return says("appelle|appeler|coup de fil|telephone a") ? .app("FaceTime") : nil
    }

    /// Something could go somewhere: worth asking the model whether it is to
    /// be read from the screen first.
    public static func mayTake(_ request: String) -> Bool {
        if Tongue.current == .english { return englishMayTake(request) }
        return French.plain(request).count >= 5 && !endsAsking(request) && !isAsked(request) && French.siteInTab(request) == nil && !request.contains("@") && !request.lowercased().contains("arobase")
            && French.plain(request).joined(separator: " ").range(of: "^(?:qu est ce que|qu est ce qu|est ce que|est ce qu|c est quoi|qui m a|qui a) ", options: .regularExpression) == nil && destination(request) != nil && !FieldTask.saysItsText(request) && !looksUpAName(request)
    }

    /// "Cherche le lac Léman sur Wikipédia", on the page of Annecy: the name to
    /// look up is said, nothing is to be read first.
    static func looksUpAName(_ request: String) -> Bool {
        if Tongue.current == .english { return englishLooksUpAName(request) }
        // "Va sur Rafael Nadal sur Wikipédia", "mets l'onglet Wikipédia en plein écran".
        if request.range(of: "^(?:[Vv]as?|[Oo]uvre|[Aa]ffiche|[Mm]ets|[Mm]ontre)(?:[- ]moi)? (?:sur )?\\p{Lu}[^,;]* (?:sur|dans) \\p{L}+$|^(?:[Mm]ets|[Pp]asse|[Aa]ffiche|[Oo]uvre)(?:[- ]moi)? l['’]onglet ", options: .regularExpression) != nil { return true }
        guard let wanted = request.range(of: "^(?:re)?cherche[rz]?(?:[- ]moi)? .+? (?=(?:sur|dans|avec) )", options: [.regularExpression, .caseInsensitive]) else { return false }
        let words = request[wanted].split(separator: " ").dropFirst()
        guard Set(words.flatMap { French.plain(String($0)) }).isDisjoint(with: ["ce", "cet", "cette", "ces", "ca", "celui", "celle", "son", "sa", "ses", "leur", "leurs"]) else { return false }
        return words.contains { word in word.split(whereSeparator: { "'’-".contains($0) }).last?.first?.isUppercase == true }
    }

    /// "Rafael Nadal est né quand", "il ferme à quelle heure le musée": asked, not
    /// ordered, wherever its word stands. The answer is wanted, not used.
    static func isAsked(_ request: String) -> Bool {
        if Tongue.current == .english { return englishIsAsked(request) }
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        guard request.range(of: "(?<![\\p{L}])(?:quand|où|combien|comment|pourquoi|quel(?:le)?s?)(?![\\p{L}])", options: options) != nil,
            request.range(of: "(?<![\\p{L}])(?:tu (?:peux|pourrais|veux|voudrais)|vous (?:pouvez|pourriez)|il faudrait|je (?:voudrais|veux|dois)|faut que) ", options: options) == nil else { return false }
        // "Il est à combien, l'aspi ? Mets le prix dans ma note": an order comes after.
        return request.split(whereSeparator: { ",.;:?!".contains($0) }).allSatisfy { part in
            let part = part.trimmingCharacters(in: .whitespaces)
            return part.range(of: "^(?:le |la |les |l['’])", options: options) != nil || order(part) == nil
        }
    }

    /// "Avec la carte, la place revient à combien ?": its word is at the end,
    /// and that card is not a map.
    private static func endsAsking(_ request: String) -> Bool {
        ["combien", "quand", "comment", "pourquoi"].contains(French.plain(request).last ?? "")
    }

    /// No rule knows it: the model may be asked, unless it is a question or
    /// a text to write.
    static func mayBeAny(_ request: String) -> Bool {
        if Tongue.current == .english { return englishMayBeAny(request) }
        return French.plain(request).count >= 4 && !FieldTask.saysItsText(request) && !endsAsking(request) && !isAsked(request)
            && French.plain(request).joined(separator: " ").range(of: "^(?:euh )?(?:qu est ce|est ce|c est (?:quoi|qui|quand|combien|ou)|qui|quel|quelle|quels|quelles|combien|pourquoi|comment|quand|ou) ", options: .regularExpression) == nil
    }

    /// "Appelle l'atelier", "un coup de fil au camping": not a person.
    static func callsAPlace(_ request: String) -> Bool {
        if Tongue.current == .english { return englishCallsAPlace(request) }
        return !givesIt(.phone, request) && French.plain(request).joined(separator: " ").range(
            of: "\\b(?:(?:appelle|appelles|appelez|telephone a) (?:le |la |les |l |au )?|(?:coup de fil|coup de telephone) (?:au |a la |a l |aux ))(?<=le |la |les |l |au |aux )\\p{L}+", options: .regularExpression) != nil
    }

    /// An order can begin here: not the end of a sentence, nor more of a text.
    static func mayBegin(_ clause: String, after first: String) -> Bool {
        if Tongue.current == .english { return englishMayBegin(clause, after: first) }
        guard let next = order(clause), !isInfinitive(clause) else { return false }
        guard let verb = order(first)?.verb else { return true }
        return !(writing.contains(verb) || ["dicter", "rappeler"].contains(verb)) || afterText.contains(next.verb)
    }

    /// The places where a second command could begin.
    static func joints(_ text: String) -> [Range<String.Index>] {
        let words = "et puis après|et après ça|et après|et pendant ce temps|et avant ça|et ensuite|et puis|et enfin|après quoi|après ça|dans la foulée|ensuite|puis|après|et"
        guard let regex = try? NSRegularExpression(pattern: Tongue.current == .english ? englishJoints : "\\s*[,;:.]\\s+(?:(?:\(words))\\s+)?|\\s+(?:\(words))\\s+", options: .caseInsensitive) else { return [] }
        let quotes = quotedRanges(text)
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text) }
            .filter { joint in joint.upperBound < text.endIndex && !quotes.contains { $0.overlaps(joint) } }
    }

    /// As the model understood it.
    static func taken(_ what: What, from request: String, use: String? = nil) -> Relay {
        let text = withoutPoliteEnding(withoutPoliteOpening(request))
        return Relay(parts: [.take(what, said: text), .use(use ?? text)])
    }

    /// The value itself is in the request: "appelle le 01 99 00 82 16".
    static func givesIt(_ what: What, _ request: String) -> Bool {
        ![.name, .title, .summary, .selection, .page, .other].contains(what) && !candidates(what, in: request).isEmpty
    }

    /// How many orders the words hold; what follows a comma counts.
    /// So does "a note that sings": there is more to do than make one.
    public static func orders(in request: String) -> Int {
        let said = Plainly.said(request), more = !Set(French.plain(said)).isDisjoint(with: ["qui", "que", "avec", "pour", "dont", "that", "with", "which", "saying", "for"])
        return clauses(said).count + (more ? 1 : 0)
    }

    /// A chain the instant rules carry out as a whole already.
    public static func isInstant(_ request: String) -> Bool {
        if Everyday.folderNamedAfter(Everyday.Said(request)) != nil { return true }
        return switch parsed(request) {
        case .compound?: true
        case .openList(let names)?: names.allSatisfy { AppIndex.shared.resolve(French.appName($0)).singleApp != nil }
        default: false
        }
    }

    /// The app a request opens before anything else, once the person has gone
    /// on to the next order: "ouvre Notes et crée…".
    public static func opensFirst(_ spoken: String) -> (clause: String, app: String)? {
        let orders = clauses(withoutPoliteOpening(spoken))
        // "Ouvre Plans et cherche cette adresse" speaks of what is in front now.
        let names: [String] = switch orders.count > 1 ? parsed(orders[0]) : nil {
        case .single(.open(let names))?, .openList(let names)?: names
        default: []
        }
        guard names.count == 1, read(spoken)?.takesSomething != true,
            French.plain(spoken).allSatisfy({ !["ce", "cet", "cette", "ces", "ici", "ca", "this", "that", "these", "here"].contains($0) }) else { return nil }
        return (French.fold(orders[0]), French.appName(names[0]))
    }

    /// The first order of several, when it can be carried out while the person
    /// still speaks: it changes nothing that matters and does not speak of
    /// what a later one is about.
    public static func beginsWith(_ spoken: String) -> String? {
        let orders = clauses(withoutPoliteOpening(spoken))
        guard orders.count > 1, read(spoken)?.takesSomething != true, !needsConfirmation(task: French.fold(orders[0]), label: ""),
            French.plain(spoken).allSatisfy({ !["ce", "cet", "cette", "ces", "ici", "ca", "this", "that", "these", "here"].contains($0) }) else { return nil }
        switch parsed(orders[0]) {
        case .single(let command)?:
            switch command {
            case .openURL, .scroll, .zoomIn, .zoomOut, .actualSize, .nextTab, .prevTab, .newTab, .back, .forward, .reload, .newWindow: return orders[0]
            default: return nil
            }
        case nil: return order(orders[0])?.verb == "cliquer" && French.plain(orders[0]).count >= 3 ? orders[0] : nil
        default: return nil
        }
    }

    /// The page a request opens, in the default browser.
    public static func page(of request: String) -> String? {
        if case .single(.openURL(let url, nil))? = parsed(request) { url } else { nil }
    }

    /// Whether the whole request, as it was heard at the end, begins with what
    /// was done already. A word may have been heard differently.
    public static func begins(_ request: String, with done: String) -> Bool {
        guard case .step(let first)? = read(request)?.parts.first else { return false }
        let one = Set(French.plain(first)), other = Set(French.plain(done))
        return !one.isEmpty && Double(one.intersection(other).count) >= 0.7 * Double(max(one.count, other.count))
    }

    public var takesSomething: Bool { parts.contains { if case .take = $0 { true } else { false } } }

    /// Verbs that write what follows them: only another order ends the text.
    private static let writing: Set<String> = ["ecrire", "taper", "saisir", "noter", "repondre", "dire", "rediger", "marquer"]
    /// What can follow a text that was dictated.
    private static let afterText: Set<String> = [
        "ouvrir", "envoyer", "cliquer", "enregistrer", "sauvegarder", "fermer", "creer", "appuyer", "valider", "imprimer", "lancer", "chercher", "copier",
        "coller", "partager", "quitter", "aller", "mettre", "revenir", "retourner", "ajouter", "supprimer",
    ]
    private static let more: [String: String] = {
        var table: [String: String] = [:]
        for (infinitive, forms) in [
            "recuperer": "recupere recuperes recuperez recuperer choper chope", "resumer": "resume resumes resumez resumer",
            "relever": "releve releves relevez relever repere reperer", "extraire": "extrais extrait extraire", "traduire": "traduis traduit traduisez traduire",
            "garder": "garde gardes garder retiens retenir", "calculer": "calcule calcules calculez calculer", "regarder": "regarde regardes regardez regarder",
            "lire": "lis lisez lire", "marquer": "marque marques marquez marquer", "dire": "dis dites dire", "creer": "cree crees creez creer",
            "noter": "note notes notez noter", "programmer": "programme programmes programmer", "reserver": "reserve reserver",
            "attraper": "attrape attraper", "appeler": "appelle appelles appelez appeler telephone telephoner", "baisser": "baisse baisser", "augmenter": "augmente augmenter",
            "preparer": "prepare prepares preparez preparer", "commencer": "commence commences commencer", "renvoyer": "renvoie renvoies renvoyer", "pivoter": "pivote pivoter tourne tourner",
            "suivre": "suis suivre", "trier": "trie trier", "filtrer": "filtre filtrer", "remettre": "remets remettre", "inviter": "invite inviter", "proposer": "propose proposer",
            "prevenir": "previens prevenir", "demander": "demande demander", "joindre": "joins joindre attache attacher", "glisser": "glisse glisser", "poser": "pose poser",
            "signaler": "signale signaler", "activer": "active activer", "desactiver": "desactive desactiver", "demarrer": "demarre demarrer", "filer": "file filer", "imprimer": "imprime imprimer", "comparer": "compare comparer", "organiser": "organise organiser", "surveiller": "surveille surveiller", "classer": "classe classer",
            "ranger": "range ranger", "connecter": "connecte connecter", "relancer": "relance relancer", "souligner": "souligne souligner", "inserer": "insere inserer",
            "dicter": "dicte dicter", "visionner": "visionne visionner", "bloquer": "bloque bloques bloquer", "convertir": "convertis convertir", "relire": "relis relire", "verifier": "verifie verifier", "rajouter": "rajoute rajoutes rajouter", "remplir": "remplis remplir",
        ] { for form in forms.split(separator: " ") { table[String(form)] = infinitive } }
        return table
    }()

    static func infinitive(_ word: String) -> String? { more[word] ?? French.infinitive(word) ?? subjunctive[word] ?? again(word) }
    /// "Rallume", "réimprime": the verb said once more.
    private static func again(_ word: String) -> String? {
        for lead in ["re", "r"] where word.hasPrefix(lead) && word.count > lead.count + 3 {
            let rest = String(word.dropFirst(lead.count))
            if let known = more[rest] ?? French.infinitive(rest) { return known }
        }
        return nil
    }
    /// A verb the tables do not have, as macOS reads the sentence.
    private static func unknownVerb(_ word: String, in clause: String) -> String? {
        guard word.count >= 4, clause.contains(" ") || clause.contains("-"), !["parfait", "super", "demain"].contains(word.lowercased()), !["cette", "votre", "notre", "quand", "pour", "dans"].contains(word.lowercased()) else { return nil }
        let tagger = NLTagger(tagSchemes: [.lexicalClass, .lemma])
        let text = "Maintenant, " + clause
        tagger.string = text
        tagger.setLanguage(.french, range: text.startIndex..<text.endIndex)
        guard let range = text.range(of: word), tagger.tag(at: range.lowerBound, unit: .word, scheme: .lexicalClass).0 == .verb else { return nil }
        let lemma = tagger.tag(at: range.lowerBound, unit: .word, scheme: .lemma).0?.rawValue ?? word
        return French.fold(lemma)
    }
    /// "J'aimerais que tu prennes …".
    private static let subjunctive = [
        "prennes": "prendre", "prenne": "prendre", "mettes": "mettre", "mette": "mettre", "ailles": "aller", "fasses": "faire", "ecrives": "ecrire", "envoies": "envoyer", "lises": "lire",
        "dises": "dire", "traduises": "traduire", "retiennes": "garder", "reviennes": "revenir", "choisisses": "choisir", "saisisses": "saisir", "repondes": "repondre", "descendes": "descendre",
    ]

    private static let fillers = "(?:(?:et|puis|ensuite|apres|après|alors|en fait|enfin|euh|heu|bah|ben|la-bas|là-bas|dedans|euh|du coup|une fois (?:que c'est )?(?:fait|ouvert|là|dessus|là-bas)|quand c'est (?:fait|bon|ouvert)|quand (?:c'est|tu as) (?:fini|terminé)|tu peux|tu pourrais|il faut que tu|faut que tu|j'aimerais que tu|je veux que tu|que tu|de|après ça|ça fait|dans la foulée|d'abord|(?:dans|sur) (?:le|la|l') ?(?:nouveau|nouvelle|premier|première|dernier|dernière)|(?:quand|dès que|une fois que) (?:tu |t')(?:auras |as )?(?:fini|terminé))[ ,]+)*"

    /// The order a clause gives: its verb, the pronoun said with it and the rest.
    static func order(_ clause: String) -> (verb: String, pronoun: String?, rest: String)? {
        if Tongue.current == .english { return englishOrder(clause) }
        let text = clause.replacingOccurrences(of: "\u{2019}", with: "'")
        // "Faut que je paye mes impôts", "je prends ce billet": said, not ordered.
        if text.range(of: "^(?:(?:parfait|super|ok|bon|bien|oui|non)[ ,]+)*(?:(?:il |y )?(?:faut|faudrait) (?:que (?:je |j'|on )|qu'on )|je |j'|on )", options: [.regularExpression, .caseInsensitive]) != nil { return nil }
        let pattern = "^\(fillers)(?:tu |vous )?(?:me |m'|nous )?(?:(l'|le |la |les |lui |leur |y |en ))?(?:me |m')?(\\p{L}+)(?:-(?:moi-)?(le|la|les|lui|leur|y|en|moi|nous)(?:[- ]moi|-lui|-leur)?)?(?=[ ,.!:?]|$)[ ,:]*(.*)$"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]),
            let hit = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
            let word = Range(hit.range(at: 2), in: text), let rest = Range(hit.range(at: 4), in: text),
            let verb = infinitive(French.fold(String(text[word]))) ?? unknownVerb(String(text[word]), in: String(text[word.lowerBound...]))
        else { return nil }
        // "Le compte rendu": a noun, where "tu le mets" is an order.
        if let before = Range(hit.range(at: 1), in: text), text[..<before.lowerBound].range(of: "\\b(?:tu|vous) $", options: [.regularExpression, .caseInsensitive]) == nil,
            text[..<before.lowerBound].range(of: "\\b(?:tu|vous) (?:me |m'|nous )$", options: [.regularExpression, .caseInsensitive]) == nil, French.fold(String(text[word])) != verb { return nil }
        var pronoun = (Range(hit.range(at: 1), in: text) ?? Range(hit.range(at: 3), in: text)).map { French.fold(String(text[$0])).trimmingCharacters(in: CharacterSet(charactersIn: " '")) }
        var tail = String(text[rest])
        // "Bloque la dans l'agenda": dictation leaves out the hyphen.
        if pronoun == nil, let loose = tail.range(of: "^(?:le|la|les|lui|leur)(?= (?:dans|sur|a|à|au|avec|par|en|un|une|que|qu'|pour|moi)\\b|$)", options: [.regularExpression, .caseInsensitive]) {
            pronoun = tail[loose].lowercased()
            tail = tail[loose.upperBound...].trimmingCharacters(in: .whitespaces)
        }
        return (verb, ["moi", "nous"].contains(pronoun) ? nil : pronoun, tail)
    }

    /// The parts that each give an order. Words between quotes are not cut.
    static func clauses(_ text: String) -> [String] {
        if Tongue.current == .english { return englishClauses(text) }
        let pattern = "\\s*[,;.]?\\s+(?:et puis après|et puis|et ensuite|et après|puis après|puis|ensuite|après ça|après|et enfin|enfin|et)\\s+|\\s*[,;]\\s*|[.!?]\\s+"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [text] }
        var found: [String] = [], start = text.startIndex
        let quotes = quotedRanges(text)
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text), !quotes.contains(where: { $0.overlaps(range) }) else { continue }
            let before = String(text[start..<range.lowerBound]), after = String(text[range.upperBound...])
            guard let next = order(after), let own = order(before) ?? order(found.last ?? "") else { continue }
            // "Une ligne qui dit vider la cave puis …": all of it is the text.
            if before.range(of: "\\b(?:qui dit|qui dise|disant|avec écrit)\\b", options: [.regularExpression, .caseInsensitive]) != nil, !afterText.contains(next.verb) { continue }
            // "Écris on part puis mange bien": still the text.
            if writing.contains(own.verb), !own.rest.isEmpty, !afterText.contains(next.verb) { continue }
            // "Acheter une cafetière, regarde sur Amazon": a wish, then how.
            if isInfinitive(before), !isInfinitive(after), text[range].contains(",") { continue }
            // "La page suivante, celle que …", "réserver, clique là-dessus": one step.
            if French.plain(after).joined(separator: " ").range(of: "\\b(?:la )?dessus$", options: .regularExpression) != nil, French.plain(after).count <= 4 { continue }
            // "Ajoute prendre le tram, visiter Belém": a list of things to do.
            if isInfinitive(after), !isInfinitive(before), !isInfinitive(found.first ?? before) { continue }
            // "Le rappel et note": a noun, not an order.
            if ["note", "notes", "marque", "commande", "recherche", "liste", "partage"].contains(French.plain(after).first ?? ""),
                French.plain(after).count == 1 { continue }
            if order(before) == nil, found.isEmpty { continue }
            found.append(before)
            start = range.upperBound
        }
        found.append(String(text[start...]))
        return found.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " ,;.")) }.filter { !$0.isEmpty }
    }

    /// "Visiter Belém", where an order says "visite".
    private static func isInfinitive(_ clause: String) -> Bool {
        guard let order = order(clause) else { return false }
        return French.plain(clause).first { (infinitive($0) ?? $0) == order.verb }.map { $0 == order.verb } ?? false
    }

    private static func quotedRanges(_ text: String) -> [Range<String.Index>] {
        guard let regex = try? NSRegularExpression(pattern: "«[^»]*»|\"[^\"]*\"|“[^”]*”") else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text) }
    }

    // MARK: What is taken

    private static let kinds: [(What, String)] = [
        (.email, "(?:adresses? )?(?:e ?mails?|mails?|courriels?|electroniques?)|adresses? (?:e ?mails?|mails?|courriels?|electroniques?)"),
        (.link, "liens?|url|adresses? (?:de la page|du site|web|internet)"),
        (.address, "adresses?|lieux?|endroits?"),
        (.phone, "(?:numeros? de )?(?:telephones?|tel|portable|mobile|fixe)|numeros? (?:du|des|de la|de l) (?!commande|suivi|colis|dossier|vol|reservation|client|facture|train)\\p{L}+"),
        (.code, "digicode|(?:codes?|numeros?|references?|ref|identifiants?)(?: (?:de|du|d|promo|wifi)(?: (?:la |l )?\\p{L}+)?)?"),
        (.amount, "montants?|prix|totaux|total|sommes?|tarifs?|couts?|loyer|solde|budget|devis|frais|salaire|combien.*"),
        (.date, "dates?|horaires?|heures?|jours?|rendez vous|rdv|creneaux?|evenements?"),
        (.title, "titres?|objets?|sujets?"),
        (.summary, "resumes?|synthese|points? (?:importants?|cles?|principaux)|essentiel"),
        (.selection, "selection|(?:texte|passage|paragraphe|phrase|mots?|partie|bout) (?:que j ai )?(?:selectionne[es]*|surligne[es]*|en surbrillance)"),
        (.name, "noms?|prenoms?|expediteur|contact|auteur"),
    ]
    /// It is on the screen, and not a thing to look for in the world.
    private static let here = "(?:ce|cet|cette|ces|qui est|qui sont|affiche[es]*|a l ecran|ici|de la page|du mail|du message|dans le mail|dans le message|sur la page|de l article|du document|de l expediteur|indique[es]*|de la facture|du site|de l annonce|dans la note|du texte)"
    private static let takers: Set<String> = [
        "prendre", "copier", "recuperer", "relever", "extraire", "garder", "noter", "trouver", "chercher", "regarder", "lire", "selectionner", "attraper", "choisir", "verifier",
    ]

    /// The value a clause names and how it was said, without the place it goes to.
    static func named(_ text: String) -> (What, said: String)? {
        if Tongue.current == .english { return englishNamed(text) }
        let words = French.plain(text).joined(separator: " ")
        var best: (What, at: Int, length: Int)?
        for (what, pattern) in kinds {
            guard let regex = try? NSRegularExpression(pattern: "(?:^| )(?:l |le |la |les |ce |cet |cette |ces |mon |ma |son |sa |leur |un |une |du |de l |des |d |regarde |vois |verifie )(?:\\p{L}+ )??(\(pattern))(?= |$)"),
                let hit = regex.firstMatch(in: words, range: NSRange(words.startIndex..., in: words)) else { continue }
            let at = hit.range(at: 1).location, length = hit.range(at: 1).length
            if best == nil || at < best!.at || at == best!.at && length > best!.length { best = (what, at, length) }
        }
        return best.map { ($0.0, text) }
    }

    /// Where something goes: "dans Plans", "à mon calendrier", "sur Google".
    static func place(_ text: String) -> (name: String, range: Range<String.Index>)? {
        if Tongue.current == .english { return englishPlace(text) }
        let folded = text.replacingOccurrences(of: "\u{2019}", with: "'")
        guard let regex = try? NSRegularExpression(
            pattern: "(?:^|\\s)(?:dans|sur|à|a|au|avec|en|vers)\\s+(?:l'(?:app(?:li(?:cation)?)?|agenda)\\s*|(?:une? |le |la |les |mon |ma |mes )?(?:nouvelle |nouveau )?)?([\\p{L}\\d][\\p{L}\\d .]*?)?(?=$|[,;]|\\s+(?:l'|le |la |les |ce |cette |cet |avec |pour |en |où |à |a |qui |que |et |comme |dans |sur ))",
            options: .caseInsensitive
        ) else { return nil }
        for hit in regex.matches(in: folded, range: NSRange(folded.startIndex..., in: folded)) {
            guard let whole = Range(hit.range, in: folded) else { continue }
            let name = Range(hit.range(at: 1), in: folded).map { String(folded[$0]) } ?? (folded[whole].contains("agenda") ? "agenda" : "")
            if tool(name) != nil { return (name, whole) }
        }
        return nil
    }

    public enum Tool: Equatable, Sendable { case maps, googleMaps, calendar, notes, reminders, mail, messages, translate, site(String), app(String) }

    static func tool(_ name: String) -> Tool? {
        if Tongue.current == .english { return englishTool(name) }
        let kinds: Set<String> = ["tableau", "tableur", "document", "fichier", "page", "site", "app", "appli", "application", "feuille"]
        let said = French.plain(name).filter { !French.determiners.contains($0) && !kinds.contains($0) }.joined(separator: " ")
        guard !said.isEmpty else { return nil }
        switch said {
        case "plans", "plan", "carte": return .maps
        case "google maps", "maps": return .googleMaps
        case "calendrier", "agenda", "calendar", "google agenda": return .calendar
        case "notes", "note", "nouvelle note", "bloc notes": return .notes
        case "rappels", "rappel", "liste de courses", "todo", "liste de taches", "taches": return .reminders
        case "mail", "gmail", "mails", "un mail", "e mail": return .mail
        case "messages", "sms", "texto", "imessage": return .messages
        case "google traduction", "traduction", "traducteur", "deepl": return .translate
        default: break
        }
        if KnownSite.named(said) != nil || French.siteAddress(said) != nil { return .site(said) }
        if ["internet", "web", "net"].contains(said) { return .site("google") }
        return AppIndex.shared.resolve(French.appName(said)).singleApp.map { .app($0.name) }
    }

    private static let movers: Set<String> = [
        "mettre", "ajouter", "rajouter", "coller", "envoyer", "renvoyer", "transferer", "partager", "ouvrir", "noter", "copier", "inserer", "bloquer", "ecrire", "marquer", "programmer", "glisser", "poser",
    ]
    private static let searchers: Set<String> = ["chercher", "rechercher", "trouver", "regarder", "verifier", "faire", "montrer", "afficher", "aller", "comparer"]
    private static let pronouns: Set<String> = ["le", "la", "les", "l", "ca", "lui", "leur", "y", "en"]

    /// Speaks of what was taken before: "ouvre-la", "ajoute ça".
    private static func refersBack(_ clause: String) -> Bool {
        guard let order = order(clause) else { return false }
        return pronouns.contains(order.pronoun ?? "") || French.plain(clause).joined(separator: " ").range(of: "\\b(?:ca|cela|avec|dedans)\\b", options: .regularExpression) != nil
    }

    /// "Regarde les photos … et mets-la en plein écran": it stays where it is.
    private static func dropFirstShown(_ clauses: [String], after index: Int) -> Bool {
        clauses.dropFirst(index + 1).contains { French.plain($0).joined(separator: " ").contains("plein ecran") }
    }

    /// "Nouveau message" is on the page, but it is no e-mail address.
    static func looksLike(_ what: What, _ value: String) -> Bool {
        let digits = value.filter(\.isNumber).count
        return switch what {
        case .email: value.contains("@")
        case .link: value.contains(".") && !value.contains(" ")
        case .phone: !value.contains("/") && !value.contains(":") && (digits == 4 || digits == 10 && value.first == "0" || digits >= 10 && value.contains("+"))
        case .date, .amount, .code: digits >= 1
        default: true
        }
    }

    /// The value is in the request already: nothing has to be read for it.
    public static func isSaid(_ value: String, in request: String) -> Bool {
        let said = Set(French.plain(request)), words = French.plain(value).filter { !French.determiners.contains($0) }
        return !words.isEmpty && words.allSatisfy(said.contains)
    }

    private static func request(_ text: String, holds part: String) -> Bool { text.contains(part) }

    private static func read(clauses: [String]) -> [Part] {
        var parts: [Part] = []
        for (index, clause) in clauses.enumerated() {
            guard let order = order(clause) else { parts.append(.step(clause)); continue }
            if let at = parts.firstIndex(where: { if case .take = $0 { true } else { false } }), at < parts.count {
                let words = French.plain(clause)
                let names = named(" " + order.rest).map { $0.0 != .title && !words.contains("un") && !words.contains("une") } ?? false
                let uses = refersBack(clause) || names || ["coller", "appeler", "traduire"].contains(order.verb) && words.count <= 5
                parts.append(uses ? .use(clause) : .step(clause))
                continue
            }
            let words = French.plain(clause).joined(separator: " ")
            func says(_ pattern: String) -> Bool { words.range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil }
            var value = says("(?:ce que|le truc que|la partie que|tout ce que) j ai (?:selectionne|surligne)") ? (What.selection, clause) : named(" " + order.rest) ?? (says("combien") ? (.amount, clause) : nil)
            // "Un mail à Paul" is what is written, not an address.
            if value?.0 == .email, !says("adresses?"), !["prendre", "copier", "recuperer", "relever", "extraire", "garder", "chercher", "trouver", "noter"].contains(order.verb) || says("un (?:e )?mail") || request(clause, holds: "@") { value = nil }
            var place = place(order.rest)
            if place == nil, let engine = clause.range(of: "(?<=recherche )\\p{L}+", options: [.regularExpression, .caseInsensitive]), tool(String(clause[engine])) != nil { place = (String(clause[engine]), engine) }
            let isHere = says(here) && !says("a ce (?:mail|message|courriel)|sur ce (?:mail|message)") || says("dont|mentionne[es]*|cite[es]*|dit la|parlent?") || value?.0 == .selection
            let goesOn = clauses.dropFirst(index + 1).contains { clause in
                refersBack(clause) && !["selectionner", "cliquer", "fermer", "supprimer", "lire", "relire", "agrandir", "imprimer", "telecharger", "enregistrer"].contains(Self.order(clause)?.verb ?? "")
            }

            if order.verb == "resumer" || order.verb == "faire" && value?.0 == .summary {
                parts.append(.take(.summary, said: clause))
                if let place { parts.append(.use("mets-le dans " + place.name)) }
                continue
            }
            let isDefinite = says("(?:\(order.rest.isEmpty ? "x" : "l|le|la|les|ce|cet|cette|ces|mon|ma|mes|son|sa|combien|ou|quand|qui"))")
            // "Prends l'adresse dans ce mail": something else says what it is for.
            if takers.contains(order.verb), index + 1 < clauses.count, isDefinite,
                value != nil && !(searchers.contains(order.verb) && !isHere && !goesOn) || goesOn && order.pronoun == nil && !French.plain(order.rest).isEmpty && !["un", "une", "des"].contains(French.plain(order.rest)[0]),
                !(value == nil && ["regarder", "lire", "verifier"].contains(order.verb)), !dropFirstShown(clauses, after: index),
                place == nil || tool(place!.name) == .mail || isHere {
                parts.append(.take(value?.0 ?? .other, said: clause))
                continue
            }
            // "Écris à Charlie le loyer est payé": a sentence, not a value.
            if ["ecrire", "envoyer", "dire", "repondre", "taper", "noter", "marquer"].contains(order.verb), says("(?:le|la|les) \\p{L}+ (?:est|sont|a|ont|sera|arrive)|j ai|je|on|il|elle|nous") && !isHere {
                parts.append(.step(clause))
                continue
            }
            // "Ouvre dans Plans l'adresse de ce mail", "ajoute cette date à mon calendrier".
            let isMail = place.map { tool($0.name) == .mail } == true || says("par (?:mail|message|sms|texto)")
            if isDefinite, let value, !givesIt(value.0, clause), place != nil || isMail || ["appeler", "traduire", "envoyer"].contains(order.verb),
                isHere || movers.contains(order.verb) && (![.title, .date, .name, .summary].contains(value.0) || value.0 == .date && tool(place?.name ?? "") == .calendar) || order.verb == "appeler" {
                parts += [.take(value.0, said: clause), .use(clause)]
                continue
            }
            // "Cherche sur Amazon le livre dont parle l'article".
            if value == nil, place != nil, searchers.contains(order.verb) || movers.contains(order.verb), says("dont|mentionne[es]*|cite[es]*") {
                parts += [.take(.other, said: clause), .use(clause)]
                continue
            }
            parts.append(.step(clause))
        }
        // "Prends le titre et cherche une vidéo sur YouTube": the last order
        // is what it was taken for.
        let takes = parts.contains { if case .take = $0 { true } else { false } }, uses = parts.contains { if case .use = $0 { true } else { false } }
        // "Copie le numéro puis ouvre la calculette": the copy was the purpose.
        let isCopy = parts.contains { if case .take(_, let said) = $0 { copies(said) } else { false } }
        if takes, !uses, case .step(let last)? = parts.last, !isCopy || !["ouvrir", "lancer", "cliquer", "appuyer", "fermer", "quitter"].contains(order(last)?.verb ?? "") { parts[parts.count - 1] = .use(last) }
        return parts
    }

    // MARK: Finding it

    private static let months = "janvier|février|fevrier|mars|avril|mai|juin|juillet|août|aout|septembre|octobre|novembre|décembre|decembre"
    private static let time = "\\d{1,2} ?(?:h|:) ?(?:\\d{2})?(?!\\d)"
    private static func pattern(_ what: What) -> String? {
        if Tongue.current == .english, let own = englishPattern(what) { return own + "|" + frenchPattern(what)! }
        return frenchPattern(what)
    }
    private static func frenchPattern(_ what: What) -> String? {
        switch what {
        case .email: "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}"
        case .phone: "(?<![\\d.])(?:\\+\\d{1,3}[ .-]?(?:\\(0\\))?[ .-]?\\d|0\\d)(?:[ .-]?\\d{2}){4}(?!\\d)"
        case .link: "(?:https?://|www\\.)[^\\s<>\"»)]+[^\\s<>\"».,;)]|(?<![@\\w.])(?:[a-z0-9-]+\\.)+(?:fr|com|org|net|eu|io)(?:/[^\\s<>\"»)]*[^\\s<>\"».,;)])?(?![\\w@])"
        case .amount: "(?<![\\d,.])\\d{1,3}(?:[ \u{a0}\u{202f}.]?\\d{3})*(?:,\\d{1,2})?[ \u{a0}\u{202f}]?(?:€|euros?|EUR|\\$|£)(?:[ \u{a0}]?\\d{2}(?!\\d))?"
        case .address:
            "\\d{1,4}(?: ?(?:bis|ter|[a-dA-D]))?,? (?:rue|avenue|av\\.?|boulevard|bd\\.?|place|chemin|impasse|allée|allee|allées|quai|route|cours|square|passage|esplanade|faubourg|sentier|villa|promenade|rond-point|voie|parvis|montée|ruelle|résidence|zone|za|zi)\\b[^\\n|;•()]*?(?:,?\\s*\\n?\\s*\\d{5}(?: +[\\p{Lu}][\\p{L}'’-]*(?:[ -][\\p{Lu}\\d][\\p{L}\\d'’-]*)*)?|(?=\\s*(?:\\n|$|[.;|(])))"
        case .date:
            "(?:(?:lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche) )?(?:\\d{1,2}(?:er)? (?:\(months))(?: \\d{4})?|\\d{1,2}/\\d{1,2}(?:/\\d{2,4})?)(?:,? (?:à|a|de|dès|vers|·|-) ?\(time)(?: (?:à|a|-|–) \(time))?)?|(?:lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche)(?: prochain)?,? (?:à|de|dès|vers) \(time)|(?:demain|ce soir|après-demain)(?: (?:à|vers) \(time))?"
        case .code: "(?<![\\p{L}\\d@./-])(?=[A-Z0-9-]*\\d)[A-Z0-9](?:[A-Z0-9-]{2,}[A-Z0-9])(?![\\p{L}\\d@/])"
        default: nil
        }
    }

    /// Everything of this kind in a text, each once, with the line it is on.
    static func candidates(_ what: What, in text: String) -> [(value: String, line: String)] {
        if what == .title {
            return text.split(separator: "\n").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " #-|")) }
                .filter { (4...110).contains($0.count) && !$0.contains("@") }.prefix(20).map { ($0, "") }
        }
        guard let pattern = pattern(what), let regex = try? NSRegularExpression(pattern: pattern, options: what == .code ? [] : [.caseInsensitive]) else { return [] }
        var found: [(String, String)] = []
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            let value = text[range].replacingOccurrences(of: "\\s*\\n\\s*", with: ", ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " ,."))
            if what == .code, candidates(.phone, in: value).first?.value == value || value.count == 5 && value.allSatisfy(\.isNumber) || value.range(of: "^(?:19|20)\\d{2}$", options: .regularExpression) != nil { continue }
            guard !value.isEmpty, !found.contains(where: { $0.0 == value }) else { continue }
            found.append((value, String(text[text.lineRange(for: range)]).trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        // "010-2108" is the end of a phone number.
        if what == .code, Tongue.current == .english {
            let phones = candidates(.phone, in: text).map(\.value)
            found.removeAll { one in phones.contains { $0.contains(one.0) } }
        }
        // When a mail came is not what it is about.
        if what == .date {
            let own = found.filter { (Tongue.current == .french || !Wording.has(englishOwnDate, $0.1)) && $0.1.range(of: "^(?:reçu|envoyé|publié|posté|mis à jour|modifié|date :)", options: [.regularExpression, .caseInsensitive]) == nil }
            if !own.isEmpty { found = own }
        }
        // "12 rue X" and "12 rue X, 75011 Paris": the longer one says it all.
        return found.filter { one in !found.contains { $0.0 != one.0 && $0.0.contains(one.0) } }
    }

    /// The only one of its kind on the page: nobody has to be asked which.
    public static func single(_ what: What, in text: String) -> String? {
        let found = what == .title ? [] : candidates(what, in: text)
        return found.count == 1 ? found[0].value : nil
    }

    /// A model's words count only when they stand on the screen.
    static func onScreen(_ reply: String, in text: String) -> String? {
        let said = reply.trimmingCharacters(in: CharacterSet(charactersIn: " \n\t.\"«»“”'*"))
        guard said.count >= 2, said.contains(where: { $0.isLetter || $0.isNumber }), let range = text.range(of: said, options: [.caseInsensitive, .diacriticInsensitive]) else { return nil }
        return String(text[range])
    }

    /// What a name on its own stands for: "le total", "la date limite".
    public static func kind(of name: String) -> What {
        if Tongue.current == .english { return englishKind(of: name) }
        let plain = " " + French.plain(name).joined(separator: " ") + " "
        for (words, what) in [
            ("numero de tel|telephone|portable", What.phone), ("mail|e mail|courriel", .email), ("adresse|lieu", .address), ("date|jour|horaire|heure|echeance|rendez vous", .date),
            ("prix|montant|total|tarif|cout|solde|somme", .amount), ("code|reference|numero", .code),
        ] where plain.range(of: " (?:\(words))", options: .regularExpression) != nil { return what }
        return .other
    }

    // MARK: Using it

    /// What to do with the value: steps, or a request with the value in it.
    public enum Use: Equatable, Sendable { case url(String), new(Tool, String), ask(String), request(String), type(String), event(String), copy }

    public static func use(_ clause: String, _ what: What, _ value: String) -> Use {
        if Tongue.current == .english { return useEnglish(clause, what, value) }
        let order = order(clause) ?? (verb: "", pronoun: nil, rest: clause)
        let place = place(order.rest)
        var tool = place.flatMap { Self.tool($0.name) } ?? destination(clause)
        // A route or a call says more than the app it is made with.
        if what == .phone, tool == .app("FaceTime") { return .url("tel:" + value.filter { $0.isNumber || $0 == "+" }) }
        if what == .address, tool == .app("FaceTime") { tool = nil }
        // A page to open, whichever browser was named.
        if value.contains("://"), value.range(of: "^\\S+$", options: .regularExpression) != nil, tool.map({ if case .site = $0 { true } else { false } }) ?? false { return .url(value) }
        func query(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? text }
        let words = French.plain(clause).joined(separator: " ")

        if order.verb == "copier", tool == nil { return .copy }
        if order.verb == "traduire" || tool == .translate {
            let to = words.contains("anglais") ? "en" : words.contains("espagnol") ? "es" : words.contains("allemand") ? "de" : words.contains("italien") ? "it" : "fr"
            return .url("https://translate.google.com/?sl=auto&tl=\(to)&op=translate&text=\(query(value))")
        }
        if order.verb == "appeler" || what == .phone && words.contains("appel") { return .url("tel:" + value.filter { $0.isNumber || $0 == "+" }) }
        // To someone: the messages' own rules fill it in and ask before sending.
        let toSomeone = order.verb == "envoyer" || order.verb == "transferer" || order.verb == "partager" || tool == .mail || tool == .messages
            || ["lui", "leur"].contains(order.pronoun ?? "") && ["ecrire", "repondre"].contains(order.verb)
            || ["preparer", "commencer", "rediger", "ecrire", "creer"].contains(order.verb) && words.range(of: "\\b(?:mail|message|courriel)\\b", options: .regularExpression) != nil
        if toSomeone {
            // The address was all it said: the rest is how it was asked.
            if what == .email, order.verb.isEmpty || words.contains(" adresse ") && !words.contains(" pour ") {
                return .request("prépare un mail à \(value)")
            }
            if what == .email, order.verb != "envoyer" || order.pronoun == "lui" || order.pronoun == "leur" || !words.contains(" a ") {
                let rest = order.rest.replacingOccurrences(of: "^(?:un |le )?(?:petit )?(?:e-?mail|mail|courriel|message) ?", with: "", options: [.regularExpression, .caseInsensitive])
                return .request("\(["ecrire", "envoyer"].contains(order.verb) ? "envoie" : "prépare") un mail à \(value) \(rest)".trimmingCharacters(in: .whitespaces))
            }
            // Who gets it, said anywhere in the request.
            let someone = "(?:à|a|au|aux) (?:l'équipe|la |le |mon |ma |mes )?[\\p{L}'-]+"
            if let whole = try? NSRegularExpression(pattern: "(?<![\\p{L}])\(someone)(?=(?: (?:sur|par|via|dans) |[,.?!]|$))", options: .caseInsensitive),
                // "Le code du local à vélos … à Charlie": a name before a thing.
                let range = { () -> Range<String.Index>? in
                    let all = whole.matches(in: clause, range: NSRange(clause.startIndex..., in: clause)).compactMap { Range($0.range, in: clause) }
                    return all.last { clause[$0].split(separator: " ").last?.first?.isUppercase == true } ?? all.last
                }(), place.map({ !clause[range].contains($0.name) }) ?? true {
                let channel = clause.range(of: "(?<![\\p{L}])(?:sur|via|par) (?:whatsapp|signal|teams|slack|messenger|telegram|messages|mail|sms|message|texto)(?![\\p{L}])(?: dans .+)?", options: [.regularExpression, .caseInsensitive]).map { " " + clause[$0] } ?? ""
                return .request("envoie \(tool == .mail || words.contains("mail") ? "un mail" : "un message") \(clause[range])\(channel) : \(value)")
            }
            // "Le code pour retirer le colis" is the value; who gets it stays.
            let to = order.rest.replacingOccurrences(
                of: "(?:^|\\s)(?:cette |cet |ce |ces |le |la |les |l')(?:(?! (?:à|a|au|par|sur|dans|via) ).)*", with: "", options: [.regularExpression, .caseInsensitive]
            ).replacingOccurrences(of: "^\\s*(?:ça|cela|tout ça)\\s*", with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
            let isMail = tool == .mail || words.contains("mail")
            return .request("envoie \(isMail ? "un mail" : "un message") \(to) : \(value)")
        }
        if words.range(of: "\\b(?:itineraire|trajet|y aller|route)\\b", options: .regularExpression) != nil { return .url("maps://?daddr=\(query(value))") }
        switch tool {
        case .maps?: return .url("maps://?q=\(query(value))")
        case .googleMaps?: return .url("https://www.google.com/maps/search/?api=1&query=\(query(value))")
        case .calendar?: return .event(value)
        case .notes?, .reminders?: return .new(tool!, value)
        case .site(let name)?:
            let site = KnownSite.named(name)
            if let url = site?.address(of: value) { return .url(url) }
            return KnownSite.google.address(of: value + " " + name).map { .url($0) } ?? .request("cherche \(value) sur \(name)")
        case .app(let name)?: return ["facetime", "telephone"].contains(name.lowercased()) ? .url("tel:" + value.filter { $0.isNumber || $0 == "+" }) : .new(.app(name), value)
        default: break
        }
        if words.range(of: "\\b(?:rendez vous|evenement|rdv)\\b", options: .regularExpression) != nil { return .event(value) }
        if words.range(of: "\\b(?:note|notes)\\b", options: .regularExpression) != nil || order.verb == "noter" { return .new(.notes, value) }
        if words.contains("rappel") { return .new(.reminders, value) }
        switch order.verb {
        case "coller", "ecrire", "taper", "saisir", "mettre", "remplir", "ajouter": return .type(value)
        case "chercher", "rechercher", "trouver", "verifier", "regarder", "faire", "comparer":
            return what == .address ? .url("maps://?q=\(query(value))") : KnownSite.google.address(of: value).map { .url($0) } ?? .request("cherche \(value)")
        case "ouvrir", "aller", "montrer", "afficher", "consulter", "visiter":
            if what == .address { return .url("maps://?q=\(query(value))") }
            if what == .link { return .url(value.contains("://") ? value : "https://" + value) }
            if what == .email { return .request("prépare un mail à \(value)") }
            return KnownSite.google.address(of: value).map { .url($0) } ?? .request("cherche \(value)")
        default: return .ask("J'ai trouvé « \(value) », mais je ne sais pas quoi en faire.")
        }
    }

    // MARK: Events

    /// An event as a file Calendar opens: it asks which calendar it goes to.
    public static func event(_ value: String, title: String, now: Date = Date()) -> String? {
        let english = Tongue.current == .english ? englishSpan(value, now: now) : nil
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
            let start = english?.start ?? frenchDate(value, now: now) ?? detector.firstMatch(in: value, range: NSRange(value.startIndex..., in: value))?.date else { return nil }
        let hasTime = english?.hasTime ?? (value.range(of: time, options: [.regularExpression, .caseInsensitive]) != nil)
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = hasTime ? "yyyyMMdd'T'HHmmss" : "yyyyMMdd"
        let end = english?.end ?? endTime(value, start: start) ?? start.addingTimeInterval(hasTime ? 3_600 : 86_400)
        let kind = hasTime ? "" : ";VALUE=DATE"
        let clean = title.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: ";", with: "\\;").replacingOccurrences(of: "\n", with: " ")
        return [
            "BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Nacre//FR", "BEGIN:VEVENT", "UID:\(UUID().uuidString)", "DTSTART\(kind):\(format.string(from: start))",
            "DTEND\(kind):\(format.string(from: end))", "SUMMARY:\(clean)", "END:VEVENT", "END:VCALENDAR", "",
        ].joined(separator: "\r\n")
    }

    private static func hour(_ text: String) -> [(Int, Int)] {
        guard let regex = try? NSRegularExpression(pattern: "(\\d{1,2}) ?(?:h|:) ?(\\d{2})?(?!\\d)", options: .caseInsensitive) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { hit in
            guard let h = Range(hit.range(at: 1), in: text).flatMap({ Int(text[$0]) }), h < 24 else { return nil }
            return (h, Range(hit.range(at: 2), in: text).flatMap { Int(text[$0]) } ?? 0)
        }
    }

    private static func endTime(_ value: String, start: Date) -> Date? {
        let hours = hour(value)
        guard hours.count >= 2, let end = Calendar.current.date(bySettingHour: hours[1].0, minute: hours[1].1, second: 0, of: start), end > start else { return nil }
        return end
    }

    /// "Jeudi 14 janvier à 10h30", "le 3/02": the next such day.
    static func frenchDate(_ value: String, now: Date) -> Date? {
        let text = French.fold(value), calendar = Calendar.current
        let names = ["janvier", "fevrier", "mars", "avril", "mai", "juin", "juillet", "aout", "septembre", "octobre", "novembre", "decembre"]
        var day = DateComponents()
        func groups(_ pattern: String) -> [String?]? {
            guard let regex = try? NSRegularExpression(pattern: pattern), let hit = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
            return (0..<hit.numberOfRanges).map { Range(hit.range(at: $0), in: text).map { String(text[$0]) } }
        }
        if let hit = groups("(\\d{1,2})(?:er)? (\(names.joined(separator: "|")))(?: (\\d{4}))?") {
            day.day = hit[1].flatMap { Int($0) }
            day.month = names.firstIndex(of: hit[2] ?? "").map { $0 + 1 }
            day.year = hit[3].flatMap { Int($0) }
        } else if let hit = groups("(\\d{1,2})/(\\d{1,2})(?:/(\\d{2,4}))?") {
            day.day = hit[1].flatMap { Int($0) }
            day.month = hit[2].flatMap { Int($0) }
            day.year = hit[3].flatMap { Int($0) }.map { $0 < 100 ? 2000 + $0 : $0 }
        } else if text.contains("apres-demain") || text.contains("demain") || text.contains("ce soir") {
            let later = calendar.date(byAdding: .day, value: text.contains("apres-demain") ? 2 : text.contains("demain") ? 1 : 0, to: now) ?? now
            day = calendar.dateComponents([.year, .month, .day], from: later)
        } else if let hit = groups("\\b(dimanche|lundi|mardi|mercredi|jeudi|vendredi|samedi)\\b"),
            let weekday = ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"].firstIndex(of: hit[1] ?? ""),
            let next = calendar.nextDate(after: now, matching: DateComponents(weekday: weekday + 1), matchingPolicy: .nextTime) {
            day = calendar.dateComponents([.year, .month, .day], from: next)
        } else { return nil }
        if day.year == nil {
            day.year = calendar.component(.year, from: now)
            if let date = calendar.date(from: day), date < calendar.startOfDay(for: now) { day.year! += 1 }
        }
        if let (h, m) = hour(value).first { (day.hour, day.minute) = (h, m) }
        guard (1...12).contains(day.month ?? 0), (1...31).contains(day.day ?? 0) else { return nil }
        return calendar.date(from: day)
    }
}

/// How far a relay is.
public struct RelayRun: Sendable {
    public var relay: Relay
    public var index = 0
    public var what: Relay.What = .other
    public var value: String?
    /// What the page it was taken from is called, for the name of an event.
    public var title: String?
    /// The part under way, in its own words.
    public var goal = ""
    /// "Document 3 sur 8".
    public var turn: String?
    /// The button under way sends off the form of a task shown by hand, and one
    /// yes is enough for it: which button, and how many documents come after.
    public var send: Send?
    public struct Send: Equatable, Sendable { public var key: String, others: Int }
    /// The steps that were done before it.
    public var doneBefore = 0

    /// The model saw it, not the rules.
    public var isGuess = false

    public init(_ relay: Relay, isGuess: Bool = false) { (self.relay, self.isGuess) = (relay, isGuess) }
    public var isOver: Bool { index >= relay.parts.count }
}

extension Relay.What {
    /// "Je ne trouve pas … à l'écran.", "I can't find … on the screen."
    public var name: String {
        switch self {
        case .address: Tongue.say("d'adresse", "an address")
        case .phone: Tongue.say("de numéro de téléphone", "a phone number")
        case .email: Tongue.say("d'adresse e-mail", "an email address")
        case .date: Tongue.say("de date", "a date")
        case .amount: Tongue.say("de montant", "an amount")
        case .code: Tongue.say("de numéro ni de code", "a number or a code")
        case .link: Tongue.say("de lien", "a link")
        case .selection: Tongue.say("de texte sélectionné", "any selected text")
        default: Tongue.say("ce que tu demandes", "what you're asking for")
        }
    }
}
