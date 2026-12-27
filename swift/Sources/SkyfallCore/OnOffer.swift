import Foundation

// ---------------------------------------------------------------------------
// OnOffer: "je prends le moins cher", "I've got a voucher, it's SPRING15"
//
// Which price is the lowest and where a code goes can be read off the screen:
// no model is needed, and a small one is often wrong about it.
// ---------------------------------------------------------------------------

enum OnOffer {
    private static let price = "(?:[£$€] ?(\\d[\\d .,\u{A0}\u{202F}]*)|(\\d[\\d .,\u{A0}\u{202F}]*?) ?(?:€|euros?|EUR|GBP|USD))"

    /// The figure of "£39.90", "1 284,16 €", "$1,250".
    static func amount(in label: String) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: price, options: .caseInsensitive), let hit = regex.firstMatch(in: label, range: NSRange(label.startIndex..., in: label)),
            let range = Range(hit.range(at: 1), in: label) ?? Range(hit.range(at: 2), in: label) else { return nil }
        var figures = label[range].filter { $0.isNumber || ".,".contains($0) }
        while let last = figures.last, ".,".contains(last) { figures.removeLast() }
        // Two figures after the last mark are cents; any other mark only groups.
        if let mark = figures.lastIndex(where: { ".,".contains($0) }), figures.distance(from: mark, to: figures.endIndex) != 4 {
            return Double(figures[..<mark].filter(\.isNumber) + "." + figures[figures.index(after: mark)...])
        }
        return Double(figures.filter(\.isNumber))
    }

    /// "Je prends le moins cher": the control of the lowest price there is.
    static func cheapest(_ task: String, elements: [Element]) -> Element? {
        let said = French.plain(task), plain = said.joined(separator: " ")
        func has(_ pattern: String) -> Bool { plain.range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil }
        let least = has("moins chere?s?|cheapest|least expensive|lowest price"), most = has("plus chere?s?|most expensive|priciest|dearest")
        guard least != most, !ToolPick.onlyAsks(task), task.last != "?", has("prends?|prendre|choisis|mets|selectionne|reserve|take|pick|choose|select|go for|go with|give me|grab|have") else { return nil }
        let pressed: Set<String> = ["AXButton", "AXLink", "AXRadioButton", "AXRow", "AXCell", "AXMenuItem"]
        let shown = elements.filter { $0.enabled && $0.menu == nil }
        var offers: [(value: Double, control: Element, words: Set<String>)] = []
        for (index, one) in shown.enumerated() {
            guard let value = amount(in: one.label) else { continue }
            if pressed.contains(one.role) { offers.append((value, one, Set(French.plain(one.label)))); continue }
            // "12:31, £39.90" and its button "Select the 12:31" after it.
            guard let next = shown[(index + 1)...].first(where: { pressed.contains($0.role) || amount(in: $0.label) != nil }), amount(in: next.label) == nil, next.role == "AXButton",
                next.label.rangeOfCharacter(from: .decimalDigits) != nil || French.plain(next.label).first.map({ ["select", "choose", "book", "add", "choisir", "selectionner", "reserver", "ajouter"].contains($0) }) == true else { continue }
            offers.append((value, next, Set(French.plain(one.label + " " + next.label))))
        }
        // "Assis, mais au moins cher": only those that say so.
        for word in Set(said) where word.count > 3 && !["moins", "chere", "cher", "plus", "cheapest", "expensive", "least", "prends", "take", "select"].contains(word) {
            let fits = offers.filter { offer in offer.words.contains { $0 == word || $0.hasPrefix(word) || word.hasPrefix($0) && $0.count > 3 } }
            if !fits.isEmpty { offers = fits }
        }
        guard offers.count > 1, let best = offers.min(by: { least ? $0.value < $1.value : $0.value > $1.value }), offers.filter({ $0.value == best.value }).count == 1, !isHighRisk(best.control) else { return nil }
        return best.control
    }

    /// "J'ai une réduction, c'est HIVER10": the code and the field for it.
    static func code(_ task: String, elements: [Element]) -> (text: String, field: Element)? {
        guard task.range(of: "\\b(?:codes?|promo|réduc\\p{L}*|bons?|coupons?|vouchers?|discount|remise|parrainage|cadeau|gift)\\b", options: [.regularExpression, .caseInsensitive]) != nil,
            let found = task.range(of: "\\b(?=[A-Z0-9-]*[A-Z])(?=[A-Z0-9-]*\\d)[A-Z0-9][A-Z0-9-]{3,}\\b", options: .regularExpression) else { return nil }
        let fields = elements.filter { one in
            one.enabled && ["AXTextField", "AXTextArea"].contains(one.role) && !Set(French.plain(one.label)).isDisjoint(with: ["code", "promo", "promotion", "coupon", "voucher", "discount", "reduction", "cadeau", "gift", "parrainage"])
        }
        return fields.count == 1 ? (String(task[found]), fields[0]) : nil
    }
}
