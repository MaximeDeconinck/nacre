import Foundation

// ---------------------------------------------------------------------------
// Conversation: "encore", "trop fort", "et à Tokyo ?", "non, plutôt demain"
//
// People do not repeat themselves. What follows a request is short and only
// makes sense after it. Here such words become a request that stands alone,
// made of the person's own words, which then takes the usual way with the
// usual questions. Nothing here comes from a model or from a page.
// ---------------------------------------------------------------------------

public struct Exchange: Sendable, Equatable {
    public var question: String, answer: String
    public init(question: String, answer: String) { (self.question, self.answer) = (question, answer) }
}

public struct Conversation: Sendable {
    /// What the last request was about.
    enum Topic: Equatable { case volume, light, look, timer, sum(Decimal?), clock, scroll, zoom, seek, pause, music, picture, map, weather, search(String?), page, other }

    /// How long a follow-up may look back.
    public static let window: Double = 150_000

    /// As it was carried out: a follow-up of a follow-up has its full words.
    public private(set) var request: String
    /// What Nacre said back. Only the writer gets to see it, whose words are
    /// read by the person and never carried out.
    private var answer: String?
    private var at: Double
    var lastAnswer: String? { answer }
    var startedAt: Double { at }
    var englishTopic: Topic { Self.englishTopic(of: request, answer: answer) }

    /// Kept while other things are asked in between: "descends", then "elle est ouverte ?".
    private(set) var subject: String?

    /// The window the request left in front: a subject belongs to it.
    public init(request: String, answer: String?, at: Double, after last: Conversation? = nil) {
        (self.request, self.at) = (request, at)
        self.answer = answer ?? Arithmetic(request)?.answer
        if Tongue.current == .english {
            subject = Self.englishSubject(of: request) ?? last.flatMap { at - $0.at < Self.window ? $0.subject : nil }
            return
        }
        subject = Self.subject(of: request) ?? last.flatMap { at - $0.at < Self.window ? $0.subject : nil }
    }

    var topic: Topic { Self.topic(of: request, answer: answer) }

    /// The question before and its answer, when these words lean on them:
    /// "et pour deux personnes ?", "et le dimanche ?".
    public func exchange(before task: String, now: Double) -> Exchange? {
        if Tongue.current == .english { return englishExchange(before: task, now: now) }
        let said = Self.plain(task), words = French.plain(task)
        guard now - at < Self.window, let answer, !answer.isEmpty, words.count <= 14, words.first == "et" || said.range(of: "^(?:pour|avec|sans|si) ", options: .regularExpression) != nil,
            French.asks(request) || request.hasSuffix("?") || Self.has("combien|quel(?:le)?s?|quand|ou|qui|a quelle heure", Self.plain(request)) else { return nil }
        return Exchange(question: request, answer: answer)
    }

    static func plain(_ text: String) -> String {
        var said = French.plain(text).joined(separator: " ")
        // "Bon", "euh", "ouh là", "s'il te plaît": around the words that count.
        let before = "^(?:(?:euh|bon|ben|bah|alors|ah|oh|ouh|oula|hop|allez|vas y|ok|d accord|c est bon|merci|dis|et puis|ah non|oh non|nan|non|la|mais|en fait|finalement) )+"
        let after = "(?: (?:s il te plait|s il vous plait|stp|svp|merci|hein|quoi|du coup|quand meme|en fait|finalement|c est bon|deja|a peu pres|maintenant|un coup|pour voir|la|alors|je suis .*|j y vois .*|j entends .*|j arrive .*|on (?:n )?y voit .*|il parle .*))+$"
        if let hit = said.range(of: before, options: .regularExpression), hit.upperBound < said.endIndex { said.removeSubrange(hit) }
        if let hit = said.range(of: after, options: .regularExpression), hit.lowerBound > said.startIndex { said.removeSubrange(hit) }
        return said
    }

    private static func fits(_ pattern: String, _ text: String) -> Bool { text.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }
    private static func has(_ pattern: String, _ text: String) -> Bool { text.range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil }

