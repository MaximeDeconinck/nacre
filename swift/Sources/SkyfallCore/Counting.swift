import Foundation

// ---------------------------------------------------------------------------
// Counting: "combien y a-t-il de casques ?"
//
// Small models guess at a number of things: five for two. The names are on the
// screen, so the code counts those that begin with the word, each once, and
// says which, so that the person can see whether that is what was meant.
// ---------------------------------------------------------------------------

public enum Counting {
    /// "casques sans fil" of "combien y a-t-il de casques sans fil sur cette page ?"
    static func wanted(_ task: String) -> [String]? {
        let said = French.plain(task).joined(separator: " ")
        let here = "(?: (?:ici|la|en tout|au total|affichee?s?|a l ecran|(?:sur|dans) (?:la|cette|ce|le) (?:page|liste|boutique|site|ecran|dossier|fenetre)))*"
        let asks = "^combien (?:y a t il |il y a |est ce qu il y a |tu vois |vois tu |tu comptes |on voit )(?:de |d )"
        guard let start = said.range(of: asks, options: .regularExpression) else { return nil }
        let rest = String(said[start.upperBound...]).replacingOccurrences(of: here + "$", with: "", options: .regularExpression)
        let words = rest.split(separator: " ").map(String.init)
        // "D'habitants à Annecy" is a fact to read, not things to count.
        guard (1...4).contains(words.count), words[0].count >= 3, Set(words).isDisjoint(with: ["a", "au", "aux", "dans", "sur", "chez", "par", "pour", "qui", "que", "en"]) else { return nil }
        return words
    }

    static func answer(_ task: String, elements: [Element], page: () -> String?) -> String? {
        if Tongue.current == .english { return English.counting(task, elements: elements, page: page) }
        guard let words = wanted(task) else { return nil }
        let needed = words.filter { $0.count >= 3 }
        var seen = Set<String>(), names: [String] = []
        for element in elements where element.menu == nil && ["AXLink", "AXHeading", "AXRow", "AXCell", "AXStaticText", "AXImage"].contains(element.role) {
            let label = French.plain(element.label)
            guard label.count <= 14, let first = label.first(where: { !["le", "la", "les", "l", "un", "une", "des"].contains($0) && $0.first?.isNumber != true }), same(first, words[0]),
                needed.allSatisfy({ word in label.contains { same($0, word) } }), seen.insert(label.joined(separator: " ")).inserted else { continue }
            names.append(element.label.split(whereSeparator: \.isNewline).first.map(String.init) ?? element.label)
        }
        // "Vélos d'occasion près de Nantes" is the title over "Vélo de ville", "Vélo enfant".
        let single = names.filter { French.plain($0).first(where: { same($0, words[0]) }).map { !$0.hasSuffix("s") && !$0.hasSuffix("x") } ?? false }
        if single.count >= 2 { names = single }
        // "132 308 habitants", "5 hôtels disponibles": the page says the number itself.
        let said = (page() ?? "").split(whereSeparator: \.isNewline).filter { French.plain(String($0)).joined(separator: " ").range(of: "\\d \(words[0])\\b", options: .regularExpression) != nil }
        if !said.isEmpty {
            guard said.count == 1, words.count == 1, said[0].count <= 80 else { return nil }
            return "La page dit : « \(said[0].trimmingCharacters(in: .whitespaces)) »."
        }
        guard names.count >= 2 else { return nil }
        return "J'en vois \(names.count) sur cette page : " + names.prefix(8).joined(separator: ", ") + (names.count > 8 ? "…" : ".")
    }

