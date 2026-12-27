import Foundation

/// A question put to each of a few papers or pages: "faut donner un acompte à
/// un des trois ?". The code finds the line that speaks of it and compares the
/// numbers, d1 says yes or no to each line. Asked over the whole at once, LFM3
/// said "aucun acompte" of three quotes of which one wants 30 %, and that two
/// weeks are shorter than twelve days.
public enum OneByOne {
    private static let empty: Set<String> = [
        "deux", "trois", "quatre", "cinq", "faut", "faudrait", "donner", "donne", "celui", "celle", "celles", "ceux", "lequel", "laquelle", "lesquels", "est", "sont", "dans", "avec", "pour", "plus", "moins", "leur", "leurs",
        "aussi", "quoi", "quel", "quelle", "quels", "quelles", "onglet", "onglets", "page", "pages", "papier", "papiers", "document", "documents", "devis", "facture", "factures", "veut", "veulent", "demande", "demandent", "ferait",
        "combien", "comment", "quand", "pourquoi", "avoir", "etre", "fait", "faire", "prix", "tous", "toutes", "tout", "toute", "autre", "autres", "possible", "mieux", "meilleur", "meilleure", "sur", "chez", "eux", "elles",
    ]

    /// The line of each that has the most words of the question; nil where none has.
    static func lines(_ question: String, _ texts: [String]) -> [String?] {
        let wanted = Set(French.plain(PaperSearch.known(question)).filter { $0.count >= 4 && !(Tongue.current == .english ? English.askedEmpty : empty).contains($0) }.map { String($0.prefix(5)) })
        func score(_ line: Substring) -> Int { let words = French.plain(String(line)); return wanted.filter { start in words.contains { $0.hasPrefix(start) } }.count }
        let best = texts.map { text in text.split(separator: "\n").map { ($0, score($0)) }.filter { $0.1 > 0 }.max { $0.1 < $1.1 } }
        let most = best.compactMap { $0?.1 }.max() ?? 0
        // A single word of three shared is another subject.
        return best.map { hit in hit.flatMap { $0.1 * 2 >= most ? String($0.0.trimmingCharacters(in: .whitespaces).prefix(140)) : nil } }
    }

    /// "Le plus près", "le moins cher": the least or the most of what is written.
    static func wantsLeast(_ question: String) -> Bool? {
        if Tongue.current == .english { return English.wantsLeast(question) }
        let said = French.plain(question).joined(separator: " ")
        func has(_ pattern: String) -> Bool { said.range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil }
        if has("plus (?:pres|proche|rapide|vite|tot|court|courte|petit|petite|leger|legere)|moins (?:cher|chere|loin|long|longue|longtemps|eleve|elevee)") { return true }
        if has("plus (?:loin|cher|chere|long|longue|longtemps|grand|grande|tard|haut|haute|lourd|eleve|elevee)|meilleure? note|mieux note|moins (?:vite|rapide)") { return false }
        return nil
    }