    static func topic(of request: String, answer: String?) -> Topic {
        let said = plain(request)
        if has("minuteur|timer|compte a rebours", said) { return .timer }
        if let answer, let equals = answer.range(of: "[=≈] ", options: [.regularExpression, .backwards]), answer.first?.isNumber == true {
            let number = answer[equals.upperBound...].prefix { $0.isNumber || ",.- \u{A0}\u{202F}−".contains($0) }.filter { $0.isNumber || $0 == "," || $0 == "-" }
            return .sum(Decimal(string: number.replacingOccurrences(of: ",", with: "."), locale: Locale(identifier: "en_US_POSIX")))
        }
        if has("quelle heure|l heure", said), has("il est|est il|l heure qu il", said) { return .clock }
        if has("son|volume", said), !has("video|onglet|reglages?", said) { return .volume }
        if has("luminosite|lumineux", said) { return .light }
        if has("mode (?:sombre|clair|nuit|jour)", said) { return .look }
        if has("musique|chanson|morceau|playlist|album", said), !has("photos?|video", said) { return .music }
        if has("meteo|quel temps|pleuvoir|pluie|degres|parapluie", said) { return .weather }
        if has("itineraire|trajet|combien de temps (?:pour|de) .*(?:voiture|pied|train)|en voiture de", said) { return .map }
        if fits("(?:descends|remonte|monte|scrolle|defile|descend|va)(?: .*)?", said), !has("volume|son|site|page de", said) { return .scroll }
        if fits("(?:zoome|dezoome|agrandis|retrecis|rapproche|eloigne|reduis|grossis)(?: .*)?", said) { return .zoom }
        if fits("(?:avance|recule)(?: .*)?", said) { return .seek }
        if fits("(?:mets |met )?(?:moi )?(?:.* )?(?:en |sur )?pause(?: .*)?|arrete (?:la |le )?(?:video|musique|chanson|film)", said) { return .pause }
        if let hit = said.range(of: "^(?:cherche|recherche|trouve|mets|lance)(?: moi)? .*(?:sur|dans) (youtube|google|wikipedia|marmiton|amazon|internet|le bon coin|leboncoin|vinted|le monde)$", options: .regularExpression) {
            return .search(said[hit].split(separator: " ").last.map(String.init))
        }
        if fits("(?:cherche|recherche|trouve)(?: .*)?", said) { return .search(nil) }
        return .other
    }