    /// "Le premier casque" as "Casque sans fil", the first of the names on the
    /// page that begin with the word; nil when there are not two of them.
    public static func withNames(_ task: String, elements: [Element]) -> String? {
        if Tongue.current == .english { return English.withNames(task, elements: elements) }
        let ranks: [String: Int] = ["premier": 0, "première": 0, "deuxième": 1, "second": 1, "seconde": 1, "troisième": 2, "quatrième": 3, "dernier": -1, "dernière": -1]
        let verb = "^(?:ajoute|ajouter|mets|prends|choisis|retire|enlève|coche|sélectionne)\\b"
        guard task.range(of: verb, options: [.regularExpression, .caseInsensitive]) != nil,
            let found = task.range(of: "(?:le|la) (?:\(ranks.keys.joined(separator: "|"))) \\p{L}{3,}", options: [.regularExpression, .caseInsensitive]) else { return nil }
        let words = task[found].split(separator: " ").map { $0.lowercased() }
        guard words.count == 3, let rank = ranks[words[1]], let noun = French.plain(words[2]).first else { return nil }
        var seen = Set<String>(), names: [String] = []
        for element in elements.filter({ ["AXLink", "AXHeading"].contains($0.role) }).sorted(by: { ($0.y, $0.x) < ($1.y, $1.x) }) {
            guard let first = French.plain(element.label).first, same(first, noun), seen.insert(element.label).inserted else { continue }
            names.append(element.label)
        }
        guard names.count >= 2, rank < names.count else { return nil }
        return task.replacingCharacters(in: found, with: rank < 0 ? names.last! : names[rank])
    }

    // MARK: The cheapest

    /// "Quel est le livre le moins cher ?": what to compare, and which end.
    static func extreme(_ task: String) -> (things: String, isLeast: Bool)? {
        let said = French.plain(task).joined(separator: " ")
        guard said.range(of: "^(?:et|quel|quelle|quels|quelles|lequel|laquelle|lesquels|c est quoi|c est lequel|c est laquelle|dis moi|donne moi|trouve moi) ", options: .regularExpression) != nil,
            let end = said.range(of: " (?:le|la|les) (moins|plus) (?:chere?s?|couteu(?:x|se)|abordables?)(?: ici| de la page| sur (?:la|cette) page| dans (?:la|cette) liste| de la liste)*$", options: .regularExpression) else { return nil }
        let noun = said[..<end.lowerBound].split(separator: " ").last.map(String.init) ?? ""
        let isNoun = noun.count >= 3 && !["est", "sont", "quoi", "lequel", "laquelle", "moi", "quel", "quelle"].contains(noun)
        // "Le plus abordable" is the least.
        let least = said[end].contains(" moins ") != (said[end].contains("abordable"))
        return (isNoun ? noun : "articles", least)
    }

    /// The things of a table with what they cost now.
    private static func priced(_ rows: [[String]], name at: Int, on page: String) -> [(name: String, text: String, value: Double)] {
        // Not one of the things: "Panier : 0 €", "Frais de port".
        let extras: Set<String> = ["panier", "total", "sous", "frais", "livraison", "port", "taxe", "remise", "garantie", "option", "caution"]
        return rows.dropFirst().compactMap { row -> (name: String, text: String, value: Double)? in
            guard row.count >= 2, let text = row.dropFirst().first(where: { price($0) != nil }), let value = price(text), value > 0, row[at].contains(where: \.isLetter),
                French.plain(row[at]).first.map({ !extras.contains($0) }) == true else { return nil }
            let now = current(text, value, on: page)
            return (row[at], now.text, now.value)
        }
    }

    /// "J'ai 30 euros max, je peux offrir quoi": the most that may be spent.
    static func budget(_ task: String) -> Double? {
        let said = Daily.withDigits(task), sum = "([0-9]+(?:[.,][0-9]+)?) ?(?:euros?|€|balles)"
        guard said.range(of: "\\b(?:quoi|qu est ce|quels?|quelles?|lesquels|lesquelles|y a t il|il y a|y a|trouve|montre|liste|articles?|produits?|cadeaux?)\\b", options: .regularExpression) != nil else { return nil }
        let hit = Daily.groups("(?:.* )?(?:budget (?:de |c est )?|moins de |pas plus de |en dessous de |sous les |jusqu a |maximum |max )\(sum)(?: .*)?", said)?[1] ?? Daily.groups("(?:.* )?\(sum) (?:max|maximum|pas plus|grand max|a depenser|de budget)(?: .*)?", said)?[1]
        return hit.flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
    }
    static func within(_ task: String, page: () -> String?, table: (String, String) throws -> PictureText.Table?) rethrows -> String? {
        if Tongue.current == .english { return try English.within(task, page: page, table: table) }
        guard let most = budget(task), let page = page(), prices(on: page) >= 3, let rows = try table("fais un tableau de ces articles avec leur prix", page)?.rows, rows.count >= 3 else { return nil }
        let all = priced(rows, name: 0, on: page).sorted { $0.value < $1.value }
        guard all.count >= 2, let least = all.first else { return nil }
        let fits = all.filter { $0.value <= most }, limit = Daily.number(most) + " €"
        guard !fits.isEmpty else { return "Rien à \(limit) ou moins ici. Le moins cher : « \(least.name) », \(least.text)." }
        return "À \(limit) ou moins : " + fits.prefix(12).map { "« \($0.name) », \($0.text)" }.joined(separator: " ; ") + "."
    }

