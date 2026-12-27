import Foundation

// ---------------------------------------------------------------------------
// Pile: many papers read at once
//
// "Fais un tableau de toutes ces factures", "combien j'ai payé d'électricité
// cette année ?", "compare ces devis". d1 says which papers are meant and what
// they are for, LFM3 who they are from. Dates, amounts, sums and comparisons
// are read and made in code: a wrong figure in a total is worse than none.
// ---------------------------------------------------------------------------

public enum Pile {
    public enum Kind: Equatable, Sendable { case bills, quotes }

    /// "Cette année", "en octobre", "en 2025".
    public struct When: Equatable, Sendable {
        public var year: Int, month: Int?
        /// "Since March": that month and all after it.
        public var isSince = false
        public init(year: Int, month: Int? = nil, isSince: Bool = false) { (self.year, self.month, self.isSince) = (year, month, isSince) }
        func holds(_ day: Day) -> Bool { isSince ? (day.year, day.month) >= (year, month ?? 1) : day.year == year && (month == nil || day.month == month) }
        public var said: String { Tongue.current == .english ? (isSince ? "since " : "in ") + (month.map { English.months[$0 - 1].capitalized + " " } ?? "") + String(year) : (month.map { "en \(PaperNames.months[$0 - 1]) " } ?? "en ") + String(year) }
    }

