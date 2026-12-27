import ApplicationServices
import Foundation

// ---------------------------------------------------------------------------
// Offers: the things a page lists one after the other, on real sites
//
// "Fais un tableau de ces annonces", "c'est lequel le moins cher ?" on Vinted,
// Amazon or Leboncoin. A small model reads sixty of them badly and a few at a
// time. The page itself says where each one starts: they are the children of
// one parent, each with a name and a price. No model, no picture; what is
// scrolled away counts as well.
// ---------------------------------------------------------------------------

public enum Offers {
    /// An element of a page with what it says and what is in it.
    public struct Node: Codable, Sendable {
        public var role: String, said: [String], address: String?, children: [Node]
        public init(_ role: String, _ said: String..., address: String? = nil, children: [Node] = []) { (self.role, self.said, self.address, self.children) = (role, said, address, children) }
        init(role: String, said: [String], address: String?, children: [Node]) { (self.role, self.said, self.address, self.children) = (role, said, address, children) }
    }

    public struct Offer: Sendable, Equatable {
        public var name: String
        /// As the page writes it: "20,00 €".
        public var price: String?
        public var value: Double?
        /// Out of five or ten, as it is written: "4,4".
        public var rating: String?
        public var reviews: Int?
        /// "marque: LEGO, état: Bon état": what the page names itself.
        public var details: [Detail] = []
        public var address: String?
        /// All it says, line by line.
        public var lines: [String] = []
    }
    public struct Detail: Sendable, Equatable { public var name: String, text: String }

    // MARK: What is asked

    public enum Order: Equatable, Sendable { case cheapest, dearest, bestRated }
    public enum Wish: Equatable, Sendable {
        /// `columns`: nil when the request does not say what it wants in it.
        case table(things: String?, columns: [String]?, app: String, order: Order?)
        /// "Les trois moins chers", "le mieux noté"; `among`: "des Sony".
        case pick(Order, count: Int, among: [String])
        case within(Double)
    }

    /// Words for what a page lists, whatever it is.
    private static let anything = "annonces?|articles?|produits?|offres?|resultats?|objets?|listings?|items?|products?|offers?|results?|ads?|things?|ones?|deals?"
    private static let small: Set<String> = ["le", "la", "les", "l", "un", "une", "des", "de", "du", "d", "a", "au", "aux", "en", "et", "ou", "est", "sont", "c", "s", "ces", "cette", "cet", "ce", "ici", "sur", "dans", "page", "liste", "site", "quel", "quelle", "quels", "quelles", "lequel", "laquelle", "lesquels", "lesquelles", "quoi", "moi", "dis", "donne", "trouve", "montre", "qui", "que", "qu", "plus", "moins", "cher", "chere", "chers", "cheres", "mieux", "note", "notee", "notes", "notees", "meilleur", "meilleure", "meilleurs", "meilleures", "avis", "parmi", "tous", "toutes",
        "the", "of", "these", "those", "this", "that", "here", "on", "in", "which", "what", "whats", "is", "are", "me", "show", "tell", "find", "cheapest", "dearest", "best", "rated", "most", "least", "expensive", "one", "ones", "among", "all", "price", "prix", "with", "for", "from", "s", "it", "y", "il"]
    private static let counts = ["deux": 2, "trois": 3, "quatre": 4, "cinq": 5, "six": 6, "sept": 7, "huit": 8, "neuf": 9, "dix": 10, "two": 2, "three": 3, "four": 4, "five": 5, "seven": 7, "eight": 8, "nine": 9, "ten": 10]

