import Foundation

// ---------------------------------------------------------------------------
// EnglishPages: counting, prices, recipes, tables and tabs, asked in English
//
// The counterparts of Counting, Recipe, PageTable, OpenTabs and OneByOne. The
// models lay out what a page says; the numbers are compared, added up and
// multiplied here.
// ---------------------------------------------------------------------------

extension English {
    private static let words = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
    private static let tens = ["twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90]
    static let anyCount = "(?:\\d{1,3}|\(words.joined(separator: "|"))|(?:\(tens.keys.sorted().joined(separator: "|")))(?: (?:\(words.prefix(9).joined(separator: "|"))))?|a dozen|half a dozen|a couple(?: of)?)"
    static func count(_ said: String?) -> Int? {
        guard let said = said?.lowercased() else { return nil }
        if let number = Int(said) ?? words.firstIndex(of: said).map({ $0 + 1 }) { return number }
        if said.hasPrefix("half a dozen") { return 6 } else if said.hasPrefix("a dozen") { return 12 } else if said.hasPrefix("a couple") { return 2 }
        let parts = said.split(separator: " ").map(String.init)
        return parts.first.flatMap { tens[$0] }.map { $0 + (parts.count > 1 ? (words.firstIndex(of: parts[1]) ?? -1) + 1 : 0) }
    }
    /// "Thirty five quid" is "35 quid", "one" stays a word.
    static func digits(_ text: String) -> String {
        guard let search = try? NSRegularExpression(pattern: "\\b(?:a hundred|one hundred|(?:\(tens.keys.sorted().joined(separator: "|")))(?: (?:\(words.prefix(9).joined(separator: "|"))))?|\(words.dropFirst().joined(separator: "|")))\\b") else { return text }
        var out = text
        for hit in search.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(hit.range, in: out) else { continue }
            out.replaceSubrange(range, with: out[range].hasSuffix("hundred") ? "100" : count(String(out[range])).map(String.init) ?? String(out[range]))
        }
        return out
    }
    private static func same(_ a: String, _ b: String) -> Bool { single(a) == single(b) }
    static func single(_ word: String) -> String {
        if word.count <= 3 { return word }
        if word.hasSuffix("ies"), word.count > 4 { return word.dropLast(3) + "y" }
        if word.hasSuffix("sses") || word.hasSuffix("shes") || word.hasSuffix("ches") || word.hasSuffix("xes") { return String(word.dropLast(2)) }
        return word.hasSuffix("s") && !word.hasSuffix("ss") && !word.hasSuffix("us") ? String(word.dropLast()) : word
    }

    // MARK: How many there are

    private static let pageWords = "(?: (?:here|there|in all|in total|altogether|listed|shown|showing|displayed|(?:on|in) (?:the|this|that) (?:page|list|shop|store|site|website|screen|folder|window)|on (?:my |the )?screen))*"

    /// "wireless headphones" of "how many wireless headphones are there on this page?"
    static func counted(_ task: String) -> [String]? {
        guard let hit = groups("^(?:and |so |tell me )?how many (?:different )?((?:\\p{L}+ ){0,3}?\\p{L}{3,})(?: (?:are|is) there(?: \\p{L}+)??| (?:do|can) (?:you|i|we) (?:see|count|have|find)| (?:are|is))\(pageWords)$", in: plain(task)) ?? groups("^(?:and |so |tell me )?how many ((?:\\p{L}+ ){0,3}?\\p{L}{3,})(?: (?:here|(?:on|in) (?:the|this|that) (?:page|list|shop|store|site|screen)))+$", in: plain(task)), let said = hit[1] else { return nil }
        let words = said.split(separator: " ").map(String.init)
        // "How many people live in Leeds" is a fact to read, not things to count.
        guard Set(words).isDisjoint(with: ["in", "at", "on", "of", "for", "does", "do", "is", "are", "live", "people", "times", "days", "hours", "minutes", "years", "more", "much", "to"]) else { return nil }
        return words
    }
    static func counting(_ task: String, elements: [Element], page: () -> String?) -> String? {
        guard let words = counted(task), let noun = words.last else { return nil }
        // "Headphone stand" is no headphone.
        let goesWith: Set<String> = ["stand", "stands", "case", "cases", "cover", "covers", "bag", "bags", "cable", "cables", "adapter", "holder", "rack", "accessories", "parts", "guide", "guides", "deals", "reviews", "department", "sale", "finder"]
        var seen = Set<String>(), names: [String] = []
        for element in elements where element.menu == nil && ["AXLink", "AXHeading", "AXRow", "AXCell", "AXStaticText", "AXImage"].contains(element.role) {
            let label = French.plain(element.label)
            // "Sell a bike" is a button, "Home > Audio > Headphones" says where one is.
            guard label != words, !element.label.contains(" > "), !element.label.contains(" › "), !["sell", "add", "see", "view", "buy", "find", "compare", "all", "more", "shop", "browse", "rent", "sort", "filter", "search", "list", "book", "about", "back"].contains(label.first ?? "") else { continue }
            guard label.count <= 14, let at = label.lastIndex(where: { same($0, noun) }), label[(at + 1)...].first.map({ !goesWith.contains($0) }) ?? true,
                words.allSatisfy({ word in label.contains { same($0, word) } }), seen.insert(label.joined(separator: " ")).inserted else { continue }
            names.append(element.label.split(whereSeparator: \.isNewline).first.map(String.init) ?? element.label)
        }
        // "Used bikes near Leeds" is the title over "City bike", "Child's bike".
        let singles = names.filter { French.plain($0).contains { same($0, noun) && $0 == single($0) } }
        if singles.count >= 2, single(noun) != noun { names = singles }
        // "132,308 inhabitants", "5 hotels available": the page says it itself.
        let said = (page() ?? "").split(whereSeparator: \.isNewline).filter { plain(String($0)).range(of: "(?:^|\\b(?:are|is|showing|of|all|have|has|found|with|your|population|total) )\\d[\\d ]* (?:\\p{L}+ )?\(noun)\\b", options: .regularExpression) != nil }
        if !said.isEmpty {
            guard said.count == 1, words.count == 1, said[0].count <= 80 else { return nil }
            return "The page says: “\(said[0].trimmingCharacters(in: .whitespaces))”."
        }
        guard names.count >= 2 else { return nil }
        return "I can see \(names.count) on this page: " + names.prefix(8).joined(separator: ", ") + (names.count > 8 ? "…" : ".")
    }

    /// "Add the first kettle to the basket", with the name it has.
    static func withNames(_ task: String, elements: [Element]) -> String? {
        let ranks = ["first": 0, "1st": 0, "second": 1, "2nd": 1, "third": 2, "3rd": 2, "fourth": 3, "last": -1]
        guard withoutPoliteOpening(task).range(of: "^(?:add|put|take|pick|choose|remove|delete|tick|check|select|open)\\b", options: [.regularExpression, .caseInsensitive]) != nil,
            let found = task.range(of: "\\bthe (?:\(ranks.keys.joined(separator: "|"))) (?!one\\b)\\p{L}{3,}", options: [.regularExpression, .caseInsensitive]) else { return nil }
        let said = task[found].split(separator: " ").map { $0.lowercased() }
        guard said.count == 3, let rank = ranks[said[1]], let noun = French.plain(said[2]).first else { return nil }
        var seen = Set<String>(), names: [String] = []
        for element in elements.filter({ ["AXLink", "AXHeading"].contains($0.role) }).sorted(by: { ($0.y, $0.x) < ($1.y, $1.x) }) {
            let label = French.plain(element.label)
            // Many of them, "Kettles", is their title.
            guard label.count <= 14, label.contains(where: { same($0, noun) && ($0 == noun || $0 == single($0)) }), seen.insert(element.label).inserted else { continue }
            names.append(element.label)
        }
        guard names.count >= 2, rank < names.count else { return nil }
        return task.replacingCharacters(in: found, with: rank < 0 ? names.last! : names[rank])
    }

    // MARK: Prices

    /// "Was $199", "List price $89": what it cost, on the line above.
    static let beforePrice = "(?:(?:was|now|from|list(?: price)?|rrp|msrp|reg(?:ular)?\\.?(?: price)?|before|sale(?: price)?|price|original(?:ly)?(?: price)?):? )?"
    static let priced = "(?:[£$€] ?\\d{1,3}(?:,\\d{3})+(?:\\.\\d{2})?|[£$€] ?\\d+(?:[.,]\\d{2})?|\\d[\\d \u{A0}\u{202F}]*(?:[.,]\\d{2})?[ \u{A0}\u{202F}]?€)"
    private static let least = "cheapest|least expensive|most affordable|lowest priced|best priced|least|lowest price", most = "most expensive|priciest|dearest|highest priced|most|highest price"