    public struct Day: Equatable, Comparable, Sendable {
        public var year: Int, month: Int, day: Int
        public var written: String { String(format: "%02d/%02d/%04d", day, month, year) }
        public static func < (a: Day, b: Day) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }
    }

    public enum Wish: Equatable, Sendable {
        case table(Kind, about: String?, when: When?, app: String)
        case total(about: String?, when: When?)
        case compare
        case extreme(ToolPick.End, about: String?, when: When?)
        public var kind: Kind { switch self { case .table(let kind, _, _, _): kind; case .total, .extreme: .bills; case .compare: .quotes } }
        public var about: String? { switch self { case .table(_, let about, _, _), .total(let about, _), .extreme(_, let about, _): about; case .compare: nil } }
        public var when: When? { switch self { case .table(_, _, let when, _), .total(_, let when), .extreme(_, _, let when): when; case .compare: nil } }
    }

    /// One paper of the pile.
    public struct Entry: Equatable, Sendable {
        public var url: URL, from: String, sort: String, day: Day?, cents: Int?
        /// For a quote: "3 semaines", "10 ans".
        public var time: String?, warranty: String?
        /// Its money: "£", "$", "€".
        public var coin = Coin.euro
    }

    /// The one of the quotes that was meant: "le moins cher", "le plus rapide".
    public static func chosen(_ entries: [Entry], _ request: String) -> Entry? {
        guard let least = OneByOne.wantsLeast(request) else { return nil }
        let said = French.plain(request).joined(separator: " ")
        func has(_ pattern: String) -> Bool { said.range(of: "\\b(?:\(pattern))", options: .regularExpression) != nil }
        let values = entries.map { entry -> Double? in
            if has("garanti") || Tongue.current == .english && English.has(request, "guarante\\w*|warrant\\w*|cover\\w*") { return entry.warranty.flatMap { OneByOne.measure($0)?.value } }
            if has("cher|chere") || Tongue.current == .english && English.has(request, "cheap\\w*|\\w*expensive|dear\\w*|price\\w*|costs?|lowest|highest") { return entry.cents.map(Double.init) }
            return entry.time.flatMap { OneByOne.measure($0)?.value }
        }
        guard values.allSatisfy({ $0 != nil }), let best = least ? values.compactMap({ $0 }).min() : values.compactMap({ $0 }).max(), values.filter({ $0 == best }).count == 1 else { return nil }
        return values.firstIndex(of: best).map { entries[$0] }
    }

    // MARK: What was asked

    private static let bills = "(?:factures?|tickets?(?: de caisse)?|recus?|justificatifs? d achat|depenses|notes? de frais)"
    private static let quotes = "(?:devis|propositions? de prix|offres? de prix)"
    private static let months = PaperNames.months.map(French.fold).joined(separator: "|")
    private static let period = "(?:(?:(?:de|d|en|sur|pour|depuis le debut de) )?(?:cette annee|l annee(?: en cours)?|annee|20\\d\\d|l an dernier|l annee derniere|ce mois(?: ci)?|le mois dernier|(?:\(months))(?: 20\\d\\d)?))"
    private static let whose = "(?:(?:de |d )?(?:toutes?|tous|l ensemble de)? ?(?:ces|mes|les|nos|des|de|d)?(?: (?:deux|trois|quatre|cinq|six|\\d+))? )"

    /// `now`: what "cette année" means.
    public static func read(_ request: String, now: Date = Date()) -> Wish? {
        if Tongue.current == .english { return English.pileWish(request, now: now) }
        let said = withoutPoliteEnding(withoutPoliteOpening(request)), words = French.split(said), plain = words.map(\.plain).joined(separator: " ")
        func groups(_ pattern: String) -> [String?]? { Daily.groups(pattern, plain) }
        // As it was said, with its accents.
        func exact(_ found: String?) -> String? {
            guard let found, !found.isEmpty else { return nil }
            let wanted = found.split(separator: " ").map(String.init)
            guard let at = words.indices.first(where: { $0 + wanted.count <= words.count && words[$0..<($0 + wanted.count)].map(\.plain) == wanted }) else { return found }
            return String(said[words[at].range.lowerBound..<words[at + wanted.count - 1].range.upperBound])
        }
        let about = "(?: (?:(?:de|d|du|des|en|pour|chez|a|au) )?(?:la |le |l |les |mon |ma |mes )?((?!(?:de|d|du|des|en|pour|chez|a|au|la|le|l|les|mon|ma|mes|cette|ce|annee|mois|dossier|tout|total|dans|sur|avec|et|par|ici|\(months)|20\\d\\d)\\b)[a-z0-9]+(?: (?!(?:cette|ce|dans|sur|avec|et|par|en|depuis|l an|l annee|le mois|de 20\\d\\d|\(months)|20\\d\\d)\\b)[a-z0-9]+){0,3}))?"
        let end = "(?: (\(period)))?(?: (?:avec|et|dans|sur|en|par|du dossier|de ce dossier|au total|ici|puis) ?.*)?"
        let make = "(?:fais|fait|faire|cree|creer|prepare|preparer|dresse|dresser|mets|met|mettre|liste|lister|range|ranger|rassemble|rassembler|regroupe|regrouper|recapitule|recapituler|resume|resumer|note|noter|sors|genere|construis|rentre|saisis|recopie)(?: moi)?"
        let sheet = "(?:(?:un|le|une) )?(?:petit )?(?:tableau|tableur|recapitulatif|recap|feuille de calcul|fichier (?:excel|numbers))(?: (?:numbers|excel|comparatif|recapitulatif))*"
        let app = plain.range(of: "\\bexcel\\b", options: .regularExpression) != nil ? "Excel" : "Numbers"
        // "… sur cette page" is about what is shown, see PageTable.
        guard plain.range(of: "\\b(?:page|site|mail|onglets?|image|photo)\\b", options: .regularExpression) == nil else { return nil }

        for (kind, noun) in [(Kind.bills, bills), (.quotes, quotes)] {
            if let hit = groups("\(make) \(sheet)(?: avec)? \(whose)\(noun)\(about)\(end)") { return .table(kind, about: exact(hit[1]), when: when(hit[2], now), app: app) }
            if let hit = groups("(?:\(make)|compare|comparer) \(whose)\(noun)\(about)(?: (\(period)))? (?:dans|en|sous forme de) (?:\(sheet)|numbers|excel)(?: .*)?") { return .table(kind, about: exact(hit[1]), when: when(hit[2], now), app: app) }
        }
        let did = "(?:est ce que )?(?:j ai|on a|ai je|a t on|nous avons|avons nous)(?: deja)? (?:paye|depense|debourse|claque)"
        if let hit = groups("combien \(did)(?: au total| en tout)?\(about)(?: (\(period)))?(?: au total| en tout)?") { return .total(about: exact(hit[1]), when: when(hit[2], now)) }
        if let hit = groups("\(did) combien\(about)(?: (\(period)))?(?: au total| en tout)?") { return .total(about: exact(hit[1]), when: when(hit[2], now)) }
        let sum = "(?:(?:fais|fait|calcule|donne|dis|quel est|c est quoi)(?: moi)? (?:le |la )?(?:total|somme|montant total)|additionne(?:r)?|combien (?:font|fait|coutent)(?: en tout| au total)?|ca fait combien(?: en tout| au total)?)"
        if let hit = groups("\(sum) \(whose)\(bills)\(about)(?: (\(period)))?(?: au total| en tout)?") { return .total(about: exact(hit[1]), when: when(hit[2], now)) }
        if groups("(?:compare|comparer|compares)(?: moi)? \(whose)\(quotes)(?: .*)?") != nil { return .compare }
        if groups("(?:c est quoi |dis moi |)(?:quel|lequel)(?: est)?(?: le)?(?: \(quotes))? (?:est )?(?:le )?(?:moins cher|meilleur|plus interessant|plus avantageux|plus rapide)(?: \(whose)\(quotes))?") != nil, plain.range(of: "\\b\(quotes)\\b", options: .regularExpression) != nil { return .compare }
        return nil
    }

    static func when(_ said: String?, _ now: Date) -> When? {
        guard let said else { return nil }
        let today = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: now), year = today.year ?? 2026, month = today.month ?? 1
        let written = said.range(of: "20\\d\\d", options: .regularExpression).flatMap { Int(said[$0]) }
        if let named = PaperNames.months.map(French.fold).firstIndex(where: { said.split(separator: " ").contains(Substring($0)) }) {
            // "En novembre", said in March, is last year's.
            return When(year: written ?? (named + 1 > month ? year - 1 : year), month: named + 1)
        }
        if let written { return When(year: written, month: nil) }
        if said.contains("mois dernier") { return month == 1 ? When(year: year - 1, month: 12) : When(year: year, month: month - 1) }
        if said.contains("ce mois") { return When(year: year, month: month) }
        return When(year: said.contains("derni") ? year - 1 : year, month: nil)
    }

    // MARK: Which papers, and what for

    static let kinds = [
        "An invoice, a bill or a receipt: something bought, a service done, a subscription or a premium, with the price that is due or was paid",
        "A quote or an estimate for work that is not agreed yet",
        "A payslip",
        "A bank statement, savings or taxes",
        "Care that was reimbursed",
        "A contract, a lease, a warranty or a certificate",
        "The confirmation of a booking",
    ]
    static var sorts: [(name: String, means: String)] { Tongue.current == .english ? English.sorts : frenchSorts }
    static let frenchSorts: [(name: String, means: String)] = [
        ("Énergie", "Electricity, gas, heating fuel"), ("Eau", "Water"), ("Internet et téléphone", "Internet, a phone plan"), ("Assurance", "Insurance"),
        ("Santé", "A doctor, a dentist, a pharmacy, glasses"), ("Animaux", "A vet, a pet"),
        ("Maison", "A plumber, an electrician, heating repairs, work done at home, tools, furniture, an appliance such as a washing machine, the garden"), ("Transport", "A car, a garage, fuel, a train, a plane"),
        ("Courses et restaurants", "Food, a bakery, a supermarket, a restaurant"), ("Enfants", "Child care, school"), ("Loisirs", "Books, games, sport, a show"),
    ]
    static let threshold = 0.5

    /// What one paper is; nil when it is none of those that were meant.
    public static func entry(_ paper: Paper, _ kind: Kind, about: String?, model: any ChoosingModel) throws -> Entry? {
        guard paper.text.count >= 20 else { return nil }
        let start = String(paper.text.prefix(1_500)), isEnglish = English.isPaper(paper.text)
        let picked = try model.ranks([("What is this paper?", kinds, "Something else"), ("What is it for?", sorts.map { "\($0.name): \($0.means)" }, "None of these")], about: "Text of a paper, in \(isEnglish ? "English" : "French"):\n\(start)")
        guard isKind(kind, start, picked[0].options) else { return nil }
        if let about, try !isFor(about, paper: start, sort: picked[1].options, model: model) { return nil }
        let best = picked[1].options.indices.max { picked[1].options[$0] < picked[1].options[$1] } ?? 0
        let from = try model.issuer(of: start) ?? title(start)
        let amount = amount(in: paper.text)
        return Entry(url: paper.url, from: from, sort: picked[1].options[best] >= 0.25 ? sorts[best].name : Tongue.say("Autre", "Other"), day: day(in: paper.text), cents: amount, time: kind == .quotes ? length(in: paper.text, of: work) : nil, warranty: kind == .quotes ? length(in: paper.text, of: "garanti") : nil, coin: Coin.of(paper.text))
    }

    /// A paper that calls itself a quote is one: d1 takes many for bills.
    static func isKind(_ kind: Kind, _ text: String, _ p: [Double]) -> Bool {
        if English.isPaper(text) { return English.isKind(kind, text, p) }
        let top = French.plain(String(text.prefix(320))).joined(separator: " ")
        func has(_ pattern: String) -> Bool { top.range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil }
        let bill = has("factures?|ticket de caisse|recu de paiement|note d honoraires|avis d echeance|justificatif d achat"), quote = has("devis|proposition de prix|offre de prix|offre commerciale")
        // Something else altogether that only speaks of one.
        if bill != quote, p[2...].allSatisfy({ $0 < 0.8 }) { return (kind == .bills) == bill }
        return p[kind == .bills ? 0 : 1] >= threshold
    }

    /// "Électricité" said of a bill; its own words settle it when they can.
    static func isFor(_ about: String, paper: String, sort: [Double], model: any ChoosingModel) throws -> Bool {
        if Tongue.current == .english { return try English.isFor(about, paper: paper, sort: sort, model: model) }
        // "Dentiste plus lunettes": the one or the other.
        let several = about.replacingOccurrences(of: ",? (?:plus|et|avec) (?:le |la |les |l'|mes |mon |ma )?|, ", with: "|", options: [.regularExpression, .caseInsensitive]).split(separator: "|").map(String.init)
        if several.count > 1 { return try several.contains { try isFor($0, paper: paper, sort: sort, model: model) } }
        let words = French.plain(about).filter { $0.count > 2 }, text = Set(French.plain(paper))
        // A plumber's bill speaks of water too: "l'eau" is what comes from the tap.
        let supply = ["eau": "Eau", "electricite": "Énergie", "gaz": "Énergie", "elec": "Énergie"], names = sorts.map(\.name)
        if words.count == 1, let own = words.first.flatMap({ supply[$0] }).flatMap({ names.firstIndex(of: $0) }), sort.indices.contains(own),
            let best = names.indices.filter({ sort.indices.contains($0) }).max(by: { sort[$0] < sort[$1] }), best != own, sort[own] < 0.4 { return false }
        if !words.isEmpty, words.allSatisfy({ word in text.contains { $0 == word || $0 + "s" == word || $0 == word + "s" } }) { return true }
        return try model.sure(["Is this paper a bill for this: \"\(about)\"?"], about: "Text of a paper, in \(English.isPaper(paper) ? "English" : "French"):\n\(paper)")[0] >= threshold
    }

    static let issuerSystem = "On te donne le texte d'une facture, d'un ticket ou d'un devis. Tu réponds par le nom de l'entreprise, du magasin ou de l'artisan qui l'a fait, recopié tel quel. Jamais le nom du client. Ce nom seul, sans phrase."
    static let issuerExamples = [
        ("FACTURE n° 118\nLe 6 mai 2025\nClient : M. Karim Benali, 17 avenue du Lac\nGarage Perrin, 5 rue Haute, 35000 Rennes\nVidange 89,00 €", "Garage Perrin"),
        ("BOUTIQUE LUMEO\nTicket 4410\n2 AMPOULES 9,80\nTOTAL 9,80", "BOUTIQUE LUMEO"),
        ("Votre devis du 3 mars\nMme Rose Amiel\nPose de parquet\nÉtabli par Parquets Vidal et fils", "Parquets Vidal et fils"),
    ]
    /// Only a name that stands in the paper.
    static func issuer(_ said: String, in text: String) -> String? {
        let name = (said.components(separatedBy: "</think>").last ?? said).trimmingCharacters(in: CharacterSet(charactersIn: " \n.,;:«»\"")).components(separatedBy: "\n")[0]
        guard (2...160).contains(name.count), name.contains(where: \.isLetter), French.plain(text).joined(separator: " ").contains(French.plain(name).joined(separator: " ")) else { return nil }
        return English.isPaper(text) ? English.calm(English.alone(name)) : calm(alone(name))
    }
    /// PDFs give several lines as one: "Garage Perrin Facture n° 1180".
    private static func alone(_ name: String) -> String {
        guard let cut = name.range(of: "(?<=\\p{L}\\p{L})[ ,-]+(?:(?:votre |notre )?(?:facture|devis|offre commerciale|ticket|certificat|reçu|note d|avis d|proposition)\\b|(?:services? d|artisan |tél|siret|n°|le \\d|date\\b|client\\b)|\\d{1,4}(?: bis| ter)?,? (?:rue|avenue|quai|place|boulevard|allée|impasse|chemin|route|cours)\\b|\\d{3,}).*$", options: [.regularExpression, .caseInsensitive]) else { return String(name.prefix(48)) }
        return String(name[..<cut.lowerBound].prefix(48))
    }
    static func title(_ text: String) -> String {
        English.isPaper(text) ? English.title(text) : calm(text.split(separator: "\n").map(String.init).first { $0.filter(\.isLetter).count >= 4 && French.fold($0).range(of: "^(?:facture|ticket|recu|devis|votre|client|date|n°)", options: .regularExpression) == nil }.map(alone) ?? "")
    }
    /// "GARAGE PERRIN" shouts.
    private static func calm(_ name: String) -> String {
        guard name.count > 5, name == name.uppercased() else { return name }
        return name.lowercased().split(separator: " ").enumerated().map { $0.offset > 0 && ["de", "du", "des", "la", "le", "les", "et", "d", "à", "au", "aux"].contains(String($0.element)) ? String($0.element) : $0.element.prefix(1).uppercased() + $0.element.dropFirst() }.joined(separator: " ")
    }

    // MARK: Figures

    private static let money = try! NSRegularExpression(pattern: "(?<![\\d.,/])(-?\\d{1,3}(?:[ \u{A0}\u{202F}.]\\d{3})+|-?\\d+)(?:,(\\d{2})|\\.(\\d{2}))?(?![\\d,.]*\\d)([ \u{A0}\u{202F}]?(?:€|EUR|euros?)(?!\\p{L}))?")

    /// The amounts of a line, in cents, each with the words it goes with: PDFs
    /// often give several lines as one. Without a sign, only "12,50".
    static func amounts(_ line: String) -> [(cents: Int, words: String)] {
        let hits = money.matches(in: line, range: NSRange(line.startIndex..., in: line)).filter { hit in [2, 3, 4].contains { hit.range(at: $0).location != NSNotFound } }
        var from = line.startIndex, last = "", found: [(cents: Int, words: String)] = []
        for (index, hit) in hits.enumerated() {
            func part(_ index: Int) -> String? { Range(hit.range(at: index), in: line).map { String(line[$0]) } }
            guard let range = Range(hit.range, in: line), let whole = part(1).flatMap({ Int($0.filter { $0.isNumber || $0 == "-" }) }) else { continue }
            let rest = Int(part(2) ?? part(3) ?? "0") ?? 0
            var words = String(line[from..<range.lowerBound])
            // "8 420,00 € TTC", "164,00 € à payer avant le 31".
            if index == hits.count - 1 || line[range.upperBound...].range(of: "^ ?TTC\\b", options: .regularExpression) != nil { words += " " + line[range.upperBound...].split(separator: " ").prefix(3).joined(separator: " ") }
            // "Total 100,00 20,00 120,00": the word goes for all three.
            if words.contains(where: \.isLetter) { last = words } else { words = last }
            found.append((whole * 100 + (part(1)?.hasPrefix("-") == true ? -rest : rest), words))
            from = range.upperBound
        }
        return found
    }

    /// How much a line looks like the one that says what is paid in all.
    static func weight(_ line: String) -> Int {
        let said = " " + French.plain(line).joined(separator: " ").replacingOccurrences(of: "t t c", with: "ttc") + " "
        func has(_ pattern: String) -> Bool { said.range(of: " (?:\(pattern)) ", options: .regularExpression) != nil }
        let isWhole = has("ttc|toutes taxes comprises")
        if !isWhole, has("ht|h t|hors taxes?|tva|taxes?|sous total|acompte|caution|remise|solde|avoir|eco participation|dont|rendu|especes|avance") { return 0 }
        if has("reste|restant|mensualites?|en \\d fois|acompte|par mois") { return 1 }
        if isWhole, has("total|net|montant|prix|a payer|a regler") { return 9 }
        if has("net a payer|total a (?:payer|regler)|montant a (?:payer|regler)|montant total|prix total|total (?:de|de la|de cette|de votre) (?:commande|facture)|total general|total preleve|total facture") { return 8 }
        if isWhole { return 7 }
        if has("total") { return 6 }
        if has("a payer|a regler|montant preleve|montant paye|preleve") { return 5 }
        if has("regle|paye|payee|montant") { return 3 }
        return 0
    }

    /// What the paper says is paid in all; nil when no line says so.
    static func amount(in text: String) -> Int? {
        if English.isPaper(text) { return English.amount(in: text) }
        let lines = text.split(separator: "\n").map(String.init)
        var best: (weight: Int, cents: Int)?
        for (index, line) in lines.enumerated() {
            var found = amounts(line)
            // The label on one line, its figure alone on the next.
            if found.isEmpty, index + 1 < lines.count, !lines[index + 1].contains(where: { $0.isLetter && !"EURO".contains($0.uppercased()) }) { found = amounts(lines[index + 1]).map { ($0.cents, line) } }
            for (cents, words) in found where cents > 0 {
                let weight = weight(words)
                // The last of equals: a bill sums up at its end.
                if weight > 0, weight >= best?.weight ?? 0 { best = (weight, cents) }
            }
        }
        return best?.cents
    }

    private static let dates = try! NSRegularExpression(pattern: "(?<![\\d/.-])(\\d{1,2})(?:er)?(?:[/.-](\\d{1,2})[/.-]|\\s+(\(PaperNames.months.joined(separator: "|")))\\s+)(\\d{4}|\\d{2})(?!\\d)", options: .caseInsensitive)

    /// The day it was made, not that of the payment, the trip or the period.
    static func day(in text: String, now: Date = Date()) -> Day? {
        if English.isPaper(text) { return English.day(in: text, now: now) }
        let year = Calendar(identifier: .gregorian).component(.year, from: now)
        var best: (weight: Int, day: Day)?
        for raw in text.precomposedStringWithCanonicalMapping.split(separator: "\n").map(String.init) {
            for hit in dates.matches(in: raw, range: NSRange(raw.startIndex..., in: raw)) {
                func part(_ index: Int) -> String? { Range(hit.range(at: index), in: raw).map { String(raw[$0]) } }
                guard let day = part(1).flatMap(Int.init), let month = part(2).flatMap(Int.init) ?? part(3).flatMap({ PaperNames.months.firstIndex(of: $0.lowercased()) }).map({ $0 + 1 }),
                    var written = part(4).flatMap(Int.init), (1...31).contains(day), (1...12).contains(month) else { continue }
                if written < 100 { written += 2000 }
                guard written > year - 15, written <= year + 1, let range = Range(hit.range, in: raw) else { continue }
                // What stands before it says what it is the date of.
                let before = " " + French.plain(String(raw[..<range.lowerBound])).suffix(6).joined(separator: " ") + " "
                func has(_ pattern: String) -> Bool { before.range(of: " (?:\(pattern)) ", options: .regularExpression) != nil }
                let weight = has("limite|avant|preleve|prelevement|paiement le|periode|au|jusqu|voyage|depart|arrivee|prochain|prochaine|echeance le|valable|naissance|acompte|verse|livraison|livre") ? 1
                    : has("facture|facturation|editee?|emise?|date|devis|recu|achat|echeance|ticket") ? 4 : 3
                if weight > best?.weight ?? 0 { best = (weight, Day(year: written, month: month, day: day)) }
            }
        }
        return best?.day
    }

    static let work = "delai|duree|chantier|travaux|pose|livraison|livre|fabrication|realis|intervention|prevoi|prevoy|sous"
    /// "3 semaines" of the line that speaks of `what`.
    static func length(in text: String, of what: String) -> String? {
        if English.isPaper(text) { return English.length(in: text, isWarranty: what == "garanti") }
        let sentences = text.replacingOccurrences(of: "[\u{A0}\u{202F}]", with: " ", options: .regularExpression).replacingOccurrences(of: "\\. (?=\\p{Lu})", with: ".\n", options: .regularExpression)
        for line in sentences.split(separator: "\n").map(String.init) {
            var from = line.startIndex
            // Several lines given as one: the words before a length are its own.
            while let found = line.range(of: "\\b\\d+(?:[.,]5)? (?:heures?|jours?(?: ouvrés)?|semaines?|mois|ans?|années?)\\b", options: [.regularExpression, .caseInsensitive], range: from..<line.endIndex) {
                let before = French.fold(String(line[from..<found.lowerBound])), after = French.fold(line[found.upperBound...].split(separator: " ").prefix(4).joined(separator: " "))
                func has(_ pattern: String, _ text: String) -> Bool { text.range(of: "\\b(?:\(pattern))", options: .regularExpression) != nil }
                let words = has("garanti|\(work)|valable|valide", before) ? before : before + " " + after
                if !has("valable|valide|offre|paiement|payable", words), has(what, words), (what == "garanti") == has("garanti", words) { return String(line[found]) }
                from = found.upperBound
            }
        }
        return nil
    }
    static func days(_ length: String?) -> Double? {
        if let known = English.days(length) { return known }
        guard let parts = length?.split(separator: " "), parts.count >= 2, let count = Double(parts[0].replacingOccurrences(of: ",", with: ".")) else { return nil }
        let unit = French.fold(String(parts[1]))
        return count * (unit.hasPrefix("heure") ? 1 / 24 : unit.hasPrefix("jour") ? 1 : unit.hasPrefix("semaine") ? 7 : unit.hasPrefix("mois") ? 30 : 365)
    }

    /// "1 249,90 €", "640 €".
    public static func euros(_ cents: Int, always: Bool = false) -> String {
        let whole = String(abs(cents) / 100), rest = abs(cents) % 100
        let grouped = String(whole.reversed().enumerated().flatMap { $0.offset > 0 && $0.offset % 3 == 0 ? [Character("\u{202F}"), $0.element] : [$0.element] }.reversed())
        return (cents < 0 ? "-" : "") + grouped + (rest > 0 || always ? String(format: ",%02d", rest) : "") + " €"
    }

    // MARK: What comes out of it

    /// Oldest first. The same paper kept twice counts once.
    public static func sorted(_ entries: [(entry: Entry, text: String)], when: When?) -> (entries: [Entry], twice: Int, undated: Int) {
        var seen: Set<String> = [], kept: [Entry] = [], twice = 0, undated = 0
        for (entry, text) in entries {
            guard seen.insert(text).inserted else { twice += 1; continue }
            if let when {
                guard let day = entry.day else { undated += 1; continue }
                guard when.holds(day) else { continue }
            }
            kept.append(entry)
        }
        return (kept.sorted { ($0.day ?? Day(year: 9999, month: 1, day: 1), $0.from) < ($1.day ?? Day(year: 9999, month: 1, day: 1), $1.from) }, twice, undated)
    }

    public static func table(_ entries: [Entry], _ kind: Kind) -> PictureText.Table {
        if Tongue.current == .english { return English.table(entries, kind) }
        func price(_ entry: Entry) -> String { entry.cents.map { entry.coin.write($0, always: true).replacingOccurrences(of: "\u{202F}", with: "") } ?? "" }
        if kind == .quotes {
            let sorted = byPrice(entries)
            var rows = [["Entreprise", "Total TTC", "Délai", "Garantie", "Fichier"]] + sorted.map { [$0.from, price($0), $0.time ?? "", $0.warranty ?? "", $0.url.lastPathComponent] }
            for column in [3, 2] where rows.dropFirst().allSatisfy({ $0[column].isEmpty }) { for index in rows.indices { rows[index].remove(at: column) } }
            return PictureText.Table(rows: rows, unread: sorted.filter { $0.cents == nil }.count)
        }
        let rows = [["Date", "Fournisseur", "Catégorie", "Montant TTC", "Fichier"]] + entries.map { [$0.day?.written ?? "", $0.from, $0.sort, price($0), $0.url.lastPathComponent] }
        return PictureText.Table(rows: rows + [["", "Total", "", entries.allSatisfy { $0.coin == .euro } ? euros(sum(entries), always: true).replacingOccurrences(of: "\u{202F}", with: "") : English.summed(entries), ""]], unread: entries.filter { $0.cents == nil }.count)
    }

    public static func sum(_ entries: [Entry]) -> Int { entries.compactMap(\.cents).reduce(0, +) }
    /// "1 249,90 €", "£84.20 and $31".
    public static func summed(_ entries: [Entry]) -> String { entries.allSatisfy { $0.coin == .euro } ? euros(sum(entries)) : English.summed(entries) }
    private static func byPrice(_ entries: [Entry]) -> [Entry] { entries.sorted { ($0.cents ?? .max, $0.from) < ($1.cents ?? .max, $1.from) } }

    /// "742,18 € en 2026, sur 6 factures", each of them below.
    public static func total(_ entries: [Entry], about: String?, when: When?, twice: Int, undated: Int) -> String {
        if Tongue.current == .english { return English.total(entries, when: when, twice: twice, undated: undated) }
        let priced = entries.filter { $0.cents != nil }, count = priced.count
        var said = "\(summed(priced))\(when.map { " " + $0.said } ?? ""), sur \(count) facture\(count > 1 ? "s" : "") :\n"
        said += priced.prefix(12).map { entry in "\(entry.day?.written ?? "sans date") · \(entry.from) · \(entry.coin.write(entry.cents ?? 0))" }.joined(separator: "\n")
        if count > 12 { said += "\n… et \(count - 12) autre\(count > 13 ? "s" : "")" }
        let unread = entries.filter { $0.cents == nil }
        if !unread.isEmpty { said += "\nMontant introuvable, pas compté : " + unread.prefix(3).map { "« \($0.url.lastPathComponent) »" }.joined(separator: ", ") + "." }
        if undated > 0 { said += "\n\(undated) facture\(undated > 1 ? "s" : "") sans date, pas comptée\(undated > 1 ? "s" : "")." }
        if twice > 0 { said += "\n\(twice) en double, comptée\(twice > 1 ? "s" : "") une fois." }
        return said
    }

    public static func compared(_ entries: [Entry]) -> String {
        if Tongue.current == .english { return English.compared(entries) }
        let sorted = byPrice(entries)
        var said = sorted.map { quote in
            "\(quote.from) : " + [quote.cents.map { quote.coin.write($0) } ?? "prix introuvable", quote.time, quote.warranty.map { "garantie \($0)" }].compactMap { $0 }.joined(separator: ", ")
        }.joined(separator: "\n")
        let priced = sorted.filter { $0.cents != nil }
        if let least = priced.first, let most = priced.last, priced.count > 1, let low = least.cents, let high = most.cents, high > low { said += "\nLe moins cher : \(least.from), \(least.coin.write(high - low)) de moins que \(most.from)." }
        let timed = sorted.compactMap { quote in days(quote.time).map { (quote, $0) } }.sorted { $0.1 < $1.1 }
        if timed.count > 1, timed[0].1 < timed[1].1 { said += "\nLe plus rapide : \(timed[0].0.from), \(timed[0].0.time ?? "")." }
        return said
    }
}

