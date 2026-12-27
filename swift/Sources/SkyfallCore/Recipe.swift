import Foundation

// ---------------------------------------------------------------------------
// Recipe: "quels sont les ingrédients ?", "et pour huit personnes ?"
//
// Asked straight out, LFM3 forgot three ingredients of fourteen. It lays them
// out one by one instead, each checked against the page, and the code does the
// multiplying.
// ---------------------------------------------------------------------------

public enum Recipe {
    struct Wish: Equatable { var people: Int?, thing: String? = nil }

    /// "On sera six à table", "et si je le fais pour deux".
    public static func people(in task: String) -> Int? {
        if Tongue.current == .english { return English.people(in: task) }
        let numbers = ["un", "deux", "trois", "quatre", "cinq", "six", "sept", "huit", "neuf", "dix", "onze", "douze"]
        let found = French.plain(task).compactMap { word in Int(word) ?? numbers.firstIndex(of: word).map { $0 + 1 } }.filter { (1...60).contains($0) }
        return found.filter { $0 > 1 }.first ?? (French.plain(task).joined(separator: " ").contains("pour un") ? 1 : nil)
    }

    static func wish(_ task: String) -> Wish? {
        let said = French.plain(task).joined(separator: " ")
        let numbers = ["un", "deux", "trois", "quatre", "cinq", "six", "sept", "huit", "neuf", "dix", "onze", "douze"]
        func has(_ pattern: String) -> Bool { said.range(of: pattern, options: .regularExpression) != nil }
        var people: Int?
        if let found = said.range(of: "\\bpour (?:\\d{1,2}|\(numbers.joined(separator: "|")))(?: (?:personnes?|parts?|couverts?|convives?))?$", options: .regularExpression) {
            let word = String(said[found].split(separator: " ")[1])
            people = Int(word) ?? numbers.firstIndex(of: word).map { $0 + 1 }
        }
        let asks = "^(?:quels sont|c est quoi|donne moi|dis moi|liste|liste moi|fais moi la liste de|fais la liste de|il faut quoi comme|quels) ?(?:tous )?(?:les |la liste des |des |l )?(?:ingredients|quantites)\\b"
        if has(asks) || has("^(?:et )?(?:les |la liste des )ingredients(?: pour \\S+(?: \\S+)?)?$") { return Wish(people: people) }
        // "Et pour huit personnes ?", but not "un hôtel pour deux personnes".
        if let people, has("^(?:et |et si on est |les quantites |quelles quantites |combien il faut |il faut quoi )?pour \\S+ (?:personnes?|parts?|couverts?|convives?)$") { return Wish(people: people) }
        return nil
    }

    /// From the word "Ingrédients" on: what other recipes need is not wanted.
    static func section(of page: String) -> String? {
        let lines = page.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let start = lines.firstIndex(where: { let words = French.plain($0); return words.first == "ingredients" && words.count <= 5 }) else { return nil }
        var kept: [String] = []
        for line in lines[start...].prefix(120) {
            let words = French.plain(line)
            if kept.count > 2, let first = words.first, words.count <= 4, ["etape", "etapes", "preparation", "instructions", "ustensiles", "materiel", "realisation", "commentaires"].contains(first) || words == ["en", "cuisine"] { break }
            kept.append(line)
        }
        return joined(kept).joined(separator: "\n")
    }

