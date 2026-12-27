import ApplicationServices
import Foundation

// ---------------------------------------------------------------------------
// Lookup: "cherche le prix de chaque jeu sur Vinted", in front of a table
//
// One search per line, in the browser, each page read whole. On a shop the
// figures come from every offer that has the name of the line in its title, by
// code. In the encyclopaedia LFM3 copies what was asked from the article, and
// what does not stand there letter for letter is left out. The table of the
// person is never changed: a copy with the new columns opens beside it.
// ---------------------------------------------------------------------------

public enum Lookup {
    public enum Site: String, Sendable, CaseIterable {
        case vinted, amazon, wikipedia
        public var name: String { switch self { case .vinted: "Vinted"; case .amazon: "Amazon"; case .wikipedia: Tongue.say("Wikipédia", "Wikipedia") } }
        public var isShop: Bool { self != .wikipedia }
        public func address(of query: String) -> String? { KnownSite(rawValue: rawValue)?.address(of: query) }
    }
    public struct Wish: Equatable, Sendable {
        public var site: Site
        /// What to find, as it was said: "Réalisateur", "Année de sortie".
        public var wanted: [String]
        public var app: String
    }

    // MARK: What is asked

    public static func read(_ request: String) -> Wish? {
        let asked = withoutPoliteEnding(withoutPoliteOpening(request)), said = French.plain(asked).joined(separator: " ")
        func has(_ pattern: String) -> Bool { said.range(of: pattern, options: .regularExpression) != nil }
        guard let site = Site.allCases.first(where: { has("\\b(?:sur|dans|de|depuis|d apres|via|on|from|in|with) \($0.rawValue)\\b") }),
            has("\\b(?:chaque|chacune?|chacuns|tous|toutes|toute la liste|(?:ce|mon|le|cette|ma|la) (?:tableau|liste|feuille)|ces lignes|each|every|all of (?:them|these)|(?:this|my|the) (?:table|list|sheet)|these rows)\\b"),
            has("^(?:et |and )?(?:cherche|chercher|recherche|trouve|trouver|releve|relever|note|noter|regarde|regarder|complete|completer|remplis|remplir|ajoute|ajouter|va|donne|dis|combien|a combien|find|look|search|get|complete|fill|add|check|note|how much|tell)\\b") else { return nil }
        let app = has("\\bexcel\\b") ? "Excel" : "Numbers"
        return Wish(site: site, wanted: site.isShop ? [] : wanted(asked), app: app)
    }

