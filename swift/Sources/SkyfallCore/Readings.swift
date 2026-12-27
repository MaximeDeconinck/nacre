import Foundation

// ---------------------------------------------------------------------------
// Readings: the command inside what a person says around it
//
// "Mince, c'est pas ce que je voulais, annule" is "annule", and "Simone Veil,
// je veux sa page Wikipédia" is "va sur la page Wikipédia de Simone Veil". A
// request no rule knows is cut at its commas; each reading is then tried as
// if it had been said alone, the best first.
// ---------------------------------------------------------------------------

extension French {
    private static let fillers = [
        "finalement non", "finalement", "non mais", "non", "plutôt", "mince", "zut", "oups", "attends", "attendez", "et sinon", "sinon", "et puis", "puis",
        "et", "en fait", "tu sais quoi", "allez hop", "hop", "bon", "bah", "euh", "alors", "du coup", "ah", "oh", "voilà", "tiens", "au fait", "je me demandais",
        "j'aimerais bien", "je voudrais bien", "je préfère", "je préférerais", "je me disais", "j'aurais besoin de", "j'aurais besoin d'", "il me faudrait",
        "il me faut", "ça serait bien de", "ce serait bien de", "garde la page et", "garde cette page et", "laisse la page et",
    ].sorted { $0.count > $1.count }