    /// "2 cuillères à soupe", "de", "sucre" on three lines are one ingredient.
    static func joined(_ lines: [String]) -> [String] {
        let links: Set<String> = ["de", "d'", "d’", "du", "des"]
        var out: [String] = [], goesOn = false
        for line in lines where line.contains(where: { $0.isLetter || $0.isNumber }) {
            let isLink = links.contains(line.lowercased())
            // Marmiton: "100 g", then "de beurre".
            let isRest = out.count > 1 && line.range(of: "^(?:de |du |des |d['’])", options: [.regularExpression, .caseInsensitive]) != nil && out[out.count - 1].range(of: "^[\\d½¼¾⅓⅔][\\d½¼¾⅓⅔ .,/]*(?:g|gr|kg|mg|l|dl|cl|ml|litres?|grammes?|kilos?|gousses?|cuill\\p{L}*(?: à \\p{L}+)?|c\\. ?à ?\\p{L}\\.?|pincées?|tranches?|feuilles?|brins?|branches?|bottes?|bouquets?|sachets?|boîtes?|verres?|tasses?|noix|noisettes?|poignées?|zestes?|gouttes?|pots?|briques?|morceaux|filets?)$", options: [.regularExpression, .caseInsensitive]) != nil
            if out.count > 1, goesOn || isLink || isRest {
                out[out.count - 1] += (out[out.count - 1].hasSuffix("'") || out[out.count - 1].hasSuffix("’") ? "" : " ") + line
            } else {
                out.append(line)
            }
            goesOn = isLink || line.range(of: "^\\d+(?: ?[.,/] ?\\d+)?$", options: .regularExpression) != nil
        }
        // "d' ail", as a page in pieces gives it.
        return out.map { $0.replacingOccurrences(of: "(?<=\\b[dD]['’]) +(?=\\p{L})", with: "", options: .regularExpression).replacingOccurrences(of: "\\bde (?=(?:de|du|des) |d['’])", with: "", options: .regularExpression) }
    }

    static func servedInFrench(_ section: String) -> Int? {
        let flat = section.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard let found = flat.range(of: "\\b\\d{1,2} (?:personnes?|parts?|couverts?|convives?)\\b", options: [.regularExpression, .caseInsensitive]) else { return nil }
        return Int(flat[found].prefix { $0.isNumber })
    }

    public static func answer(_ task: String, page: () -> String?, table: (String, String) throws -> PictureText.Table?) rethrows -> String? {
        if Tongue.current == .english { return try English.recipe(task, page: page, table: table) }
        guard let wish = wish(task), let whole = page(), let section = section(of: whole) else { return nil }
        // "Pour 4 parts" may stand above the word.
        let base = servedInFrench(section) ?? servedInFrench(whole)
        // Without the number they are for, there is nothing to multiply by.
        if wish.people != nil, base == nil { return "La page ne dit pas pour combien de personnes est la recette, alors je ne peux pas recalculer." }
        guard let rows = try table("fais un tableau des ingrédients avec leur quantité", section)?.rows, rows.count >= 3 else { return nil }
        let factor = wish.people.flatMap { wanted in base.map { Double(wanted) / Double($0) } } ?? 1
        let things = rows.dropFirst().compactMap { row -> String? in
            guard let name = row.first, name.contains(where: \.isLetter) else { return nil }
            // "25 cl de crème fraîche" may come whole, as the page has it.
            if name.first?.isNumber == true { return agreed(times(name, factor)) }
            let amount = row.count > 1 ? row[1].trimmingCharacters(in: .whitespaces) : ""
            guard amount.contains(where: \.isNumber) else { return name }
            let much = times(amount, factor)
            let unit = much.contains(where: \.isLetter)
            guard unit else { return agreed(much + " " + name) }
            // "D'huile", but "de haricots".
            let start = name.lowercased(), breathes = !["haricot", "hareng", "homard", "houmous", "hachis"].contains(where: start.hasPrefix)
            return agreed(much) + (breathes && "aeiouyhéèêœ".contains(start.first ?? " ") ? " d’" : " de ") + name
        }
        guard things.count >= 2 else { return nil }
        let people = wish.people ?? base
        return (people.map { "Pour \($0) personne\($0 > 1 ? "s" : "") : " } ?? "") + things.joined(separator: ", ") + "."
    }

    // MARK: When it is ready

