import Foundation

// ---------------------------------------------------------------------------
// EnglishPicks: ToolPick.swift, for a request in English
//
// d1 chooses the tool in both languages. What is here is what must be certain:
// two tools that are close, what a question is about, and over which months.
// ---------------------------------------------------------------------------

extension English {
    /// What a pattern takes out of the words, as they were written.
    static func groups(_ pattern: String, in text: String) -> [String?]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive), let hit = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<hit.numberOfRanges).map { Range(hit.range(at: $0), in: text).map { String(text[$0]) } }
    }
    /// "What’s", with the apostrophe the rules are written with.
    static func straight(_ text: String) -> String { text.replacingOccurrences(of: "\u{2019}", with: "'") }

    static let billWords = "(?:bills?|invoices?|receipts?|statements?)", quoteWords = "(?:quotes?|quotations?|estimates?|bids?|proposals?)"
    static let sheetWords = "(?:table|spreadsheet|sheet|excel|numbers|csv)"

    // MARK: Two tools that are close

    /// Something the app itself does, said in its own words: no tool is meant.
    static func isPlainCommand(_ request: String, in place: ToolPick.Place) -> Bool {
        let said = withoutPoliteEnding(withoutPoliteOpening(straight(request))).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        if groups("^(?:click|double[- ]click|press|tap|scroll|type|zoom)\\b", in: said) != nil { return true }
        return switch place {
        case .folder: folderCommand(said) != nil
        case .text: groups("^(?:put|make|set|turn|change|format)\\b.* (?:bold|italics?|underlined|bigger|smaller|larger|font|cent(?:er|re)d|colou?r|heading)\\b", in: said) != nil
        case .browser: false
        }
    }
    /// Little doubt that it is about the papers, only between two tools: the
    /// words settle that (`sure`).
    static func isOneOfThese(_ ranked: (options: [Double], none: Double)) -> Bool { ranked.none < 0.15 && (ranked.options.max() ?? 0) >= 0.3 }

    static func sure(_ tool: ToolPick.Tool, _ request: String, title: String?) -> ToolPick.Tool {
        let isPaid = has(request, "(?:cost|costing|set) (?:me|us)|(?:have|ve|did|has|had) (?:i|we)(?: \\w+)? (?:spent|spend|paid|pay|forked out|shelled out|blown)|(?:i|we) (?:spent|paid|ve spent|ve paid|have spent|have paid)|(?:did|do|does|has|have) .+ (?:come|came|add up|cost) (?:to|me|us)")
        if tool == .read, isPaid, has(request, "how much|what|total"), !has(request, "when|whether") { return .total }
        if tool == .sort, has(request, "rename|names?|called") { return .rename }
        if [.extreme, .table, .read].contains(tool), has(request, "\(quoteWords)|contractors?|builders?|tradesm[ae]n|tradespeople|installers?|plumbers?|electricians?|roofers?|decorators?|joiners?|carpenters?|landscapers?"), !has(request, "\(sheetWords)|\(billWords)") { return .quotes }
        if let title, has(title, quoteWords), tool == .extreme || tool == .read && compares(request) { return .quotes }
        return tool
    }

    /// Asked about what the comparison of the quotes says anyway.
    static func compares(_ request: String) -> Bool {
        has(request, "compar\\w*|cheap\\w*|dear\\w*|expensive|pric\\w*|costs?|fast\\w*|quick\\w*|soon\\w*|first|times?|timescales?|long|longest|longer|guarante\\w*|warrant\\w*|differen\\w*|gap|choos\\w*|pick|go (?:for|with)|better|best|worth|value|side by side|finish\\w*|done by")
    }

    /// "The biggest electricity bill", "the last bill from the dentist".
    static func billFor(_ request: String) -> String? {
        let said = straight(request)
        if let hit = groups("\\b\(billWords) (?:for|from|of|with) (?:the |my |our |that |a )?(\\p{L}{3,})", in: said), let word = hit[1], !saysNothing(word) { return word }
        let words = French.split(said)
        guard let noun = words.lastIndex(where: { fits($0.plain, billWords) }) else { return nil }
        var first = noun
        while first > 0, noun - first < 3, !nothing.contains(words[first - 1].plain), !around(words[first - 1].plain), said[words[first - 1].range.upperBound..<words[first].range.lowerBound].allSatisfy({ " -".contains($0) }) { first -= 1 }
        return first < noun ? String(said[words[first].range.lowerBound..<words[noun - 1].range.upperBound]) : nil
    }
    private static func around(_ word: String) -> Bool { word.count < 3 || fits(word, "\\w+est|most|more|less|least|last|recent|latest|new|old|expensive|dear|only|first|next|big|high|low|small|single|which|whose") }
    static func fits(_ word: String, _ pattern: String) -> Bool { word.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }

    static func wantsItOpen(_ request: String) -> Bool { has(request, "open|show|display|pull (?:it |that |this )?up|bring (?:it |that |this )?up|let me see|get (?:me )?(?:it )?out|dig (?:me )?out") }

    static func meansOneOfThem(_ request: String) -> Bool {
        has(request, "(?:is|are) there (?:one|any|some|a \\w+)|do(?:es)? any(?: one)?(?: of (?:them|these|those))?|any of (?:them|these|those)|which (?:one|ones|of)|which \\w+(?: \\w+)? (?:is|are|has|have|was|costs?|takes?|gives?) (?:the )?(?:\\w+est|most|least|best|more|less)|the (?:one|ones) (?:that|which|with|where|closest|nearest|in|on|near)|whichever|the (?:\\w+est|best|most \\w+|least \\w+) (?:one|of (?:them|these|those|the))|between (?:them|these|those|the (?:two|three|four))")
    }

    static func isOwn(_ request: String) -> Bool { !Set(French.plain(request)).isDisjoint(with: ["my", "mine", "our", "ours", "i", "we"]) }

    /// Something is asked, and what is ordered is only to tell.
    static func onlyAsks(_ request: String) -> Bool { asksSomething(request) && !orders(request) }

    static func asksSomething(_ request: String) -> Bool {
        request.contains("?") || has(request, "how|what|whats|which|who|whos|whose|when|where|why|whether|until when") || asks(request)
    }
    /// "Can you delete it?" is one; "when does my order arrive?" is none.
    static func orders(_ request: String) -> Bool {
        let said = plain(withoutPoliteOpening(straight(request)))
        if said.range(of: "^(?:then |now |and |also )?(?:open|close|show me the|put|fill|sort|tidy|make|create|write|type|add|click|press|tap|go|find|get|bring|pull|turn|set|play|print|save|copy|paste|scroll|take me|pick|choose|select|change|correct|fix|reply|compare|drag|download|upload|call|ring|text|email|mail)\\b", options: .regularExpression) != nil { return true }
        // "Where is Share and click it" goes on to an order.
        if said.range(of: "^where(?: is| are| s|s)? .* (?:and|then) (?:click|press|tap|open|close|select|choose|tick|check) \\w", options: .regularExpression) != nil { return true }
        // "How do I cancel it?" asks for something a person does next: it presses nothing either way.
        return said.range(of: "(?<!\\b(?:the|my|our|your|this|that|an|a|of|last|first|next|new|in|per|for|by|will|does|did|do) )\\b(?:\(bold))\\b(?! (?:date|number|total|confirmation|status))", options: .regularExpression) != nil && said.range(of: "^(?:how|when|why|who|what|which|where)\\b", options: .regularExpression) == nil
    }
    static func wantsToldOnly(_ request: String) -> Bool {
        onlyAsks(request) || plain(withoutPoliteOpening(request)).range(of: "^(?:tell|give|work out|calculate|explain|do|remind)(?: me| us)? (?:the |a |just )?(?:maths?|sums?|total|price|cost|amount|difference|how|what|if|whether|which|when|who|where)\\b", options: .regularExpression) != nil
    }

    /// "With my latest electricity bill": the paper that was named.
    static func with(_ request: String) -> String? {
        guard let hit = groups("\\b(?:with|using|from|based on|according to|off|out of) ((?:my|the|our|that|this) (?!papers|documents|paperwork|files|folder).{3,})$", in: straight(request)), let words = hit[1]?.trimmingCharacters(in: CharacterSet(charactersIn: " ?!.")) else { return nil }
        let known = PaperSearch.known(words)
        return PaperTask.isPaper(words) || PaperTask.isPaper(known) ? known : nil
    }

    // MARK: What it is about

    /// "How much has the car cost me this year" is about "car".
    static func spentOn(_ request: String) -> String? {
        // "The plumber, tax and everything": every bill speaks of tax.
        let extra = "(?:tax(?:es)?|vat|delivery|shipping|postage|fees|service|extras|labou?r|parts|(?:the )?tip)"
        let request = Wording.cut("(?:,|,? (?:with|including|plus|inc|incl|counting|and))(?: the| all the)? \(extra)(?:(?:,| and|, and) (?:the )?(?:\(extra)|everything|all|all that|the lot))*(?: included)?(?=\\s*(?:[?.!,]|$))", request, with: "")
        let words = French.split(request), kept = words.indices.filter { !nothing.contains(words[$0].plain) && Int(words[$0].plain) == nil }
        guard let first = kept.first, let last = kept.last, last - first <= 4, kept.count <= 3 else { return nil }
        return String(request[words[first].range.lowerBound..<words[last].range.upperBound])
    }
    static func saysNothing(_ words: String) -> Bool { French.plain(words).allSatisfy { nothing.contains($0) || Int($0) != nil } }
    static let nothing = Set("""
        a about add added adds adding all altogether am amount amounts an and any approximately are around as at back be been bill bills blown budget but by calculate came can come comes cost costing costs could count d did do does document documents \
        down each entire ever every everything far file files folder for forked from full get give go gone grand had has have here how i if in into invoice invoices is it its just know last let ll long m made make many me mine money month months much my of off on one ones \
        our out over overall paid paper papers pay paying payment payments please pounds dollars euros quid bucks quickly receipt receipts re roughly s say set shelled should since so some spend spending spent splash splashed statement statements sum tell than that the them there these they this those \
        through till to today together tot total totals up us ve was we week weeks went were what whats which whole will with work would year years yet you your january february march april may june july august september october november december so far during between past previous current \
        shell fork lay laid blow shell drop dropped put chuck chucked worth me us then ok okay well right now anyway thing things stuff t exactly actually really both two three four five six seven eight nine ten
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    /// "And the broadband?", after a question about the electricity.
    static func next(_ request: String) -> String? {
        let said = straight(request).trimmingCharacters(in: CharacterSet(charactersIn: " ?!.,"))
        guard let hit = said.range(of: "^(?:(?:and|ok|okay|so|then),? )?(?:(?:what|how) about|and|or|then)(?: for| on| in| at| from| with)? (?:the |my |our |all the )?", options: [.regularExpression, .caseInsensitive]) else { return nil }
        // "And water, where are we at?" asks the same again.
        let rest = String(said[hit.upperBound...]).replacingOccurrences(of: ",? (?:where|what|how much) (?:are|were|have|did|do|is|was|has|does) (?:we|i|it|that|they)\\b.*$", with: "", options: [.regularExpression, .caseInsensitive])
        return (1...4).contains(French.plain(rest).count) && !asks(rest + ".") && !has(rest, "then|now|is|are|was|were") ? rest : nil
    }

    static func isStillAbout(_ paper: String, _ request: String) -> Bool {
        if has(request, "which (?:one|ones|of)|who s the|who is the|the (?:best|cheapest|fastest|quickest|longest)|(?:most|least) \\w+|the one (?:that|who|with)|the (?:two|three|four)|of them") { return false }
        guard let hit = groups("^(?:and|what about|how about|and what about),? (?:for |at |in |on |with )?(?:the |my |our )([^,?]{3,40})(?=,|\\?|$)", in: straight(request)), let words = hit[1] else { return true }
        let named = French.plain(words).filter { $0.count > 3 && !nothing.contains($0) }
        guard !named.isEmpty, named.count <= 3 else { return true }
        let there = Set(French.plain(paper))
        return named.contains { word in there.contains { $0 == word || $0 + "s" == word || $0 == word + "s" } }
    }

    static let aboutSystem = "You get a request made in front of some papers. Answer with the words of the request that say what it is about: the thing paid for, or the paper meant. Copied as they are, without article or date. If the request is about everything, answer: everything"
    static let aboutExamples = [
        ("what did gas set me back in 2025", "gas"), ("how much have I handed over to the vet", "vet"), ("what did we spend all in all", "everything"),
        ("when does my work contract run out", "work contract"), ("can you dig out the certificate from the insurer", "certificate from the insurer"),
        ("fill this in using my last water bill", "last water bill"), ("what's my excess, it's in my car policy", "car policy"), ("complete the page from my papers", "everything"), ("put all that neatly in a spreadsheet", "everything"),
        ("how long is the fridge guaranteed for", "fridge"),
    ]
    /// Only words that were said; nil when it is about all of them.
    static func about(told: String, _ request: String) -> String? {
        let small: Set<String> = ["the", "a", "an", "my", "our", "of", "for", "from", "s", "to", "this", "that", "these"]
        let wanted = French.plain(told).filter { !small.contains($0) }, said = French.plain(request)
        guard !wanted.isEmpty, wanted != ["everything"], wanted.allSatisfy(said.contains) else { return nil }
        if Set(wanted).isSubset(of: ["papers", "paper", "documents", "document", "files", "file", "bills", "bill", "invoices", "invoice", "receipts", "receipt", "folder", "paperwork", "everything", "all", "here", "it", "year", "quotes", "stuff", "things", "one"]) { return nil }
        return told.replacingOccurrences(of: "^(?:the |my |our |an? |of |for |this |that |these )+", with: "", options: [.regularExpression, .caseInsensitive])
    }

    // MARK: When

    static let months = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]
    static let anyMonth = months.joined(separator: "|")
    /// "This year", "in March", "since June", "2025"; nil when no time is said.
    static func when(_ request: String, now: Date = Date()) -> Pile.When? {
        let said = plain(request)
        let today = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: now), year = today.year ?? 2026, month = today.month ?? 1
        let written = groups("\\b(20\\d\\d)\\b", in: said).flatMap { $0[1] }.flatMap(Int.init)
        // "May" alone is a verb.
        if let hit = groups("\\b(in|of|since|for|during|last|this|from|back in) (\(anyMonth))\\b(?: (?:of )?(last year|this year))?|\\b()(\(anyMonth))()(?= 20\\d\\d)", in: said), let named = (hit[2] ?? hit[5]).flatMap({ months.firstIndex(of: $0) }) {
            // "In November", said in March, is last year's.
            let year = written ?? (hit[3] == "last year" || named + 1 > month ? year - 1 : year)
            return Pile.When(year: year, month: named + 1, isSince: hit[1] == "since")
        }
        if let written { return Pile.When(year: written, isSince: has(said, "since(?: \\w+){0,2} \(written)")) }
        if has(said, "last month") { return month == 1 ? Pile.When(year: year - 1, month: 12) : Pile.When(year: year, month: month - 1) }
        if has(said, "this month") { return Pile.When(year: year, month: month) }
        if has(said, "last year|the year before|previous year") { return Pile.When(year: year - 1) }
        return has(said, "this year|the year|year to date|so far this") ? Pile.When(year: year) : nil
    }

    static func end(_ request: String) -> ToolPick.End {
        if has(request, "oldest|earliest|first|longest ago") { return .oldest }
        if has(request, "latest|newest|last|(?:most|more) recent\\w*|just (?:came|arrived|got)|freshest") { return .latest }
        if has(request, "least|cheapest|lowest|smallest|minimum|tiniest") { return .least }
        return .most
    }
}