    public static func read(_ request: String) -> Wish? {
        let words = French.plain(withoutPoliteEnding(withoutPoliteOpening(request))), said = words.joined(separator: " ")
        func has(_ pattern: String) -> Bool { said.range(of: pattern, options: .regularExpression) != nil }
        let least = "moins cher(?:e?s?)|cheapest|least expensive|lowest priced?", most = "plus cher(?:e?s?)|most expensive|dearest|priciest", best = "mieux notee?s?|meilleures? notes?|meilleurs avis|best rated|highest rated|top rated|best reviewed"
        let order: Order? = has("\\b(?:\(least))\\b") ? .cheapest : has("\\b(?:\(most))\\b") ? .dearest : has("\\b(?:\(best))\\b") ? .bestRated : nil
        // A table first: "un tableau de ces casques, du moins cher au plus cher".
        let make = "(?:fais|faire|cree|creer|prepare|dresse|mets|mettre|range|liste|rassemble|note|copie|recopie|exporte|make|create|build|put|list|copy|export)"
        if let app = tableApp(said), has("^\(make)\\b"), !has("\\b(?:ce|le|cette|this|the) (?:tableau|grille|table|grid)\\b(?!.*\\b(?:ces|these)\\b)") {
            let noun = said.range(of: "\\b(?:ces|toutes ces|tous ces|these|those|all these|(?:toutes |tous )?(?:les|des)|all the|the)(?: \\d+| (?:deux|trois|quatre|cinq|six|dix|vingt))? ([a-z]{3,})", options: .regularExpression).map { said[$0].split(separator: " ").last.map(String.init) } ?? nil
            let isHere = has("\\b(?:ces|these|those)\\b") || has("\\b(?:\(anything))\\b") || has("\\b(?:tout ca|tout cela|all (?:of )?(?:this|that|it))\\b")
            guard isHere else { return nil }
            let sorted: Order? = has("du \(least)|(?:tries?|triees?|classees?|classes?|ranges?|sorted|ordered) (?:par|by) (?:prix|price)|cheapest first|from (?:the )?cheapest") ? .cheapest : has("du \(most)|dearest first|most expensive first") ? .dearest : has("(?:tries?|triees?|classees?|classes?|sorted|ordered) (?:par|by) (?:notes?|ratings?|avis)|best rated first|(?:du|des?) mieux notee?s?") ? .bestRated : nil
            return .table(things: noun, columns: PageTable.columns(request.replacingOccurrences(of: ",? *(?:du (?:moins|plus) cher au (?:plus|moins) cher|du mieux noté.*|(?:tri|class|rang)[ée]e?s? par .*|sorted by .*|ordered by .*|(?:cheapest|dearest|best rated) first)", with: "", options: [.regularExpression, .caseInsensitive])).map { Array($0.dropFirst()) }, app: app, order: sorted)
        }
        if let order {
            guard has("^(?:et |and )?(?:quel|quelle|quels|quelles|lequel|laquelle|lesquels|lesquelles|c est|dis moi|donne moi|trouve(?: moi)?|montre(?: moi)?|le|la|les|which|what|whats|show me|find(?: me)?|tell me|give me|the)\\b") else { return nil }
            let count = Daily.withDigits(said).range(of: "(?:les|the) (\\d{1,2}) ", options: .regularExpression).flatMap { hit in Int(Daily.withDigits(said)[hit].filter(\.isNumber)) } ?? words.lazy.compactMap { counts[$0] }.first ?? 1
            let others = words.filter { word in word.count > 1 && !small.contains(word) && counts[word] == nil && Int(word) == nil && word.range(of: "^(?:\(anything))$", options: .regularExpression) == nil }
            return .pick(order, count: min(max(count, 1), 12), among: others)
        }
        if Tongue.current == .french, let most = Counting.budget(request) { return .within(most) }
        if Tongue.current == .english, let hit = said.range(of: "(?:under|below|less than|up to|at most) (?:£|\\$|€)?(\\d+)", options: .regularExpression), has("^(?:which|what|show|find|list|are there|is there|anything)\\b") { return Double(said[hit].filter(\.isNumber)).map { .within($0) } }
        return nil
    }

    /// "Ouvre-le", "montre-moi l'annonce", once one was told.
    public static func opens(_ request: String) -> Bool {
        let said = French.plain(withoutPoliteEnding(withoutPoliteOpening(request))).joined(separator: " ")
        return said.range(of: "^(?:ouvre|ouvrir|montre|affiche|va voir|open|show)(?: moi| me)? ?(?:le|la|l annonce|cette annonce|l article|cet article|la page|sa page|it|that one|this one|the page|the listing)$|^(?:va|clique|go|click)(?: dessus| to it| on it)$", options: .regularExpression) != nil
    }

    private static func tableApp(_ said: String) -> String? {
        guard said.range(of: "\\b(?:tableau|tableur|numbers|excel|table|spreadsheet)\\b", options: .regularExpression) != nil else { return nil }
        return said.contains("excel") ? "Excel" : "Numbers"
    }

    // MARK: What is answered