    /// "Which book is the cheapest?": what to compare, and which end.
    static func extreme(_ task: String) -> (things: String, isLeast: Bool)? {
        let said = plain(task), end = "(?: (?:one|ones|item|items|thing|product|here|on (?:this|the) page|on here|in (?:this|the) (?:list|shop|store)|of (?:these|them|those|the lot|all)))*"
        func least(_ words: String?) -> Bool { words?.range(of: "^(?:\(Self.least))$", options: .regularExpression) != nil }
        let opens = "(?:(?:and|so|ok) )?(?:(?:what|which|who)(?: s| is| are| one is| one s)?|tell me|give me|find me|show me)"
        if let hit = groups("^\(opens)(?: me)? (?:the )?(\(Self.least)|\(Self.most))(?: ((?:\\p{L}+ ){0,2}?\\p{L}{3,}))??\(end)$", in: said), hit[1] != "least", hit[1] != "most" { return (hit[2] ?? "items", least(hit[1])) }
        // "What's my biggest bill this month?", "and which one's the smallest?"
        let sums = "bills?|payments?|amounts?|prices?|expenses?|charges?|fees?|costs?|invoices?|direct debits?|standing orders?|transactions?|subscriptions?|purchases?|outgoings?", large = "biggest|largest|highest|steepest", low = "smallest|lowest|littlest"
        if let hit = groups("^\(opens)(?: me)? (?:the |my |our )?(\(large)|\(low)) (\(sums))(?: i have| i ve got| i pay| there)?(?: (?:this|for the|of the|for this) (?:month|year|week))?\(end)$", in: said) { return (hit[2].map { $0.hasSuffix("s") ? $0 : $0 + "s" } ?? "items", hit[1]?.range(of: "^(?:\(low))$", options: .regularExpression) != nil) }
        if let hit = groups("^\(opens)(?: me)? (?:the )?(\(large)|\(low))(?: (?:one|of them|of all|of the lot|here|this month|this year))*$", in: said), let word = hit[1] { return (["highest", "lowest"].contains(word) ? "items" : "bills", word.range(of: "^(?:\(low))$", options: .regularExpression) != nil) }
        if let hit = groups("^(?:(?:and|so|ok) )?(?:what about |how about )?the (\(Self.least)|\(Self.most))\(end)$", in: said), hit[1] != "least", hit[1] != "most" { return ("items", least(hit[1])) }
        if let hit = groups("^(?:(?:and|so|ok) )?(?:which|what)(?: of (?:these|the|those))? ((?:\\p{L}+ ){0,2}?\\p{L}{3,}) (?:is|are|has|costs?|s) (?:the )?(\(Self.least)|\(Self.most))\(end)$", in: said), let things = hit[1] { return (["one", "ones", "item", "items"].contains(things) ? "items" : things, least(hit[2])) }
        return nil
    }
    /// "Which has got the best rating?": the marks laid out, each checked
    /// against the page. A small model asked straight out named the second.
    static func rated(_ task: String, page: String, table: (String, String) throws -> PictureText.Table?) rethrows -> String? {
        let said = plain(task), mark = "(best|highest|top|worst|lowest|poorest)"
        guard let hit = groups("^(?:(?:and|so|ok) )?(?:which|what|who)(?: one| ones)?(?: of (?:these|the|those|them))?((?: \\p{L}{3,}){0,2}?)(?: has| have| s| is| are| got| comes out)* (?:the )?\(mark)(?: (?:guest|user|customer|overall|average|review))? ?(?:rating|rated|scores?|marks?|reviews?|reviewed)(?: here| on (?:this|the) page)?$", in: said) else { return nil }
        let isLeast = ["worst", "lowest", "poorest"].contains(hit[2] ?? ""), things = hit[1].map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        // As many marks as the page shows, or the best may be the one left out.
        let form = "(?<![\\d.,£$€:])(?:10|\\d)\\.\\d(?![\\d.,]| ?(?:km|mi|miles?|m|kg|lbs?|oz|%|percent|k|million|hours?|h)\\b)"
        let shown = page.split(whereSeparator: \.isNewline).filter { $0.range(of: form, options: [.regularExpression, .caseInsensitive]) != nil }.count
        guard shown >= 2, let rows = try table(asTable(things.isEmpty || things == "has" ? "items" : things, "rating"), page)?.rows, rows.count >= 3 else { return nil }
        let marks = rows.dropFirst().compactMap { row -> (name: String, value: Double)? in
            guard let name = row.first, name.contains(where: \.isLetter), let cell = row.dropFirst().first(where: { $0.range(of: form, options: [.regularExpression, .caseInsensitive]) != nil }), let found = cell.range(of: form, options: [.regularExpression, .caseInsensitive]), let value = Double(cell[found]) else { return nil }
            return (name, value)
        }
        guard marks.count >= max(2, shown), let best = isLeast ? marks.map(\.value).min() : marks.map(\.value).max() else { return nil }
        return "\(isLeast ? "Lowest" : "Best") rating: " + marks.filter { $0.value == best }.prefix(3).map { "“\($0.name)”" }.joined(separator: " and ") + ", \(written(best, asFraction: false))."
    }
    private static func asTable(_ things: String, _ columns: String) -> String { "make a table of these \(things) with their \(columns)" }

    static func extreme(_ task: String, page: String, table: (String, String) throws -> PictureText.Table?) rethrows -> String? {
        guard let wish = extreme(task) else { return try rated(task, page: page, table: table) }
        // "Which one's the smallest?" is about money on a page of bills only.
        if wish.things == "bills", !has(page, "bills?|due|direct debits?|payments?|invoices?|statement|account") { return nil }
        let shown = Counting.prices(on: page), noun = wish.things.split(separator: " ").last.map { single(String($0)) } ?? ""
        // The writer would name the author.
        let titled = ["book", "novel", "film", "movie", "album", "record", "comic", "game"].contains(noun)
        guard shown >= 2, let rows = try table(asTable(wish.things, titled ? "title and price" : "price"), page)?.rows, rows.count >= 3 else { return nil }
        let priced = prices(rows, name: titled && rows[0].count > 2 ? 1 : 0, on: page)
        guard priced.count >= 2, let best = wish.isLeast ? priced.map(\.value).min() : priced.map(\.value).max() else { return nil }
        let winners = priced.filter { $0.value == best }
        guard winners.allSatisfy({ winner in priced.filter { $0.name == winner.name }.count == 1 }) else { return nil }
        let isBill = has(wish.things, "bills?|payments?|amounts?|expenses?|charges?|fees?|costs?|invoices?|debits?|orders|transactions?|subscriptions?|outgoings?")
        return "\(isBill ? wish.isLeast ? "Smallest" : "Biggest" : wish.isLeast ? "Cheapest" : "Most expensive")\(priced.count >= shown ? "" : " of the \(priced.count) I read"): " + winners.prefix(3).map { "“\($0.name)”" }.joined(separator: " and ") + ", \(winners[0].text)."
    }
    /// The things of a table with what they cost now.
    private static func prices(_ rows: [[String]], name at: Int, on page: String) -> [(name: String, text: String, value: Double)] {
        rows.dropFirst().compactMap { row in
            guard row.count >= 2, let text = row.dropFirst().first(where: { !Counting.found($0).isEmpty }) ?? row.dropFirst().first(where: { Counting.price($0) != nil }), let value = Counting.price(Counting.found(text).first ?? text), value > 0,
                row[at].contains(where: \.isLetter), French.plain(row[at]).first.map({ !extras.contains($0) }) == true else { return nil }
            let now = Counting.current(text, value, on: page)
            return (row[at], now.text, now.value)
        }
    }
    /// Not one of the things: "Basket: £0.00", "Delivery".
    private static let extras: Set<String> = ["basket", "cart", "bag", "total", "subtotal", "delivery", "shipping", "postage", "tax", "vat", "discount", "warranty", "option", "deposit", "free", "charge", "charges", "fee", "fees"]
    private static func sign(of page: String) -> Coin {
        let signs = ["£", "$", "€"].map { sign in (sign, page.filter { String($0) == sign }.count) }.max { $0.1 < $1.1 }
        return signs.map { $0.0 == "€" && page.range(of: "€ ?\\d", options: .regularExpression) == nil ? .euro : Coin(sign: $0.0, isBefore: true) } ?? Coin(sign: "£", isBefore: true)
    }
    private static func cents(_ value: Double) -> Int { Int((value * 100).rounded()) }

    /// "I've got £30 max, what can I get?": the most that may be spent.
    static func budget(_ task: String) -> Double? {
        let said = digits(task.lowercased().replacingOccurrences(of: "(?<=\\d),(?=\\d{3}\\b)", with: "", options: .regularExpression)), sum = "[£$€]? ?([0-9]+(?:\\.[0-9]+)?)(?: ?(?:€|pounds?|quid|dollars?|bucks?|euros?))?"
        guard has(said, "what|which|anything|something|show|find|list|any|is there|are there|gifts?|presents?|items?|products?") else { return nil }
        let hit = groups("\\b(?:budget(?: is| of| s)?(?: about| around)?|under|below|less than|no more than|not more than|up to|within|at most|maximum(?: of)?|max(?: of)?|only got|only have|got|have) (?:a )?\(sum)(?! ?(?:%|percent|people|stars?|days?|minutes?|hours?|nights?|of us|kids|children))(?=[ ?,.!]|$)", in: said) ?? groups("[£$€] ?([0-9]+(?:\\.[0-9]+)?) (?:max|maximum|tops|at most|or less|or under|to spend|budget)\\b", in: said) ?? groups("\\b([0-9]+(?:\\.[0-9]+)?) ?(?:pounds?|quid|dollars?|bucks?|euros?) (?:max|maximum|tops|at most|or less|or under|to spend|budget)\\b", in: said)
        // "I have 2 kids" speaks of no money.
        guard let hit, said.range(of: "[£$€]|\\b(?:pounds?|quid|dollars?|bucks?|euros?|budget|under|less than|below)\\b", options: .regularExpression) != nil else { return nil }
        return hit[1].flatMap(Double.init)
    }
    static func within(_ task: String, page: () -> String?, table: (String, String) throws -> PictureText.Table?) rethrows -> String? {
        guard let most = budget(task), let page = page(), Counting.prices(on: page) >= 3, let rows = try table(asTable("items", "price"), page)?.rows, rows.count >= 3 else { return nil }
        let all = prices(rows, name: 0, on: page).sorted { $0.value < $1.value }
        guard all.count >= 2, let least = all.first else { return nil }
        let fits = all.filter { $0.value <= most }, limit = sign(of: page).write(cents(most))
        guard !fits.isEmpty else { return "Nothing for \(limit) or less here. The cheapest: “\(least.name)”, \(least.text)." }
        return "For \(limit) or less: " + fits.prefix(12).map { "“\($0.name)”, \($0.text)" }.joined(separator: "; ") + "."
    }