    /// "1,2 km" is 1200 m: a number and what it counts.
    static func measure(_ line: String) -> (value: Double, of: String)? {
        if Tongue.current == .english, let found = English.measure(line) { return found }
        let units: [(String, String, Double)] = [
            ("km|kilomètres?", "m", 1000), ("m|mètres?", "m", 1), ("minutes?|min|mn", "s", 60), ("heures?|h", "s", 3600), ("jours?", "s", 86_400), ("semaines?", "s", 604_800), ("mois", "s", 2_592_000), ("ans?|années?", "s", 31_536_000),
            ("€|euros?", "€", 1), ("%", "%", 1), ("/ ?10", "/10", 1), ("/ ?5", "/5", 1), ("m²|m2", "m²", 1), ("kg|kilos?", "g", 1000), ("g|grammes?", "g", 1),
        ]
        let text = line.replacingOccurrences(of: "[\u{A0}\u{202F}]", with: " ", options: .regularExpression)
        guard let hit = text.range(of: "\\d[\\d ]*(?:[.,]\\d+)?", options: .regularExpression), let value = Double(text[hit].replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".")) else { return nil }
        let after = text[hit.upperBound...].trimmingCharacters(in: .whitespaces)
        for (names, kind, factor) in units where after.range(of: "^(?:\(names))(?![\\p{L}²])", options: [.regularExpression, .caseInsensitive]) != nil { return (value * factor, kind) }
        return nil
    }

    public static func answer(_ question: String, _ all: [(name: String, text: String)], model: any ChoosingModel) throws -> String? {
        if Tongue.current == .english { return try English.eachAnswer(question, all, model: model) }
        let said = French.plain(question).joined(separator: " ")
        func has(_ pattern: String) -> Bool { said.range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil }
        // A mark is "9,3 / 10", a price has its sign: no word says so.
        let isValue = wantsLeast(question) != nil || has("combien|quels?|quelles?|ecart|difference|quoi")
        let sign = !isValue ? nil : has("note|notes|notee?|avis") ? "\\d ?/ ?(?:10|5)\\b|étoiles" : has("cher|chere|chers|prix|coute|tarif") ? "\\d[  ]?(?:€|euros?)" : nil
        let lines = sign.map { sign in all.map { one in one.text.split(separator: "\n").first { $0.range(of: sign, options: .regularExpression) != nil }.map { String($0.trimmingCharacters(in: .whitespaces).prefix(140)) } } } ?? lines(question, all.map(\.text))
        guard all.count > 1, lines.contains(where: { $0 != nil }) else { return nil }
        let shown = zip(all, lines).map { one, line in "\(one.name) : " + (line.map { "« \($0) »" } ?? "je n'en vois rien d'écrit") }.joined(separator: "\n")
        // "Il est plus cher que les Capucins de combien ?"
        if all.count == 2, has("de combien|combien de plus|combien de moins|ecart|difference"), let one = lines[0].flatMap(measure), let other = lines[1].flatMap(measure), one.of == other.of, ["€", "/10", "/5"].contains(one.of) {
            let gap = Daily.number(abs(one.value - other.value)), unit = one.of == "€" ? " €" : " point" + (abs(one.value - other.value) >= 2 ? "s" : "")
            return one.value == other.value ? "Pareil.\n" + shown : "\(gap)\(unit) de plus pour \(one.value > other.value ? all[0].name : all[1].name).\n" + shown
        }
        if let least = wantsLeast(question) {
            let found = lines.map { $0.flatMap(measure) }
            // Compared only when each of them says it, in the same measure.
            guard found.allSatisfy({ $0 != nil }), Set(found.compactMap { $0?.of }).count == 1, let best = least ? found.compactMap({ $0?.value }).min() : found.compactMap({ $0?.value }).max() else { return nil }
            let names = all.indices.filter { found[$0]?.value == best }.map { all[$0].name }
            return names.joined(separator: " et ") + ".\n" + shown
        }
        let asksWhat = French.plain(question).contains { ["combien", "quel", "quelle", "quels", "quelles", "quand", "comment", "pourquoi", "quoi"].contains($0) }
        guard !asksWhat else { return shown }
        var yes: [String] = []
        for (one, line) in zip(all, lines) {
            guard let line else { continue }
            if try model.sure(["Is it so for \(one.name), going by this line?"], about: "Question in French about several of them: \"\(question)\"\nLine written by \(one.name): \"\(line)\"")[0] >= 0.5 { yes.append(one.name) }
        }
        return (yes.isEmpty ? "" : "Oui, \(yes.count) sur \(all.count) : \(yes.joined(separator: " et ")).\n") + shown
    }

    /// The name of a page is its title, where the page has it too.
    public static func named(_ page: String, titles: [String]) -> String {
        titles.first { !$0.isEmpty && page.contains($0) } ?? String((page.split(separator: "\n").first ?? "").prefix(48))
    }
}