    /// "Préparation : 15 min, cuisson : 1 h 30": minutes, by kind.
    static func lengths(of page: String) -> [(name: String, minutes: Int)] {
        let said = French.plain(page).joined(separator: " ")
        return [("preparation", "de préparation"), ("repos", "de repos"), ("marinade", "de marinade"), ("levee", "de levée"), ("refrigeration", "au frais"), ("cuisson", "de cuisson")].compactMap { word, name in
            guard let hit = Daily.groups(".*?\\b\(word) (?:au four |totale? |environ )?(?:([0-9]{1,2}) ?(?:h|heures?)(?: ?([0-9]{1,2}))?|([0-9]{1,3}) ?(?:min|mn|minutes?))\\b.*", said) else { return nil }
            let minutes = (hit[1].flatMap { Int($0) } ?? 0) * 60 + (hit[2].flatMap { Int($0) } ?? 0) + (hit[3].flatMap { Int($0) } ?? 0)
            return minutes > 0 ? (name, minutes) : nil
        }
    }

    /// "Si je m'y mets à 19 heures, ça sort du four à quelle heure ?", "pour
    /// manger à 20 h, je commence quand ?": the times of the page, added to
    /// the hour or taken from it. A model made the hour up.
    static func ready(_ task: String, page: () -> String?) -> String? {
        if Tongue.current == .english { return English.ready(task, page: page) }
        let said = Daily.withDigits(task)
        guard let hit = Daily.groups("(.*?)\\b(?:a|vers|pour) ([0-9]{1,2}) ?(?:h|heures?)(?: ?(?:et )?([0-9]{1,2}|quart|demie?))?\\b(.*)", said), let hour = hit[2].flatMap({ Int($0) }), hour < 25,
            said.range(of: "\\b(?:quelle heure|quand)\\b", options: .regularExpression) != nil else { return nil }
        let before = hit[1] ?? "", all = before + " " + (hit[4] ?? "")
        func has(_ pattern: String, _ text: String) -> Bool { text.range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil }
        let oven = "enfourne|mets au four|met au four|mets ca au four|mets le plat au four", starts = "m y mets|m y met|commence|commencer|lance|attaque|demarre|cuisine|\(oven)", ends = "manger|mange|servir|serve|passer a table|passe a table|pret|prete|diner|dejeuner|arrivent"
        guard has(starts, before) != has(ends, before), has(starts, all), has("\(ends)|sort|sorte|sortir|fini|cuit|cuite|table", all), let page = page() else { return nil }
        let forward = has(starts, before)
        var lengths = lengths(of: page)
        guard lengths.contains(where: { $0.name == "de cuisson" }) else { return nil }
        if has(oven, all) { lengths = lengths.filter { $0.name == "de cuisson" } }
        let minute = switch hit[3] { case "quart": 15; case "demi", "demie": 30; default: Int(hit[3] ?? "0") ?? 0 }
        let took = lengths.reduce(0) { $0 + $1.minutes }, at = ((hour * 60 + minute + (forward ? took : -took)) % 1440 + 1440) % 1440
        let clock = "\(at / 60) h\(at % 60 == 0 ? "" : " " + String(format: "%02d", at % 60))"
        return "\(forward ? "Vers" : "Commence vers") \(clock) : " + lengths.map { "\(Daily.duration($0.minutes * 60)) \($0.name)" }.joined(separator: ", ") + "."
    }