    /// "How much for two candles and the vase?": each at its price, added up.
    static func basket(_ task: String, page: () -> String?) -> String? {
        let said = French.plain(digits(task.lowercased()))
        guard has(task, "how much|total|altogether|come to|what would"), !has(task, "delivery|shipping|discount|off|coupon|each|days?|times?|instal\\w+|payments?|months?|people|nights?"), let page = page() else { return nil }
        let empty: Set<String> = ["the", "a", "an", "of", "in", "with", "for", "and", "to", "set", "new"]
        var taken: [(name: String, value: Double, count: Int)] = []
        let sold = Counting.onSale(page).filter { French.plain($0.name).first.map { !extras.contains($0) } == true }
        for at in said.indices where said[at].count > 2 && !empty.contains(said[at]) {
            // The noun of a name comes last, or before "with", "in", "of".
            let hits = sold.filter { item in
                let name = French.plain(item.name), end = name.firstIndex { ["with", "in", "of", "for", "from"].contains($0) } ?? name.count
                return name.prefix(end).contains { same($0, said[at]) }
            }
            guard !hits.isEmpty else { continue }
            let named = hits.count == 1 ? hits : hits.filter { item in
                // Two candles on the page: the word before says which.
                at > 0 && !empty.contains(said[at - 1]) && French.plain(item.name).contains { same($0, said[at - 1]) }
            }
            // "Cast iron teapot": "iron" and "teapot" name the same one.
            if hits.count > 1, named.isEmpty, at + 1 < said.count, hits.contains(where: { item in French.plain(item.name).contains { same($0, said[at + 1]) } }) { continue }
            guard let one = named.count == 1 ? named[0] : nil else { return nil }
            guard !taken.contains(where: { $0.name == one.name }) else { continue }
            let number = (1...3).lazy.compactMap { back -> Int? in at >= back ? Int(said[at - back]).flatMap { (2...20).contains($0) ? $0 : nil } : nil }.first
            taken.append((one.name, one.value, number ?? 1))
        }
        guard taken.reduce(0, { $0 + $1.count }) >= 2 else { return nil }
        let coin = sign(of: page)
        return "\(coin.write(cents(taken.reduce(0) { $0 + $1.value * Double($1.count) }))): " + taken.map { "\($0.count > 1 ? "\($0.count) × " : "")“\($0.name)”, \(coin.write(cents($0.value)))" }.joined(separator: " + ") + "."
    }

    /// "If I pay in three instalments, how much is each one?"
    static func instalments(_ task: String, page: () -> String?) -> String? {
        let said = plain(digits(task.lowercased()))
        guard let times = (groups("\\b(?:in|over|into|with|by) ([0-9]{1,2}) (?:monthly |equal )?(?:payments?|instal\\w+|times|goes|months|parts|bits)\\b", in: said) ?? groups("\\b(?:pay|split|spread)(?: \\w+){0,3} (?:in|into|over|by) ([0-9]{1,2})\\b(?! people| of us)", in: said))?[1].flatMap(Int.init), (2...36).contains(times),
            asksSomething(task), has(task, "pay\\w*|split|spread|instal\\w+"), let page = page(), let whole = Pile.amount(in: page) else { return nil }
        let each = whole / times, left = whole - each * times, coin = Coin.of(page)
        return "\(coin.write(whole)) in \(times) payments: \(coin.write(each)) each" + (left > 0 ? ", and \(coin.write(each + left)) for the last." : ".")
    }

    // MARK: Recipes

    private static let guests = "(?:people|persons?|of us|servings?|portions?|guests?|adults|diners|kids)"

    static func people(in task: String) -> Int? {
        let said = plain(task)
        return (groups("\\b(?:for|to|serves?|feed|feeds|we are|we re|were|be|are) (\(anyCount))\\b", in: said) ?? groups("\\b(\(anyCount)) \(guests)\\b", in: said))?[1].flatMap(count).flatMap { (1...60).contains($0) ? $0 : nil }
    }
    static func recipeWish(_ task: String) -> Recipe.Wish? {
        let said = plain(withoutPoliteEnding(withoutPoliteOpening(task)))
        func fits(_ pattern: String) -> Bool { said.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }
        let served = "(?: (?:for|to serve|to feed) \(anyCount)(?: \(guests))?)?"
        if fits("(?:so |and )?(?:(?:what are|what s|what|tell me|give me|list|show me|read me|read out|get me)(?: me)? ?)?(?:all )?(?:the |a list of (?:the )?|of )*(?:ingredients?|quantities|amounts|shopping list)(?: (?:list|do i need|are needed|needed|i need|for (?:this|it|the recipe)))?\(served)(?: (?:do i need|instead))?") { return Recipe.Wish(people: groups("\\b(?:for|serve|feed) (\(anyCount))(?: \(guests))?$", in: said)?[1].flatMap(count)) }
        if fits("(?:so |and )?what (?:do i|do we|would i|will i|ll i|should i) (?:need|have to buy|need to buy|buy|need to get)(?: for (?:this|it|the recipe))?\(served)") { return Recipe.Wish(people: groups("\\b(?:for|serve|feed) (\(anyCount))(?: \(guests))?$", in: said)?[1].flatMap(count)) }
        // "How much flour if there's twelve of us?": one of them.
        if let hit = groups("^(?:(?:and|so|ok|now) )?how (?:much|many) ((?!(?:do|does|would|is|are|for|it|everything|of)\\b)\\p{L}+(?: \\p{L}+){0,2}?)(?: (?:do i need|would i need|will i need|ll i need|does it need|is that|is it|would that be))? (?:for|to serve|to feed|(?:what )?if (?:there (?:are|re|s|is)|it s|we re|we are|i m feeding|there ll be|i make it for|it s for)) (?:just |only )?(\(anyCount))(?: \(guests))?(?: instead)?$", in: said), let number = hit[2].flatMap(count) { return Recipe.Wish(people: number, thing: hit[1]) }
        // "And for eight people?", but not "a hotel for two people".
        if let hit = groups("^(?:(?:and|so|ok|now) )?(?:(?:what|how) about |what if (?:it s|i make it|i cook it|i do it) (?:just |only )?|(?:what )?if (?:it s|i make it|i do it) (?:just |only )?|how much (?:do i need |of everything |would i need )?|what do i need |(?:make|do|work) (?:it|this|that)(?: out)? |scale (?:it|this|that)(?: up| down)? |(?:the )?(?:quantities|amounts) )?(?:for|to) (\(anyCount)) \(guests)(?: instead)?$", in: said)
            ?? groups("^(?:(?:and|so|ok|now) )?(?:(?:what|how) about |make (?:it|this) |scale (?:it|this|that)(?: up| down)? )(?:for |to )(\(anyCount))(?: instead)?$", in: said)
            ?? groups("^(?:(?:and|so|ok) )?(?:what )?if (?:there (?:are|re|s|is)|it s|we re|we are|i m feeding|there ll be) (?:just |only )?(\(anyCount))(?: \(guests))?$", in: said) { return hit[1].flatMap(count).map { Recipe.Wish(people: $0) } }
        return nil
    }

    static func section(of page: String) -> String? {
        let lines = page.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let start = lines.firstIndex(where: { let words = French.plain($0); return words.contains("ingredients") && words.count <= 5 && $0.filter { $0 == "|" }.isEmpty }) else { return nil }
        var kept: [String] = []
        for line in lines[start...].prefix(120) {
            let words = French.plain(line)
            if kept.count > 2, let first = words.first, words.count <= 4, ["method", "directions", "instructions", "steps", "step", "preparation", "equipment", "nutrition", "notes", "comments", "reviews", "how", "etape", "etapes", "ustensiles", "materiel", "realisation"].contains(first) { break }
            kept.append(line)
        }
        // "2", "cups", "flour" on three lines are one ingredient.
        var out: [String] = [], goesOn = false
        let amount = "^(?:\\d+(?: \\d+/\\d+|[.,/]\\d+)?|[½¼¾⅓⅔⅛])(?: ?\(unit))?$|^(?:of|\(unit))$"
        for line in kept where line.contains(where: { $0.isLetter || $0.isNumber }) {
            let isPart = line.range(of: amount, options: [.regularExpression, .caseInsensitive]) != nil, isUnit = line.range(of: "^(?:of|\(unit))$", options: [.regularExpression, .caseInsensitive]) != nil
            if out.count > 1, goesOn || isUnit { out[out.count - 1] += " " + line } else { out.append(line) }
            goesOn = isPart
        }
        return out.joined(separator: "\n")
    }
    static func served(_ section: String) -> Int? {
        let flat = section.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let hit = groups("\\b(?:serves|feeds)(?: about| up to)?:? (\\d{1,2})\\b", in: flat) ?? groups("(?<![\\d/.])\\b(\\d{1,2})(?: ?(?:-|\u{2013}|to) ?\\d{1,2})? (?:servings?|people|persons?|portions?)\\b", in: flat) ?? groups("\\b(?:servings?|yields?|portions)(?: size)?:? (?:about |approx\\.? )?(\\d{1,2})\\b", in: flat) ?? groups("\\bfor (\\d{1,2}|\(words.joined(separator: "|"))) people\\b", in: flat)
        return hit?[1].flatMap(count) ?? Recipe.servedInFrench(section)
    }

