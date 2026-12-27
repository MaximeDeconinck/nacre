import Foundation

// ---------------------------------------------------------------------------
// Quantities: "300 g de farine" stays 300 g
//
// LFM3 read "15 crêpes" and "300 g de farine" on one page and wrote "15 g de
// farine". Every quantity of an answer is looked up on the page: put right
// when the page gives one for the same thing, pointed out when it does not.
// ---------------------------------------------------------------------------

enum Quantities {
    private static let number = "\\d+(?:[.,/]\\d+)?"
    private static let unit = "(?:kg|g|mg|cl|ml|dl|l|grammes?|litres?|cuill[eè]res? [aà] (?:soupe|caf[eé])|c\\. ?[aà] ?[sc]\\.?|sachets?|pinc[eé]es?|verres?|gousses?|tranches?)"
    private static let stated = try! NSRegularExpression(pattern: "(?<![\\d.,/])(\(number)) ?(\(unit)) (?:de |d['’])(\\p{L}{3,})", options: .caseInsensitive)

    private static func flat(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "[\\s\u{A0}\u{202F}]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "' ", with: "'")
    }

    private struct Quantity { var amount: String, unit: String, thing: String, range: Range<String.Index> }

    private static func all(in text: String) -> [Quantity] {
        stated.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { hit in
            guard let amount = Range(hit.range(at: 1), in: text), let unit = Range(hit.range(at: 2), in: text), let thing = Range(hit.range(at: 3), in: text) else { return nil }
            return Quantity(amount: String(text[amount]), unit: String(text[unit]), thing: plainKey(String(text[thing])), range: amount.lowerBound..<unit.upperBound)
        }
    }

    private static func plainKey(_ text: String) -> String { text.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR")) }

    static func checked(_ answer: String, against page: String) -> String {
        if Tongue.current == .english { return English.checked(answer, against: page) }
        var answer = answer
        let known = all(in: flat(page))
        guard !known.isEmpty else { return answer }
        var unsure: [String] = []
        for said in all(in: answer).reversed() {
            let same = known.filter { $0.thing == said.thing }
            if same.contains(where: { $0.amount == said.amount && plainKey($0.unit) == plainKey(said.unit) }) { continue }
            let given = Set(same.map { "\($0.amount) \($0.unit)" })
            if given.count == 1, let right = given.first { answer.replaceSubrange(said.range, with: right) }
            else if !(" " + plainKey(flat(page))).contains(" " + plainKey(flat(String(answer[said.range]))) + " ") { unsure.append(String(answer[said.range])) }
        }
        return unsure.isEmpty ? answer : answer + " À vérifier sur la page : \(unsure.reversed().joined(separator: ", "))."
    }
}