/// Which bills of a folder are taken for "eau" or "ramonage", and why.
public func benchAbout(folder: URL, about: String) throws {
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { throw SkyfallError("no model") }
    _ = try model.ensureReady()
    let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { !$0.lastPathComponent.hasPrefix(".") }.sorted { $0.path < $1.path }
    for paper in Paper.read(files, most: Paper.wholeText) {
        let start = String(paper.text.prefix(1_500)), sort = try model.ranks([("What is it for?", Pile.sorts.map { "\($0.name): \($0.means)" }, "None of these")], about: "Text of a paper, in \(English.isPaper(start) ? "English" : "French"):\n\(start)")[0].options
        let best = sort.indices.sorted { sort[$0] > sort[$1] }.prefix(2).map { "\(Pile.sorts[$0].name) \(String(format: "%.2f", sort[$0]))" }.joined(separator: ", ")
        let p = try model.sure(["Is this paper a bill for this: \"\(about)\"?"], about: "Text of a paper, in \(English.isPaper(start) ? "English" : "French"):\n\(start)")[0]
        print("\(try Pile.isFor(about, paper: start, sort: sort, model: model) ? "TAKEN" : "-    ") \(paper.url.lastPathComponent): p \(String(format: "%.2f", p)), \(best)")
    }
}