    /// "complète ce tableau avec le réalisateur et la durée, sur Wikipédia"
    static func wanted(_ request: String) -> [String] {
        let text = request.replacingOccurrences(of: "\u{2019}", with: "'"), options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        let site = ",? *(?:sur|dans|de|depuis|d'après|via|avec|on|from|in|using) +(?:wikip[ée]dia)\\b", each = "(?:chaque|chacune?|tous|toutes|ces|ce|mon|ma|each|every|all|these|the|this|my)\\b"
        let whole = text.replacingOccurrences(of: site, with: "", options: options).trimmingCharacters(in: CharacterSet(charactersIn: " .?!,"))
        func after(_ pattern: String) -> String? { whole.range(of: pattern, options: options).map { String(whole[$0.upperBound...]) } }
        func between(_ start: String, _ end: String) -> String? {
            guard let first = whole.range(of: start, options: options), let last = whole.range(of: end, options: options, range: first.upperBound..<whole.endIndex) else { return nil }
            return String(whole[first.upperBound..<last.lowerBound])
        }
        // "cherche chaque film et note l'année", "complète ce tableau avec …", "trouve l'année de chaque film".
        let words = after("\\b(?:et|puis|and|then) +(?:note|relève|ajoute|donne-moi|écris|mets|trouve|get|add|write(?: down)?|find|give me) +") ?? after("\\b(?:tableau|liste|feuille|table|list|sheet)\\b *(?:avec|with|by adding|en ajoutant) +")
            ?? between("^(?:et |and )?\\S+(?:-moi)?(?: me| up| for)? +", " +(?:de|du|des|pour|of|for) +\(each)") ?? ""
        return words.components(separatedBy: CharacterSet(charactersIn: ",;")).flatMap { $0.replacingOccurrences(of: " +(?:et|and|&) +", with: ";", options: options).components(separatedBy: ";") }.compactMap { part in
            // "La monnaie de chaque pays" is "la monnaie".
            let bare = part.replacingOccurrences(of: " +(?:de|du|des|pour|of|for) +\(each).*$", with: "", options: options).trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: "^(?:(?:le|la|les|leur|leurs|son|sa|ses|un|une|the|its|their|a|an) +|l')", with: "", options: options).trimmingCharacters(in: .whitespaces)
            return bare.count < 2 || bare.count > 40 ? nil : bare.prefix(1).uppercased() + bare.dropFirst()
        }
    }

    // MARK: The lines

    public struct Line: Equatable, Sendable {
        /// As the table names it, what an offer has to say to be it, and what is
        /// typed: "Azul" is a game here, and a colour in half of the world.
        public var name: String, query: String, cells: [String], search: String
    }
    public struct Plan: Equatable, Sendable {
        public var head: [String]?
        public var lines: [Line]
        /// "film", when the head of the column says it: "Avatar" is many things.
        public var kind: String?
    }

    private static let names = "titres?|noms?|objets?|articles?|livres?|films?|jeux?|series?|albums?|produits?|modeles?|villes?|pays|personnes?|auteurs?|artistes?|plantes?|animaux|animal|monuments?|entreprises?|names?|titles?|items?|books?|movies?|games?|shows?|products?|models?|cit(?:y|ies)|countr(?:y|ies)|people|things?|quoi|designation"

    /// Which column says what each line is, and what to type for it.
    public static func plan(_ table: [[String]], on site: Site) -> Plan? {
        // Numbers gives every table more columns than are used.
        let used = (table.flatMap { row in row.indices.filter { !row[$0].trimmingCharacters(in: .whitespaces).isEmpty } }.max() ?? -1) + 1
        let table = table.map { Array($0.prefix(used)) }
        guard let width = table.map(\.count).max(), width > 0 else { return nil }
        let isHead = Shown.hasHead(table) || table[0].contains { title in French.plain(title).joined(separator: " ").range(of: "^(?:\(names))$", options: .regularExpression) != nil }
        let head = isHead ? table[0] : nil, rows = Array(table.dropFirst(isHead ? 1 : 0)).filter { row in row.contains { $0.contains(where: \.isLetter) } }
        func cells(_ column: Int) -> [String] { rows.map { $0.indices.contains(column) ? $0[column].trimmingCharacters(in: .whitespaces) : "" } }
        func isNaming(_ column: Int) -> Bool { let all = cells(column); return all.filter { $0.filter(\.isLetter).count >= 2 }.count * 4 >= all.count * 3 }
        func title(_ column: Int) -> String { head.flatMap { $0.indices.contains(column) ? French.plain($0[column]).joined(separator: " ") : nil } ?? "" }
        guard !rows.isEmpty, let name = (0..<width).first(where: { title($0).range(of: "^(?:\(names))\\b", options: .regularExpression) != nil && isNaming($0) }) ?? (0..<width).first(where: isNaming) else { return nil }
        // A book goes by its author too, a lamp by its make.
        let more = site.isShop ? (0..<width).filter { $0 != name && title($0).range(of: "^(?:auteurs?|marques?|editeurs?|references?|ref|author|brand|make|model|modele|reference)\\b", options: .regularExpression) != nil } : []
        let kind = title(name), vague: Set<String> = ["titre", "titres", "nom", "noms", "objet", "objets", "article", "articles", "produit", "produits", "name", "names", "title", "titles", "item", "items", "thing", "things", "quoi", "designation", ""]
        // One of them: "Jeux" is "jeu", "Livres" is "livre".
        let games = ["jeu video": "jeu vidéo", "jeux video": "jeu vidéo", "video game": "video game", "video games": "video game"][kind]
        let one = games ?? (vague.contains(kind) || kind.contains(" ") ? nil : ["jeux": "jeu", "animaux": "animal", "countries": "country", "cities": "city"][kind] ?? (kind.count > 4 && kind.hasSuffix("s") ? String(kind.dropLast()) : kind))
        let lines = rows.compactMap { row -> Line? in
            func cell(_ column: Int) -> String { row.indices.contains(column) ? row[column].trimmingCharacters(in: .whitespaces) : "" }
            let said = cell(name)
            guard said.contains(where: { $0.isLetter || $0.isNumber }), said.lowercased().range(of: "^(?:sous-?)?tota(?:l|ux)\\b", options: .regularExpression) == nil else { return nil }
            let query = ([said] + more.map(cell).filter { extra in !extra.isEmpty && !French.plain(said).joined(separator: " ").contains(French.plain(extra).joined(separator: " ")) }).joined(separator: " ")
            return Line(name: said, query: query, cells: row, search: site.isShop ? one.flatMap { French.plain(query).contains($0) ? nil : query + " " + $0 } ?? query : query)
        }
        return lines.isEmpty ? nil : Plan(head: head, lines: lines, kind: one)
    }

    // MARK: On a shop

    private static let small: Set<String> = ["le", "la", "les", "l", "un", "une", "des", "de", "du", "d", "a", "au", "aux", "en", "et", "ou", "pour", "avec", "sans", "sur", "dans", "the", "of", "and", "a", "an", "for", "with", "in", "on", "to"]

    /// Whether this offer is of that thing: its numbers all, its words nearly
    /// all. "Lego 75192" is no 75257, a cover for it is not it either.
    static func fits(_ offer: String, _ query: String) -> Bool {
        let wanted = French.plain(query).filter { !small.contains($0) && ($0.count > 1 || Int($0) != nil) }, said = French.plain(offer), stems = Set(said.map { LongPage.stem($0) } + said)
        guard !wanted.isEmpty else { return false }
        func holds(_ word: String) -> Bool { stems.contains(word) || stems.contains(LongPage.stem(word)) || word.count >= 5 && said.contains { $0.count >= 5 && ($0.hasPrefix(word) || word.hasPrefix($0)) } }
        // "3 joints pour cafetière Silvo": what comes before "pour" is what is sold.
        if let cut = said.firstIndex(where: { ["pour", "compatible", "for", "compatibles"].contains($0) }), cut > 0, !wanted.contains(where: { ["pour", "for"].contains($0) }) {
            let sold = Set(said[..<cut].flatMap { [$0, LongPage.stem($0)] })
            if wanted.filter({ sold.contains($0) || sold.contains(LongPage.stem($0)) }).count * 2 < wanted.count { return false }
        }
        let numbers = wanted.filter { $0.contains(where: \.isNumber) }, words = wanted.filter { !$0.contains(where: \.isNumber) }
        // To the digit: a stem of "9350" would do for 9318.
        guard numbers.allSatisfy({ said.contains($0) }) else { return false }
        // What goes with it, unless that is what is looked for.
        let around: Set<String> = ["coque", "housse", "etui", "notice", "regle", "regles", "sticker", "poster", "affiche", "protection", "chargeur", "cable", "cover", "case", "manual", "extension", "goodies", "tshirt", "shirt"]
        if let first = said.first(where: { !small.contains($0) }), around.contains(first), !wanted.contains(first) { return false }
        // Three words all of them, five words four of them.
        return words.filter(holds).count * 5 >= words.count * 4
    }

    public struct Figures: Equatable, Sendable {
        /// Half of them are between `low` and `high`: the cheapest of all is a
        /// lone card or a missing board.
        public var median: Double, low: Double, high: Double, count: Int
        /// The first of them, as the site ranks them.
        public var first: Offers.Offer
    }
    public static func figures(_ line: Line, in offers: [Offers.Offer]) -> Figures? {
        let hits = offers.filter { $0.value != nil && fits($0.name + " " + $0.details.map(\.text).joined(separator: " "), line.query) }
        let values = hits.compactMap(\.value).sorted()
        guard let first = hits.first else { return nil }
        func at(_ part: Double) -> Double {
            let place = part * Double(values.count - 1), under = Int(place)
            return under + 1 < values.count ? values[under] + (values[under + 1] - values[under]) * (place - Double(under)) : values[under]
        }
        return Figures(median: at(0.5), low: at(0.25), high: at(0.75), count: values.count, first: first)
    }

    // MARK: In the encyclopaedia

    /// Only what the article says first: its table of facts and its opening.
    public static func facts(_ page: String) -> String {
        let lines = page.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { line in line.contains { $0.isLetter || $0.isNumber } }
        let start = lines.firstIndex { ["donnees cles", "biographie", "fiche technique", "administration"].contains(French.plain($0).joined(separator: " ")) } ?? lines.firstIndex { $0.contains("\t") || $0.contains(" | ") } ?? 0
        return lines.dropFirst(max(0, start - 1)).joined(separator: "\n").prefix(3_600).description
    }
    /// `page`: as the browser gives it, tabs and all.
    public static func found(_ wanted: [String], for line: Line, page: String, model: any ChoosingModel) throws -> [String] {
        let stated = wanted.map { stated($0, in: page) }, left = zip(wanted, stated).filter { $1 == nil }.map(\.0)
        guard !left.isEmpty else { return stated.map { $0 ?? "" } }
        let text = line.name + "\n" + facts(LongPage.tidied(page))
        var written = told(left, try model.details([Tongue.say("Nom", "Name")] + left, of: text) ?? "", text)[...]
        return stated.map { $0 ?? written.popFirst() ?? "" }
    }

    /// "Capitale ⇥ Lisbonne": what the article's own table of facts calls just
    /// that, letter for letter. No model has to read it.
    static func stated(_ column: String, in page: String) -> String? {
        func words(_ text: String) -> String { French.plain(text.replacingOccurrences(of: "\\[[^\\]]*\\]|\\([^)]*\\)", with: " ", options: .regularExpression)).map { $0.count > 3 && $0.hasSuffix("s") ? String($0.dropLast()) : $0 }.joined(separator: " ") }
        func clean(_ text: String) -> String {
            text.replacingOccurrences(of: "\u{FFFC}|\\[[^\\]]{1,8}\\]", with: "", options: .regularExpression).replacingOccurrences(of: "[ \u{A0}\u{202F}]+", with: " ", options: .regularExpression)
                .replacingOccurrences(of: "(?<=[\\p{L}\\d)]),(?=,|$)|^[ ,;:]+|[ ,;:]+$", with: "", options: .regularExpression)
        }
        // The table stands before the first sentence.
        let all = page.components(separatedBy: "\n"), end = all.firstIndex { $0.count > 90 && $0.range(of: "\\b(?:est|sont|était|is|are|was) (?:une?|l[ea'’]|des|an?|the)\\b", options: .regularExpression) != nil && !$0.contains("\t") } ?? all.count
        let lines = all.prefix(min(end, 400)), wanted = words(column)
        guard !wanted.isEmpty else { return nil }
        var found: (rank: Int, value: String)?
        for (at, line) in lines.enumerated() {
            guard let tab = line.firstIndex(of: "\t"), case let label = words(String(line[..<tab])), !label.isEmpty else { continue }
            // "Siège" is the "siège social", "Naissance" has the "date de naissance" in it.
            let isDay = ["date de ", "date d ", "date of ", "annee de ", "annee d ", "year of "].contains { wanted == $0 + label } || wanted.hasPrefix("annee ") && label == "date " + wanted.dropFirst(6)
            guard let rank = label == wanted ? 0 : label.hasPrefix(wanted + " ") ? 1 : isDay || !wanted.contains(" de ") && label.count > 4 && wanted.hasPrefix(label + " ") ? 2 : nil else { continue }
            guard found.map({ rank < $0.rank }) ?? true else { continue }
            var values = [clean(String(line[line.index(after: tab)...]))].filter { !$0.isEmpty }
            // "Wii U, Nintendo Switch", then "INT : 3 mars 2017": the day is under it.
            if asksDay(column) {
                let under = lines.dropFirst(at + 1).prefix(5).prefix { !$0.contains("\t") }.map(clean)
                guard let told = (values + under).filter({ $0.count <= 120 }).compactMap({ day(column, $0) }).first else { continue }
                found = (rank, told)
                continue
            }
            // The value may stand under its label, and several people one under the other.
            for next in lines.dropFirst(at + 1).prefix(5) {
                let next = clean(next)
                guard !next.contains("\t"), values.isEmpty || values.allSatisfy(isPerson) && isPerson(next) else { break }
                if !next.isEmpty { values.append(next) }
            }
            // A paragraph is no fact, and one that has other columns is another table.
            guard let first = values.first, first.count <= 120, !first.contains("\t") else { continue }
            found = (rank, values.joined(separator: ", "))
        }
        return found?.value
    }
    static func asksDay(_ column: String) -> Bool { French.fold(column).range(of: "^(?:date|annee|year)\\b", options: .regularExpression) != nil }
    /// A day has its year with it, or it is something else that stands there;
    /// of an "année", the year alone. "INT : 3 mars 2017" is a day in a place.
    static func day(_ column: String, _ text: String) -> String? {
        guard let year = text.range(of: "\\b\\d{3,4}\\b", options: .regularExpression) else { return nil }
        if French.fold(column).hasPrefix("date") { return text.replacingOccurrences(of: "^\\p{Lu}{2,4} ?: ", with: "", options: .regularExpression) }
        // "1753/1759", "vers 480 av. J.-C.": not one year, told as it stands.
        let years = text.matches(of: /\b\d{4}\b/).map { String($0.output) }
        guard Set(years).count < 2, text.range(of: "(?i)av(?:ant|\\.) |vers |siècle|\\bBC", options: .regularExpression) == nil else { return text }
        return years.first ?? String(text[year])
    }
    private static func isPerson(_ text: String) -> Bool { text.range(of: "^\\p{Lu}[\\p{L}'’.-]*(?: [\\p{L}'’.-]+){1,4}$", options: .regularExpression) != nil }

    /// "Germinal (roman)": how the encyclopaedia tells two things of one name apart.
    public static func namesake(_ name: String, _ kind: String?) -> String? {
        let ways = ["livre": "roman", "roman": "roman", "book": "novel", "film": "film", "movie": "film", "album": "album", "chanson": "chanson", "song": "song", "jeu": "jeu", "jeu video": "jeu vidéo", "video game": "video game", "game": "game", "ville": "ville", "entreprise": "entreprise", "marque": "entreprise", "company": "company", "peintre": "peintre", "compositeur": "compositeur", "fleuve": "fleuve", "serie": "série télévisée"]
        return name.contains("(") ? nil : kind.flatMap { ways[French.fold($0)] }.map { "\(name) (\($0))" }
    }
    /// "Intouchables_(film)": the title says itself what it is.
    public static func saysKind(_ kind: String?, address: String?) -> Bool {
        guard let kind, let title = address.flatMap({ URL(string: $0)?.lastPathComponent }), let open = title.firstIndex(of: "(") else { return false }
        let words = French.plain(title[open...].replacingOccurrences(of: "_", with: " "))
        return words.contains(French.fold(kind)) || namesake("x", kind).map { French.plain(String($0.dropFirst(2))).allSatisfy(words.contains) } ?? false
    }
    /// Whether the article that a search led to bears that name: "Germinal" is
    /// not told by a "Liste des monnaies de la France".
    public static func isNamed(_ name: String, address: String?) -> Bool {
        guard let title = address.flatMap({ URL(string: $0)?.lastPathComponent }) else { return false }
        let words = French.plain(name).filter { !small.contains($0) && $0.count > 1 }, there = Set(French.plain(title.replacingOccurrences(of: "_", with: " ")))
        return !words.isEmpty && words.filter(there.contains).count * 2 > words.count
    }
    /// What the writer took from it, less what does not stand there: "Olivier
    /// Nakache et Éric Toledano" when the page has them on two lines.
    static func told(_ wanted: [String], _ json: String, _ page: String) -> [String] {
        let reply = JSON.parseOptional(json), flat = PageTable.flat(page)
        return wanted.map { column in
            let value = (reply?.get(column)?.stringValue ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " .,;:|"))
            let parts = value.replacingOccurrences(of: " (?:et|and|&) |[,;/] ?|\n", with: "\u{1}", options: .regularExpression).split(separator: "\u{1}").map(String.init)
            guard !value.isEmpty, value != "-", PageTable.stands(PageTable.flat(value), in: flat) || parts.count > 1 && parts.allSatisfy({ $0.count > 2 && PageTable.stands(PageTable.flat($0), in: flat) }) else { return "" }
            return asksDay(column) ? day(column, value) ?? "" : value
        }
    }

    /// Whether the article is about such a thing, by its first sentence: "Le
    /// Dîner de cons est une pièce de théâtre" is not the film.
    public static func isAbout(_ kind: String?, _ page: String) -> Bool {
        let words = ["film": "film|long[- ]métrage|court[- ]métrage|comédie|drame|thriller|western|documentaire|réalisée? par", "livre": "livre|roman|recueil|essai|conte|nouvelle|récit|ouvrage|œuvre|saga|trilogie|tragédie|poème|pamphlet|bande dessinée|manga|autobiographie|book|novel", "book": "book|novel|memoir|essay", "movie": "film|movie", "serie": "série|feuilleton|series", "album": "album", "jeu": "jeu|game", "jeu video": "jeu", "video game": "game", "game": "game", "chanson": "chanson|single|song", "roman": "roman|novel", "entreprise": "entreprise|société|groupe|marque|enseigne|constructeur|fabricant|multinationale|firme|maison|company|brand|corporation", "company": "company|corporation|brand|group|manufacturer|retailer", "marque": "marque|entreprise|société|groupe|brand|company", "peintre": "peintre|artiste|dessinateur|dessinatrice|graveur|graveuse|sculpteur|sculptrice|plasticien|plasticienne|painter|artist", "compositeur": "compositeur|compositrice|musicien|musicienne|pianiste|organiste|violoniste|chef d[’']orchestre|composer|musician", "fleuve": "fleuve|rivière|cours d['’]eau|river", "ville": "ville|commune|capitale|métropole|municipalité|cité|city|town|capital"]
        guard let kind, let wanted = words[French.fold(kind)], let sentence = page.range(of: "(?<!\\bc['’])\\b(?:est|sont|était|is|are|was) (?:une?|l[ea’']|des|an?|the)\\b[^\n]{0,170}", options: [.regularExpression, .caseInsensitive]) else { return true }
        // "Une pièce de théâtre, une comédie de…" is not the film made of it.
        if wanted.hasPrefix("film"), page[sentence].range(of: "^\\S+ une? pièce\\b", options: [.regularExpression, .caseInsensitive]) != nil { return false }
        return page[sentence].range(of: "\\b(?:\(wanted))s?\\b", options: [.regularExpression, .caseInsensitive]) != nil
    }
    /// A page that only lists what the name can mean, or what was found.
    public static func isList(_ page: String) -> Bool {
        page.range(of: "page d['’]homonymie|cette page répertorie|résultats de (?:la )?recherche|disambiguation page|may refer to|search results", options: [.regularExpression, .caseInsensitive]).map { page.distance(from: page.startIndex, to: $0.lowerBound) < 6_000 } ?? false
    }

    // MARK: What is handed over

    public struct Answer: Equatable, Sendable {
        public var figures: Figures?, facts: [String]?, address: String?, read: Int
        public init(figures: Figures? = nil, facts: [String]? = nil, address: String? = nil, read: Int = 0) { (self.figures, self.facts, self.address, self.read) = (figures, facts, address, read) }
    }

    /// "8 à 15 €": to the euro, for no more is known.
    static func range(_ low: Double, _ high: Double) -> String {
        let (low, high) = (Int(low.rounded()), Int(high.rounded()))
        return low == high ? "\(low) €" : Tongue.say("\(low) à \(high) €", "\(low) to \(high) €")
    }
    static func price(_ value: Double) -> String {
        let cents = Int((value * 100).rounded())
        return (cents % 100 == 0 ? "\(cents / 100)" : "\(cents / 100),\(String(format: "%02d", cents % 100))") + " €"
    }

    public static func table(_ wish: Wish, _ plan: Plan, _ answers: [Answer]) -> PictureText.Table {
        let width = max(plan.lines.map(\.cells.count).max() ?? 1, plan.head?.count ?? 1)
        func wide(_ row: [String]) -> [String] { Array((row + Array(repeating: "", count: width)).prefix(width)) }
        let head = plan.head ?? [Tongue.say("Nom", "Name")] + Array(repeating: "", count: width - 1)
        switch wish.site {
        case .vinted:
            return PictureText.Table(rows: [wide(head) + [Tongue.say("Prix médian", "Median price"), Tongue.say("Fourchette", "Range"), Tongue.say("Annonces", "Listings"), Tongue.say("Lien", "Link")]]
                + zip(plan.lines, answers).map { line, answer in wide(line.cells) + (answer.figures.map { [price($0.median), range($0.low, $0.high), String($0.count)] } ?? ["", "", "0"]) + [answer.address ?? ""] })
        case .amazon:
            return PictureText.Table(rows: [wide(head) + [Tongue.say("Produit trouvé", "Product found"), Tongue.say("Prix", "Price"), Tongue.say("Note", "Rating"), Tongue.say("Lien", "Link")]]
                + zip(plan.lines, answers).map { line, answer in wide(line.cells) + (answer.figures.map { [String($0.first.name.prefix(90)), $0.first.price ?? "", $0.first.rating ?? ""] } ?? ["", "", ""]) + [answer.figures?.first.address ?? answer.address ?? ""] })
        case .wikipedia:
            return PictureText.Table(rows: [wide(head) + wish.wanted + [Tongue.say("Source", "Source")]] + zip(plan.lines, answers).map { line, answer in wide(line.cells) + (answer.facts ?? wish.wanted.map { _ in "" }) + [answer.address ?? ""] })
        }
    }

    /// "12 lignes cherchées sur Vinted, 1 043 annonces lues. Au prix médian, le tout fait 214 €."
    public static func told(_ wish: Wish, _ plan: Plan, _ answers: [Answer]) -> String {
        let read = answers.reduce(0) { $0 + $1.read }, count = answers.count
        var said = wish.site.isShop
            ? Tongue.say("\(count) ligne\(count > 1 ? "s" : "") cherchée\(count > 1 ? "s" : "") sur \(wish.site.name), \(Offers.grouped(read)) annonces lues.", "\(count) row\(count > 1 ? "s" : "") looked up on \(wish.site.name), \(Offers.grouped(read)) listings read.")
            : Tongue.say("\(count) article\(count > 1 ? "s" : "") lu\(count > 1 ? "s" : "") sur \(wish.site.name).", "\(count) article\(count > 1 ? "s" : "") read on \(wish.site.name).")
        if wish.site == .vinted, case let sum = answers.compactMap({ $0.figures?.median }).reduce(0, +), sum > 0 { said += Tongue.say(" Au prix médian, le tout fait \(price(sum)).", " At the median price, all of it comes to \(price(sum)).") }
        let empty = zip(plan.lines, answers).filter { wish.site.isShop ? $1.figures == nil : ($1.facts ?? []).allSatisfy(\.isEmpty) }.map(\.0.name)
        if !empty.isEmpty { said += Tongue.say(" Rien trouvé pour \(empty.prefix(3).map { "« \($0) »" }.joined(separator: ", "))\(empty.count > 3 ? "…" : "").", " Nothing found for \(empty.prefix(3).map { "“\($0)”" }.joined(separator: ", "))\(empty.count > 3 ? "…" : "").") }
        return said
    }
}