    /// "2 poireau" as "2 poireaux", "1 pommes de terre" as "1 pomme de terre".
    static func agreed(_ thing: String) -> String {
        // Without a word it is a bare number.
        let words = thing.split(separator: " ", maxSplits: 2).map(String.init)
        guard words.count >= 2, !words[0].contains("/"), let count = Double(words[0].replacingOccurrences(of: ",", with: ".")) else { return thing }
        let units = ["g", "kg", "mg", "l", "cl", "dl", "ml", "cm", "càs", "càc", "cs", "cc"], alwaysS = ["pois", "radis", "ananas", "noix", "maïs", "anis", "cassis", "petits"]
        var word = words[1]
        guard word.count > 2, !units.contains(word.lowercased()), !alwaysS.contains(word.lowercased()) else { return thing }
        if count >= 2, !["s", "x", "z"].contains(word.last.map(String.init)) {
            word += word.hasSuffix("eau") || word.hasSuffix("eu") ? "x" : "s"
        } else if count < 2, word.hasSuffix("s") || word.hasSuffix("eaux") {
            word.removeLast()
        }
        var rest = words.dropFirst(2).joined(separator: " ")
        if count >= 2, ["rouge", "jaune", "vert", "verte", "blanc", "noir", "noire", "moyen", "moyenne", "mûr", "mûre", "entier", "battu"].contains(rest) { rest += "s" }
        return [words[0], word, rest].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// "1/2" by 2 is "1", "25 cl" by 1.5 is "37,5 cl", "1 ½ kg" by 4/3 is "2 kg",
    /// "2 à 3 gousses" by 2 is "4 à 6 gousses".
    static func times(_ amount: String, _ factor: Double) -> String {
        let one = "\\d+ ?[½¼¾⅓⅔]|[½¼¾⅓⅔]|\\d+ +\\d+ ?/ ?\\d+|\\d+ ?/ ?\\d+|\\d+(?:[.,]\\d+)?"
        guard factor != 1, let found = amount.range(of: one, options: .regularExpression) else { return amount }
        let until = amount[found.upperBound...].range(of: "^ ?(?:à|ou|-|–) ?(?=\\d)", options: .regularExpression)
        let upTo = until.flatMap { amount.range(of: one, options: .regularExpression, range: $0.upperBound..<amount.endIndex) }
        let rest = String(amount[(upTo ?? found).upperBound...])
        func said(_ range: Range<String.Index>) -> String? { number(String(amount[range])).map { measured($0 * factor, before: rest) } }
        guard let first = said(found) else { return amount }
        let second = upTo.flatMap(said).map { String(amount[until!]) + $0 } ?? ""
        return amount[..<found.lowerBound] + first + second + rest
    }

    /// "1 ½", "1 1/2", "3/4", "2,5".
    private static func number(_ text: String) -> Double? {
        let signs: [Character: Double] = ["½": 0.5, "¼": 0.25, "¾": 0.75, "⅓": 1.0 / 3, "⅔": 2.0 / 3]
        if let sign = text.last, let part = signs[sign] { return (Double(text.dropLast().trimmingCharacters(in: .whitespaces)) ?? 0) + part }
        guard let bar = text.firstIndex(of: "/") else { return Double(text.replacingOccurrences(of: ",", with: ".")) }
        let over = text[..<bar].split(separator: " ").compactMap { Double($0) }
        guard let under = Double(text[text.index(after: bar)...].trimmingCharacters(in: .whitespaces)), under != 0, let top = over.last else { return nil }
        return (over.count > 1 ? over[0] : 0) + top / under
    }

    /// As one weighs and counts: whole grams, half centilitres, half cloves.
    private static func measured(_ value: Double, before rest: String) -> String {
        func isUnit(_ units: String) -> Bool { rest.range(of: "^\\s*(?:\(units))(?![\\p{L}])", options: [.regularExpression, .caseInsensitive]) != nil }
        let step: Double = if isUnit("g|gr|grammes?|ml|mg") { value >= 10 ? 1 : 0.5 } else if isUnit("cl") { 0.5 } else if isUnit("kg|kilos?|l|litres?|dl") { 0.05 } else { value < 1 ? 0.25 : 0.5 }
        let near = max(step, (value / step).rounded() * step), rounded = (near * 100).rounded() / 100
        if step == 0.25, let part = [0.25: "1/4", 0.5: "1/2", 0.75: "3/4"][rounded] { return part }
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded).replacingOccurrences(of: ".", with: ",")
    }
}