/// bench/french/pile.py: which papers were taken, and what was read in them.
public func benchPile(folder: URL, split: String, verbose: Bool) throws {
    struct Truth: Decodable { struct Item: Decodable { var file: String, kind: String, from: String, date: String, amount: Double }; struct Quote: Decodable { var from: String, amount: String, time: String, warranty: String }; var papers: [Item], quotes: [[Quote]] }
    let truth = try JSONDecoder().decode(Truth.self, from: Data(contentsOf: folder.appendingPathComponent("\(split).json")))
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { throw SkyfallError("no model") }
    _ = try model.ensureReady()
    let here = folder.appendingPathComponent(split)
    func same(_ a: String, _ b: String) -> Bool { let (a, b) = (French.plain(a).joined(separator: " "), French.plain(b).joined(separator: " ")); return !a.isEmpty && (a.contains(b) || b.contains(a)) }
    var row = (kept: 0, bills: 0, wrong: 0, from: 0, day: 0, amount: 0), started = DispatchTime.now()
    let papers = Paper.read(truth.papers.map { here.appendingPathComponent($0.file) }, most: Paper.wholeText)
    let read = elapsedMsPublic(started)
    started = DispatchTime.now()
    for (item, paper) in zip(truth.papers, papers) {
        let found = try Pile.entry(paper, .bills, about: nil, model: model)
        guard ["facture", "bill"].contains(item.kind) else { if let found { row.wrong += 1; print("TAKEN \(item.file): \(found.from)") }; continue }
        row.bills += 1
        guard let found else { print("MISSED \(item.file)"); continue }
        let good = (same(found.from, item.from), found.day?.written == item.date, found.cents == Int((item.amount * 100).rounded()))
        (row.kept, row.from, row.day, row.amount) = (row.kept + 1, row.from + (good.0 ? 1 : 0), row.day + (good.1 ? 1 : 0), row.amount + (good.2 ? 1 : 0))
        if verbose || !good.0 || !good.1 || !good.2 { print("\(good.0 && good.1 && good.2 ? "ok" : "WRONG") \(item.file): \(found.from) | \(found.sort) | \(found.day?.written ?? "-") | \(found.cents.map { found.coin.write($0) } ?? "-")   (\(item.from), \(item.date), \(item.amount))") }
    }
    print("\(split): \(row.kept) of \(row.bills) bills taken, \(row.wrong) others with them; issuer \(row.from), day \(row.day), amount \(row.amount). Read in \(Int(read)) ms, understood in \(Int(elapsedMsPublic(started))) ms")
    // The second question about the same folder.
    started = DispatchTime.now()
    let again = Paper.read(truth.papers.map { here.appendingPathComponent($0.file) }, most: Paper.wholeText)
    let reread = elapsedMsPublic(started)
    let taken = try again.compactMap { try Pile.entry($0, .bills, about: nil, model: model) }.count
    print("\(split), asked again: \(taken) bills taken. Read in \(Int(reread)) ms, all of it in \(Int(elapsedMsPublic(started))) ms")
    var right = 0, all = 0
    for (number, group) in truth.quotes.enumerated() {
        let papers = Paper.read(group.indices.map { index in
            let name = here.appendingPathComponent("devis \(number + 1)/devis \(index + 1)")
            return ["pdf", "jpg", "png"].map(name.appendingPathExtension).first { FileManager.default.fileExists(atPath: $0.path) } ?? name.appendingPathExtension("pdf")
        }, most: Paper.wholeText)
        var found: [Pile.Entry] = []
        for (wanted, paper) in zip(group, papers) {
            all += 4
            guard let quote = try Pile.entry(paper, .quotes, about: nil, model: model) else { print("MISSED \(wanted.from)"); continue }
            found.append(quote)
            let price = quote.cents.map { quote.coin.write($0, always: true).replacingOccurrences(of: "\u{202F}", with: " ") } ?? ""
            let good = [same(quote.from, wanted.from), price == wanted.amount, quote.time ?? "" == wanted.time, quote.warranty ?? "" == wanted.warranty]
            right += good.filter { $0 }.count
            if good.contains(false) { print("WRONG \(wanted): \(quote.from) | \(price) | \(quote.time ?? "-") | \(quote.warranty ?? "-")") }
        }
        if verbose { print(Pile.compared(found)) }
    }
    print("\(split) quotes: \(right) of \(all) right")
}