    static func sorted(_ offers: [Offer], by order: Order) -> [Offer] {
        func score(_ offer: Offer) -> Double { offer.rating.flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) } ?? 0 }
        switch order {
        case .cheapest: return offers.filter { $0.value != nil }.sorted { $0.value! < $1.value! }
        case .dearest: return offers.filter { $0.value != nil }.sorted { $0.value! > $1.value! }
        // Ten out of ten from one person says little: among equals, the most asked.
        case .bestRated: return offers.filter { $0.rating != nil }.sorted { (score($0), $0.reviews ?? 0) > (score($1), $1.reviews ?? 0) }
        }
    }

    /// Those of a name that was said, when some have it and some do not.
    static func among(_ words: [String], _ offers: [Offer]) -> (offers: [Offer], said: [String]) {
        var kept = offers, said: [String] = []
        for word in words {
            let stem = LongPage.stem(word)
            let hits = kept.filter { offer in French.plain(offer.name + " " + offer.details.map(\.text).joined(separator: " ")).contains { $0 == word || LongPage.stem($0) == stem && word.count > 4 } }
            if !hits.isEmpty, hits.count < kept.count { kept = hits; said.append(word) }
        }
        return (kept, said)
    }

    public static func told(_ wish: Wish, of offers: [Offer]) -> (text: String, first: Offer)? {
        func line(_ offer: Offer) -> String {
            var parts = ["« \(offer.name) »"]
            if Tongue.current == .english { parts = ["“\(offer.name)”"] }
            if let price = offer.price { parts.append(price) }
            if let rating = offer.rating { parts.append(Tongue.say("noté \(rating)", "rated \(rating)") + (offer.reviews.map { Tongue.say(" (\(grouped($0)) avis)", " (\(grouped($0)) reviews)") } ?? "")) }
            return parts.joined(separator: ", ")
        }
        switch wish {
        case .pick(let order, let count, let words):
            let (some, said) = among(words, offers), ranked = sorted(some, by: order)
            guard let first = ranked.first, ranked.count >= 2 || !said.isEmpty else { return nil }
            let of = Tongue.say(" des \(ranked.count)", " of the \(ranked.count)") + (said.isEmpty ? "" : " « \(said.joined(separator: " ")) »")
            let name = switch order {
            case .cheapest: count > 1 ? Tongue.say("Les \(count) moins chers", "The \(count) cheapest") : Tongue.say("Le moins cher", "The cheapest")
            case .dearest: count > 1 ? Tongue.say("Les \(count) plus chers", "The \(count) most expensive") : Tongue.say("Le plus cher", "The most expensive")
            case .bestRated: count > 1 ? Tongue.say("Les \(count) mieux notés", "The \(count) best rated") : Tongue.say("Le mieux noté", "The best rated")
            }
            if count > 1 { return ("\(name)\(of) :\n" + ranked.prefix(count).enumerated().map { "\($0.offset + 1). \(line($0.element))" }.joined(separator: "\n"), first) }
            // Several at that price: as many as can be said.
            let equal = ranked.filter { order == .bestRated ? $0.rating == first.rating && $0.reviews == first.reviews : $0.value == first.value }
            let more = equal.count > 1 ? Tongue.say(" Ils sont \(equal.count) à ce prix.", " There are \(equal.count) at that price.") : ""
            return ("\(name)\(of) : \(line(first)).\(order == .bestRated ? "" : more)", first)
        case .within(let most):
            let ranked = sorted(offers, by: .cheapest), fits = ranked.filter { $0.value! <= most }, limit = Daily.number(most) + " €"
            guard ranked.count >= 2, let least = ranked.first else { return nil }
            guard !fits.isEmpty else { return (Tongue.say("Rien à \(limit) ou moins parmi les \(ranked.count). Le moins cher : \(line(least)).", "Nothing at \(limit) or less among the \(ranked.count). The cheapest: \(line(least))."), least) }
            return (Tongue.say("\(fits.count) sur \(ranked.count) à \(limit) ou moins :\n", "\(fits.count) of \(ranked.count) at \(limit) or less:\n") + fits.prefix(8).map { "• \(line($0))" }.joined(separator: "\n") + (fits.count > 8 ? "\n…" : ""), least)
        case .table: return nil
        }
    }
    static func grouped(_ number: Int) -> String {
        var text = String(number), at = text.count - 3
        while at > 0 { text.insert(Tongue.current == .english ? "," : "\u{202F}", at: text.index(text.startIndex, offsetBy: at)); at -= 3 }
        return text
    }

    /// A line for each, with the columns that were asked for, else all that most
    /// of them have. `missing`: asked for, and on none of them.
    public static func table(of offers: [Offer], things: String?, columns: [String]?, order: Order?) -> (table: PictureText.Table, missing: [String]) {
        let offers = order.map { sorted(offers, by: $0) } ?? offers, half = max(2, offers.count / 2)
        let title = things.map { thing -> String in
            let one = thing.count > 3 && thing.hasSuffix("s") ? String(thing.dropLast()) : thing
            return one.prefix(1).uppercased() + one.dropFirst()
        } ?? Tongue.say("Article", "Item")
        typealias Column = (title: String, words: String, cell: (Offer) -> String?)
        var all: [Column] = [
            (Tongue.say("Prix", "Price"), "prix|tarifs?|couts?|montants?|price|cost|fare", { $0.price }),
            (Tongue.say("Note", "Rating"), "notes?|etoiles?|rating|stars?|score", { $0.rating }),
            (Tongue.say("Avis", "Reviews"), "avis|evaluations?|commentaires?|reviews?", { $0.reviews.map(String.init) }),
        ]
        var names: [String] = []
        for offer in offers { for one in offer.details where !names.contains(where: { $0.lowercased() == one.name.lowercased() }) { names.append(one.name) } }
        for name in names { all.append((name, NSRegularExpression.escapedPattern(for: French.plain(name).joined(separator: " ")) + "s?", { offer in offer.details.first { $0.name.lowercased() == name.lowercased() }?.text })) }
        all.append((Tongue.say("Adresse", "Address"), "adresses?|address(?:es)?|ville|lieu|place", { offer in offer.lines.first { $0.count < 90 && $0.range(of: "\\b\\d{5} \\p{Lu}", options: .regularExpression) != nil }.map { $0.replacingOccurrences(of: " *(?:Voir|Indiquer)[^,]*$", with: "", options: .regularExpression) } }))
        let link: Column = (Tongue.say("Lien", "Link"), "liens?|url|links?|page", { $0.address })
        var kept: [Column] = [], missing: [String] = []
        if let columns {
            for asked in columns {
                let plain = French.plain(asked).joined(separator: " ")
                if let hit = (all + [link]).first(where: { column in plain.range(of: "\\b(?:\(column.words))\\b", options: .regularExpression) != nil && offers.contains { column.cell($0) != nil } }) {
                    if !kept.contains(where: { $0.title == hit.title }) { kept.append(hit) }
                } else { missing.append(asked) }
            }
        } else { kept = all.filter { column in offers.filter { column.cell($0) != nil }.count >= half } }
        if !kept.contains(where: { $0.title == link.title }), offers.filter({ $0.address != nil }).count >= half { kept.append(link) }
        return (PictureText.Table(rows: [[title] + kept.map(\.title)] + offers.map { offer in [offer.name] + kept.map { $0.cell(offer) ?? "" } }), missing)
    }

    // MARK: Reading the page

    public static func read(pid: pid_t) -> [Offer] {
        guard let page = tree(pid: pid) else { return [] }
        let found = offers(in: page)
        guard found.isEmpty, count(page) < 150, uncover(pid: pid) else { return found }
        // It fades out.
        for _ in 0..<6 {
            usleep(300_000)
            if let page = tree(pid: pid), count(page) >= 150 { return offers(in: page) }
        }
        return []
    }
    static func count(_ node: Node) -> Int { 1 + node.children.reduce(0) { $0 + count($1) } }

    /// "Connectez-vous pour économiser", over a page that says nothing behind
    /// it: closed as anyone would. Cookies are never settled this way, and no
    /// button that signs up, signs in or agrees is pressed.
    private static func uncover(pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let page = PageHeadings.page(of: app) else { return false }
        let buttons = PageHeadings.found("AXButtonSearchKey", in: page, limit: 20).map { button -> (AXUIElement, String) in
            let said = axCopyAttributes(button, ["AXTitle", "AXDescription"])
            return (button, [said["AXTitle"], said["AXDescription"]].compactMap(cfToString).filter { !$0.isEmpty }.joined(separator: " "))
        }
        guard let hit = buttons.first(where: { closes($0.1) }) else { return false }
        return AXUIElementPerformAction(hit.0, kAXPressAction as CFString) == .success
    }
    static func closes(_ label: String) -> Bool {
        let said = French.plain(label).joined(separator: " ")
        return said.range(of: "^(?:fermer|ferme|close|dismiss|ignorer|plus tard|pas maintenant|not now|maybe later|no thanks|non merci)(?: .*)?$", options: .regularExpression) != nil && said.range(of: "cookie|accept|consent", options: .regularExpression) == nil || ["×", "✕", "x"].contains(label.trimmingCharacters(in: .whitespaces).lowercased())
    }

    /// All of the page in front; of the window with this title, for a bench.
    public static func tree(pid: pid_t, window title: String? = nil, most: Int = 40_000, budgetMs: Double = 5_000) -> Node? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        let named = title.flatMap { title in (axCopyAttribute(app, "AXWindows").0.map(cfArrayElements) ?? []).compactMap(axElement(of:)).first { cfToString(axCopyAttribute($0, "AXTitle").0)?.contains(title) ?? false } }
        guard let page = title == nil ? PageHeadings.page(of: app) : named.flatMap(PageHeadings.page(in:)) else { return nil }
        let deadline = DispatchTime.now().uptimeNanoseconds + UInt64(budgetMs * 1_000_000)
        var left = most
        return node(page, depth: 0, left: &left, until: deadline)
    }

    private static func node(_ element: AXUIElement, depth: Int, left: inout Int, until deadline: UInt64) -> Node? {
        guard left > 0, depth < 80, DispatchTime.now().uptimeNanoseconds < deadline else { return nil }
        left -= 1
        let found = axCopyAttributes(element, ["AXRole", "AXTitle", "AXDescription", "AXValue", "AXChildren", "AXURL"])
        let role = cfToString(found["AXRole"]) ?? ""
        var said: [String] = []
        for name in ["AXTitle", "AXDescription", "AXValue"] {
            guard let text = cfToString(found[name])?.replacingOccurrences(of: "\u{FFFC}", with: " ").trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty, !said.contains(text) else { continue }
            said.append(text)
        }
        // What a person typed is theirs, and no offer.
        if ["AXTextField", "AXTextArea", "AXComboBox", "AXPopUpButton", "AXMenu"].contains(role) { return Node(role: role, said: [], address: nil, children: []) }
        let address = (found["AXURL"].flatMap { CFGetTypeID($0) == CFURLGetTypeID() ? ($0 as! CFURL) as URL : nil })?.absoluteString
        var children: [Node] = []
        for child in (found["AXChildren"].map(cfArrayElements) ?? []).compactMap(axElement(of:)) {
            if let one = node(child, depth: depth + 1, left: &left, until: deadline) { children.append(one) }
        }
        return Node(role: role, said: said, address: address, children: children)
    }

    // MARK: Which are the offers

    /// Fewer than that are no list.
    public static let fewest = 4

    /// The children of one parent that each have a name and a price: the parent
    /// with the most of them. Empty when the page lists nothing of that kind.
    public static func offers(in root: Node) -> [Offer] {
        var best: [Node] = []
        /// How many things with a price there are in it.
        @discardableResult func look(_ node: Node) -> Int {
            var own = ownPrices(node) ? 1 : 0, cards: [Node] = []
            for child in node.children {
                let inside = look(child)
                own += inside
                if inside > 0, named(child) { cards.append(child) }
            }
            // "285", ",00", "€": a price in pieces belongs to what holds them.
            if own == 0, texts(of: node).contains(where: { price(alone: $0) != nil }) { own = 1 }
            // A row of the shop's own ("vu récemment") is a list inside a list.
            let single = cards.filter { !holdsList($0) }
            if single.count >= fewest, single.count > best.count { best = single }
            let flat = own > best.count ? cut(node.children) : []
            if flat.count >= fewest, flat.count > best.count { best = flat }
            return own
        }
        look(root)
        // Plumbers, films, jobs: things with a name and something said of each.
        if best.isEmpty { best = things(in: root) }
        guard !best.isEmpty else { return [] }
        // The same words on most of them are the page's: "Voir l'annonce", "Ajouter au panier".
        var times: [String: Int] = [:]
        for card in best { for text in Set(texts(of: card)) { times[text, default: 0] += 1 } }
        let common = Set(times.filter { $0.value * 2 > best.count && $0.value > 2 }.keys)
        var seen: Set<String> = []
        return best.compactMap { offer($0, common: common) }.filter { seen.insert($0.name + "|" + ($0.price ?? "") + "|" + ($0.address ?? "")).inserted }
    }

    private static func things(in root: Node) -> [Node] {
        var best: [Node] = []
        func has(_ node: Node, _ role: String) -> Bool { node.role == role && node.said.contains { $0.filter(\.isLetter).count >= 3 } || node.children.contains { has($0, role) } }
        func look(_ node: Node) {
            let cards = node.children.filter { has($0, "AXHeading") && has($0, "AXLink") && Set(texts(of: $0)).count >= 5 }
            if cards.count >= fewest, cards.count > best.count { best = cards }
            node.children.forEach(look)
        }
        look(root)
        return best
    }

    /// Vinted has no frame around an offer: its picture, its link, its brand and
    /// its price lie one after the other beside those of all the others. Each
    /// one starts at its link.
    private static func cut(_ children: [Node]) -> [Node] {
        func isTitle(_ node: Node) -> Bool { ["AXLink", "AXHeading"].contains(node.role) && named(node) }
        let starts = children.indices.filter { isTitle(children[$0]) }
        guard starts.count >= fewest else { return [] }
        return starts.enumerated().compactMap { place, start in
            let end = place + 1 < starts.count ? starts[place + 1] : min(children.count, start + 24)
            // Something in between that leads elsewhere is another one's.
            let parts = [children[start]] + children[(start + 1)..<end].prefix { !(named($0) && links(in: $0)) }
            let card = Node(role: flat, said: [], address: nil, children: parts)
            return prices(in: card) > 0 ? card : nil
        }
    }

    /// Not a role of macOS: an offer put together here, called by its first part.
    private static let flat = "flat"
    private static func links(in node: Node) -> Bool { node.role == "AXLink" || node.children.contains(where: links) }

    private static func holdsList(_ card: Node) -> Bool {
        func most(_ node: Node) -> Int { max(node.children.filter { named($0) && prices(in: $0) > 0 }.count, node.children.map(most).max() ?? 0) }
        return most(card) >= 3
    }
    private static func prices(in node: Node) -> Int { (ownPrices(node) ? 1 : 0) + node.children.reduce(0) { $0 + prices(in: $1) } }
    private static func ownPrices(_ node: Node) -> Bool { node.said.contains { price(alone: $0) != nil } }
    private static func named(_ node: Node) -> Bool { name(in: node, common: []) != nil }

    /// All that is said there, with the prices that a page writes in pieces.
    static func texts(of node: Node) -> [String] {
        func all(_ node: Node) -> [String] { node.said.map(clean) + node.children.flatMap(all) }
        let said = all(node)
        return said.enumerated().flatMap { at, text -> [String] in
            guard text.range(of: "^\\d{1,3}(?: ?\\d{3})*$", options: .regularExpression) != nil, at + 1 < said.count else { return [text] }
            let next = said[at + 1], sign = said[at + 1..<min(at + 3, said.count)].contains { $0 == "€" || $0.hasSuffix("€") && $0.count <= 4 }
            guard sign, next.range(of: "^(?:[.,]?\\d{2} ?€?|€\\d{0,2})$", options: .regularExpression) != nil else { return [text] }
            let cents = next.filter(\.isNumber)
            return [text + (cents.isEmpty ? "" : ",\(cents)") + " €"]
        }
    }
    /// The same few words are asked about at every level of a page, and there are
    /// thousands of them.
    private final class Memo<Value>: @unchecked Sendable {
        private var kept: [String: Value] = [:], lock = NSLock()
        func of(_ text: String, _ make: (String) -> Value) -> Value {
            lock.lock()
            if let known = kept[text] { lock.unlock(); return known }
            lock.unlock()
            let value = make(text)
            lock.lock()
            if kept.count > 30_000 { kept = [:] }
            kept[text] = value
            lock.unlock()
            return value
        }
    }
    private static let pricesSeen = Memo<(text: String, value: Double)?>(), baresSeen = Memo<String>(), ratingsSeen = Memo<String?>(), cleaned = Memo<String>()
    static func clean(_ text: String) -> String {
        cleaned.of(text) { said in
            let flat = said.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard flat.contains("EUR") else { return flat }
            // eBay: "56,14 EUR", "73,50 EUR(73,50 EUR/kg)".
            return flat.replacingOccurrences(of: "(?<=\\d) ?EUR\\b", with: " €", options: .regularExpression).replacingOccurrences(of: "\\bEUR ?(?=\\d)", with: "€ ", options: .regularExpression)
                .replacingOccurrences(of: "(?<=€) ?\\([^)]*€ ?/[^)]*\\)", with: "", options: .regularExpression)
        }
    }

    // MARK: One of them

    /// A text that is a price and little else: "20,00 €", "Prix : 20 €", "dès 12 €".
    static func price(alone text: String) -> (text: String, value: Double)? { text.utf8.count > 120 || !text.contains(where: \.isNumber) ? nil : pricesSeen.of(text, pricedAlone) }
    private static func pricedAlone(_ text: String) -> (text: String, value: Double)? {
        guard text.count <= 60, let first = Counting.found(clean(text)).first else { return nil }
        var text = clean(text), hit = first
        // "Tarif initial : € 166. Tarif actuel : € 142."
        if let now = text.range(of: "(?:actuel|maintenant|désormais|now|current)\\w*\\W", options: [.regularExpression, .caseInsensitive]), now.lowerBound > text.startIndex { text = String(text[now.lowerBound...]); hit = Counting.found(text).first ?? hit }
        guard text.count <= 40, let value = Counting.price(hit), value > 0 else { return nil }
        let rest = text.replacingOccurrences(of: hit, with: " ").lowercased()
        // "12,50 €/kg", "-20 €", "Conseillé : 59,99 €", "+ 3 € de frais".
        guard rest.range(of: "[/+]|\\bpar\\b|-\\s*$|^\\s*-|\\bneuf\\b|\\bcontre\\b|initial|conseill|ancien|barr|au lieu|avant|économi|remise|réduc|frais|livraison|offert|bon d|cagnott|was|list price|save|shipping|delivery|off\\b|per\\b", options: .regularExpression) == nil,
            rest.filter(\.isLetter).count <= 14 else { return nil }
        // "€ 142" in a French page is "142 €" to a French table.
        let said = hit.trimmingCharacters(in: .whitespaces)
        return (said.hasPrefix("€") && Tongue.current == .french ? said.dropFirst().trimmingCharacters(in: .whitespaces) + " €" : said, value)
    }

    private static let sponsored = "^(?:publicité sponsorisée|sponsorisée?|publicité|annonce|sponsored(?: ad)?)\\s*[-:–·]\\s*"

    /// Its heading, else its link that says the most, else what the group is called.
    private static func name(in card: Node, common: Set<String>) -> String? {
        var headings: [String] = [], links: [String] = [], groups: [String] = [], words: [String] = []
        func look(_ node: Node) {
            for said in node.said where !common.contains(clean(said)) {
                var text = bare(said)
                // The link holds all of the offer: its name is the first thing in it.
                if ["AXLink", "AXHeading"].contains(node.role), !node.children.isEmpty, text.count > 60 || rating(in: text) != nil || !Counting.found(text).isEmpty,
                    let first = Self.words(in: node).map(bare).first(where: { $0.filter(\.isLetter).count >= 3 && !common.contains($0) && price(alone: $0) == nil && rating(in: $0) == nil }) { text = first }
                // "Prix 9,99 €" is what it costs, and "Prix" is not what it is called.
                guard text.filter(\.isLetter).count >= 3, price(alone: text) == nil, rating(in: text) == nil, text.range(of: priceWord, options: [.regularExpression, .caseInsensitive]) == nil else { continue }
                switch node.role {
                case "AXHeading": headings.append(text)
                case "AXLink": links.append(text)
                case "AXGroup", "AXImage", "AXCell": groups.append(text)
                case "AXStaticText": words.append(text)
                default: break
                }
            }
            node.children.forEach(look)
        }
        look(card.role == flat ? card.children[0] : card)
        if let heading = headings.first { return heading }
        // "4,5 sur 5, voir les 212 avis" is a link too.
        return (links.max { $0.count < $1.count } ?? groups.first ?? words.first).map { String($0.prefix(160)) }
    }

    private static let priceWord = "^(?:nouveau |ancien |new |old )?(?:prix|tarif|price)(?: (?:actuel|initial|total|normal|régulier|membre|de vente|now|before))?$|^(?:à partir de|dès|from|total)$"

    private static func words(in node: Node) -> [String] { (node.role == "AXStaticText" ? node.said : []) + node.children.flatMap(words) }

    /// Without the price and the particulars that a link repeats after the name.
    private static func bare(_ said: String) -> String { baresSeen.of(said, bared) }
    private static func bared(_ said: String) -> String {
        var text = said.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if let cut = text.range(of: "[,;.·|] *\\p{L}[\\p{L} ]{1,18} ?: ", options: .regularExpression), cut.lowerBound > text.startIndex { text = String(text[..<cut.lowerBound]) }
        text = text.replacingOccurrences(of: "(?:[,;·|–-]? *\(Counting.priced))+$", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: " *(?:Une nouvelle fenêtre va s['’]ouvrir|La page s['’]ouvre dans une nouvelle fenêtre.*|\\(?(?:s['’]ouvre|nouvelle fenêtre|nouvel onglet|opens in)[^)]*\\)?)$", with: "", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: sponsored, with: "", options: [.regularExpression, .caseInsensitive])
        return text.trimmingCharacters(in: CharacterSet(charactersIn: " ,;·|–-"))
    }

    /// "marque: LEGO, état: Bon état, taille: Taille unique, 20.00 €".
    static func details(in said: String) -> [Detail] {
        guard let search = try? NSRegularExpression(pattern: "(?:^|[,;·|] *)(\\p{L}[\\p{L} ]{1,18}?) ?: ([^:]+?)(?=[,;·|] *\\p{L}[\\p{L} ]{1,18}? ?: |[,;·|]? *\(Counting.priced)|$)") else { return [] }
        return search.matches(in: said, range: NSRange(said.startIndex..., in: said)).compactMap { hit in
            guard let name = Range(hit.range(at: 1), in: said), let text = Range(hit.range(at: 2), in: said) else { return nil }
            let value = said[text].trimmingCharacters(in: CharacterSet(charactersIn: " ,;·|"))
            return value.isEmpty || value.count > 60 || price(alone: value) != nil || value.filter(\.isLetter).isEmpty && price(alone: "\(said[name]) 1 €") == nil ? nil : Detail(name: said[name].prefix(1).uppercased() + said[name].dropFirst(), text: value)
        }
    }

    /// "4,4 sur 5 étoiles", "Note : 8,6 sur 10", "4.7/5".
    static func rating(in text: String) -> String? { text.contains(where: \.isNumber) ? ratingsSeen.of(text, rated) : nil }
    private static func rated(_ text: String) -> String? {
        if let hit = text.range(of: "(?<=\\bnote de )\\d{1,2}[.,]\\d(?! ?(?:/|sur))|(?<=\\bscored )\\d{1,2}\\.\\d", options: [.regularExpression, .caseInsensitive]) { return String(text[hit]) }
        // "2 étoiles sur 5" is what kind of hotel it is.
        guard text.range(of: "établissement|property", options: [.regularExpression, .caseInsensitive]) == nil, let hit = text.range(of: "(?<![\\d,.])(?:10|\\d(?:[.,]\\d{1,2})?)(?= ?(?:/|sur|out of|étoiles? sur) ?(?:5|10|cinq|dix)\\b)", options: [.regularExpression, .caseInsensitive]) else { return nil }
        return String(text[hit])
    }
    static func reviews(in text: String) -> Int? {
        let text = clean(text)
        if let hit = text.range(of: "(?<=^\\()\\d[\\d .,]*(?=\\)$)", options: .regularExpression) { return Int(text[hit].filter(\.isNumber)) }
        guard let hit = text.range(of: "(?:(?<![\\d.,])\\d{1,3}(?:[ .,]\\d{3})+|\\d+)(?= ?(?:évaluations?|avis|notes?\\b|commentaires?|expériences|reviews?|ratings?))", options: [.regularExpression, .caseInsensitive]) else { return nil }
        return Int(text[hit].filter(\.isNumber))
    }

    private static func offer(_ card: Node, common: Set<String>) -> Offer? {
        guard let name = name(in: card, common: common) else { return nil }
        let said = texts(of: card)
        var details: [Detail] = []
        for text in said { for one in Self.details(in: text) where !details.contains(where: { $0.name.lowercased() == one.name.lowercased() }) { details.append(one) } }
        let price = said.lazy.compactMap { Self.price(alone: $0) }.first
        // The link of the name, else the first that leads somewhere.
        var links: [(said: String, address: String)] = []
        func look(_ node: Node) {
            if let address = node.address, node.role == "AXLink", address.hasPrefix("http") { links.append((node.said.joined(separator: " "), address)) }
            node.children.forEach(look)
        }
        look(card)
        var seen: Set<String> = []
        let lines = said.flatMap { $0.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) } }.filter { !$0.isEmpty && seen.insert($0).inserted }
        return Offer(name: name, price: price?.text, value: price?.value, rating: said.lazy.compactMap(rating).first, reviews: said.sorted { $0.count < $1.count }.lazy.compactMap(reviews).first, details: details,
            address: (links.first { $0.said.contains(name) } ?? links.first).map { tidy($0.address) }, lines: lines)
    }

    /// The address without what only follows the visitor: "?referrer=catalog".
    static func tidy(_ address: String) -> String {
        if let hit = address.range(of: "/dp/[A-Z0-9]{10}", options: .regularExpression) ?? address.removingPercentEncoding?.range(of: "/dp/[A-Z0-9]{10}", options: .regularExpression), let host = URL(string: address)?.host, host.contains("amazon") {
            let whole = address.range(of: "/dp/[A-Z0-9]{10}", options: .regularExpression) == nil ? address.removingPercentEncoding ?? address : address
            return "https://\(host)" + whole[hit]
        }
        guard var parts = URLComponents(string: address), parts.path.count > 12 || parts.path.contains(where: \.isNumber) else { return address }
        (parts.query, parts.fragment) = (nil, nil)
        return parts.string ?? address
    }
}