    /// The request in full, or nil when it stands alone.
    public func complete(_ task: String, now: Double, title: String? = nil) -> String? {
        // Another page than the one spoken of: its own name, when it has one.
        if let title, let subject, Set(French.plain(title)).isDisjoint(with: French.plain(subject).filter { $0.count > 3 }) {
            var here = self
            let ends = [" — Wikipédia", " - Wikipédia", " - Wikipedia", " — Wikipedia"]
            here.subject = ends.first(where: title.hasSuffix).map { String(title.dropLast($0.count)) }
            return here.complete(task, now: now)
        }
        if Tongue.current == .english { return englishComplete(task, now: now) }
        // "Montre-moi où c'est écrit": the number or the name of the answer.
        if let answer, Self.fits("(?:montre |fais voir )?(?:moi )?(?:ou )?(?:est ce que )?c est (?:ecrit|marque|dit|note)(?: ou)?(?: ca)?", Self.plain(task)),
            let hit = answer.range(of: "\\d[\\d \u{A0}\u{202F},.]*\\d|\\p{Lu}[\\p{L}'-]+(?: \\p{Lu}[\\p{L}'-]+)+", options: .regularExpression) {
            return "entoure \(answer[hit])"
        }
        guard now - at < Self.window else { return nil }
        // "Elle est où la photo du perroquet": who "elle" is comes after it.
        if task.range(of: "^(?:et )?(?:ils?|elles?) .*\\b(?:où|quand|combien|comment|quoi|quelle heure)(?: déjà)?,? (?:(?:le|la|les|mon|ma|mes|ce|cet|cette|ces) (?!lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche|week|matin|soir|midi|nuit|jour)|l['’])\\p{L}", options: [.regularExpression, .caseInsensitive]) != nil { return nil }
        let said = Self.plain(task), all = French.plain(task).joined(separator: " ")
        guard !said.isEmpty else { return nil }
        func fits(_ pattern: String) -> Bool { Self.fits(pattern, said) || Self.fits(pattern, all) }
        func groups(_ pattern: String, _ text: String) -> [String?]? { Daily.groups(pattern, text) }

        // "Ah non, c'est seize heures trente": the same appointment, at another hour.
        let written = Plainly.hours(Plainly.said(request.replacingOccurrences(of: "remplace par ", with: "")))
        if Everyday.isReminder(written) || Everyday.isAppointment(written), all.split(separator: " ").count <= 10,
            let from = task.range(of: "\\b(?:\\d{1,2} ?h|\\p{L}+(?:-\\p{L}+)* heures?\\b|\\d{1,2} heures?\\b).*$", options: [.regularExpression, .caseInsensitive]),
            let hour = Plainly.hours("à " + task[from]).range(of: "à \\d{1,2}:\\d{2}", options: .regularExpression).map({ String(Plainly.hours("à " + task[from])[$0]) }) {
            if let old = written.range(of: "à \\d{1,2}:\\d{2}", options: .regularExpression) { return "remplace par " + written.replacingCharacters(in: old, with: hour) }
            return "remplace par \(written) \(hour)"
        }

        // "Et si on est que six ?", after the bill was shared by seven.
        if let many = groups("(?:et )?(?:si )?(?:on est|on sera|nous sommes) (?:que |plus que |finalement |seulement )?(\\p{L}+|\\d+)(?: finalement| au lieu de .*)?", said)?[1],
            let old = request.range(of: "(?<=\\bon est |\\bon sera |\\bnous sommes )(?:\\p{L}+|\\d+)", options: [.regularExpression, .caseInsensitive]) {
            return request.replacingCharacters(in: old, with: many)
        }

        let again = "(?:encore|encore (?:un (?:peu|coup|cran)|plus|une fois|plus fort)|un peu plus|plus|refais le|recommence|continue|vas y encore|encore un petit peu|davantage|pas assez|c est pas assez)"
        let less = "(?:un peu moins|moins|moins fort|c est trop|(?:c est |la c est |la )?(?:beaucoup )?trop(?: fort| haut| clair| lumineux| gros| grand| loin| bas| sombre| petit| pres| vite)?|dans l autre sens|l autre sens|l inverse|le contraire|pas autant|reviens un peu|un peu trop)"
        switch topic {
        case .volume:
            let wasUp = !Self.has("baisse|diminue|moins|baisser|descends", Self.plain(request))
            if fits(again) || fits("(?:monte|plus fort|augmente)") && wasUp { return wasUp ? "monte le son" : "baisse le son" }
            if fits("(?:c est )?(?:beaucoup )?trop fort|baisse|moins fort|un peu moins fort") { return "baisse le son" }
            if fits("(?:c est )?(?:beaucoup )?trop (?:bas|faible)|monte|plus fort|un peu plus fort|remonte") { return "monte le son" }
            if fits(less) { return wasUp ? "baisse le son" : "monte le son" }
        case .light:
            let wasUp = !Self.has("baisse|diminue|moins|sombre", Self.plain(request))
            if fits("(?:c est )?trop (?:clair|lumineux|fort)|baisse|moins (?:clair|lumineux)|plus sombre") { return "baisse la luminosité" }
            if fits("(?:c est )?trop sombre|monte|plus (?:clair|lumineux)") { return "monte la luminosité" }
            if fits(again) { return wasUp ? "monte la luminosité" : "baisse la luminosité" }
            if fits(less) { return wasUp ? "baisse la luminosité" : "monte la luminosité" }
        case .look:
            if fits("(?:j aime pas|c est moche|je n aime pas|pas ca|remets?|reviens|annule|enleve|comme avant|l autre)(?: .*)?") {
                if Self.has("blanc|clair|jour|normal", said) { return "passe en mode clair" }
                if Self.has("noir|sombre|nuit", said) { return "passe en mode sombre" }
                return Self.has("mode (?:sombre|nuit)", Self.plain(request)) ? "passe en mode clair" : "passe en mode sombre"
            }
        case .timer:
            if fits("(?:il )?(?:me )?reste (?:encore )?combien(?: de temps)?|combien (?:de temps )?(?:il )?(?:me )?reste(?: t il)?|c est bientot fini|on en est ou|combien encore") { return "il reste combien de temps au minuteur" }
            if let time = groups("(?:mets|mais|plutot|change|passe|fais)?(?: le| en| moi)?(?: plutot)?(?: a| pour)? ?((?:[0-9]|une? (?:heure|minute|demi)).*?)(?: plutot)?", SpokenNumber.digits(in: " \(said) ").trimmingCharacters(in: .whitespaces))?[1], Daily.seconds(time) != nil {
                return "change le minuteur pour \(time)"
            }
            if fits("(?:arrete|stop|stoppe|annule|coupe)(?: le| tout| ca)?") { return "arrête le minuteur" }
        case .sum(let last?):
            let number = last.description, digits = SpokenNumber.digits(in: " \(said) ").trimmingCharacters(in: .whitespaces)
            let lead = "(?:et )?(?:si )?(?:je |j |tu |on |maintenant )?"
            func amount(_ verbs: String) -> String? { groups("\(lead)(?:\(verbs)) (?:encore )?(?:par |a |de )?([0-9]+(?:[.,][0-9]+)?|2)(?: euros?)?(?: (?:ca fait|ca donne) combien)?", digits)?[1] }
            for (verbs, sign) in [("enleve|retire|moins|soustrais|deduis", "-"), ("ajoute|rajoute|plus|additionne", "+"), ("divise|partage|divise le", "/"), ("multiplie|fois", "*")] {
                if let by = amount(verbs) { return "calcule \(number) \(sign) \(by)" }
            }
            if Self.fits("\(lead)(?:la moitie|divise en 2)", digits) { return "calcule \(number) / 2" }
            if Self.fits("\(lead)(?:le double)", digits) { return "calcule \(number) * 2" }
        case .clock:
            if let place = groups("(?:et )?(?:a|au|en) (.+)", said)?[1] { return "il est quelle heure à \(place)" }
        case .scroll:
            // The letters, not the way down.
            if fits("(?:la )?(?:c est |c est ecrit )?(?:beaucoup |bien )?trop petit(?: .*)?") { return "zoome" }
            if fits("(?:la )?(?:c est |c est ecrit )?(?:beaucoup |bien )?trop gros(?: .*)?") { return "remets la page à sa taille normale" }
            if fits(again) { return request }
            if fits(less) || fits("trop bas|trop loin|remonte(?: un peu)?") { return Self.has("remonte|monte|haut", Self.plain(request)) ? "descends un peu" : "remonte un peu" }
        case .zoom, .page, .picture:
            let wasIn = !Self.has("dezoome|retrecis|eloigne|reduis|petit|petites?", Self.plain(request))
            if fits(again) { return request }
            if Self.has("(?:remets|reviens|comme avant|taille normale|normal)", said), Self.has("trop|avant|normal", said) { return "remets la page à sa taille normale" }
            if fits(less) || fits("(?:dans l autre sens|dezoome|eloigne|recule)(?: .*)?|dans l autre sens eloigne") { return wasIn ? "dézoome" : "zoome" }
        case .seek:
            if fits(again) { return request }
            if fits(less) || fits("reviens(?: un peu)?") { return "recule un peu" }
        case .music:
            // Never ⌘X: "coupe" is about what one hears.
            if fits("(?:coupe|arrete|stop|stoppe|pause|eteins|tais toi|silence)(?: tout| ca| la)?") { return "mets la musique en pause" }
            if fits("(?:remets|relance|reprends)(?: la)?") { return "relance la musique" }
            if fits("(?:j aime pas|bof|change|passe|zappe|la suivante|suivante|passe a la suivante)(?: .*)?") { return "chanson suivante" }
            if fits("(?:remets |reviens a )?(?:celle|celui|la) (?:d avant|precedente)") { return "chanson précédente" }
            if fits("(?:c est )?trop fort|moins fort|baisse") { return "baisse le son" }
            if fits("plus fort|monte|j entends rien") { return "monte le son" }
        case .pause:
            if fits("(?:remets?|relance|reprends|continue|play|lecture|relance la|remets la|reprends la|c est reparti|vas y)(?: .*)?") { return Self.has("musique|chanson", Self.plain(request)) ? "relance la musique" : "relance la vidéo" }
        case .weather:
            let place = Self.place(in: request)
            if let next = groups("(?:et )?(?:pour )?(demain|apres demain|ce week end|le week end|ce soir|cet apres midi|lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche|la semaine prochaine)(?: matin| soir| apres midi)?(?: (?:il fait|ca donne|c est) .*)?", said)?[1] {
                return "quel temps fait-il \(next)" + (place.map { " à \($0)" } ?? "")
            }
            if let city = groups("(?:et )?(?:regarde |cherche |fais voir )?(?:a|pour|au|en) (.+)", said)?[1], !city.contains("demain") { return "quel temps fait-il à \(city)" }
            if fits("(?:et )?(?:il |ca )?(?:fera|fait|va faire) (?:combien|chaud|froid|beau|quel temps).*|combien de degres.*|(?:il y a |y a )?(?:du vent|du soleil|de l orage|des alertes|des vigilances).*") {
                let day = ["apres demain", "demain", "ce week end", "ce soir"].first { Self.plain(request).contains($0) && !said.contains($0) }
                return said + (place.map { " à \($0)" } ?? "") + (day.map { " \($0)" } ?? "")
            }
        case .map:
            if let by = groups("(?:et )?(?:en|a) (train|voiture|pied|velo|transports?(?: en commun)?|metro|bus)", said)?[1], let way = Self.way(in: request) { return "itinéraire \(way) en \(by)" }
        case .search(let site):
            // "Non, plutôt du classique" in its place; "plutôt en inox" on top, below.
            if let what = Self.instead(said), !Self.narrows(what) { return "cherche \(what)" + (site.map { " sur \($0)" } ?? "") }
        case .sum(nil), .other: break
        }
        return withSubject(task)
    }