    static func recipe(_ task: String, page: () -> String?, table: (String, String) throws -> PictureText.Table?) rethrows -> String? {
        guard let wish = recipeWish(task), let whole = page(), let section = section(of: whole) else { return nil }
        let base = served(section) ?? served(whole)
        if wish.people != nil, base == nil { return "The page doesn't say how many people the recipe is for, so I can't work it out." }
        let factor = wish.people.flatMap { wanted in base.map { Double(wanted) / Double($0) } } ?? 1, people = wish.people ?? base
        let opening = people.map { "For \($0) \($0 == 1 ? "person" : "people"): " } ?? ""
        func written(_ all: [String]) -> String? {
            guard let thing = wish.thing else { return opening + all.joined(separator: ", ") + "." }
            let asked = French.plain(thing), some = all.filter { line in let words = French.plain(line); return asked.allSatisfy { one in words.contains { same($0, one) } } }
            return some.isEmpty ? nil : opening + some.joined(separator: ", ") + "."
        }
        // One to a line, as nearly every page has them: nothing to lay out,
        // and none that a small model may leave out.
        let lines = section.split(separator: "\n").dropFirst().map { $0.replacingOccurrences(of: "^[-•*▢☐□·+\\s]+", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasSuffix(":") && !has($0, "serves|servings?|feeds|people|yield|units?|metric|us customary|shop|print|save|cook mode") }
        let measured = lines.filter { $0.range(of: "^(?:about |approx\\.? )?(?:\(quantity))", options: .regularExpression) != nil }
        if measured.count >= 3, measured.count * 3 >= lines.count * 2, lines.allSatisfy({ $0.count <= 90 }) { return written(lines.map { scaled($0, factor) }) }
        guard let rows = try table("make a table of the ingredients with their quantity", section)?.rows, rows.count >= 3 else { return nil }
        let things = rows.dropFirst().compactMap { row -> String? in
            guard let name = row.first, name.contains(where: \.isLetter) else { return nil }
            // "1 cup of flour" may come whole, as the page has it.
            if name.range(of: "^[\\d½¼¾⅓⅔⅛]", options: .regularExpression) != nil { return scaled(name, factor) }
            let amount = row.count > 1 ? row[1].trimmingCharacters(in: .whitespaces) : ""
            guard amount.range(of: "[\\d½¼¾⅓⅔⅛]", options: .regularExpression) != nil else { return name }
            return scaled(amount + " " + name, factor)
        }
        guard things.count >= 2 else { return nil }
        return written(things)
    }

    static let unit = "(?:cups?|tablespoons?|teaspoons?|tbsps?|tbs|tsps?|fl\\.? ?oz|oz|ounces?|lbs?|pounds?|kg|g|grams?|mg|ml|cl|dl|l|litres?|liters?|pints?|quarts?|gallons?|sticks?|cloves?|pinch(?:es)?|handfuls?|bunch(?:es)?|slices?|sprigs?|cans?|tins?|jars?|packets?|packs?|sachets?|stalks?|knobs?)\\.?(?!\\p{L})"
    private static let fractions: [(String, Double)] = [("½", 0.5), ("¼", 0.25), ("¾", 0.75), ("⅓", 1.0 / 3), ("⅔", 2.0 / 3), ("⅛", 0.125)]
    private static let quantity = "\\d+ ?[½¼¾⅓⅔⅛]|[½¼¾⅓⅔⅛]|\\d+ \\d+ ?/ ?\\d+|\\d+ ?/ ?\\d+|\\d+(?:\\.\\d+)?"

    static func value(_ said: String) -> Double? {
        var rest = said.trimmingCharacters(in: .whitespaces), sum = 0.0
        if let (sign, part) = fractions.first(where: { rest.contains($0.0) }) { sum = part; rest = rest.replacingOccurrences(of: sign, with: "").trimmingCharacters(in: .whitespaces); return rest.isEmpty ? sum : Double(rest).map { $0 + sum } }
        let parts = rest.replacingOccurrences(of: " ?/ ?", with: "/", options: .regularExpression).split(separator: " ").map(String.init)
        for part in parts {
            let halves = part.split(separator: "/").compactMap { Double($0) }
            guard let first = halves.first else { return nil }
            sum += halves.count == 2 && halves[1] != 0 ? first / halves[1] : first
        }
        return sum
    }
    /// "1 1/2 cups (180 g) flour" by 2 is "3 cups (360 g) flour"; the size of
    /// a can stays what it is: "1 (14 oz) can" by 2 is "2 (14 oz) cans".
    static func scaled(_ thing: String, _ factor: Double) -> String {
        guard factor != 1, let start = thing.range(of: "^(?:about |approx\\.? )?(?:\(quantity))(?: ?(?:-|\u{2013}|to) ?(?:\(quantity)))?", options: .regularExpression) else { return thing }
        let isMetric = thing[start.upperBound...].range(of: "^ ?(?:kg|g|grams?|mg|ml|cl|dl|l|litres?|liters?)\\b", options: [.regularExpression, .caseInsensitive]) != nil
        func times(_ text: String, asFraction: Bool) -> String {
            guard let search = try? NSRegularExpression(pattern: quantity) else { return text }
            var out = text
            for hit in search.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() { if let range = Range(hit.range, in: out), let number = value(String(out[range])) { out.replaceSubrange(range, with: written(number * factor, asFraction: asFraction)) } }
            return out
        }
        var rest = String(thing[start.upperBound...])
        let last = value(String(thing[start].split(whereSeparator: { "-\u{2013}".contains($0) }).last ?? "").replacingOccurrences(of: "^.*to |^about |^approx\\.? ", with: "", options: .regularExpression)) ?? 1
        // In brackets after a unit, the same amount in another one.
        if let twice = rest.range(of: "^ ?\(unit) ?\\([^)]*\\)", options: [.regularExpression, .caseInsensitive]), let open = rest.range(of: "(", range: twice) { rest.replaceSubrange(open.lowerBound..<twice.upperBound, with: times(String(rest[open.lowerBound..<twice.upperBound]), asFraction: false)) }
        return times(String(thing[start]), asFraction: !isMetric) + agreeing(rest, last * factor)
    }
    private static func written(_ number: Double, asFraction: Bool) -> String {
        let whole = number.rounded(.down), part = number - whole
        if part < 0.02 { return String(Int(whole)) } else if part > 0.98 { return String(Int(whole) + 1) }
        if asFraction, let (_, name) = [(0.125, "1/8"), (0.25, "1/4"), (1.0 / 3, "1/3"), (0.375, "3/8"), (0.5, "1/2"), (0.625, "5/8"), (2.0 / 3, "2/3"), (0.75, "3/4"), (0.875, "7/8")].first(where: { abs($0.0 - part) < 0.02 }) { return whole > 0 ? "\(Int(whole)) \(name)" : name }
        let rounded = number >= 20 ? (number * 2).rounded() / 2 : (number * 100).rounded() / 100
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
    }
    /// " cup flour" after 2 is " cups flour", " onions" after 1 " onion".
    private static func agreeing(_ rest: String, _ count: Double) -> String {
        guard let word = rest.range(of: "(?<=^ |\\) )\\p{L}{3,}", options: .regularExpression) else { return rest }
        let said = String(rest[word]), never: Set<String> = ["tsp", "tbsp", "tbs", "large", "small", "medium", "big", "ripe", "fresh", "red", "green", "white", "yellow", "brown", "black", "whole", "free", "dried", "grams", "gram", "ounce", "garlic", "salt", "pepper", "bay", "spring", "heaped", "level", "plain", "extra", "sweet", "new", "baking", "lean", "chicken", "beef", "handful"]
        let isUnit = said.range(of: "^\(unit)$", options: [.regularExpression, .caseInsensitive]) != nil, isLast = rest[word.upperBound...].range(of: "^(?:,|$| \\()", options: .regularExpression) != nil
        guard !never.contains(said.lowercased()), isUnit || isLast else { return rest }
        let one = single(said), more = said != one ? said : said.hasSuffix("ch") || said.hasSuffix("sh") || said.hasSuffix("ato") ? said + "es" : said.hasSuffix("s") ? said : said + "s"
        return rest.replacingCharacters(in: word, with: count > 1 ? more : one)
    }

    /// "Prep: 15 min, cook time 1 hr 30": minutes, by kind.
    static func lengths(of page: String) -> [(name: String, minutes: Int)] {
        let said = plain(page)
        return [("prep(?:aration)?", "prep"), ("rest(?:ing)?|ris(?:e|ing)|proving", "resting"), ("marinat\\w+|marinade", "marinating"), ("chill(?:ing)?|refrigerat\\w+", "chilling"), ("cook(?:ing)?|bak(?:e|ing)|roast(?:ing)?", "cooking")].compactMap { word, name in
            guard let hit = groups("\\b(?:\(word))(?: time)?(?: about| approx)? (?:([0-9]{1,2}) ?(?:h|hrs?|hours?)(?: (?:and )?([0-9]{1,2})(?: ?(?:m|mins?|minutes?))?)?|([0-9]{1,3}) ?(?:m|mins?|minutes?))\\b", in: said) else { return nil }
            let minutes = (hit[1].flatMap { Int($0) } ?? 0) * 60 + (hit[2].flatMap { Int($0) } ?? 0) + (hit[3].flatMap { Int($0) } ?? 0)
            return minutes > 0 ? (name, minutes) : nil
        }
    }
    /// "If I start at 7, when will it be ready?", "I want to eat at 8pm, when
    /// do I start?": the times of the page, added to the hour or taken from it.
    static func ready(_ task: String, page: () -> String?) -> String? {
        let said = digits(plain(task.replacingOccurrences(of: "(?<=\\d)[:.](?=\\d{2})", with: "h", options: .regularExpression)))
        guard let hit = groups("\\b(?:at|by|for|around|about) (?:(half past|quarter past|quarter to|\\d{1,2} past|\\d{1,2} to) )?([0-9]{1,2}|one)(?:h([0-9]{2}))? ?(am|pm|a m|p m|o clock)?\\b(?! (?:people|of us|minutes|mins|hours|servings))", in: said), let hour = hit[2] == "one" ? 1 : hit[2].flatMap(Int.init), hour < 25,
            has(task, "what time|when|how long before") else { return nil }
        let starts = "(?:if i|i(?: ll| m going to)?|we) (?:start|begin|get going|put (?:it|this) (?:in|on)|get cooking|cook)|starting|(?:put|goes|go|pop) (?:it |this )?in(?:to)? (?:the )?oven", ends = "eat|serve|serving|dinner|lunch|supper|on the table|ready (?:at|by|for)|done (?:at|by|for)|guests|come|arrive"
        // The hour goes with the words just before it.
        let before = said.components(separatedBy: hit[0] ?? "").first ?? "", forward = has(before, starts) && !has(before, ends)
        guard forward || has(before, ends), forward ? has(said, "ready|done|finished|finish|out|cooked|eat|serve") : has(said, "start|begin|get going|put (?:it|this) (?:in|on)|cook"), let page = page() else { return nil }
        var lengths = lengths(of: page)
        guard lengths.contains(where: { $0.name == "cooking" }) else { return nil }
        if has(task, "in the oven|into the oven") { lengths = lengths.filter { $0.name == "cooking" } }
        let part = hit[1]?.split(separator: " ").map(String.init)
        var minute = hit[3].flatMap(Int.init) ?? 0
        if let part { let some = part[0] == "half" ? 30 : part[0] == "quarter" ? 15 : Int(part[0]) ?? 0; minute = part.last == "to" ? -some : some }
        let took = lengths.reduce(0) { $0 + $1.minutes }, isLate = hit[4]?.hasPrefix("p") == true, isEarly = hit[4]?.hasPrefix("a") == true
        let from = (isLate && hour < 12 ? hour + 12 : isEarly && hour == 12 ? 0 : hour) * 60 + minute, at = ((from + (forward ? took : -took)) % 1440 + 1440) % 1440
        let clock: String
        // Said back the way it was said: "7:30", "7:30pm", "19:30".
        if isLate || isEarly { clock = "\((at / 60 + 11) % 12 + 1):\(String(format: "%02d", at % 60))\(at >= 720 ? "pm" : "am")" }
        else if hour > 12 { clock = String(format: "%d:%02d", at / 60, at % 60) }
        else { clock = "\((at / 60 + 11) % 12 + 1):\(String(format: "%02d", at % 60))" }
        return "\(forward ? "At about" : "Start at about") \(clock): " + lengths.map { "\(lasting($0.minutes)) \($0.name)" }.joined(separator: ", ") + "."
    }
    static func lasting(_ minutes: Int) -> String {
        [(minutes / 60, "hour"), (minutes % 60, "minute")].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)\($0.0 == 1 ? "" : "s")" }.joined(separator: " and ")
    }

