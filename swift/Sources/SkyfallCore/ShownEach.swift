import Foundation

// ---------------------------------------------------------------------------
// A task shown with one thing of a list, on a page with a button for each
//
// "Ajouter au panier Saumon fumé" is not pressed again for the blinis: what the
// buttons all say is kept, and the one for the next thing is found by what it
// is for. The words decide when they can; between several that fit, d1 does.
// ---------------------------------------------------------------------------

extension Shown {
    /// What the buttons of such a page all say, around the thing each is for.
    public struct Each: Codable, Equatable, Sendable {
        public var role: String, before: String, after: String
        public init(role: String, before: String, after: String) { (self.role, self.before, self.after) = (role, before, after) }

        /// The thing this button is for; nil for another kind of button.
        public func thing(_ name: String) -> String? {
            let words = Each.words(name), first = Each.words(before), last = Each.words(after)
            guard words.count > first.count + last.count, Array(words.prefix(first.count)) == first, Array(words.suffix(last.count)) == last else { return nil }
            let thing = words.dropFirst(first.count).dropLast(last.count).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " :,-\"“”«»'"))
            return thing.isEmpty ? nil : thing
        }

        /// The buttons of this kind, in the order of the page.
        public func things(in screen: [Element]) -> [(element: Element, name: String)] {
            screen.filter { $0.enabled && $0.menu == nil && $0.role == role }.compactMap { element in thing(element.shownName).map { (element, $0) } }
        }

        /// "Ajouter au panier"
        public var label: String { after.isEmpty ? before : before + " … " + after }

        static func words(_ text: String) -> [String] { text.split(whereSeparator: \.isWhitespace).map(String.init) }
        private static let places: Set = ["panier", "caddie", "liste", "favoris", "basket", "cart", "bag", "trolley", "list", "favorites", "favourites", "wishlist"]

        /// What this button shares with the others of the page; nil when it
        /// stands alone or says no thing.
        public static func of(_ button: Element, in screen: [Element]) -> Each? {
            let mine = words(button.shownName)
            guard mine.count >= 3, ["AXButton", "AXLink"].contains(button.role) else { return nil }
            let others = Set(screen.filter { $0.enabled && $0.menu == nil && $0.role == button.role && $0.shownName != button.shownName }.map(\.shownName)).map(words)
            let shared = others.compactMap { other -> (first: Int, last: Int)? in
                let most = min(mine.count, other.count) - 1, first = min(most, zip(mine, other).prefix { $0 == $1 }.count)
                let last = min(most - first, zip(mine.reversed(), other.reversed()).prefix { $0 == $1 }.count)
                return first >= 1 && first + last >= 2 ? (first, last) : nil
            }
            // Two things may begin alike: only what many of them say is the button's.
            var first = (1..<mine.count).last { count in shared.filter { $0.first >= count }.count * 5 >= max(1, shared.count) * 2 && !shared.isEmpty } ?? 0
            let alike = shared.filter { $0.first >= first }
            var last = alike.map(\.last).min() ?? 0
            // "Ajouter au panier" ends at its place, whatever comes after it.
            func isPlace(_ word: String) -> Bool { places.contains(plain(word).trimmingCharacters(in: .punctuationCharacters)) }
            if let place = mine.prefix(5).firstIndex(where: isPlace), place >= 1, place < mine.count - 1, first == 0 || place < first { (first, last) = (place + 1, 0) }
            if first == 0, isPlace(mine[mine.count - 1]), mine.count >= 4 { (first, last) = (1, 2) }
            guard first >= 1, first + last >= 2, first + last < mine.count else { return nil }
            return Each(role: button.role, before: mine.prefix(first).joined(separator: " "), after: mine.suffix(last).joined(separator: " "))
        }
    }

    /// Which of these things is the one on the list; nil when none is. The site
    /// puts the likeliest first: d1 takes another only when it is sure of it.
    public static func pick(_ wanted: String, among things: [String], model: (any ChoosingModel)?) throws -> Int? {
        let list = fitting(wanted, among: things)
        if list.fits && list.places.count == 1 || model == nil { return list.fits ? list.places.first : nil }
        guard let model, !list.places.isEmpty else { return nil }
        let ranked = try rank(wanted, among: list.places.map { things[$0] }, model: model)
        return chosen(ranked, fits: list.fits).map { list.places[$0] }
    }

    /// The ones that say every word of it, or else all of them.
    static func fitting(_ wanted: String, among things: [String]) -> (places: [Int], fits: Bool) {
        let small: Set = ["de", "du", "des", "le", "la", "les", "un", "une", "au", "aux", "et", "en", "pour", "the", "of", "and", "for", "with", "avec"]
        func words(_ text: String) -> [String] {
            plain(text).split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !small.contains($0) && $0.count > 1 }.map {
                ["st": "saint", "ste": "sainte"][$0] ?? ($0.count > 3 && "sx".contains($0.last!) ? String($0.dropLast()) : $0)
            }
        }
        let asked = words(wanted)
        guard !asked.isEmpty else { return ([], false) }
        let fits = things.indices.filter { Set(words(things[$0])).isSuperset(of: asked) }
        return (Array((fits.isEmpty ? Array(things.indices) : fits).prefix(8)), !fits.isEmpty)
    }

    /// Each one asked about apart: alike ones would share the marks of a choice.
    static func rank(_ wanted: String, among things: [String], model: any ChoosingModel) throws -> [Double] {
        try model.sure(things.map { "Is “\($0)” simply “\(wanted)”, and not another product or a dish made with it?" }, about: "Shopping list: \(wanted)")
    }

    static func chosen(_ ranked: [Double], fits: Bool) -> Int? {
        guard let best = ranked.indices.max(by: { ranked[$0] < ranked[$1] }) else { return nil }
        return ranked.firstIndex { $0 >= 0.5 } ?? (fits ? best : nil)
    }

    // MARK: A list

    static let lists: Set<String> = ["com.apple.textedit", "com.apple.notes"]
    /// Where a list of things to do or to buy may stand.
    public static func isList(_ app: String?) -> Bool { app.map { lists.contains($0.lowercased()) } ?? false }

    /// The things on a list, one a line, without its title and its bullets.
    public static func items(of text: String) -> [String] {
        let lines = text.replacingOccurrences(of: "\u{2028}", with: "\n").components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let start = lines.firstIndex(where: { !$0.isEmpty }) else { return [] }
        let rest = lines[(start + 1)...], isTitle = lines[start].hasSuffix(":") || (rest.first?.isEmpty ?? false) && rest.filter { !$0.isEmpty }.count > 1 && zip(rest.dropFirst(), rest.dropFirst(2)).contains { !$0.isEmpty && !$1.isEmpty }
        return (isTitle ? Array(rest) : Array(lines[start...])).compactMap { line in
            let bare = line.replacingOccurrences(of: "^(?:[-–—•*◦▪☐☑✓✔︎]+|\\[[ xX]?\\]|\\d{1,2}[.)])\\s*", with: "", options: .regularExpression)
            return bare.isEmpty ? nil : bare
        }
    }
}