    /// A part of a request without what is said around the command.
    private static func bare(_ part: String) -> String {
        var rest = part.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " ,.;!?"))
        while true {
            let before = rest
            if let filler = fillers.first(where: { rest.lowercased().hasPrefix($0 + ($0.hasSuffix("'") ? "" : " ")) }) {
                rest = String(rest.dropFirst(filler.count)).trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
            }
            rest = withoutPoliteEnding(withoutPoliteOpening(rest))
            if rest == before || rest.isEmpty { break }
        }
        for (pattern, with) in [
            ("^(\\p{L}+(?:[- ]moi)?) plutôt ", "$1 "), (" (?:à la place|à côté|plutôt|quand même|vite fait)(?= |$)", ""), ("(onglet)-(?:là|ci)", "$1"), ("^(\\p{L}+)-y$", "$1"),
        ] { rest = rest.replacingOccurrences(of: pattern, with: with, options: [.regularExpression, .caseInsensitive]) }
        return rest
    }

    private static func groups(_ pattern: String, _ text: String) -> [String?]? {
        guard let regex = try? NSRegularExpression(pattern: "^(?:\(pattern))$", options: .caseInsensitive),
            let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
    }

    /// What the part before is about: "un exposé sur les dinosaures" ->
    /// "dinosaures", "j'ai perdu mon attestation" -> "attestation".
    private static func topic(_ part: String) -> String? {
        var text = bare(part)
        if let hit = groups("(?:mon|ma|mes|on|il|elle|je|j').* (?:sur|à propos de) (.+)", text)?[1] { text = hit }
        if let hit = groups("(?:j'ai|on a|il y a|y a|c'est|j'aurais)(?: perdu| besoin d'| besoin de| envie de| envie d'| oublié| cherché)? ?(.+)", text)?[1] { text = hit }
        let words = split(text).drop { determiners.contains($0.plain) }
        guard let first = words.first, let last = words.last, words.count <= 8, infinitive(first.plain) == nil, !["je", "tu", "on", "ca"].contains(first.plain) else { return nil }
        return String(text[first.range.lowerBound..<last.range.upperBound])
    }

    static func readings(_ task: String) -> [String] {
        if Tongue.current == .english { return English.readings(task) }
        let text = task.replacingOccurrences(of: "\u{2019}", with: "'")
        let parts = text.replacingOccurrences(of: "[,;.!?]+(?=\\s|$)", with: "\u{1}", options: .regularExpression)
            .split(separator: "\u{1}").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let end = parts.last, parts.count <= 6 else { return [] }
        // Taken back: nothing of it is to be done.
        if ["non", "non attends", "attends", "laisse tomber", "laisse", "oublie", "rien", "non rien", "stop"].contains(plain(end).joined(separator: " ")) { return [] }
        var found: [String] = []
        func add(_ reading: String?) {
            guard let reading, plain(reading) != plain(task), !found.contains(reading) else { return }
            found.append(reading)
        }
        if let story = story(text) { add("calcule \(story)") }
        if parts.count > 1 {
            for index in parts.indices.dropFirst() {
                let said = bare(parts[index])
                guard let topic = topic(parts[index - 1]) else { continue }
                let to = "(?:(?:va|voir|lire|ouvre|ouvrir|ouvres|m'ouvres|montre|montrer|affiche|afficher|trouve|cherche|mets)(?:[- ]moi)? ?)?(?:sur )?"
                if let page = groups("\(to)(?:tu m'ouvres |tu me montres |tu m'affiches )?(?:sa|leur|la|une) (?:page|fiche)( wikip[ée]dia)?(?: du pays| du film| du livre| de la ville| web)?", said) {
                    add("va sur la page\(page[1] ?? "") de \(topic)")
                } else if let hit = groups("(?:cherche|chercher|regarde|regarder|trouve|trouver|voir|va voir)(?:[- ]moi)?(?:[- ](?:ça|la|le|les))? sur (.+)", said), let place = hit[1],
                    KnownSite.named(plain(place).joined(separator: " ")) != nil || siteAddress(place) != nil {
                    add("cherche \(topic) sur \(place)")
                } else if groups("(?:la|le|les|l') ?(?:chercher|trouver|retrouver)|(?:cherche|trouve|retrouve)(?:[- ]moi)?[- ](?:ça|la|le|les)", said) != nil {
                    add("cherche \(topic)")
                } else if groups("(?:voir|ouvrir|ouvre|montre|affiche|lire|va|aller)(?:[- ]moi)?[- ](?:ça|la|le|les|dessus)|(?:la|le|les|l') ?(?:voir|ouvrir|lire|afficher)", said) != nil {
                    add("ouvre \(topic)")
                } else if groups("(?:tu as|t'as|vous avez|il y a|y a|y a-t-il|ils ont)(?: ça| (?:un|une|des) (?:article|page|vidéo|vidéos|truc|trucs|infos))?(?: là-dessus| dessus| sur ça)?", said) != nil {
                    add("regarde s'il y a quelque chose sur \(topic)")
                } else if let hit = groups("((?:trouve|cherche|montre|mets)(?:[- ]moi)? .+ \\p{L}+r) ça", said), let lead = hit[1] {
                    add("\(lead) \(topic)")
                }
            }
        }
        // The command by itself; the last one said counts first.
        for part in parts.reversed() {
            let said = bare(part)
            let words = plain(said)
            guard let first = words.first else { continue }
            let ranked = words.prefix(3).contains { ["premier", "premiere", "deuxieme", "troisieme", "quatrieme", "cinquieme", "dernier", "derniere", "second", "seconde"].contains($0) }
            // "FaceTime s'il te plaît, je dois appeler" is the app's name.
            let isAppName = parts.count > 1 && words.count <= 3 && AppIndex.shared.named(said) != nil
            if isAppName { add("ouvre \(said)") }
            if first == "page" || (words.prefix(2) == ["la", "page"]) { add("va sur \(said)") }
            if infinitive(first) != nil && !["etre", "avoir", "dire", "vouloir", "faire"].contains(infinitive(first)!) || ranked { add(said) }
            if ["note", "notez", "ecris", "ecrit"].contains(first), words.count == 1, let after = parts.firstIndex(of: part).map({ parts.dropFirst($0 + 1) }), !after.isEmpty {
                found.insert("écris \(after.joined(separator: ", "))", at: 0)
            }
        }
        return found
    }

    /// Sums told as a story: "on est 4 et l'addition fait 92 euros".
    private static func story(_ text: String) -> String? {
        let said = fold(text).replacingOccurrences(of: "[^a-z0-9%.,]+", with: " ", options: .regularExpression)
        guard said.contains("combien") || said.contains("chacun") || said.contains("par personne") else { return nil }
        let n = "([0-9]+(?:[.,][0-9]+)?)", money = " ?(?:euros?|balles)\\b"
        func find(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: pattern), let match = regex.firstMatch(in: said, range: NSRange(said.startIndex..., in: said)) else { return nil }
            return (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: said).map { String(said[$0]) } }
        }
        if let hit = find("\(n) ?(?:%|pour ?cent) (?:de )?(?:reduction|remise|rabais|promo|moins)[a-z ]* (?:sur|de|a) [a-z ]*?\(n)") { return "\(hit[1]) - \(hit[0]) % de \(hit[1])" }
        if said.contains("chacun") || said.contains("par personne") || said.contains("par tete") {
            if let hit = find("(?:on est|nous sommes|on sera|a|pour|entre) \(n)\\b(?!\(money)).*? \(n)\(money)") { return "\(hit[1]) / \(hit[0])" }
            if let hit = find("\(n)\(money).*?(?:on est|nous sommes|on sera|a|pour|entre|par|en) \(n)\\b") { return "\(hit[0]) / \(hit[1])" }
        }
        return nil
    }
}