    // MARK: Quantities an answer gives

    private static let stated = try! NSRegularExpression(pattern: "(?<![\\d.,/])(\(quantity)) ?(\(unit)) ?(?:of )?((?:\\p{L}{3,} ?){1,3})", options: .caseInsensitive)
    static func checked(_ answer: String, against page: String) -> String {
        func flat(_ text: String) -> String { text.replacingOccurrences(of: "[\\s\u{A0}\u{202F}]+", with: " ", options: .regularExpression) }
        func all(_ text: String) -> [(amount: String, unit: String, words: Set<String>, range: Range<String.Index>)] {
            stated.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { hit in
                guard let amount = Range(hit.range(at: 1), in: text), let unit = Range(hit.range(at: 2), in: text), let thing = Range(hit.range(at: 3), in: text) else { return nil }
                return (String(text[amount]), single(text[unit].lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))), Set(French.plain(String(text[thing])).map(single)).subtracting(["and", "the", "plus"]), amount.lowerBound..<unit.upperBound)
            }
        }
        var answer = answer, unsure: [String] = []
        let page = flat(page), known = all(page)
        guard !known.isEmpty else { return answer }
        for said in all(answer).reversed() {
            let same = known.filter { !$0.words.isDisjoint(with: said.words) }
            if same.contains(where: { value($0.amount) == value(said.amount) && $0.unit == said.unit }) { continue }
            let given = Set(same.map { String(page[$0.range]) })
            if given.count == 1, let right = given.first { answer.replaceSubrange(said.range, with: right) }
            else if !known.contains(where: { value($0.amount) == value(said.amount) && $0.unit == said.unit }) { unsure.append(String(answer[said.range])) }
        }
        return unsure.isEmpty ? answer : answer + " Check it on the page: \(unsure.reversed().joined(separator: ", "))."
    }

    // MARK: A table of what a page says

    private static let sheet = "(?:a |an |the |one )?(?:little |small |quick |new )?(?:table|spreadsheet|sheet|excel(?: file| sheet| table)?|numbers(?: file| sheet| table)?|chart|grid)"
    static func tableApp(_ request: String) -> String? {
        let said = plain(withoutPoliteEnding(withoutPoliteOpening(request)))
        func fits(_ pattern: String) -> Bool { said.range(of: "^(?:\(pattern))", options: .regularExpression) != nil }
        let app = has(said, "excel") ? "Excel" : "Numbers"
        if fits("(?:make|create|build|do|draw up|prepare|give|get|generate|write)(?: me| us)? (?:up )?\(sheet) (?:of|with|from|out of|for|listing|comparing|showing|that (?:compares|lists|shows))\\b(?! (?:contents|\\d+ (?:rows|columns)))") { return app }
        if fits("(?:put|list|turn|sort|arrange|compare|sum up|gather|collect|lay|note|get|organi[sz]e|enter|drop)(?: me| us)?(?: up| out| down)? (?!(?:this|that|the) (?:table|chart|grid|picture)\\b).+ (?:in|into|in to|as|to|onto) \(sheet)\\b") { return app }
        return nil
    }
    static let tableSystem = "You pick out of a text the things a request is about. One row for each thing, in the order of the text, every one of them. "
        + "You copy names and numbers without changing anything. You put a dash when the text does not say it."
    static func tableAsking(_ request: String, _ page: String, _ columns: [String]) -> String { "Text:\n\(page.prefix(9_000))\n\nRequest: \(request)\nColumns: \(columns.joined(separator: ", "))" }
    static let tableExamples = [
        (tableAsking("make a table of these teapots with their capacity and price", "Teapots\nKobe teapot\n0.8 L, cast iron\n4.5 stars\n£59.00\nAdd\nDaisy teapot\n1.2 L, earthenware\n4.2 stars\n£34.50\nAdd\nView basket", ["Teapot", "Capacity", "Price"]),
         #"{"rows":[{"Teapot":"Kobe teapot","Capacity":"0.8 L","Price":"£59.00"},{"Teapot":"Daisy teapot","Capacity":"1.2 L","Price":"£34.50"}]}"#),
        (tableAsking("put the people who are coming in a table", "Hi, for the trip we already have Paul (two adults), Nour (one adult, one child) and the Weber family, who are coming as five.\nLove", ["Name", "Coming"]),
         #"{"rows":[{"Name":"Paul","Coming":"two adults"},{"Name":"Nour","Coming":"one adult, one child"},{"Name":"Weber family","Coming":"five"}]}"#),
        (tableAsking("list these rooms in a table with the start, the end and the price", "Bookings for Friday\n8:10 – 9:40\nGreen Room, floor 2\nfree\n10:25 – 12:00\nBlue Room, floor 1\nfrom $12", ["Room", "Start", "End", "Price"]),
         #"{"rows":[{"Room":"Green Room","Start":"8:10","End":"9:40","Price":"free"},{"Room":"Blue Room","Start":"10:25","End":"12:00","Price":"$12"}]}"#),
    ]
    static let titleSystem = "What a text says is to be put in a table. You give only the titles of the columns, two to four, separated by \" | \", starting with the name of the things."
    static func titleAsking(_ request: String, _ page: String) -> String { "Text:\n\(page.prefix(4_000))\n\nRequest: \(request)\nColumns:" }
    static let titleExamples = [
        (titleAsking("make a table of these teapots", "Kobe teapot\n0.8 L, cast iron\n£59.00\nAdd\nDaisy teapot\n1.2 L, earthenware\n£34.50\nAdd"), "Teapot | Capacity | Material | Price"),
        (titleAsking("put the people who are coming in a table", "Hi, for the trip we already have Paul (two adults), Nour (one adult, one child) and the Weber family, who are coming as five."), "Name | Coming"),
        (titleAsking("make me a table of the fees", "For the club: licence $42, insurance $11, and the shirt $25."), "Fee | Amount"),
    ]

    /// "These trains to Leeds with the departure time and price": Train,
    /// Departure time, Price. Nil when the request does not say.
    static func columns(_ request: String) -> [String]? {
        let said = straight(withoutPoliteEnding(request)), into = "\\s+(?:in|into|in to|as|to|onto)\\s+\(sheet).*$"
        guard let hit = groups("(?:^|.*?\\b)(?:these|those|the|this|my|all|of|listing|comparing)\\s+((?:(?!with\\b)[\\p{L}\\d'-]+\\s+){0,5}?(?!with\\b)[\\p{L}\\d'-]+)\\s*,?\\s+(?:with|including|showing|by)\\s+(.+)$", in: said.replacingOccurrences(of: "\\s+(?:in|into|in to|as)\\s+\(sheet)(?=\\s+(?:with|showing|including|by)\\b)", with: "", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: into, with: "", options: [.regularExpression, .caseInsensitive])), let things = hit[1], let list = hit[2] else { return nil }
        // "Trains to Leeds" are trains, "wireless headphones" headphones.
        let head = things.split(separator: " ").map(String.init).prefix { !["to", "from", "in", "on", "at", "for", "of", "near", "under", "that", "i", "you", "we"].contains($0.lowercased()) }
        let thing = head.last { !["these", "those", "the", "this", "my", "all", "of"].contains($0.lowercased()) } ?? ""
        let asked = list.replacingOccurrences(of: "\\s*,\\s*(?:and\\s+)?|\\s+and\\s+|\\s*&\\s*", with: "|", options: .regularExpression).split(separator: "|").map {
            $0.trimmingCharacters(in: CharacterSet(charactersIn: " .?!")).replacingOccurrences(of: "^(?:the |their |its |an? |his |her |my |how much (?:they|it) costs?$)", with: "", options: [.regularExpression, .caseInsensitive])
        }.filter { !$0.isEmpty }
        guard thing.count > 2, !asked.isEmpty, asked.count <= 8, asked.allSatisfy({ $0.count <= 40 }) else { return nil }
        let never = ["headphones", "glasses", "sunglasses", "trousers", "jeans", "shorts", "series", "species", "news", "classes", "scissors", "clothes", "shoes", "boots", "trainers", "sneakers"]
        let one = never.contains(thing.lowercased()) ? thing : single(thing)
        return ([one] + asked).map { $0.prefix(1).uppercased() + $0.dropFirst() }
    }

    // MARK: The open tabs

    static func tabsWish(_ request: String) -> OpenTabs.Wish? {
        let said = straight(withoutPoliteEnding(withoutPoliteOpening(request))), number = "(?:(?:two|three|four|five|six|seven|eight|\\d) )?"
        let open = "(?:(?:that )?(?:i have|i've got|i've|i got|are|we have)(?: all)? (?:open|opened|up)(?: (?:in|on) (?:my |the |these )?tabs)?|(?:that are )?open(?: (?:in|on) (?:my |the |these )?tabs)?|(?:in|from|on|across) (?:my|the|these|all my|all the|those)(?: open| different)? tabs)"
        let start = "(?:compare(?: me)?|(?:make|create|do|build|give me|draw up)(?: me)? \(sheet) (?:of|from|with|comparing|out of)|put|list)", whose = "(?:(?:all |all of )?(?:the|these|those|my|all) )?\(number)"
        guard let hit = groups("^\(start) \(whose)(?:(?:open )?(?:tabs|pages)(?: \(open))?|((?!tabs|pages|open )[\\p{L}]+(?: \\p{L}+){0,2}?) \(open))((?:,? (?:with|on|by|for|in|into|to|side|based|according|showing|as|using|going) .*)?)$", in: said) else { return nil }
        let rest = hit[2] ?? "", wantsSheet = has(said, "table|spreadsheet|numbers|excel|sheet")
        if groups("^(?:put|list)\\b", in: said) != nil, !wantsSheet { return nil }
        var columns: [String] = []
        if let list = groups("^,? (?:with|on|by|for|based on|according to|showing|going by) (?!me\\b|each other|one another)(?:their |the )?(.+)$", in: rest.replacingOccurrences(of: ",?\\s*\\b(?:in|into|in to|to|as)\\s+\(sheet).*$", with: "", options: [.regularExpression, .caseInsensitive]))?[1] {
            columns = list.replacingOccurrences(of: "\\s*,\\s*(?:and\\s+)?|\\s+and\\s+", with: "|", options: .regularExpression).split(separator: "|").map {
                $0.trimmingCharacters(in: CharacterSet(charactersIn: " .?!")).replacingOccurrences(of: "^(?:the |their |its |an? )", with: "", options: [.regularExpression, .caseInsensitive])
            }.filter { !$0.isEmpty && $0.count <= 40 }.prefix(6).map { $0.prefix(1).uppercased() + $0.dropFirst() }
        }
        return OpenTabs.Wish(things: hit[1], columns: columns, app: wantsSheet ? (has(said, "excel") ? "Excel" : "Numbers") : nil)
    }
    static let tabSmall: Set<String> = ["the", "a", "an", "of", "in", "on", "at", "and", "for", "to", "with", "page", "site", "hotel", "home", "uk", "us", "com", "co"]

    /// "Show me the one at £94": the price that names a page.
    static func pricedAt(_ request: String) -> Double? {
        let said = digits(straight(request).lowercased())
        guard has(said, "show|go|open|switch|bring|take|back|see|pick|pull|put") else { return nil }
        return (groups("\\b(?:one|page|tab|hotel|flat|apartment|place|ticket|flight|train|model|offer|listing) (?:that(?:'s| is| costs)? |which (?:is|costs) |priced |costing )?(?:at |for )?[£$€] ?([0-9]+(?:\\.[0-9]+)?)", in: said) ?? groups("\\b(?:one|page|tab|hotel|flat|apartment|place|ticket|flight|train|model|offer|listing) (?:that(?:'s| is| costs)? |which (?:is|costs) |priced |costing )?(?:at |for )?([0-9]+(?:\\.[0-9]+)?) ?(?:pounds?|quid|dollars?|bucks?|euros?|€)", in: said) ?? groups("\\bthe [£$€] ?([0-9]+(?:\\.[0-9]+)?) (?:one|hotel|flat|page|tab)\\b", in: said))?[1].flatMap(Double.init)
    }

    static let tabSystem = "You get the text of a web page and some headings. For each heading, copy word for word what the page says, in five words at most. If the page does not say it, leave the heading empty: \"\"."
    static func tabAsking(_ columns: [String], _ page: String) -> String { "Page:\n\(page.prefix(6_000))\n\nHeadings: \(columns.joined(separator: "; "))" }
    static let tabExamples = [
        (tabAsking(["Campsite", "Price", "Rating", "Pool", "Pets"], "Dunes Campsite\nHome | Prices | Contact\n8.4 / 10 from 212 reviews\nTent pitch: £24 a night\nHeated pool from May to September\nBook"), #"{"Campsite":"Dunes Campsite","Price":"£24 a night","Rating":"8.4 / 10","Pool":"Heated pool","Pets":""}"#),
        (tabAsking(["Vacuum cleaner", "Price", "Run time"], "Lumeo Home\nSilvo X2 cordless vacuum\nList price $289\n$249.00\nUp to 45 minutes\nFree shipping\nAdd to cart"), #"{"Vacuum cleaner":"Silvo X2","Price":"$249.00","Run time":"Up to 45 minutes"}"#),
    ]
    static let tabTitleSystem = "Things of the same kind are to be compared, one on each page. You give the titles of the columns of the table, four or five, separated by \" | \": first the name of the thing, then the price if there is one, then what helps to choose and every page says."
    static func tabTitleAsking(_ things: String?, _ first: String, _ second: String) -> String { "Page 1:\n\(first.prefix(1_600))\n\nPage 2:\n\(second.prefix(1_600))\n\nTo compare: \(things ?? "these pages")\nColumns:" }
    static let tabTitleExamples = [
        (tabTitleAsking("campsites", "Dunes Campsite\n8.4 / 10 from 212 reviews\nTent: £24 a night\nHeated pool\n300 m from the beach", "Lake Campsite\nRated 7.9 / 10\nTent £19 a night\nNo pool\nBeach 1 km away"), "Campsite | Price | Rating | Pool | Beach"),
        (tabTitleAsking("vacuum cleaners", "Silvo X2\n$249.00\nRun time 45 minutes\n5.7 lb\n2-year warranty", "Orvane Air\n$199.00\nRun time 30 minutes\n6.8 lb\n3-year warranty"), "Vacuum cleaner | Price | Run time | Weight | Warranty"),
        (tabTitleAsking(nil, "12 Mill Lane\nOtley\n£780 per month\n1 bed, 48 m2\nNo pets\nAvailable now", "Flat 3, The Maltings\nIlkley\n£910 per month\n2 beds, 61 m2\nPets considered\nAvailable 1 May"), "Flat | Price | Town | Size | Pets"),
    ]
    /// "Address/street", "product name (or model)": one plain title each, and
    /// always the price when the pages have one.
    static func tabColumns(_ titles: [String], _ pages: [String]) -> [String] {
        var seen: Set<String> = [], kept = titles.map { title -> String in
            let bare = title.replacingOccurrences(of: "\\s*\\([^)]*\\)|\\s*/.*$", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            return bare.prefix(1).uppercased() + bare.dropFirst()
        }.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        // "Laptop | Product name | …": the second says the first again.
        if kept.count > 2, has(kept[1], "(?:product |model |hotel |item )?(?:name|model|product|title)") { kept.remove(at: 1) }
        let money = "[£$€] ?\\d|\\d ?€"
        if kept.count > 1, !kept.contains(where: { has($0, "prices?|costs?|rent|fare|fee|rate|total|premium|salary|pay") }), pages.allSatisfy({ $0.range(of: money, options: .regularExpression) != nil }) { kept.insert("Price", at: 1) }
        return Array(kept.prefix(6))
    }
    static let askedSystem = "Several web pages are compared. You are told what the person asks. Answer with the title of the column to pick up on each page, in four words at most."
    static let askedExamples = [("which one is the biggest", "Size"), ("do any of them take dogs", "Pets allowed"), ("which one has the best rating", "Rating"), ("which is closest to the beach", "Distance to the beach"), ("which one gets here fastest", "Delivery time"), ("which of them is the cheapest", "Price")]

    static func compared(_ table: PictureText.Table) -> String {
        let head = table.rows[0], rows = Array(table.rows.dropFirst())
        func column(_ pattern: String) -> Int? { head.indices.dropFirst().first { has(head[$0], pattern) } }
        let price = column("prices?|costs?|total|fare|rent|amount|nightly rate|rate per night|fee|premium"), rate = column("ratings?|scores?|reviews?|stars?|guest rating")
        func value(_ cell: String) -> Double? { Counting.price(Counting.found(cell).first ?? cell) }
        let shown = price.map { at in rows.sorted { (value($0[at]) ?? .infinity) < (value($1[at]) ?? .infinity) } } ?? rows
        var said = shown.map { row in
            "\(row[0]): " + head.indices.dropFirst().filter { !row[$0].isEmpty }.map { at in
                // "Yes" and "free" say nothing without their title.
                at == price || PageTable.flat(row[at]).contains(PageTable.flat(head[at])) ? row[at] : "\(head[at].lowercased()) \(row[at])"
            }.joined(separator: ", ")
        }.joined(separator: "\n")
        let priced = price.map { at in shown.compactMap { row in value(row[at]).map { (row[0], row[at], $0) } } } ?? []
        if priced.count == rows.count, priced[0].2 < priced[1].2 { said += "\nCheapest: \(priced[0].0), \(priced[0].1)." }
        let rated = (rate.map { at in rows.compactMap { row in Counting.price(row[at]).map { (row[0], row[at], $0) } } } ?? []).sorted { $0.2 > $1.2 }
        if rated.count == rows.count, rated[0].2 > rated[1].2, rated[0].2 <= 10 { said += "\nBest rated: \(rated[0].0), \(rated[0].1)." }
        return said
    }

    // MARK: A question put to each of a few

    static let askedEmpty: Set<String> = small.union([
        "two", "three", "four", "five", "need", "needs", "want", "wants", "which", "whichever", "both", "each", "every", "tab", "tabs", "page", "pages", "paper", "papers", "document", "documents", "quote", "quotes", "estimate", "estimates", "bill", "bills", "ask", "asks", "asking", "give", "gives", "much", "many", "long",
        "price", "best", "better", "possible", "them", "those", "these", "going", "does", "have", "offer", "offers", "hotel", "hotels", "include", "includes", "including", "takes", "take", "there", "come", "comes", "says", "said",
    ])
    static func wantsLeast(_ question: String) -> Bool? {
        if has(question, "(?:most|least) (?:reliable|popular)|best rated|(?:highest|best|top) (?:rating|rated|score|reviews?|marks?)|most expensive|priciest|dearest|furthest|farthest|further|longest|longer|biggest|largest|larger|bigger|highest|latest|heaviest|slowest|most (?:money|expensive|room|space)|more expensive|dearer") { return false }
        if has(question, "cheap\\w*|closest|nearest|closer|nearer|fast\\w*|quick\\w*|soonest|earliest|shortest|shorter|smallest|smaller|lightest|lowest|lower|least (?:\\w+)|less expensive|finish(?:es)? first|done first|first to finish") { return true }
        return nil
    }

    /// "0.6 miles" is 966 m: the first number that has a unit.
    static func measure(_ line: String) -> (value: Double, of: String)? {
        let units: [(String, String, Double)] = [
            ("km|kilomet(?:re|er)s?", "m", 1000), ("miles?|mi", "m", 1609), ("yards?|yds?", "m", 0.9144), ("ft|feet|foot", "m", 0.3048), ("m|met(?:re|er)s?", "m", 1), ("minutes?|mins?", "s", 60), ("hours?|hrs?|h", "s", 3600), ("(?:working |business )days?", "s", 120_960), ("days?", "s", 86_400), ("weeks?", "s", 604_800), ("months?", "s", 2_592_000), ("years?|yrs?", "s", 31_536_000),
            ("€|euros?", "€", 1), ("pounds?(?! of)|quid", "£", 1), ("dollars?|bucks?", "$", 1), ("%|percent|per cent", "%", 1), ("(?:/|out of) ?10", "/10", 1), ("(?:/|out of) ?5|stars?", "/5", 1), ("m²|m2|sq ?m", "m²", 1), ("sq ?ft|square feet", "m²", 0.0929), ("kg|kilos?", "g", 1000), ("lbs?", "g", 453.6), ("oz|ounces?", "g", 28.35), ("g|grams?", "g", 1),
        ]
        let text = digits(line.lowercased()).replacingOccurrences(of: "[\u{A0}\u{202F}]", with: " ", options: .regularExpression)
        var from = text.startIndex
        while let hit = text.range(of: "[£$€]? ?\\d+(?:,\\d{3})*(?:\\.\\d+)?", options: .regularExpression, range: from..<text.endIndex) {
            from = hit.upperBound
            guard let value = Double(text[hit].filter { $0.isNumber || $0 == "." }) else { continue }
            if let sign = text[hit].first(where: { "£$€".contains($0) }) { return (value, String(sign)) }
            let after = text[hit.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: " -"))
            for (names, kind, factor) in units where after.range(of: "^(?:\(names))(?![\\p{L}²])", options: .regularExpression) != nil { return (value * factor, kind) }
        }
        return nil
    }

    static func eachAnswer(_ question: String, _ all: [(name: String, text: String)], model: any ChoosingModel) throws -> String? {
        let isValue = wantsLeast(question) != nil || has(question, "how (?:much|long|far|many|big)|what|differen\\w*|gap")
        let isGuarantee = has(question, "guarante\\w*|warrant\\w*"), wantsRating = has(question, "rat(?:ed|ing|ings)|scores?|reviews?|stars?")
        let sign = !isValue || isGuarantee ? nil : wantsRating ? "\\d ?/ ?(?:10|5)\\b|out of (?:10|5)\\b|\\d stars?\\b" : has(question, "cheap\\w*|expensive|dearer|dearest|pric\\w*|costs?|how much") && !has(question, "deposit") ? "[£$€] ?\\d|\\d[  ]?€" : nil
        // "Was $1,099.00" is what it cost, "breakfast £12" is another price.
        let isPrice = sign?.contains("[£$€]") == true, beside = "^\\W*(?:was|rrp|msrp|list price|reg(?:ular)? price|breakfast|parking|delivery|shipping|postage|deposit|save|tax|city tax|from the|gift)\\b"
        func first(_ pattern: String) -> [String?] {
            all.map { one in
                let hits = one.text.split(separator: "\n").filter { $0.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
                return (isPrice ? hits.first { $0.range(of: beside, options: [.regularExpression, .caseInsensitive]) == nil } : hits.first).map { String($0.trimmingCharacters(in: .whitespaces).prefix(140)) }
            }
        }
        var lines = sign.map(first) ?? OneByOne.lines(question, all.map(\.text))
        // "The lightest": no page says "light", each has its weight.
        if lines.contains(where: { $0 == nil }), let (_, unit) = [("light\\w*|heav\\w*|weigh\\w*", "\\d ?(?:lbs?|kg|oz|g|pounds|ounces)\\b"), ("big\\w*|larg\\w*|small\\w*|roomi\\w*|spacious|most (?:space|room)", "\\d ?(?:sq\\.? ?ft|square feet|m²|m2|sq\\.? ?m|acres?)\\b"),
            ("close\\w*|near\\w*|far\\w*|furth\\w*", "\\d ?(?:miles?|mi|km|yards?|m|minutes?|mins?)\\b.* (?:from|to|walk|away)\\b"), ("fast\\w*|quick\\w*|soon\\w*", "\\d ?(?:(?:working |business )?days?|weeks?|hours?)\\b")].first(where: { has(question, $0.0) }) {
            let measured = first(unit)
            if measured.allSatisfy({ $0 != nil }) { lines = measured }
        }
        guard all.count > 1, lines.contains(where: { $0 != nil }) else { return nil }
        let shown = zip(all, lines).map { one, line in "\(one.name): " + (line.map { "“\($0)”" } ?? "I see nothing written about it") }.joined(separator: "\n")
        if all.count == 2, has(question, "how much (?:more|less|cheaper|dearer|further|longer)|by how much|differen\\w*|gap"), let one = lines[0].flatMap(measure), let other = lines[1].flatMap(measure), one.of == other.of, ["€", "£", "$", "/10", "/5"].contains(one.of) {
            let gap = abs(one.value - other.value), said = one.of.hasPrefix("/") ? "\(written(gap, asFraction: false)) point\(gap == 1 ? "" : "s")" : Coin(sign: one.of, isBefore: true).write(cents(gap))
            return gap == 0 ? "The same.\n" + shown : "\(said) more for \(one.value > other.value ? all[0].name : all[1].name).\n" + shown
        }
        if let least = wantsLeast(question) {
            let found = lines.map { $0.flatMap(measure) }
            // Compared only when each of them says it, in the same measure.
            guard found.allSatisfy({ $0 != nil }), Set(found.compactMap { $0?.of }).count == 1, let best = least ? found.compactMap({ $0?.value }).min() : found.compactMap({ $0?.value }).max() else { return nil }
            return listed(all.indices.filter { found[$0]?.value == best }.map { all[$0].name }) + ".\n" + shown
        }
        guard !has(question, "how|what|when|where|why|who") else { return shown }
        var yes: [String] = []
        for (one, line) in zip(all, lines) {
            guard let line, !deniesIt(line, question) else { continue }
            if try model.sure(["Is it so for \(one.name), going by this line?"], about: "Question in English about several of them: \"\(question)\"\nLine written by \(one.name): \"\(line)\"")[0] >= 0.5 { yes.append(one.name) }
        }
        // "Do they all…" is a no when one of them does not.
        let isAll = has(question, "all|both|every|each|everyone") && yes.count < all.count
        return (yes.isEmpty ? "" : isAll ? "No, only \(yes.count) of \(all.count): \(listed(yes)).\n" : "Yes, \(yes.count) of \(all.count): \(listed(yes)).\n") + shown
    }
    /// "No parking", and "breakfast £12" to who asks for one that includes it:
    /// a small model says yes to both.
    static func deniesIt(_ line: String, _ question: String) -> Bool {
        // "Cats welcome, no dogs": the no is for the word that follows it.
        let asked = French.plain(question).filter { $0.count >= 4 && !askedEmpty.contains($0) }.map { NSRegularExpression.escapedPattern(for: String($0.prefix(5))) }
        let isNo = has(line, "not (?:available|included|allowed|offered|possible)|unavailable|excluded|excluding|none|sold out") || !asked.isEmpty && plain(line).range(of: "\\b(?:no|not|non|without) (?:\\w+ ){0,2}(?:\(asked.joined(separator: "|")))", options: .regularExpression) != nil
        let asksNo = has(question, "not|no|without|non|can t|cannot|cant|don t|doesn t|isn t|aren t|won t")
        if isNo, !asksNo { return true }
        return has(question, "free|includ\\w*|inclusive|for nothing|no extra") && !asksNo && line.range(of: "[£$€] ?\\d|\\d ?€", options: .regularExpression) != nil && !has(line, "free|includ\\w*|inclusive|complimentary")
    }
    static func listed(_ names: [String]) -> String { names.count < 3 ? names.joined(separator: " and ") : names.dropLast().joined(separator: ", ") + " and " + names.last! }

    // MARK: The passages of a long page

    static let pageSmall: Set<String> = small.subtracting(["open", "back", "time", "directions", "play"]).union(["does", "did", "do", "done", "been", "being", "am", "than", "its", "tell", "much", "many", "which", "there", "here", "say", "says", "said"])
    static let instead: [(String, [String])] = [
        ("live", ["population", "inhabitants"]), ("people", ["population", "inhabitants"]), ("die", ["death", "died", "dead"]), ("dead", ["death", "died"]), ("born", ["birth", "born"]), ("old", ["age", "born", "built", "founded"]),
        ("cost", ["price", "fee", "fare", "admission", "ticket"]), ("price", ["cost", "fee", "fare"]), ("cheap", ["price", "fee"]), ("close", ["hours", "opening", "closed"]), ("open", ["hours", "opening", "closed"]), ("shut", ["hours", "opening", "closed"]),
        ("call", ["phone", "telephone", "contact"]), ("number", ["phone", "telephone"]), ("ring", ["phone", "telephone"]), ("tall", ["height", "elevation"]), ("high", ["height", "elevation"]), ("big", ["area", "size"]), ("weigh", ["weight", "kg", "lb"]),
        ("sleep", ["sleep"]), ("climb", ["ascent"]), ("moor", ["berth", "marina"]), ("park", ["parking", "park"]), ("allowed", ["permitted", "allowed"]), ("last", ["duration", "length"]), ("long", ["duration", "length", "time"]), ("married", ["spouse", "wife", "husband", "marriage"]), ("kids", ["children", "son", "daughter"]), ("child", ["children", "son", "daughter"]),
        ("deliver", ["delivery", "shipping", "dispatch"]), ("ship", ["delivery", "shipping"]), ("refund", ["return", "returns", "refund"]), ("return", ["refund", "returns"]), ("cancel", ["cancellation", "refund"]), ("notice", ["notice", "terminate", "termination"]), ("leave", ["notice", "terminate"]),
    ]

    // MARK: The words of a picture

    static func pictureWish(_ request: String, pictured: Bool) -> PictureText.Wish? {
        let said = plain(withoutPoliteEnding(withoutPoliteOpening(request)))
        func fits(_ pattern: String) -> Bool { said.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }
        let take = "(?:copy|grab|get|extract|lift|pull|take|transcribe|type out|type up)(?: me)?(?: out)?", picture = "(?:this |the |that |my )?(?:image|picture|photo|pic|screenshot|poster|scan|screen|receipt|sign|slide|video|menu|label|leaflet)"
        let grid = "(?:this |the |that |these )?(?:table|grid|chart|figures in the table)(?: (?:in|on|from|off|out of) \(picture))?", out = "(?:from|in|on|off|out of)"
        if fits("\(take) (?:all )?(?:the |this |that |any )?(?:text|words|writing|wording) \(out) \(picture)|\(take) (?:everything |what s |what is |all that s )(?:that s )?written \(out) \(picture)|\(take) what \(picture) says") { return .text }
        if pictured, fits("\(take) (?:all )?(?:the |this |that )?(?:text|words|writing|wording)(?: here| out)?|\(take) (?:everything |what s |what is )(?:that s )?written(?: here| there| on it)?|\(take) what (?:it|this) says") { return .text }
        if fits("\(take) \(grid)") { return .table(into: nil) }
        if fits("(?:\(take)|put|export|turn|convert|open|send|move|paste|transfer)(?: me)? \(grid) (?:in|into|to|as|with|on|onto)(?: to)? (?:an? |the )?(?:new )?(?:numbers|excel|spreadsheet|csv|sheet)(?: .*)?") { return .table(into: has(said, "excel") ? "Excel" : "Numbers") }
        return nil
    }

    // MARK: Files of a folder

    /// Sorting and naming files, in the words the rules of Desk.swift know.
    static func fileCommand(_ text: String, front: FrontAppInfo?) -> String? {
        front?.bundleId == "com.apple.finder" ? folderCommand(text) : nil
    }
    static func folderCommand(_ text: String) -> String? {
        func hit(_ pattern: String) -> [String?]? { groups("^(?:\(pattern))$", in: straight(text)) }
        let these = "(?:(?:it|this|them|everything|all|(?:all )?(?:the|these|those|my|this)(?: \\p{L}+)?) )?"
        if let by = hit("(?:sort|order|arrange|group|organi[sz]e|list) \(these)by (?:the )?(date|name|size|type|kind|alphabetical order|when .+|how big .+)(?: (?:modified|added|created|order))?")?[1] ?? hit("(?:sort|order|arrange|put|list) \(these)(?:in )?(alphabetical(?:ly)?)(?: order)?")?[1] {
            return "trie les fichiers par " + (by.hasPrefix("date") || by.hasPrefix("when") ? "date" : by == "size" || by.hasPrefix("how") ? "taille" : by == "type" || by == "kind" ? "type" : "nom")
        }
        if hit("(?:what(?:'s| is| are)|which (?:one )?(?:is|are)|show me|find)(?: me)? the (?:biggest|largest|heaviest)(?: (?:files?|documents?|ones?))?(?: (?:here|in here|in this folder))?|(?:what|which files?)(?:'s| is| are)? (?:taking|takes?)(?: up)? (?:the most|so much|all the)(?: space| room)?(?: here| in here)?") != nil { return "quels sont les fichiers les plus lourds" }
        if let look = hit("(?:show|view|display|put|switch)(?: me)? \(these)(?:as|to|in|by) (?:an? )?(lists?|icons?|columns?)(?: view)?")?[1] { return "affiche en " + (look.hasPrefix("l") ? "liste" : look.hasPrefix("i") ? "icônes" : "colonnes") }
        if let found = hit("(?:put|move|group|gather|stick)(?: all)?(?: of)?(?: the| my| these)? (.+?) (?:in|into|in to|inside) (?:a |one )(?:new )?folder(?: (?:called|named|for))? ?(.+)?"), let what = found[1] { return "mets les \(what) dans un dossier" + (found[2].map { " qui s'appelle \($0)" } ?? "") }
        if let found = hit("rename (?:the |my )?(.+?) (?:to|as|into) [\"“]?(.+?)[\"”]?"), let what = found[1], let name = found[2] {
            let bare = what.replacingOccurrences(of: "^(?:file|folder|document) (?=\\S)", with: "", options: [.regularExpression, .caseInsensitive])
            return ["it", "this", "that", "this file", "this folder", "this document", "file", "folder", "document", "this one", "selection", "this photo", "this picture"].contains(what.lowercased()) ? "renomme ça en \(name)" : "renomme \(bare) en \(name)"
        }
        if let name = hit("(?:call|name) (?:it|this|this (?:file|folder|document)) [\"“]?(.+?)[\"”]?")?[1] { return "renomme ça en \(name)" }
        if let what = hit("(?:select|highlight|pick) (?:all|every)(?: of)?(?: the| my)? (.+)")?[1] { return "sélectionne tous les \(what)" }
        return nil
    }
}
