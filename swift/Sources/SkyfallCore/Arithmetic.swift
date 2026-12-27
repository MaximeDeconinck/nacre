import Foundation

/// "Calcule 1000 × 57", "combien ça fait 20 % de 350 ?": worked out here, and
/// typed when the Calculator is in front.
struct Arithmetic: Equatable {
    /// As the Calculator takes it: "1000*57".
    let keys: String
    /// As it is read: "1 000 × 57 = 57 000".
    let answer: String

    private static let openings = [
        "calcule moi", "calcule", "calculer", "calculate", "combien ca fait", "combien est ce que ca fait", "combien font", "combien fait",
        "combien est ce que font", "ca fait combien", "c est combien", "fais", "fais moi",
        "c est quoi", "ca donne quoi", "ca fait quoi", "quel est le resultat de", "donne moi", "dis moi", "tu peux calculer",
    ]
    private static let endings = ["ca fait combien", "font combien", "fait combien", "c est combien", "egale combien", "egal", "s il te plait"]
    private static let spoken: [(String, String)] = [
        ("multiplie par", "*"), ("divise par", "/"), ("pour cent de", "%"), ("pourcent de", "%"), ("% de", "%"), ("fois", "*"),
        ("times", "*"), ("sur", "/"), ("plus", "+"), ("moins", "-"), ("x", "*"), ("×", "*"), ("÷", "/"), (":", "/"), ("−", "-"), ("–", "-"),
    ]

    /// "Quinze pour cent de quatre-vingts euros", "si on divise 126 euros à
    /// quatre, ça fait combien chacun".
    private static func worded(_ request: String) -> String {
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        // "Ça fait combien, 15 % de 84 ?"
        var text = request.replacingOccurrences(of: "(?<=combien|quoi) ?, ", with: " ", options: options).replacingOccurrences(of: " ?(?:pour cents?|%) (?=de |sur )", with: " pourcent ", options: options)
        if text.range(of: "pourcent (?:de|sur) ", options: options) != nil {
            text = text.replacingOccurrences(of: "pourcent sur ", with: "pourcent de ", options: options).replacingOccurrences(of: " ?(?:euros?|€|balles)", with: "", options: options)
            if text.range(of: "^(?:combien|c'est|calcule|ça)", options: options) == nil { text = "calcule " + text }
        }
        return text.replacingOccurrences(
            of: "^(?:si )?(?:on |je )?(?:divise|partage|sépare)[rs]? (.+?)(?: euros| €)? (?:à|par|en|entre)(?: nous)? (\\S+?)(?: personnes| parts| amis)?(?:,? ?(?:ça fait|c'est|on doit|on paie) combien(?: chacune?| par personne| par tête)?)? *\\??$", with: "calcule $1 divisé par $2", options: options
        )
    }

    init?(_ request: String, decimalSeparator: String = Locale.current.decimalSeparator ?? ",") {
        // English is put into signs first, "18 * 24", and worked out below.
        let request = Tongue.current == .english ? English.sumKeys(request).map { "calcule " + $0.replacingOccurrences(of: "%", with: "% de") } ?? request : request
        var text = " " + Self.worded(French.sumWords(request)).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr"))
            .replacingOccurrences(of: "[’'\u{2010}]", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "(?<=\\p{L})-(?=\\p{L})", with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " .?!=")) + " "
        text = text.replacingOccurrences(of: "[\\s\u{A0}\u{202F}]+", with: " ", options: .regularExpression)
        // "On est 14 à 23 euros chacun".
        var isAsked = false
        let each = " ([0-9.,]+) (?:personnes? |places? |billets? )?a ([0-9.,]+) (?:euros?|€|balles) (?:chacune?|par personne|la place|l unite|piece|le billet|par tete)"
        if let range = text.range(of: each, options: .regularExpression) {
            let numbers = text[range].split(separator: " ").filter { $0.first?.isNumber == true }
            if numbers.count == 2 { (text, isAsked) = (" \(numbers[0]) * \(numbers[1]) ", true) }
        }
        for opening in Self.openings.sorted(by: { $0.count > $1.count }) where text.hasPrefix(" \(opening) ") {
            text = String(text.dropFirst(opening.count + 1))
            isAsked = true
            break
        }
        for ending in Self.endings where text.hasSuffix(" \(ending) ") {
            text = String(text.dropLast(ending.count + 1))
            isAsked = true
        }
        // Without a word for it, "24/12" is a date and "3-4" a range.
        guard isAsked || !Set(French.plain(request)).isDisjoint(with: ["fois", "plus", "moins", "divise", "multiplie"]) || text.contains(where: { "×÷+*".contains($0) }) else { return nil }
        text = SpokenNumber.digits(in: text)
        for (word, sign) in Self.spoken {
            let isWord = word.first!.isLetter && word != "x"
            text = isWord ? text.replacingOccurrences(of: " \(word) ", with: " \(sign) ")
                : word == "x" ? text.replacingOccurrences(of: "(?<=[0-9 ])x(?=[0-9 ])", with: "*", options: .regularExpression)
                : text.replacingOccurrences(of: word, with: sign)
        }
        // "1 000" is one number, "10 20" is none.
        text = text.replacingOccurrences(of: "(?<=[0-9]) (?=[0-9]{3}(?![0-9]))", with: "", options: .regularExpression)
            .replacingOccurrences(of: " *([-+*/%]) *", with: " $1 ", options: .regularExpression)
            .replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        let parts = text.split(separator: " ").map(String.init)
        guard parts.count >= 3, parts.count % 2 == 1, parts.count < 40 else { return nil }
        var values: [Decimal] = [], signs: [String] = [], read: [String] = [], typed = ""
        for (index, part) in parts.enumerated() {
            if index % 2 == 0 {
                guard part.wholeMatch(of: /[0-9]{1,15}(\.[0-9]{1,10})?/) != nil,
                    let value = Decimal(string: part, locale: Locale(identifier: "en_US_POSIX"))
                else { return nil }
                read.append(Self.shown(value))
                typed += part.replacingOccurrences(of: ".", with: decimalSeparator)
                switch signs.last {
                case "*": values[values.count - 1] *= value; signs.removeLast()
                case "%": values[values.count - 1] *= value / 100; signs.removeLast()
                case "/":
                    guard !value.isZero else { return nil }
                    values[values.count - 1] /= value
                    signs.removeLast()
                default: values.append(value)
                }
            } else {
                guard let sign = ["*": "×", "/": "÷", "+": "+", "-": "−", "%": Tongue.say("% de", "% of")][part] else { return nil }
                signs.append(part)
                read.append(sign)
                typed += part == "%" ? "/100*" : part
            }
        }
        var total = values[0]
        for (sign, value) in zip(signs, values.dropFirst()) { total = sign == "+" ? total + value : total - value }
        var exact = total, rounded = Decimal()
        NSDecimalRound(&rounded, &exact, 6, .plain)
        keys = typed
        answer = read.joined(separator: " ").replacingOccurrences(of: " % of", with: "% of") + (rounded == total ? " = " : " ≈ ") + Self.shown(rounded)
    }

    private static func shown(_ value: Decimal) -> String {
        let format = NumberFormatter()
        format.locale = Locale(identifier: Tongue.say("fr_FR", "en_GB"))
        format.numberStyle = .decimal
        format.maximumFractionDigits = 10
        return format.string(from: value as NSDecimalNumber) ?? "\(value)"
    }
}