/// The page in front of a browser, taken from one address to the next in the
/// tab it is in: its own address field, no key pressed.
public enum BrowserTab {
    private static func window(_ pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        return axCopyAttribute(app, "AXFocusedWindow").0.flatMap(axElement(of:)) ?? axCopyAttribute(app, "AXMainWindow").0.flatMap(axElement(of:))
    }

    static func isPrivate(pid: pid_t) -> Bool { window(pid).flatMap { cfToString(axCopyAttribute($0, "AXTitle").0) }?.range(of: "navigation privée|private browsing", options: [.regularExpression, .caseInsensitive]) != nil }

    public static func address(pid: pid_t) -> String? {
        guard let page = window(pid).flatMap(PageHeadings.page(in:)), let value = axCopyAttribute(page, "AXURL").0, CFGetTypeID(value) == CFURLGetTypeID() else { return nil }
        return ((value as! CFURL) as URL).absoluteString
    }

    /// False when the browser does not let its address be written: it is then
    /// opened as any link is.
    public static func go(to address: String, pid: pid_t) -> Bool {
        guard let window = window(pid) else { return false }
        var waiting = [window], seen = 0
        while !waiting.isEmpty, seen < 300 {
            let element = waiting.removeFirst()
            seen += 1
            let found = axCopyAttributes(element, ["AXRole", "AXIdentifier", "AXDescription", "AXChildren"]), role = cfToString(found["AXRole"]) ?? ""
            if role == "AXWebArea" { continue }
            if role == "AXTextField" || role == "AXComboBox" {
                let called = (cfToString(found["AXIdentifier"]) ?? "") + " " + (cfToString(found["AXDescription"]) ?? "")
                if called.range(of: "ADDRESS|adresse|address", options: [.regularExpression, .caseInsensitive]) != nil {
                    AXUIElementSetAttributeValue(element, "AXFocused" as CFString, kCFBooleanTrue)
                    return AXUIElementSetAttributeValue(element, "AXValue" as CFString, address as CFString) == .success && AXUIElementPerformAction(element, "AXConfirm" as CFString) == .success
                }
            }
            waiting += found["AXChildren"].map(cfArrayElements)?.compactMap(axElement(of:)) ?? []
        }
        return false
    }

