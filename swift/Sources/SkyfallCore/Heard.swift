import Foundation

/// What a voice leaves in a transcript and no one means: "euh", and a word
/// said twice while looking for the next one.
enum Heard {
    /// Said twice on purpose.
    private static let doubled: Set<String> = [
        "nous", "vous", "très", "non", "oui", "si", "bla", "ha", "hein", "tout", "bien", "cha", "that", "had", "no", "bye", "dur", "chut", "toc",
    ]
    private static let typing: Set<String> = ["taper", "ecrire", "saisir", "noter"]

    static func cleaned(_ text: String) -> String {
        // Said before anything is known of the request, its language included.
        if (Tongue.fixed ?? Tongue.of(text)) == .english { return englishCleaned(text) }
        guard !text.contains(where: { "\"«“\n".contains($0) }) else { return text }
        let hesitation = "(?:(?<=^)|(?<=[\\s,]))(?:euh+|heu+|hum+|hmm+)(?:\\s*(?:,|\\.\\.\\.|…))?(?:\\s+|(?=[.?!]*$))"
        var result = text.replacingOccurrences(of: hesitation, with: "", options: [.regularExpression, .caseInsensitive])
        guard !result.trimmingCharacters(in: CharacterSet(charactersIn: " ,.?!")).isEmpty else { return text }
        // What is dictated stays as it was said, but for its verb.
        let isDictated = French.plain(withoutPoliteOpening(result)).first.flatMap(French.infinitive).map(typing.contains) == true
        if !isDictated { result = homophones(withoutFiller(result)) }
        result = sameSound(result, isDictated: isDictated)
        let word = "[\\p{L}'’]+"
        let twice = "(?<![\\p{L}\\p{N}'’\\-])(\(word)(?: \(word))?),? \\1(?![\\p{L}\\p{N}'’\\-])"
        guard let regex = try? NSRegularExpression(pattern: twice, options: .caseInsensitive) else { return result }
        var from = result.startIndex
        while let match = regex.firstMatch(in: result, range: NSRange(from..., in: result)),
            let all = Range(match.range, in: result), let one = Range(match.range(at: 1), in: result) {
            let said = result[one].lowercased(), second = result[all].dropFirst(result[one].count).drop { " ,".contains($0) }
            // "Duran Duran" is a name.
            let isName = all.lowerBound > result.startIndex && result[one].first?.isUppercase == true && second.first?.isUppercase == true
            let start = result.distance(from: result.startIndex, to: all.lowerBound)
            if doubled.contains(said) || isName {
                from = all.upperBound
            } else if isDictated, start > 0 {
                break
            } else {
                result.replaceSubrange(all, with: String(result[one]))
                from = result.index(result.startIndex, offsetBy: start)
            }
        }
        return result
    }
}

extension Heard {
    /// "Tiens, remplis ça", "c'est combien déjà mon loyer": words that only
    /// hold the floor.
    private static func withoutFiller(_ text: String) -> String {
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        let opening = "^(?:(?:tiens|sinon|du coup|en fait|au fait|dis donc|bon ben|bon alors|ah oui|maintenant)(?:,\\s*|\\s+)|(?:bon|alors|allez|dis|ok|ah|oh|ben|bah|oui|voilà|non mais|écoute),\\s*)(?=\\S+\\s+\\S)(?!compte |bon )"
        let ending = "(?<=\\S\\s\\S{1,30}),?\\s+(?:au fait|en fait|du coup|au juste|déjà|stp|steuplaît)(?=\\s*[?.!]*$)"
        var result = text
        for _ in 0..<2 { result = result.replacingOccurrences(of: opening, with: "", options: options) }
        result = result.replacingOccurrences(of: ending, with: "", options: options)
        // "C'est combien déjà mon loyer".
        result = result.replacingOccurrences(of: "\\b(combien|quand|où|quoi|comment) déjà (?=\\p{L})", with: "$1 ", options: options)
        return result
    }