    /// "Il va pleuvoir à Nantes demain".
    static func place(in request: String) -> String? {
        guard let hit = request.range(of: "\\b(?:à|pour|au|en) (?!pied|voiture|train|peu|moment|ce |quel|combien|la |demain)(\\p{Lu}[\\p{L}’' -]*?)(?= (?:demain|ce|cet|cette|aujourd|lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche|en ce)|[ ?!.,]*$)", options: .regularExpression) else { return nil }
        return request[hit].split(separator: " ").dropFirst().joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ?!.,"))
    }

    /// "De Bordeaux à Toulouse".
    static func way(in request: String) -> String? {
        guard let hit = request.range(of: "\\bde (\\p{Lu}[\\p{L}’' -]*?) (?:à|jusqu'à) (\\p{Lu}[\\p{L}’'-]*)", options: .regularExpression) else { return nil }
        return String(request[hit])
    }

    // MARK: What it was about

    /// "La mairie de Tours", "gratin dauphinois": the words of the person for
    /// what they asked about. LFM3 was tried here and made things up (Sydney
    /// for "la capitale de l'Australie").
    static func subject(of request: String) -> String? {
        let text = (Plainly.nameFirst(request) ?? request).replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " ?!.,"))
        let sites = "(?:Google|YouTube|Wikipédia|Marmiton|Amazon|Internet|Safari|Notes|Mail|Plans|Musique|Photos|Finder|Vinted|Leboncoin)"
        let small = "(?:de la |de l'|du |des |de |d')"
        // A name, with the noun it goes with: "la tour Eiffel".
        let named = "(?<![\\p{L}])(?:(?:la |le |les |l')?(?:(?!sur |dans |pour |de |du |des |au |aux |en |et |ou |avec |par |chez |moi |est |quoi |qui |que |quel|quand |où |combien |comment |née? |morte? )\\p{Ll}[\\p{L}-]+ )\(small)?)?(?!\(sites)\\b)\\p{Lu}[\\p{L}'-]+(?: \(small)?\\p{Lu}[\\p{L}'-]+)*"
        // "Rafael Nadal est né quand", "il est né quand Rafael Nadal".
        if text.range(of: "(?<![\\p{L}])(?:quand|où|combien|comment|quel(?:le)?s?)(?![\\p{L}])", options: .regularExpression) != nil, let hit = text.range(of: "^(?!(?:Ils?|Elles?|On|Ça|Ce|Cela|Tu|Je|Vous|Nous|Qui|Que|Quel|Quelle|Quand|Où|Le|La|Les|Mon|Ma|Mes|Un|Une|Cet|Cette)\\b)\\p{Lu}[\\p{L}'-]+(?: \(small)?\\p{Lu}[\\p{L}'-]+)*(?= (?:est|était|sera|a|joue|habite|vit|mesure|pèse|gagne|fait)\\b)", options: .regularExpression) { return String(text[hit]) }
        // "À quoi sert Aperçu": the app is in front, not spoken of.
        if text.range(of: "\\bà quoi sert\\b|\\bsert à quoi\\b", options: [.regularExpression, .caseInsensitive]) != nil { return nil }
        let body = text.replacingOccurrences(of: "^(?:c'est (?:qui|quoi|où)|qui (?:est|était)|où (?:est|se trouve)|montre(?:-| )moi (?:où (?:c'est|est) )?|clique sur|il pleut à|(?:va|vas|aller|file|passe) (?:à|sur|voir)|va me (?:chercher|trouver)|(?:fais|je veux|je voudrais) voir|cherche(?:[- ]moi)?|trouve(?:[- ]moi)?|(?:ouvre|affiche|montre)(?:[- ]moi)?(?: la (?:page|fiche) (?:de |d'|du ))?) ", with: "", options: [.regularExpression, .caseInsensitive])
        let start = body == text ? (text.firstIndex(of: " ") ?? text.endIndex) : body.startIndex
        let from = body == text ? text : body
        if let hit = from.range(of: named, options: .regularExpression, range: (from == text ? start : from.startIndex)..<from.endIndex) {
            // "La page de Louis de Funès": who it is about.
            return String(from[hit]).replacingOccurrences(of: "^(?:la |une |l'|sa )?(?:page|fiche|article|biographie)(?: wikipédia)? (?:de la |de l'|du |des |de |d'|sur )", with: "", options: [.regularExpression, .caseInsensitive])
        }
        // The folder just made.
        if let folder = Everyday.folderNamedAfter(Everyday.Said(text))?[1] ?? Everyday.Said(text).match("(?:cree|creer|fais|ajoute|mets)(?: moi)? (?:un )?(?:nouveau )?dossier (?:qui s appelle|nomme|appele|intitule) (.+?)(?: (?:sur|dans) .*)?")?[1] { return "le dossier \(folder)" }
        // Something to look for, without a name in it.
        guard let hit = Daily.groups("(?:cherche|recherche|trouve|mets|montre|je (?:cherche|voudrais|veux))(?: moi)? (.+?)(?: sur \(KnownSite.spoken)| sur internet)?", French.plain(text).joined(separator: " "))?[1], [.other, .music, .page].contains(topic(of: request, answer: nil)) || isSearch(topic(of: request, answer: nil)) else { return nil }
        let words = French.split(text), wanted = hit.split(separator: " ").map(String.init)
        guard wanted.count <= 8, wanted.count <= words.count, let at = (0...(words.count - wanted.count)).first(where: { words[$0..<($0 + wanted.count)].map(\.plain) == wanted }) else { return nil }
        return String(text[words[at].range.lowerBound..<words[at + wanted.count - 1].range.upperBound])
            .replacingOccurrences(of: "^(?:une |un |des |du |la |le |les |l')?(?:(?:recette|vidéo|article|photo|image|page|numéro|adresse)s? (?:de la |de l'|du |des |de |d'|sur les |sur le |sur la |sur l'|sur ))?", with: "", options: [.regularExpression, .caseInsensitive])
    }

    private static func isSearch(_ topic: Topic) -> Bool { if case .search = topic { true } else { false } }

    /// Whether the words may lean on what came before.
    static func mayLean(_ task: String) -> Bool {
        if Tongue.current == .english { return englishMayLean(task) }
        let said = plain(task)
        guard French.plain(task).count <= 14 else { return false }
        return has("la bas|la dedans|chez eux|leur|leurs|celui la|celle la|un autre|une autre", said)
            || fits("(?:et )?(?:lui |elle |eux )?(?:il|elle|ils|elles) (?!y a|faut|fait|pleut|va pleuvoir|est quelle|me |fera|reste|parle trop).*", said)
            || fits("(?:cherche|recherche|trouve|regarde)(?: moi)? (?:ca|cela) (?:sur|dans) .*", said)
            || fits("(?:et )?(?:son|sa|ses|leurs?) .* (?:il|elle|ils|elles|c est|c etait) .*", said)
            || fits("(?:cherche|recherche|trouve|mets|montre|ouvre|regarde|affiche)(?: moi)? .* (?:d elles?|de lui|d eux|sur elles?|sur lui|sur eux)(?: (?:sur|dans) .*)?", said)
            || has("(?:sa|son|ses) [a-z]+(?: [a-z]+)? (?:sur|dans) [a-z]+", said) && fits("(?:cherche|recherche|trouve|mets|montre|ouvre|ecoute|joue|lance|regarde|affiche|va voir)(?: moi)? .*", said)
            || fits("(?:et|ou|plutot) .*|.* plutot", said) || task.range(of: "^[\\p{L}]+-(?:le|la|les)\\b", options: .regularExpression) != nil
    }

    private static func instead(_ said: String) -> String? {
        Daily.groups("(?:cherche |trouve |mets |je veux |je voudrais |montre )?(?:moi )?plutot (?:pour )?(.+)|(.+) plutot", said).flatMap { $0[1] ?? $0[2] }
    }

    private static func narrows(_ what: String) -> Bool {
        fits("(?:un |une |des |la |le |les )?(?:en|sans|avec|a|pour|pas|moins|plus|vers|avant|apres|matin|soir|apres midi|demain|week end|lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche)\\b.*|.* (?:pour|sans) .*", what)
    }

    /// The new words with the subject of the last ones in the place of "elle".
    func withSubject(_ task: String) -> String? {
        guard let subject, Self.mayLean(task), Plainly.nameFirst(task) == nil else { return nil }
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        var said = Plainly.tidied(task).replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: .whitespaces)
        said = said.replacingOccurrences(of: "^(?:et|ou|non|ah|mais) (?:puis )?", with: "", options: options)
        func put(_ pattern: String, _ with: String) -> String? {
            said.range(of: pattern, options: options).map { said.replacingCharacters(in: $0, with: with) }
        }
        func escaped(_ text: String) -> String { text }
        let of = Self.joined("de", subject), at = Self.joined("à", subject)
        // "Plutôt en inox": the same search, with that.
        if let what = Self.instead(Self.plain(task)), Self.narrows(what) {
            return request.trimmingCharacters(in: CharacterSet(charactersIn: " ?.!")) + " " + what.replacingOccurrences(of: "^(?:un|une|des|du) ", with: "", options: options)
        }
        if let full = put("\\bleurs? site(?:,? le vrai| officiel)?", "le site " + of) ?? put("\\bsur leurs? ", "sur " + of + " ") { return full }
        if let full = put("\\b(?:là-bas|la bas|là bas|là-dedans)\\b", at) { return full }
        // "Et son mari, il s'appelait comment ?"
        if let hit = said.range(of: "^(?:son|sa|ses|leurs?) [^,]{2,30}?,? (?=(?:il|elle|ils|elles|c'est|c'était) )", options: options) {
            let who = owned(said[hit].trimmingCharacters(in: CharacterSet(charactersIn: " ,"))), rest = said[hit.upperBound...]
            return who.prefix(1).uppercased() + who.dropFirst() + (rest.lowercased().hasPrefix("c'") ? ", " : " ") + rest.replacingOccurrences(of: "^(?:il|elle|ils|elles) ", with: "", options: options)
        }
        // "Trouve des vidéos d'elle sur YouTube".
        if let full = put("(?:d'elles?|de lui|d'eux|sur elles?|sur lui|sur eux)(?=$| (?:sur|dans) |[ ?!.]*$)", (said.range(of: "\\bsur (?:elle|lui|eux)", options: options) != nil ? "sur " + subject : of)) { return full }
        if let full = put("^(?:lui |elle |eux |elles )?(?:il|elle|ils|elles) ", subject + " ") { return full }
        // "Cherche ça sur YouTube".
        if let full = put("(?<=^cherche |^recherche |^trouve |^regarde |^cherche-moi |^trouve-moi )(?:ça|ca|cela)(?= (?:sur|dans) )", subject) { return full }
        // "Trouve-moi ses chansons sur YouTube".
        if let hit = said.range(of: "(?<=^cherche |^recherche |^trouve |^mets |^montre |^ouvre |^écoute |^joue |^lance |^regarde |^affiche |^va voir |[a-z][ -]moi |[a-z] de )(?:sa|son|ses|leurs?) [^ ]+(?: [^ ]+)?(?= (?:sur|dans) )", options: options) {
            let own = said[hit].split(separator: " ", maxSplits: 1)
            return said.replacingCharacters(in: hit, with: "\(own.last ?? "") \(subject)")
        }
        // "Ouvre-le", "tape-la dans la recherche".
        if let hit = said.range(of: "^[\\p{L}]+-(?:le|la|les)\\b", options: options) {
            let verb = said[hit].split(separator: "-")[0]
            return "\(verb) \(subject)" + said[hit.upperBound...]
        }
        // "Et ça reste combien de temps au four ?"
        if task.range(of: "^et ", options: options) != nil, French.asks(said) || said.range(of: "\\b(?:combien|comment|quand|où|quel|quelle|pourquoi)\\b", options: options) != nil {
            let start = said.range(of: "\\b(?:combien|comment|quand|où|quel|quelle|pourquoi)\\b", options: options)?.lowerBound ?? said.startIndex
            return said[start...].trimmingCharacters(in: CharacterSet(charactersIn: " ?")) + " " + subject + " ?"
        }
        return nil
    }

    /// "Sa date de naissance", of the one spoken of: "la date de naissance de
    /// Rafael Nadal". Unchanged when nobody was.
    public func owned(_ thing: String) -> String {
        if Tongue.current == .english { return englishOwned(thing) }
        guard let subject, let hit = thing.range(of: "^(?:sa|son|ses|leur|leurs) ", options: [.regularExpression, .caseInsensitive]) else { return thing }
        let own = thing[hit].lowercased().trimmingCharacters(in: .whitespaces), rest = String(thing[hit.upperBound...])
        let article = ["ses", "leurs"].contains(own) ? "les " : "aâeiîoôuéèêh".contains(rest.lowercased().first ?? "x") ? "l'" : own == "sa" ? "la " : "le "
        return article + rest + " " + Self.joined("de", subject)
    }

    private static func joined(_ word: String, _ name: String) -> String {
        for (article, short) in [("le ", word == "de" ? "du " : "au "), ("les ", word == "de" ? "des " : "aux ")] where name.lowercased().hasPrefix(article) { return short + name.dropFirst(article.count) }
        return word == "de" && "aeiouéèêh".contains(name.lowercased().first ?? "x") ? "d'" + name : word + " " + name
    }
}