    /// Waits until the page is another one than `before` and has all come.
    public static func settled(pid: pid_t, not before: String?, whole: Bool = true, mostMs: Int = 12_000) -> Bool {
        for _ in 0..<(mostMs / 100) {
            usleep(100_000)
            // Between two pages there is none, and it has no address.
            guard let page = window(pid).flatMap(PageHeadings.page(in:)), let now = address(pid: pid), now != before, now != "about:blank" else { continue }
            // A shop goes on loading its pictures long after its offers are there.
            if !whole { return true }
            if let loaded = axCopyAttribute(page, "AXLoaded").0, CFGetTypeID(loaded) == CFBooleanGetTypeID(), CFBooleanGetValue((loaded as! CFBoolean)) { return true }
        }
        return address(pid: pid).map { $0 != before } ?? false
    }

    /// The banner of the site, refused: never accepted.
    @discardableResult public static func refuseCookies(pid: pid_t) -> Bool {
        guard let page = window(pid).flatMap(PageHeadings.page(in:)) else { return false }
        for button in PageHeadings.found("AXButtonSearchKey", in: page, limit: 60) {
            let said = axCopyAttributes(button, ["AXTitle", "AXDescription"])
            if ["AXTitle", "AXDescription"].contains(where: { name in cfToString(said[name]).map(Everyday.refusesCookies) ?? false }) { return AXUIElementPerformAction(button, kAXPressAction as CFString) == .success }
        }
        return false
    }