    /// "Entoure ça date de naissance", "le quel", "sa tombe quel jour".
    private static func homophones(_ text: String) -> String {
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        var result = text
        for (said, meant) in [
            // "Et du coup, en fromage râpé ?"
            ("^((?:et|bon|alors|mais|ben) )?du co[uû]ts?,\\s*", "$1"),
            // "Mets-moi les deux dans le panier, la théière et la bougie".
            ("^(?:vas-y,? |allez,? )?((?:mets|ajoute|prends|range|glisse)(?:[ -]moi)?) (?:les (?:deux|trois|quatre)|tout ça|ça) ((?:dans|au|à|sur) [^,]{3,30}), ((?:le |la |les |l'|l’|un |une )[^,]{2,60} et (?:le |la |les |l'|l’|un |une )[^,.!?]{2,40})[ .!?]*$", "$1 $3 $2"),
            ("^en cadre(?=[ -]moi )", "encadre"), ("\\b(un |d'|l'|cet |quel )à compte\\b", "$1acompte"),
            // "Et sur YouTube, y aurait pas des extraits de ses films ?"
            ("^(?:et )?sur (youtube|google|wikipédia|amazon|marmiton|vinted|leboncoin),? (?:il )?y (?:a|aurait)(?:[ -]t[ -]il)?(?: pas)? (des |un |une |de |d')(.+?)[ ?!.]*$", "cherche $2$3 sur $1"),
            ("^(?!et |puis )((?:le |la |les |l'|mon |ma |mes )[^,]{3,60}),? (entoure|souligne|encadre|surligne)[ -](?:le|la|les)\\b.*$", "$2 $1"),
            ("\\b(plus|moins) (?:chair|chaire|cherre)s?\\b", "$1 cher"),
            ("^le quel(?= )", "lequel"), ("^la quelle(?= )", "laquelle"), ("\\b(plus|moins) prêts? (?=du |de |d'|des )", "$1 près "),
            ("\\bsa (?=(?:tombe (?:quel|un |le |en |bien|mal|quand)|fait|coûte|prend|marche|veut|va|vaut|dure|se trouve|m'a|me|donne|existe|commence|ouvre|ferme|finit|s'appelle)(?:\\b|(?<= )))", "ça "),
            ("\\b((?:entoure|souligne|encadre|surligne|montre|trouve)[rz]?(?:[ -]moi)?) ça (?=(?!en |avec |sur |dans |là|avant |à |de |du |pour |par )\\p{Ll}+ (?:de|du|d'))", "$1 sa "),
        ] { result = result.replacingOccurrences(of: said, with: meant, options: options) }
        return result
    }

    private static let this = "(?=(?:moi|le|la|les|ce|cet|cette|ces|ça|un|une|mon|ma|mes|son|sa|ses|leur|leurs|notre|nos|votre|vos|tout|toute|tous) |l['’])"
    /// Written another way than the order that sounds the same. Read at the
    /// start of a request, where only an order makes sense.
    private static let orders: [(String, String)] = [
        ("remplit?e?s? \(this)", "remplis "), ("(?:joint|juin|joints) \(this)", "joins "), ("en ?tour[es]? \(this)", "entoure "), ("baise \(this)", "baisse "),
        ("(?:fait|faits|fais) \(this)", "fais "), ("(?:met|mes|m['’]est) (?=(?:le|la|les|ce|cet|cette|ces|ça|un|une|mon|ma|en) |l['’])", "mets "),
        ("(?:lit|lie|lits) \(this)", "lis "), ("(?:éteint|atteint|étain) \(this)", "éteins "), ("(?:descend|descente) (?=un peu|en bas|tout|jusqu|à |au )", "descends "),
        ("écrit (?!par |en )", "écris "), ("envoi \(this)", "envoie "), ("traduit \(this)", "traduis "),
        // "Mais" begins an order only when no verb follows.
        ("mais (?=(?:un|une) (?:minuteur|minuterie|rappel|alarme|réveil|note|rendez|événement|chronom))", "mets "),
        ("mais (?=(?:ce|cet|cette|ces|ça|le|la|les|mon|ma|mes|l['’])(?: ?(?:(?!est |sont |a |ont |était )[^?]){1,40})? (?:dans|sur|à gauche|à droite|en plein|en haut|en bas|à la|à côté|au) ?[^?]*$)", "mets "),
        ("mais (?=en (?:mode|vue|pause|plein|gras|italique|silencieux)\\b)", "mets "),
    ]

    /// "Joint mon CV", "range ses fichiers": what French writes in several
    /// ways and says in one.
    fileprivate static func sameSound(_ text: String, isDictated: Bool) -> String {
        var result = text
        // After "et" too, unless the words are for someone else.
        let start = isDictated ? "^" : "(?:^|(?<=, puis )|(?<= et )|(?<= puis ))"
        for (said, meant) in orders {
            guard let found = result.range(of: start + said, options: [.regularExpression, .caseInsensitive]) else { continue }
            let isFirst = found.lowerBound == result.startIndex && result.first?.isUppercase == true
            result.replaceSubrange(found, with: isFirst ? meant.prefix(1).uppercased() + meant.dropFirst() : meant)
        }
        // "Ses fichiers" of an order are the ones in front of the person.
        let several = "(^(?:range|trie|classe|renomme|copie|supprime|compresse|sélectionne|ouvre|ferme|déplace|regroupe|joins|envoie|mets)[rz]?(?: moi| tous| toutes)?) ses (?=(?:\\d+ |deux |trois |quatre )?(?:fichiers?|dossiers?|documents?|papiers?|photos?|images?|fenêtres?|onglets?|pages?|lignes?|factures?)\\b)"
        return result.replacingOccurrences(of: several, with: "$1 ces ", options: [.regularExpression, .caseInsensitive])
    }
}