    /// The things of a page with the price that stands by each.
    static func onSale(_ page: String) -> [(name: String, text: String, value: Double)] {
        let lines = page.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        func isName(_ line: String) -> Bool { (3...80).contains(line.count) && line.contains(where: \.isLetter) && found(line).isEmpty }
        return lines.indices.compactMap { at in
            guard let shown = found(lines[at]).first, let value = price(shown), value > 0 else { return nil }
            // "Théière en fonte 49 €" on one line, or the name on the line before.
            let own = lines[at].replacingOccurrences(of: priced, with: "", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " :·–-,"))
            let name = own.filter(\.isLetter).count >= 3 ? own : (1...2).lazy.compactMap { back in at >= back ? lines[at - back] : nil }.first(where: isName)
            return name.map { ($0, shown, current(shown, value, on: page).value) }
        }
    }

    /// "La théière avec la bougie, j'en aurais pour combien ?", "deux bougies
    /// et le vase, ça fait combien": each named thing at its price, added up.
    static func basket(_ task: String, page: () -> String?) -> String? {
        if Tongue.current == .english { return English.basket(task, page: page) }
        let said = French.plain(task)
        guard ToolPick.asks(task), said.contains("combien") || said.contains("total"), Set(said).isDisjoint(with: ["livraison", "reduction", "remise", "promo", "fois", "chacun", "jours", "temps"]),
            let page = page() else { return nil }
        let small: Set<String> = ["le", "la", "les", "l", "un", "une", "des", "de", "du", "d", "a", "au", "aux", "en"], many = ["deux": 2, "trois": 3, "quatre": 4, "cinq": 5, "six": 6]
        var taken: [(name: String, value: Double, count: Int, at: Int)] = []
        let sold = onSale(page).filter { French.plain($0.name).first.map { !["total", "panier", "sous", "livraison", "frais"].contains($0) } == true }
        for at in said.indices where said[at].count > 2 {
            let hits = sold.filter { item in French.plain(item.name).first { !small.contains($0) }.map { same($0, said[at]) } ?? false }
            guard !hits.isEmpty else { continue }
            // Two candles on the page: the rest of the name says which.
            let named = hits.filter { item in French.plain(item.name).filter { $0.count > 2 && !same($0, said[at]) }.contains { word in said.contains { same($0, word) } } }
            guard let one = hits.count == 1 ? hits[0] : named.count == 1 ? named[0] : nil else { return nil }
            guard !taken.contains(where: { $0.name == one.name }) else { continue }
            let count = at > 0 ? many[said[at - 1]] ?? Int(said[at - 1]).flatMap { (2...20).contains($0) ? $0 : nil } ?? 1 : 1
            taken.append((one.name, one.value, count, at))
        }
        guard taken.reduce(0, { $0 + $1.count }) >= 2 else { return nil }
        func euros(_ value: Double) -> String { Pile.euros(Int((value * 100).rounded())) }
        return "\(euros(taken.reduce(0) { $0 + $1.value * Double($1.count) })) : " + taken.map { "\($0.count > 1 ? "\($0.count) × " : "")« \($0.name) », \(euros($0.value))" }.joined(separator: " + ") + "."
    }

    /// "Si je le règle en trois fois, ça fait combien": the total of the page.
    static func instalments(_ task: String, page: () -> String?) -> String? {
        if Tongue.current == .english { return English.instalments(task, page: page) }
        guard let times = Daily.groups("(?:.* )?en ([0-9]{1,2}) fois?(?: .*)?", Daily.withDigits(task))?[1].flatMap(Int.init), (2...36).contains(times), ToolPick.asks(task), let cents = page().flatMap({ Pile.amount(in: $0) }) else { return nil }
        let each = cents / times, left = cents - each * times
        return "\(Pile.euros(cents)) en \(times) fois : \(Pile.euros(each)) à chaque fois" + (left > 0 ? ", et \(Pile.euros(each + left)) la dernière." : ".")
    }

    static func price(_ text: String) -> Double? {
        if let whole = text.range(of: "[£$€] ?\\d{1,3}(?:,\\d{3})+(?:\\.\\d{2})?", options: .regularExpression) { return Double(text[whole].filter { $0.isNumber || $0 == "." }) }
        guard let found = text.range(of: "\\d[\\d \u{A0}\u{202F}]*(?:[.,]\\d{1,2}(?!\\d))?", options: .regularExpression) else { return nil }
        return Double(text[found].filter { $0.isNumber || $0 == "." || $0 == "," }.replacingOccurrences(of: ",", with: "."))
    }

    /// LFM3 lays the names and prices out, each checked against the page; the
    /// code compares. Asked straight out, it named the fourth cheapest of 11.
    static func extreme(_ task: String, page: String, table: (String, String) throws -> PictureText.Table?) rethrows -> String? {
        if Tongue.current == .english { return try English.extreme(task, page: page, table: table) }
        guard let wish = extreme(task) else { return nil }
        let shown = prices(on: page)
        // The writer would name the author.
        let titled = ["livre", "livres", "roman", "romans", "film", "films", "album", "albums", "bd", "disque", "disques"].contains(wish.things)
        guard shown >= 2, let rows = try table("fais un tableau de ces \(wish.things) avec leur \(titled ? "titre et leur " : "")prix", page)?.rows, rows.count >= 3 else { return nil }
        let at = titled && rows[0].count > 2 ? 1 : 0
        let priced = priced(rows, name: at, on: page)
        guard priced.count >= 2, let best = wish.isLeast ? priced.map(\.value).min() : priced.map(\.value).max() else { return nil }
        let winners = priced.filter { $0.value == best }
        // "Paris – Lyon" for each of the trains names none of them.
        guard winners.allSatisfy({ winner in priced.filter { $0.name == winner.name }.count == 1 }) else { return nil }
        let all = priced.count >= shown ? "" : " des \(priced.count) que j'ai lus"
        return "Le \(wish.isLeast ? "moins" : "plus") cher\(all) : " + winners.prefix(3).map { "« \($0.name) »" }.joined(separator: " et ") + ", \(winners[0].text)."
    }

    static var priced: String { Tongue.current == .english ? English.priced : frenchPriced }
    private static let frenchPriced = "(?:[€£$] ?\\d{1,3}(?:,\\d{3})+(?:\\.\\d{2})?|[€£$] ?\\d+(?:[.,]\\d{2})?|\\d[\\d \u{A0}\u{202F}]*(?:[.,]\\d{2})?[ \u{A0}\u{202F}]?[€£$])"
    static func prices(on page: String) -> Int { found(page).count }
    static func found(_ text: String) -> [String] {
        guard let pattern = try? NSRegularExpression(pattern: priced) else { return [] }
        return pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
    }

    /// "160 € 135 € la nuit": the first one is struck out.
    static func current(_ text: String, _ value: Double, on page: String) -> (text: String, value: Double) {
        let lines = page.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        func onlyPrices(_ line: String) -> Bool { line.range(of: "^\(Tongue.current == .english ? English.beforePrice : "")\(priced)", options: [.regularExpression, .caseInsensitive]) != nil }
        guard let at = lines.firstIndex(where: { onlyPrices($0) && found($0).contains { price($0) == value } }) else { return (text, value) }
        let near = lines[at] + (at + 1 < lines.count && found(lines[at]).count == 1 && onlyPrices(lines[at + 1]) ? "\n" + lines[at + 1] : "")
        let shown = near.split(separator: "\n").flatMap { found(String($0)) }.compactMap { one in price(one).map { (one, $0) } }
        guard shown.count == 2, let least = shown.min(by: { $0.1 < $1.1 }), least.1 < value else { return (text, value) }
        return (least.0, least.1)
    }

    private static func same(_ a: String, _ b: String) -> Bool {
        func stem(_ word: String) -> Substring { word.count > 3 && (word.hasSuffix("s") || word.hasSuffix("x")) ? word.dropLast() : word[...] }
        return stem(a) == stem(b)
    }
}
