import Foundation

// ---------------------------------------------------------------------------
// ToolPick: the tool somebody means, in words no rule knows.
//
// "Combien j'ai payé d'électricité cette année" is written down somewhere in
// the rules, "l'électricité m'a coûté combien" was not, and went to a picture
// of the window. A small model knows both say the same thing: d1 picks one of
// the tools there are for what is in front, LFM3 copies out what it is about,
// and the code does the work. Asked only when no rule is sure.
// ---------------------------------------------------------------------------

public enum ToolPick {
    public enum Place: String, Sendable { case folder, browser, text }

    public enum Tool: String, CaseIterable, Sendable {
        case total, extreme, quotes, table, read, find, sort, rename
        case form, tabs, recipe, own
        case proofread, words, change

        /// As d1 is told of it.
        var means: String {
            switch self {
            case .total: "Add up how much money was spent, on everything or on one thing"
            case .extreme: "Say which one of these bills or papers is the most expensive, the cheapest, the latest or the oldest"
            case .quotes: "Compare quotes for some work, or say which craftsman or company to choose"
            case .table: "Put these papers in a table, a list of figures or a spreadsheet"
            case .read: "Tell a fact that is written inside one of the papers: a date, an amount, a name, a condition"
            case .find: "Find, show or open one of the papers"
            case .sort: "Tidy up: put the files into folders by subject"
            case .rename: "Give the files clearer names, from what is in them"
            case .form: "Fill in the form on this page with what the user's own papers say"
            case .tabs: "Compare the pages open in several tabs with each other"
            case .recipe: "Work out the ingredients of the recipe on this page for another number of people"
            case .proofread: "Correct the spelling and grammar mistakes of the text"
            case .words: "Count the words of the text"
            case .change: "Change one precise thing that is written in the text: a name, a date, a time, a place, a word"
            case .own: "Tell a fact that is written in one of the user's own papers (their lease, payslip, contract, bill) and not on this page"
            }
        }
        static func here(_ place: Place) -> [Tool] {
            switch place {
            case .folder: [.total, .extreme, .quotes, .table, .read, .find, .sort, .rename]
            case .browser: [.form, .tabs, .recipe, .own]
            case .text: [.proofread, .words, .change]
            }
        }
    }

    static let none: [Place: String] = [
        .folder: "Something else: a command of the Finder or of the Mac, how the window looks, how many files there are, an app, the web, or just talk",
        .browser: "Something else: a question about this page, a click, scrolling, a search on the web, buying, writing, an app, or just talk",
        .text: "Something else: write something new, make it bold or bigger, a question about the text, a command of the app, another app, the web, or just talk",
    ]
    static let threshold = 0.42

    /// Nothing of it can be about papers: no model is asked.
    static func mayBe(_ request: String, in place: Place) -> Bool {
        let words = French.plain(request)
        if Tongue.current == .english, English.isPlainCommand(request, in: place) { return false }
        return words.count >= 2 && words.count <= 30
    }

    /// The tool that was meant and how sure that is; nil for anything else.
    public static func pick(_ request: String, in place: Place, title: String? = nil, tabs: [String] = [], model: any ChoosingModel) throws -> (tool: Tool, p: Double)? {
        guard mayBe(request, in: place) else { return nil }
        let tools = Tool.here(place), named = title.map { ", \"\($0.prefix(80))\"" } ?? ""
        let front = switch place {
        case .folder: "a Finder window with a folder of the user's own papers (bills, quotes, contracts, letters)" + named
        case .browser: "a page in a web browser" + named + (tabs.count > 1 ? ", with \(tabs.count) tabs open: " + tabs.prefix(8).map { "\"\($0.prefix(50))\"" }.joined(separator: ", ") : "")
        case .text: "a text the user is writing" + named
        }
        let state = "In front of the user of a Mac: \(front).\nThe user says in \(Tongue.current.name): \"\(request)\""
        let ranked = try model.rank("What does the user want?", about: state, options: tools.map(\.means), none: none[place]!)
        guard let top = ranked.options.indices.max(by: { ranked.options[$0] < ranked.options[$1] }), ranked.options[top] >= threshold || Tongue.current == .english && English.isOneOfThese(ranked), ranked.options[top] > ranked.none else { return nil }
        return (sure(tools[top], request, title: title), ranked.options[top])
    }