/// "Quinze", "deux cent vingt-trois", "quatre-vingt-dix": numbers in words.
enum SpokenNumber {
    private static let units: [String: Int] = [
        "zero": 0, "un": 1, "une": 1, "deux": 2, "trois": 3, "quatre": 4, "cinq": 5, "six": 6, "sept": 7, "huit": 8, "neuf": 9, "dix": 10,
        "onze": 11, "douze": 12, "treize": 13, "quatorze": 14, "quinze": 15, "seize": 16, "vingt": 20, "vingts": 20, "trente": 30,
        "quarante": 40, "cinquante": 50, "soixante": 60, "septante": 70, "huitante": 80, "nonante": 90,
    ]

    static func value(_ words: [String]) -> Int? {
        var total = 0, group = 0, last = Int.max
        guard !words.isEmpty, words.last != "et" else { return nil }
        for word in words {
            switch word {
            case "et": guard group > 0 else { return nil }
            case "cent", "cents":
                guard group < 10 else { return nil }
                group = max(1, group) * 100
                last = 100
            case "mille":
                guard total == 0 else { return nil }
                total = max(1, group) * 1000
                group = 0
                last = 1000
            default:
                guard let unit = units[word] else { return nil }
                if unit == 20, group % 100 == 4 {
                    group += 76
                } else {
                    // "Dix-sept" and "soixante-douze", but not "trois quatre".
                    guard group == 0 && last > unit || unit < last && last >= 20 || last == 10 && unit > 6 && unit < 10 else { return nil }
                    group += unit
                }
                last = unit
            }
        }
        return total + group
    }

    /// The numbers in words of a text as digits.
    static func digits(in text: String) -> String {
        var out: [String] = [], run: [String] = []
        func flush() {
            // "Quatorze heures vingt et que…": the "et" goes with what follows.
            let isOpen = run.last == "et", number = isOpen ? Array(run.dropLast()) : run
            if let value = value(number) { out += [String(value)] + (isOpen ? ["et"] : []) } else { out += run }
            run = []
        }
        for word in text.split(separator: " ").map(String.init) {
            if units[word] != nil || ["cent", "cents", "mille"].contains(word) || word == "et" && !run.isEmpty {
                run.append(word)
            } else {
                flush()
                out.append(word)
            }
        }
        flush()
        return " " + out.joined(separator: " ") + " "
    }
}

extension French {
    /// "Il est où mon carnet d'adresses ? Ouvre Contacts": the question was
    /// thinking aloud, the command is what is wanted.
    static func lastRequest(_ task: String) -> String {
        if Tongue.current == .english { return English.lastRequest(task) }
        guard let mark = task.range(of: "? ", options: .backwards) else { return task }
        let last = task[mark.upperBound...].trimmingCharacters(in: .whitespaces), words = plain(last)
        guard words.count >= 2, !last.contains("?"), let verb = words.first.flatMap(infinitive),
            ["ouvrir", "cliquer", "lancer", "aller", "afficher", "fermer"].contains(verb),
            Set(words).isDisjoint(with: ["ca", "le", "y", "dessus"]) || words.count > 2 && !["le", "la", "les", "ca", "y", "dessus"].contains(words.last!) else { return task }
        return last
    }
}

extension French {
    /// "Clique là", "c'est quoi ça", "à quoi il sert ce bouton": the control
    /// under the mouse, when nothing names another one.
    static func pointerRequest(_ task: String) -> PointerRequest? {
        let said = plain(sumWords(task)).joined(separator: " ")
        let this = "(?:ca|la|ici|la dessus|ici meme|ce qu il y a sous (?:la|ma) souris|(?:ce|cet|cette) (?:bouton|icone|lien|truc|case|onglet|menu|chose|machin)(?: la| ci)?)"
        func matches(_ pattern: String) -> Bool { said.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }
        if matches("(?:clique|cliquer|appuie|appuyer)(?: moi)?(?: sur)? \(this)") { return .click }
        let what = "(?:ca|ce truc|ce bouton|cette icone|ce machin|ce lien|ce menu|cette case|ce symbole|ce logo)(?: la)?"
        return matches("(?:c est quoi|qu est ce que c est(?: que)?|ca sert a quoi|a quoi (?:ca )?(?:sert|il sert|elle sert)|il sert a quoi|elle sert a quoi|ca fait quoi|il fait quoi|qu est ce que fait) \(what)|\(what) (?:ca |il |elle )?(?:c est quoi|sert a quoi|fait quoi)|a quoi ca sert(?: ca)?|a quoi sert \(what)|qu est ce qu il y a sous (?:la|ma) souris") ? .describe : nil
    }
}