    /// What the page lists, once two readings in a row are of one size: only
    /// then is it gone through.
    public static func offers(pid: pid_t, mostMs: Int = 7_000) -> [Offers.Offer] {
        var size = 0, refused = false
        let start = DispatchTime.now().uptimeNanoseconds
        func isLate() -> Bool { Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000) >= mostMs }
        while !isLate() {
            guard let page = Offers.tree(pid: pid) else { usleep(100_000); continue }
            let now = Offers.count(page)
            // Shops add and drop a picture or two at any time.
            if now > 150, abs(now - size) * 50 <= now {
                let found = Offers.offers(in: page)
                if found.count >= Offers.fewest { return found }
            }
            if !refused { refused = refuseCookies(pid: pid) }
            size = now
            usleep(120_000)
        }
        return Offers.read(pid: pid)
    }

    /// The first article a page of results leads to.
    public static func firstResult(pid: pid_t) -> String? {
        guard let page = window(pid).flatMap(PageHeadings.page(in:)) else { return nil }
        for link in PageHeadings.found("AXLinkSearchKey", in: page, limit: 200) {
            guard let value = axCopyAttribute(link, "AXURL").0, CFGetTypeID(value) == CFURLGetTypeID() else { continue }
            let address = ((value as! CFURL) as URL).absoluteString
            // An article, and not a page of the site about itself.
            if let path = URLComponents(string: address)?.path, path.hasPrefix("/wiki/"), !path.dropFirst(6).contains(":"), !["Accueil", "Main_Page"].contains(String(path.dropFirst(6))) { return address }
        }
        return nil
    }
}