    /// A word that leaves no doubt between two tools that are close.
    private static func sure(_ tool: Tool, _ request: String, title: String?) -> Tool {
        if Tongue.current == .english { return English.sure(tool, request, title: title) }
        let said = French.plain(request).joined(separator: " ")
        func has(_ pattern: String) -> Bool { said.range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil }
        if tool == .read, has("(?:eu|suis|est) pour combien|(?:en est|en suis) a combien|(?:m a|nous a|a) coute|coute combien|(?:ai|a|avons) (?:depense|paye|debourse|claque)") { return .total }
        if tool == .sort, has("renomme|renommer|noms?") { return .rename }
        if [.extreme, .table, .read].contains(tool), has("devis|artisans?|propositions?"), !has("tableau|tableur|excel|numbers|feuille") { return .quotes }
        // In a folder of quotes, "qui finirait le toit le plus vite".
        if let title, French.plain(title).contains("devis"), tool == .extreme || tool == .read && Pile.compares(request) { return .quotes }
        return tool
    }

    /// "La plus grosse facture d'électricité", "la facture internet la plus
    /// récente": which kind of bill.
    public static func billFor(_ request: String) -> String? {
        if Tongue.current == .english { return English.billFor(request) }
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive], said = request.replacingOccurrences(of: "\u{2019}", with: "'")
        guard let hit = said.range(of: "\\bfactures? (?:de la |de l'|du |des |de |d'|chez |pour (?:la |le |l'|les )?)?\\p{L}{3,}", options: options), let word = said[hit].split(whereSeparator: { " '".contains($0) }).last.map(String.init) else { return nil }
        return saysNothing(word) || ["plus", "moins", "que", "qui", "avec", "dans", "sur"].contains(French.plain(word).first ?? "") ? nil : word
    }

    /// "Ouvre le moins cher": to be seen, not only told.
    public static func wantsItOpen(_ request: String) -> Bool {
        if Tongue.current == .english { return English.wantsItOpen(request) }
        return French.plain(request).joined(separator: " ").range(of: "\\b(?:ouvre|ouvrir|affiche|afficher|montre|montrer|fais voir|sors|ressors|sortir)\\b", options: .regularExpression) != nil
    }

    /// "Y en a où le petit déj est compris ?", "va sur celui qui est le plus
    /// près": one of several, and only the tabs are several.
    public static func meansOneOfThem(_ request: String) -> Bool {
        if Tongue.current == .english { return English.meansOneOfThem(request) }
        return French.plain(request).joined(separator: " ").range(of: "^(?:est ce qu |et )?(?:il )?y en a|\\b(?:l|la|le) \\p{L}+ (?:qui|qu) (?:a|est|fait) (?:l |le |la )?(?:plus|moins|meilleure?)\\b|\\bqu a l[ae] (?:plus|moins|meilleure?)\\b|\\b(?:lequel|laquelle|lesquels|lesquelles|celui|celle|celles)\\b", options: .regularExpression) != nil
    }

    /// "J'ai emménagé quand ?": about the person's own life.
    public static func isOwn(_ request: String) -> Bool { Tongue.current == .english ? English.isOwn(request) : !Set(French.plain(request)).isDisjoint(with: ["mon", "ma", "mes", "j", "je", "nos", "notre"]) }

    /// "Fais-moi le calcul", "dis-moi combien": told, though it is an order.
    public static func wantsToldOnly(_ request: String) -> Bool {
        if Tongue.current == .english { return English.wantsToldOnly(request) }
        return onlyAsks(request) || French.plain(request).joined(separator: " ").range(of: "^(?:dis|donne|fais|calcule|explique)(?: moi)? (?:le |la |les |un )?(?:calcul|total|compte|prix|cout|montant|combien|ce que|si|quel)", options: .regularExpression) != nil
    }

    /// "Avec ma dernière facture d'électricité": the paper that was named.
    public static func with(_ request: String) -> String? {
        if Tongue.current == .english { return English.with(request) }
        guard let hit = request.range(of: "\\b(?:avec|à partir de|d['’]après|grâce à) (?:mon |ma |la |le |l['’])(?!dossier|papiers).{4,}$", options: [.regularExpression, .caseInsensitive]) else { return nil }
        let words = request[hit].replacingOccurrences(of: "^(?:avec|à partir de|d['’]après|grâce à) ", with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: CharacterSet(charactersIn: " ?!."))
        return PaperTask.isPaper(words) || PaperTask.isPaper(PaperSearch.known(words)) ? PaperSearch.known(words) : nil
    }

    /// "Décale au dimanche 24": a day or an hour of the text, without a model.
    public static func moved(_ request: String, in text: String) -> (old: String, new: String)? {
        if Tongue.current == .english { return englishMoved(request, in: text) }
        guard French.plain(request).joined(separator: " ").range(of: "\\b(?:decale\\w*|repousse\\w*|reporte\\w*|avance\\w*|deplace\\w*|change\\w*|remplace\\w*|plutot|finalement)\\b", options: .regularExpression) != nil else { return nil }
        return moment(request, in: text)
    }

    /// "Au début mets Cher Paul": the greeting the text has makes way for it.
    public static func greeting(_ request: String, in text: String) -> (old: String, new: String)? {
        if Tongue.current == .english { return englishGreeting(request, in: text) }
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive], hello = "(?:bonjour|bonsoir|salut|coucou|hello|chère?s?|cher|chers|madame|monsieur|mon cher|ma chère)"
        let first = "(?:au (?:tout )?début|en (?:haut|tête|premier)|pour (?:commencer|débuter)|comme (?:formule|début)|à la place (?:de|du) (?:bonjour|salut|cher|chère)(?: \\p{L}+)?)", puts = "(?:mets?|écris|marque|dis|commence par|remplace par|je préfère|plutôt)(?:[ -]moi)?(?: plutôt)?"
        let said = request.replacingOccurrences(of: "\u{2019}", with: "'")
        guard let start = said.range(of: "(?:\\b\(first),? (?:tu )?\(puts)|\\b\(puts) \(first)|\\bcommence(?: plutôt)? (?:par|avec)):? [«\"]?(?=\(hello)\\b)", options: options),
            let end = said.range(of: "^\(hello)(?: (?!ça |c'est |et |au |à |plutôt |c'|pour |sinon )[\\p{L}'-]+){0,3}", options: options, range: start.upperBound..<said.endIndex),
            let old = text.range(of: "^\\s*\(hello)\\b[^,\\n.!]{0,40}", options: options) else { return nil }
        let was = text[old].trimmingCharacters(in: .whitespacesAndNewlines), wanted = String(said[end]), new = wanted.prefix(1).uppercased() + wanted.dropFirst()
        // Said again further down, it would change there too.
        guard was != new, text.components(separatedBy: was).count == 2 else { return nil }
        return (was, new)
    }

    // MARK: Changing a word of a text

    static let changeSystem = "On te donne un texte et ce que la personne veut y changer. « avant » : le passage du texte à remplacer, recopié mot pour mot, avec son article. « apres » : ce qu'il faut mettre à la place, avec les mots de la demande."
    static let changeExamples = [
        ("Texte :\nSalut Marc, on mange ensemble mardi au café de la gare.\n\nDemande : c'est pas le café c'est le restaurant", #"{"avant":"au café","apres":"au restaurant"}"#),
        ("Texte :\nMadame Petit, je confirme ma venue avec mon mari le 12 juin.\n\nDemande : je viens avec ma sœur finalement", #"{"avant":"mon mari","apres":"ma sœur"}"#),
        ("Texte :\nLe loyer est de 640 euros par mois, charges comprises.\n\nDemande : le loyer c'est 655", #"{"avant":"640 euros","apres":"655 euros"}"#),
        ("Texte :\nBonjour Léa, merci pour le livre. Bises, Max\n\nDemande : elle s'appelle Lina pas Léa", #"{"avant":"Léa","apres":"Lina"}"#),
    ]
    static var changeSchema: JSONValue { .object([
        ("type", .string("object")), ("required", .array([.string("avant"), .string("apres")])), ("additionalProperties", .bool(false)),
        ("properties", .object(["avant", "apres"].map { ($0, .object([("type", .string("string")), ("maxLength", .int(80))])) })),
    ]) }
    /// What to replace and by what: the first stands in the text, the second
    /// is made of words of the request or of what it replaces.
    public static func change(_ request: String, in text: String, model: any ChoosingModel) throws -> (old: String, new: String)? {
        if Tongue.current == .english { return try englishChange(request, in: text, model: model) }
        if let found = moment(request, in: text) { return found }
        guard let line = try model.write("Texte :\n\(text.prefix(4_000))\n\nDemande : \(request)", system: changeSystem, examples: changeExamples, most: 80, schema: changeSchema) else { return nil }
        if ProcessInfo.processInfo.environment["CHANGE_RAW"] != nil { print("  raw", line) }
        return change(from: line, request: request, text: text)
    }
    static func change(from line: String, request: String, text: String) -> (old: String, new: String)? {
        func said(_ key: String) -> String { (JSON.parseOptional(line)?.get(key)?.stringValue ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " «»\".,")) }
        let old = said("avant")
        var new = said("apres")
        // "Signe Camille et Hugo" adds a name, it takes none away.
        if !old.isEmpty, request.range(of: "\(old) et \(new)", options: .caseInsensitive) != nil { new = "\(old) et \(new)" }
        guard !old.isEmpty, !new.isEmpty, old != new, text.contains(old) else { return nil }
        let known = Set(French.plain(request) + French.plain(old)), own = French.plain(request)
        // At least one word of the request: else it only plays with the text.
        guard French.plain(new).allSatisfy(known.contains), French.plain(new).contains(where: { own.contains($0) && !French.plain(old).contains($0) }) else { return nil }
        return (old, new)
    }

    /// "C'est samedi 16, change le jour", "l'apéro est à 18 h 30": the one day
    /// or hour of the text makes way for the one that was said.
    static func moment(_ request: String, in text: String) -> (old: String, new: String)? {
        let months = PaperNames.months.joined(separator: "|"), options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        // "Au dimanche d'après, le 24" is dimanche 24.
        let request = request.replacingOccurrences(of: "\\b(lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche)(?: (?:d['’]après|suivant|prochain|qui suit))?,? (?:donc |soit )?le (?=\\d{1,2}\\b)", with: "$1 ", options: options)
        let day = "(?<!\\p{L})(?:(?:lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche) )?\\d{1,2}(?:er)?(?: (?:\(months)))?(?!\\d| ?h\\b| ?heures?| ?€| ?euros|e\\b|\\p{L})", hour = "\\b\\d{1,2} ?(?:h|heures?)(?: ?\\d{2})?\\b"
        func all(_ pattern: String, _ text: String) -> [String] {
            var found: [String] = [], from = text.startIndex
            while let hit = text.range(of: pattern, options: options, range: from..<text.endIndex) { found.append(String(text[hit])); from = hit.upperBound }
            return found
        }
        func has(_ pattern: String, _ text: String) -> Bool { text.range(of: pattern, options: options) != nil }
        let hours = all(hour, request), written = all(hour, text)
        if hours.count == 1, written.count == 1, hours[0] != written[0] { return (written[0], hours[0]) }
        // A number alone is no day.
        let isDay = "(?:lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche|\(months))", days = all(day, request).filter { has(isDay, $0) }, dates = all(day, text).filter { has(isDay, $0) }
        guard hours.isEmpty, days.count == 1, dates.count == 1 else { return nil }
        var new = days[0], old = dates[0]
        // "Samedi 16" leaves "janvier" where it is; "le 24" leaves no "dimanche" that may be wrong.
        if !has(months, new), let month = old.range(of: " (?:\(months))$", options: options) { old.removeSubrange(month) }
        if has("^\\d", new), let name = old.range(of: "^\\p{L}+ ", options: options) { new = has("^\\p{L}+ \\d", old) ? new : String(old[name]) + new }
        return old == new ? nil : (old, new)
    }

    /// Something is asked and nothing is ordered.
    public static func onlyAsks(_ request: String) -> Bool { Tongue.current == .english ? English.onlyAsks(request) : asks(request) && Relay.order(request) == nil && Set(French.plain(request)).isDisjoint(with: French.operationVerbs) }

    /// What a question may press on the way to its answer: a link, a line of a
    /// list, "Semaine suivante". Never "Répondre", never a field.
    public static func mayPress(_ element: Element) -> Bool {
        if isHighRisk(element) { return false }
        if ["AXLink", "AXRow", "AXCell", "AXTab", "AXRadioButton", "AXStaticText"].contains(element.role) { return true }
        if Tongue.current == .english, englishMayPress(element) { return true }
        return element.role == "AXButton" && French.plain(element.label).joined(separator: " ").range(of: "\\b(?:suivante?|precedente?|semaine|mois|jour|annee|aujourd hui|afficher?|voir|details?|en savoir plus|plus d infos|next|previous|show|view|more)\\b", options: .regularExpression) != nil
    }

    /// Something is asked that one of the papers may say.
    public static func asks(_ request: String) -> Bool {
        if Tongue.current == .english { return English.asksSomething(request) }
        let said = French.plain(request).joined(separator: " ")
        return request.contains("?") || said.range(of: "\\b(?:combien|quand|quel|quelle|quels|quelles|qui|ou|comment|quoi|est ce que|jusqu a)\\b", options: .regularExpression) != nil
    }

    // MARK: What it is about

    /// What is left of a question about money without the asking: "l'électricité
    /// m'a coûté combien cette année" is about "électricité".
    public static func spentOn(_ request: String) -> String? {
        if Tongue.current == .english { return English.spentOn(request) }
        // "Le plombier, TVA et main d'œuvre comprises": every bill speaks of them.
        let extra = "(?:taxes?|tva|livraison|port|frais de port|main d['’](?:œuvre|oeuvre)|pièces|frais)"
        let request = request.replacingOccurrences(of: "(?:,| avec| y compris| en comptant| plus)(?: la| les| le| l['’])? ?\(extra)(?:(?:,| et)(?: la| les| le| l['’])? ?(?:\(extra)|tout))*(?: compris(?:e|es)?| inclus(?:e|es)?)?(?=\\s*(?:[?.!,]|$))", with: "", options: [.regularExpression, .caseInsensitive])
        let words = French.split(request), kept = words.indices.filter { !nothing.contains(words[$0].plain) && Int(words[$0].plain) == nil }
        guard let first = kept.first, let last = kept.last, last - first <= 4, kept.count <= 3 else { return nil }
        return String(request[words[first].range.lowerBound..<words[last].range.upperBound])
    }
    /// "Toutes les factures" names none of them.
    public static func saysNothing(_ words: String) -> Bool { Tongue.current == .english ? English.saysNothing(words) : French.plain(words).allSatisfy { nothing.contains($0) || Int($0) != nil } }
    private static let nothing = Set("""
        a ai as au aux avec avoir bien budget c ca ce cela ces cet cette suis sommes serai chez combien compte cout coute couter coutent d dans de deja depense depenser depenses des dis dit donne du elle elles en ensemble est et etre eu eus \
        euros facture factures fait faire fais il ils j je l la le les leur m ma me mes moi moins mon montant n ne nous on ou paie paye payer payes pas peu peux plus pour pres quel quelle qu que quoi revenu revient sa se si \
        somme sont sur t ta te tes ton total tout tous toute toutes truc tu un une y additionne addition calcule claque debourse environ grosso modo ici la-dedans dedans dossier papiers documents annee an mois dernier derniere \
        passe passee mis mise mises bout depuis debut janvier fevrier mars avril mai juin juillet aout septembre octobre novembre decembre semaine s ete genre niveau cote question part parti laisse mis lache envoye balance argent sous fric alors
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    /// "Et ils me prennent combien ?" goes on from what was just read: the rest.
    public static func goesOn(_ request: String) -> String? {
        request.range(of: Tongue.current == .english ? "^(?:and|so|but|what about|how about) " : "^et ", options: [.regularExpression, .caseInsensitive]).map { String(request[$0.upperBound...]) }
    }

    /// "Et la fibre ?", after a question about the electricity.
    public static func next(_ request: String) -> String? {
        if Tongue.current == .english { return English.next(request) }
        let said = request.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " ?!.,"))
        guard let hit = said.range(of: "^(?:et|ou|puis)(?: pour| chez| en| dans)? (?:le |la |les |l'|mon |ma |mes |du |des |de la |de l'|au |aux )?", options: [.regularExpression, .caseInsensitive]) else { return nil }
        let rest = String(said[hit.upperBound...])
        return (1...4).contains(French.plain(rest).count) && French.asks(rest + ".") == false ? rest : nil
    }

    /// Whether "et …", said after a paper was read, is still about that paper:
    /// not when it names something the paper never speaks of ("et le garage,
    /// c'est quoi qu'il a changé ?"), nor when it sets several side by side.
    public static func isStillAbout(_ paper: String, _ request: String) -> Bool {
        if Tongue.current == .english { return English.isStillAbout(paper, request) }
        let said = French.plain(request).joined(separator: " ")
        if said.range(of: "\\b(?:lequel|laquelle|lesquels|lesquelles|c est qui l[ea]|qui l[ea]s? (?:plus|moins|mieux|meilleure?)|le mieux|le meilleur|la meilleure|celui qui|celle qui|les (?:deux|trois|quatre))\\b", options: .regularExpression) != nil { return false }
        guard let hit = request.range(of: "^et,? (?:pour |chez |dans |sur )?(?:le |la |les |l['’]|mon |ma |mes |au |du |de la )([^,?]{3,40})(?=,|\\?|$)", options: [.regularExpression, .caseInsensitive]) else { return true }
        let named = French.plain(String(request[hit])).filter { $0.count > 3 && !nothing.contains($0) && !["pour", "chez", "dans"].contains($0) }
        guard !named.isEmpty, named.count <= 3 else { return true }
        let words = Set(French.plain(paper))
        return named.contains { word in words.contains { $0 == word || $0 + "s" == word || $0 == word + "s" } }
    }

    static let aboutSystem = "On te donne une demande faite devant des papiers. Tu réponds par les mots de la demande qui disent de quoi il s'agit : la chose payée, ou le papier dont on parle. Recopiés tels quels, sans article ni date. Si la demande parle de tout, réponds : tout"
    static let aboutExamples = [
        ("ça m'est revenu à combien le gaz en 2025", "gaz"), ("j'ai laissé combien chez le vétérinaire", "vétérinaire"), ("on a dépensé combien en tout", "tout"),
        ("il finit quand mon contrat de travail", "contrat de travail"), ("tu peux me sortir l'attestation de la mutuelle", "attestation de la mutuelle"),
        ("remplis ça avec ma dernière facture d'eau", "dernière facture d'eau"), ("c'est combien ma franchise, regarde dans mon contrat auto", "contrat auto"), ("complète la page avec mes papiers", "tout"), ("mets-moi tout ça au propre dans un tableau", "tout"),
        ("la garantie du frigo dure combien de temps", "garantie du frigo"),
    ]

    /// Only words that were said; nil when it is about all of them.
    public static func about(_ request: String, model: any ChoosingModel) throws -> String? {
        guard let told = try model.write(request, system: Tongue.say(aboutSystem, English.aboutSystem), examples: Tongue.current == .english ? English.aboutExamples : aboutExamples, most: 24)?.trimmingCharacters(in: CharacterSet(charactersIn: " .\"«»\n")), !told.isEmpty else { return nil }
        if Tongue.current == .english { return English.about(told: told, request) }
        let wanted = French.plain(told).filter { !["le", "la", "les", "l", "un", "une", "des", "mon", "ma", "mes", "de", "du", "d"].contains($0) }, said = French.plain(request)
        guard !wanted.isEmpty, wanted != ["tout"], wanted.allSatisfy(said.contains) else { return nil }
        // "Papiers", "documents": all of them.
        if Set(wanted).isSubset(of: ["papiers", "papier", "documents", "document", "fichiers", "fichier", "factures", "facture", "dossier", "tickets", "ici", "tout", "ca", "annee"]) { return nil }
        return told.replacingOccurrences(of: "^(?:le |la |les |l['’]|mon |ma |mes |un |une |des |du |de la |de l['’]|de |d['’])", with: "", options: [.regularExpression, .caseInsensitive])
    }

    /// "Cette année", "en mars", "2025".
    public static func when(_ request: String, now: Date = Date()) -> Pile.When? {
        if Tongue.current == .english { return English.when(request, now: now) }
        let said = French.plain(request).joined(separator: " ")
        let months = PaperNames.months.map(French.fold).joined(separator: "|")
        guard said.range(of: "\\b(?:20\\d\\d|cette annee|l an dernier|l annee derniere|l an passe|ce mois|le mois dernier|(?:en|de|d|depuis|au mois de|au mois d) (?:\(months)))\\b", options: .regularExpression) != nil else { return nil }
        return Pile.when(said, now)
    }

    /// Which end of the pile: the most, the least, the latest or the oldest.
    public enum End: Sendable, Equatable { case most, least, latest, oldest }
    public static func end(_ request: String) -> End {
        if Tongue.current == .english { return English.end(request) }
        let said = French.plain(request).joined(separator: " ")
        func has(_ pattern: String) -> Bool { said.range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil }
        if has("plus ancien(?:ne)?|plus vieux|plus vieille|premiere?|date le plus") { return .oldest }
        if has("dernier|derniere|plus recente?|vient d arriver") { return .latest }
        if has("moins|plus petite?|plus basse?|minimum|donne") { return .least }
        return .most
    }
}

extension Pile {
    /// Of quotes and not of bills: a request, or the name of a folder.
    public static func speaksOfQuotes(_ text: String) -> Bool {
        text.lowercased().contains("devis") || Tongue.current == .english && English.has(text, English.quoteWords)
    }

    /// Asked about what the comparison says anyway.
    public static func compares(_ request: String) -> Bool {
        if Tongue.current == .english { return English.compares(request) }
        return French.plain(request).joined(separator: " ").range(of: "\\b(?:compar\\w*|cher|chere|chers|prix|coute\\w*|tarif|rapide|vite|delai|temps|longtemps|garanti\\w*|ecart|difference|choisi\\w*|prends?|prendre|mieux|meilleur\\w*|interessant\\w*|cote a cote)\\b", options: .regularExpression) != nil
    }

    /// "22 avril 2026", as the paper is dated.
    public static func dated(_ text: String) -> String? { Tongue.current == .english ? English.dated(text) : day(in: text).map { "\($0.day == 1 ? "1er" : "\($0.day)") \(PaperNames.months[$0.month - 1]) \($0.year)" } }

    /// "La plus chère : Garage Perrin, 412 €, le 22 avril 2026 (« garage.pdf »)."
    public static func extreme(_ entries: [Entry], _ end: ToolPick.End) -> String? {
        if Tongue.current == .english { return English.extreme(entries, end) }
        let priced = entries.filter { $0.cents != nil }, dated = entries.filter { $0.day != nil }
        let one: Entry? = switch end {
        case .most: priced.max { $0.cents! < $1.cents! }
        case .least: priced.min { $0.cents! < $1.cents! }
        case .latest: dated.max { $0.day! < $1.day! }
        case .oldest: dated.min { $0.day! < $1.day! }
        }
        guard let one else { return nil }
        let name = switch end { case .most: "La plus chère"; case .least: "La moins chère"; case .latest: "La plus récente"; case .oldest: "La plus ancienne" }
        let day = one.day.map { ", le \($0.day == 1 ? "1er" : "\($0.day)") \(PaperNames.months[$0.month - 1]) \($0.year)" } ?? ""
        return "\(name) : \(one.from)\(one.cents.map { ", " + one.coin.write($0) } ?? "")\(day) (« \(one.url.lastPathComponent) »)."
    }
}

// MARK: The bench

public func benchRoute(split: String, verbose: Bool) throws {
    struct File: Decodable { struct Case: Decodable { var place: String, text: String, tool: String, title: String?, tabs: [String]? }; struct Change: Decodable { var text: String, ask: String, old: String, new: String }; var requests: [Case]; var changes: [Change]? }
    let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: benchFolder().appendingPathComponent("aiguillage-\(split).json")))
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { throw SkyfallError("d1 is needed") }
    var right = 0, wrong = 0, missed = 0, false_ = 0, times: [Double] = []
    for one in file.requests {
        guard let place = ToolPick.Place(rawValue: one.place) else { continue }
        let began = DispatchTime.now(), found = try ToolPick.pick(one.text, in: place, title: one.title, tabs: one.tabs ?? [], model: model)
        times.append(elapsedMsPublic(began))
        let got = found?.tool.rawValue ?? "none"
        if got == one.tool { right += 1 } else if one.tool == "none" { false_ += 1 } else if got == "none" { missed += 1 } else { wrong += 1 }
        if verbose || got != one.tool, split != "final" || verbose { print(got == one.tool ? "ok " : "NO ", one.place, "|", one.text, "|", got, String(format: "%.2f", found?.p ?? 0), "| wanted", one.tool, "| about", try found.flatMap { _ in try ToolPick.about(one.text, model: model) } ?? "-") }
    }
    if let changes = file.changes {
        var done = 0
        for one in changes {
            let found = try ToolPick.change(one.ask, in: one.text, model: model)
            let made = found.map { one.text.replacingOccurrences(of: $0.old, with: $0.new) }, isRight = made == one.text.replacingOccurrences(of: one.old, with: one.new)
            if isRight { done += 1 } else { print("NO change |", one.ask, "|", found.map { "\($0.old) => \($0.new)" } ?? "nothing") }
        }
        print("changes in a text: \(done)/\(changes.count)")
    }
    print("aiguillage-\(split): \(right)/\(file.requests.count) right; \(missed) missed, \(wrong) other tool, \(false_) taken for a tool; median \(Int(times.sorted()[times.count / 2])) ms")
}
