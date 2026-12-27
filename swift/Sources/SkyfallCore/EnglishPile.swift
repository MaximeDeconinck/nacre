import Foundation

// ---------------------------------------------------------------------------
// EnglishPile: bills and quotes written in English, and what is said of them
//
// Two languages are at work. How a paper is read goes by the paper: "£1,284.16"
// and "03/14/2026" mean the same whoever asks. How the answer is put goes by
// the request. A sum never adds pounds to dollars.
// ---------------------------------------------------------------------------

/// The money of a paper, and how it writes it.
public struct Coin: Hashable, Sendable {
    public var sign: String, isBefore: Bool
    public static let euro = Coin(sign: "€", isBefore: false)

    /// "£1,284.16", "1 284,16 €".
    public func write(_ cents: Int, always: Bool = false) -> String {
        if !isBefore { return Pile.euros(cents, always: always) }
        let whole = String(abs(cents) / 100), rest = abs(cents) % 100
        let grouped = String(whole.reversed().enumerated().flatMap { $0.offset > 0 && $0.offset % 3 == 0 ? [Character(","), $0.element] : [$0.element] }.reversed())
        return (cents < 0 ? "-" : "") + sign + grouped + (rest > 0 || always ? String(format: ".%02d", rest) : "")
    }
    static func of(_ text: String) -> Coin {
        guard English.isPaper(text) else { return .euro }
        let count = ["£", "$", "€"].map { sign in (sign, text.filter { String($0) == sign }.count) }
        guard let most = count.max(by: { $0.1 < $1.1 }), most.1 > 0 else { return Coin(sign: text.contains("USD") ? "$" : text.contains("EUR") ? "€" : "£", isBefore: true) }
        // "49,90 €" in an English paper of a French firm.
        return most.0 == "€" && text.range(of: "€ ?\\d", options: .regularExpression) == nil ? .euro : Coin(sign: most.0, isBefore: true)
    }
}

extension English {
    // MARK: What language a paper is in

    private static let written: Set<String> = [
        "the", "of", "and", "your", "you", "for", "to", "invoice", "bill", "amount", "due", "receipt", "quote", "estimate", "quotation", "with", "is", "are", "by", "from", "our", "we", "charges", "account", "number", "thank", "paid", "payment", "balance", "price", "subtotal", "vat", "customer", "this", "that", "will", "at", "street", "road", "lane", "avenue",
    ]
    private static let french: Set<String> = [
        "le", "la", "les", "de", "du", "des", "et", "votre", "vous", "pour", "facture", "montant", "ttc", "ht", "tva", "devis", "avec", "est", "sont", "par", "notre", "nous", "rue", "euros", "n", "un", "une", "au", "aux", "sur", "payer", "regler", "date", "ticket", "recu", "merci", "client", "l", "d",
    ]
    /// Only words that one of the two has, or its money.
    static func isPaper(_ text: String) -> Bool {
        let words = French.plain(String(text.prefix(3_000)))
        let english = words.filter(written.contains).count + (text.range(of: "[£$] ?\\d", options: .regularExpression) != nil ? 3 : 0)
        return english > words.filter(french.contains).count
    }

    // MARK: Amounts

    /// "£1,284.16", "$ 45", "1,284.16", "49,90 €", "-£20.00", "(£20.00)".
    private static let money = try! NSRegularExpression(
        pattern: "(?<![\\d.,/])(\\(|-|\u{2212}|\u{2013})?((?:US|AU|CA|A|C)?[£$€]|GBP |USD |EUR )? ?(-)?(\\d{1,3}(?:,\\d{3})+|\\d{1,3}(?:[ \u{A0}\u{202F}]\\d{3})+(?=,\\d{2}(?!\\d))|\\d+)(?:\\.(\\d{2})|,(\\d{2})(?!\\d))?(?![\\d,.]*\\d)(\\)?)([ \u{A0}\u{202F}]?(?:€|GBP|USD|EUR|(?:pounds?|dollars?|euros?)(?!\\p{L})))?")

    static func amounts(_ line: String) -> [(cents: Int, words: String)] {
        let hits = money.matches(in: line, range: NSRange(line.startIndex..., in: line)).filter { hit in [2, 5, 6, 8].contains { hit.range(at: $0).location != NSNotFound } }
        var from = line.startIndex, last = "", found: [(cents: Int, words: String)] = []
        for (index, hit) in hits.enumerated() {
            func part(_ index: Int) -> String? { Range(hit.range(at: index), in: line).map { String(line[$0]) } }
            guard let range = Range(hit.range, in: line), let whole = part(4).flatMap({ Int($0.filter(\.isNumber)) }) else { continue }
            let rest = Int(part(5) ?? part(6) ?? "0") ?? 0, after = line[range.upperBound...]
            var words = String(line[from..<range.lowerBound])
            // "£120.00 inc VAT", "$84.20 will be charged to your card".
            if index == hits.count - 1 || after.range(of: "^ ?\\(?(?:inc|ex|excl|plus|\\+)\\w*\\.? ?(?:of )?(?:vat|tax|gst)\\b|^ ?(?:per|/|each|a month|due)", options: [.regularExpression, .caseInsensitive]) != nil { words += " " + after.split(separator: " ").prefix(6).joined(separator: " ") }
            // "Total 100.00 20.00 120.00": the word goes for all three.
            if words.contains(where: \.isLetter) { last = words } else { words = last }
            let isLess = part(1) != nil && (part(1) != "(" || part(7) == ")") && part(1) != "\u{2013}" || part(3) != nil || after.range(of: "^ ?CR\\b", options: .regularExpression) != nil
            found.append(((whole * 100 + rest) * (isLess ? -1 : 1), words))
            from = range.upperBound
        }
        return found
    }

    /// How much a line looks like the one that says what is paid in all.
    static func weight(_ line: String) -> Int {
        let said = " " + plain(line) + " "
        func has(_ pattern: String) -> Bool { said.range(of: " (?:\(pattern)) ", options: .regularExpression) != nil }
        let tax = "(?:vat|sales tax|taxes|tax|gst|hst|ipt|insurance premium tax)"
        let isWhole = has("(?:inc|incl|including|inclusive|includes|with)(?: of)?(?: all)?(?: \\d+)? \(tax)|\(tax) (?:inc|incl|included|inclusive)") && !has("(?:includes|including|of which) (?:\\w+ ){0,3}\(tax) (?:of|at)")
        if has("(?:ex|excl|excluding|exclusive|before|without|plus|less|minus)(?: of)?(?: any)? \(tax)|net total|total net|sub ?total|sub total|(?:previous|opening|old|last|prior) (?:balance|bill|statement|month|reading)|(?:balance )?(?:brought|carried) forward|payments? received|received|thank you|deposit|down payment|on account|credit|credits|discounts?|savings?|saved|save|refund|change|tendered|per|each|unit price|rate|after|late|overdue fee|penalty|credit limit|available|minimum|cover|insured|excess|deductible|limit|insurance (?:paid|pays|payment)|plan (?:paid|pays|discount)|adjustments?|if you|could|cash|billed to|estimated (?:annual|yearly)|projected") { return 0 }
        if !isWhole, has("\(tax)|shipping|postage|delivery|p p|tip|gratuity|service charge|standing charge|labou?r|parts|materials") && !has("total") || has("total \(tax)|\(tax) total|total (?:items|savings|usage|units|payments|parts|labou?r|materials|hours)") { return 0 }
        if has("instal\\w+|monthly payments?|a month|per month|payments of|balance (?:remaining|left|on completion)|remaining|remainder|outstanding balance|final payment|stage payment") { return 1 }
        if isWhole, has("total|price|amount|due|pay|premium|cost") { return 9 }
        if has("grand total|(?:total )?amount (?:due|payable|owed|owing|to pay)|total (?:amount )?(?:due|payable|to pay|now due|owed|owing|charged|paid|price|cost|premium|amount|for this \\w+)|(?:invoice|order|bill|quote|estimate|project|job) total|you owe|patient (?:responsibility|balance)|your (?:share|responsibility)|please pay|pay this amount|total (?:this|your) (?:bill|invoice|order|quote)|total of this (?:bill|invoice)") { return 8 }
        if isWhole { return 7 }
        if has("total") { return 6 }
        if has("balance due|due|to pay|payable|will be (?:taken|charged|collected|debited|deducted|paid)|direct debit|autopay|auto pay|charged|your bill|this bill|this month s bill|new charges|current charges|premium|annual fee|rent") { return 5 }
        if has("paid|payment|pay|amount|price|cost|fee|visa|mastercard|amex|card|balance") { return 3 }
        return 0
    }

    static func amount(in text: String) -> Int? {
        let lines = text.split(separator: "\n").map(String.init)
        // What is left to pay is not the price when some of it was paid before.
        let isPartPaid = lines.contains { has($0, "deposit|down payment|part payment|paid on account|stage payment|advance payment|already paid|paid to date") && !has($0, "no deposit") && amounts($0).contains { $0.cents != 0 } }
        var best: (weight: Int, cents: Int)?
        for (index, line) in lines.enumerated() {
            var found = amounts(line)
            if found.isEmpty, index + 1 < lines.count, !lines[index + 1].contains(where: \.isLetter) { found = amounts(lines[index + 1]).map { ($0.cents, line) } }
            for (cents, words) in found where cents > 0 {
                var weight = weight(words)
                if isPartPaid, weight >= 5, has(words, "due|owe|owed|owing|to pay|payable|please pay|balance"), !has(words, "total (?:price|cost|inc\\w*)|(?:invoice|order|quote|estimate|project|job) total|grand total") { weight = 4 }
                if weight > 0, weight >= best?.weight ?? 0 { best = (weight, cents) }
            }
        }
        // Last month's bill is in what is due today, and has a paper of its own:
        // what this one charges, once the paper itself has that figure.
        if let whole = best?.cents {
            let all = lines.flatMap { amounts($0) }, before = all.filter { $0.cents > 0 && has($0.words, "(?:previous|opening|old|last|prior|unpaid|past due|overdue) (?:balance|bill|statement|amount)|past due|(?:brought|carried) (?:forward|over)|balance (?:at|from|on) your last (?:bill|statement)") }.map(\.cents)
            if let left = before.first(where: { $0 < whole }), all.contains(where: { $0.cents == whole - left }) { return whole - left }
        }
        return best?.cents
    }

    // MARK: Dates

    private static let monthName = "(\(months.joined(separator: "|"))|jan|feb|mar|apr|jun|jul|aug|sept?|oct|nov|dec)\\.?"
    private static let dates = try! NSRegularExpression(
        pattern: "(?<![\\d/.-])(?:(\\d{4})-(\\d{1,2})-(\\d{1,2})|(\\d{1,2})(?:st|nd|rd|th)?(?: of)?[ -]+\(monthName),?[ -]+(\\d{4}|\\d{2})|\(monthName) (\\d{1,2})(?:st|nd|rd|th)?,? (\\d{4})|(\\d{1,2})([/.-])(\\d{1,2})\\11(\\d{4}|\\d{2}))(?![\\d/-]|\\.\\d)",
        options: .caseInsensitive)

    /// Every date of a paper with the words before it, up to the date before.
    private static func allDays(in text: String) -> [(day: Pile.Day, before: String)] {
        let lines = text.precomposedStringWithCanonicalMapping.split(separator: "\n").map(String.init)
        func number(_ name: String?) -> Int? { name.flatMap { said in months.firstIndex { $0.hasPrefix(said.lowercased().prefix(3)) } }.map { $0 + 1 } }
        var found: [(first: Int?, second: Int?, day: Pile.Day?, year: Int, before: String)] = []
        for (index, line) in lines.enumerated() {
            var from = line.startIndex
            for hit in dates.matches(in: line, range: NSRange(line.startIndex..., in: line)) {
                func part(_ index: Int) -> String? { Range(hit.range(at: index), in: line).map { String(line[$0]) } }
                func digits(_ index: Int) -> Int? { part(index).flatMap(Int.init) }
                guard let range = Range(hit.range, in: line) else { continue }
                var before = String(line[from..<range.lowerBound])
                // "Invoice date" on one line, the day alone on the next.
                if !before.contains(where: \.isLetter), from == line.startIndex, index > 0, dates.firstMatch(in: lines[index - 1], range: NSRange(lines[index - 1].startIndex..., in: lines[index - 1])) == nil { before = lines[index - 1] }
                from = range.upperBound
                if let year = digits(1), let month = digits(2), let day = digits(3) { found.append((nil, nil, Pile.Day(year: year, month: month, day: day), year, before)) }
                else if let day = digits(4), let month = number(part(5)), let year = digits(6) { found.append((nil, nil, Pile.Day(year: year < 100 ? year + 2000 : year, month: month, day: day), year, before)) }
                else if let month = number(part(7)), let day = digits(8), let year = digits(9) { found.append((nil, nil, Pile.Day(year: year, month: month, day: day), year, before)) }
                else if let first = digits(10), let second = digits(12), let year = digits(13) { found.append((first, second, nil, year < 100 ? year + 2000 : year, before)) }
            }
        }
        // One date with a 28 in it says how the paper writes the others.
        let isMonthFirst = found.contains { $0.second ?? 0 > 12 } ? true : found.contains { $0.first ?? 0 > 12 } ? false : isAmerican(text)
        return found.compactMap { one in
            guard let day = one.day ?? one.first.flatMap({ first in one.second.map { isMonthFirst ? Pile.Day(year: one.year, month: first, day: $0) : Pile.Day(year: one.year, month: $0, day: first) } }),
                (1...12).contains(day.month), (1...31).contains(day.day) else { return nil }
            return (day, one.before)
        }
    }
    /// Dollars, a ZIP code after a state, a sales tax.
    static func isAmerican(_ text: String) -> Bool {
        if text.contains("£") || text.range(of: "\\b(?:GST|ABN|VAT)\\b", options: .regularExpression) != nil { return false }
        return text.contains("$") || text.range(of: "\\b[A-Z]{2} \\d{5}(?:-\\d{4})?\\b|\\b(?:ZIP|USD|[Ss]ales [Tt]ax)\\b", options: .regularExpression) != nil
    }

    static func day(in text: String, now: Date = Date()) -> Pile.Day? {
        let year = Calendar(identifier: .gregorian).component(.year, from: now)
        var best: (weight: Int, day: Pile.Day)?
        for (day, words) in allDays(in: text) where day.year > year - 15 && day.year <= year + 1 {
            let before = " " + French.plain(words).suffix(5).joined(separator: " ") + " "
            func has(_ pattern: String) -> Bool { before.range(of: " (?:\(pattern)) ", options: .regularExpression) != nil }
            let weight = has("due|by|before|until|to|through|thru|and|from|between|period|paid|payment|pay|autopay|collected|taken|charged|debited|on or (?:around|after|about)|next|last|previous|expires?|expiry|valid|deliver\\w*|deposit|birth|dob|born|travel\\w*|depart\\w*|arriv\\w*|check in|check out|renew\\w*|reading|read|start\\w*|begin\\w*|ends?|ending|visit|service|completed|appointment|since|received|effective|cover\\w*") && !has("(?:invoice|bill|billing|statement|issue|receipt|quote|estimate|tax) date|date of (?:issue|invoice|bill)|issued(?: on)?|dated?(?: of)?") ? 1
                : has("due|payment") && !has("invoice date|bill date|statement date|issue date|issued") ? 1
                : has("(?:invoice|bill|billing|statement|issue|quote|estimate) date|issued(?: on)?|tax point") ? 5
                : has("dated?|issue|invoice|bill|billing|statement|receipt|quote|quotation|estimate|ordered|order|purchase|purchased") ? 4 : 3
            if weight > best?.weight ?? 0 { best = (weight, day) }
        }
        return best?.day
    }
    static func dated(_ text: String) -> String? { Pile.day(in: text).map { long($0) } }
    static func long(_ day: Pile.Day) -> String { "\(day.day) \(months[day.month - 1].prefix(1).uppercased() + months[day.month - 1].dropFirst()) \(day.year)" }
    /// As the paper's country writes it, never "03/04".
    static func short(_ day: Pile.Day, _ coin: Coin) -> String {
        let month = months[day.month - 1].prefix(1).uppercased() + months[day.month - 1].dropFirst().prefix(2)
        return coin.sign == "$" ? "\(month) \(day.day), \(day.year)" : "\(day.day) \(month) \(day.year)"
    }

    // MARK: How long

    static let counts = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]
    private static let span = "\\b(\\d+(?:\\.5)?(?: ?(?:-|\u{2013}|to) ?\\d+)?|\(counts.joined(separator: "|"))|an?)[ -]((?:working |business |calendar |full )?(?:hour|day|week|month|year)s?)\\b(?! (?:old|ago))"
    private static let warrants = "guarante|warrant|covered|cover for", works = "lead time|duration|work|install|fit|deliver|complet|finish|turnaround|timescale|timeframe|timeline|time|take|within|project|job|done|build|expected|estimated|schedule|allow|on[ -]site"

    /// "3 weeks" of the line that speaks of the work, or of the guarantee.
    static func length(in text: String, isWarranty: Bool) -> String? {
        let sentences = text.replacingOccurrences(of: "[\u{A0}\u{202F}]", with: " ", options: .regularExpression).replacingOccurrences(of: "\\. (?=\\p{Lu})", with: ".\n", options: .regularExpression)
        var spare: String?
        for line in sentences.split(separator: "\n").map(String.init) {
            var from = line.startIndex
            while let found = line.range(of: span, options: [.regularExpression, .caseInsensitive], range: from..<line.endIndex) {
                defer { from = found.upperBound }
                let before = French.fold(line[from..<found.lowerBound].replacingOccurrences(of: "^.*[£$€] ?\\d[\\d,.]*", with: "", options: .regularExpression)), next = line[found.upperBound...].split(separator: " ").prefix(4), isShouted = line[found].contains(where: \.isLetter) && line[found] == line[found].uppercased()
                // PDFs give several lines as one: a capital starts the next one.
                let after = French.fold(next.prefix { (isShouted || $0.first?.isUppercase != true) && $0.first?.isNumber != true }.joined(separator: " "))
                func says(_ pattern: String, _ text: String) -> Bool { text.range(of: "\\b(?:\(pattern))", options: .regularExpression) != nil }
                let other = "valid|good (?:for|until|through)|open for|offer|payment|payable|pay |net |notice|cancel|interest|expire|balance|invoice|finance"
                // "Guaranteed for 10 years", "10-year guarantee": the word before it, else the one after.
                let words = says("\(warrants)|\(works)|\(other)", before) ? before + (says(warrants, after) && !says(warrants, before) ? " " + after : "") : before + " " + after
                // "6 working days", alone on its line.
                let isAlone = !isWarranty && line[found].lowercased().contains("working") && words.replacingOccurrences(of: "about|approx|around|roughly", with: "", options: .regularExpression).allSatisfy { !$0.isLetter }
                guard !says(other, words), says(warrants, words) == isWarranty, isWarranty || isAlone || says(works, words) else { continue }
                let said = lasting(String(line[found]))
                // "Can start in 2 weeks": when it begins, not how long it takes.
                if !isWarranty, says("start|begin|available|earliest|book", words), !says("take|complet|finish|duration|lead", words) { spare = spare ?? said; continue }
                return said
            }
        }
        return spare
    }
    /// "10-year" is "10 years", "two weeks" stays as it is.
    private static func lasting(_ said: String) -> String {
        let text = said.replacingOccurrences(of: "(?<=[\\p{L}\\d])-(?=\\p{L})", with: " ", options: .regularExpression)
        let isOne = text.range(of: "^(?:1|one|an?) ", options: [.regularExpression, .caseInsensitive]) != nil
        return isOne || text.lowercased().hasSuffix("s") ? text : text + "s"
    }
    /// In days; of "2 to 3 weeks", the longer.
    static func days(_ length: String?) -> Double? {
        guard let length = length?.lowercased(), let hit = groups("^(?:(?:\\d+(?:\\.5)?) ?(?:-|\u{2013}|to) ?)?(\\S+) (?:(working|business) )?(?:calendar |full )?(hour|day|week|month|year)", in: length), let said = hit[1],
            let count = Double(said) ?? counts.firstIndex(of: said).map({ Double($0 + 1) }) ?? (["a", "an"].contains(said) ? 1 : nil) else { return nil }
        // Five working days are a week.
        return count * (hit[2] != nil ? 1.4 : 1) * ["hour": 1 / 24, "day": 1, "week": 7, "month": 30, "year": 365][hit[3] ?? "day", default: 1]
    }

    // MARK: What a paper is, and whom it is from

    static func isKind(_ kind: Pile.Kind, _ text: String, _ p: [Double]) -> Bool {
        let top = String(text.prefix(320))
        // What a US insurer sends says it itself.
        if kind == .bills, has(String(text.prefix(900)), "(?:this is )?not (?:a|an) (?:bill|invoice)") { return false }
        let bill = has(top.replacingOccurrences(of: "\\bbill(?:ed)? to\\b", with: "", options: [.regularExpression, .caseInsensitive]), "invoice|bill|receipt|amount due|statement of account"), quote = has(top, "quote|quotation|estimate|proposal")
        if bill != quote, p[2...].allSatisfy({ $0 < 0.8 }) { return (kind == .bills) == bill }
        return p[kind == .bills ? 0 : 1] >= Pile.threshold
    }

    static let sorts: [(name: String, means: String)] = zip(["Energy", "Water", "Internet and phone", "Insurance", "Health", "Pets", "Home", "Transport", "Food and restaurants", "Children", "Leisure"], Pile.frenchSorts.map(\.means)).map { ($0, $1) }

    /// "Electricity" said of a bill; its own words settle it when they can.
    static func isFor(_ about: String, paper: String, sort: [Double], model: any ChoosingModel) throws -> Bool {
        let several = about.replacingOccurrences(of: ",? (?:plus|and|or|&) (?:the |my )?|, ", with: "|", options: [.regularExpression, .caseInsensitive]).split(separator: "|").map(String.init)
        if several.count > 1 { return try several.contains { try isFor($0, paper: paper, sort: sort, model: model) } }
        let words = French.plain(about).filter { $0.count > 2 && !["the", "bill", "bills", "for"].contains($0) }, text = Set(French.plain(paper))
        // "Gas" is what heats the house, and in dollars what goes in the car.
        let supply = ["water": 1, "electricity": 0, "electric": 0, "energy": 0, "gas": 0, "power": 0]
        if words.count == 1, let own = supply[words[0]], sort.indices.contains(own), !(words[0] == "gas" && paper.contains("$")),
            let best = sort.indices.prefix(sorts.count).max(by: { sort[$0] < sort[$1] }), best != own, sort[own] < 0.4 { return false }
        if !words.isEmpty, words.allSatisfy({ word in text.contains { $0 == word || $0 + "s" == word || $0 == word + "s" } }) { return true }
        return try model.sure(["Is this paper a bill for this: \"\(about)\"?"], about: "Text of a paper, in \(isPaper(paper) ? "English" : "French"):\n\(paper)")[0] >= Pile.threshold
    }

    static let issuerSystem = "You get the text of a bill, a receipt or a quote. Answer with the name of the company, shop or tradesperson who made it, copied as it is. Never the name of the customer. That name alone, no sentence."
    static let issuerExamples = [
        ("INVOICE no. 118\n6 May 2025\nBill to: Mr Karim Benali, 17 Lake Avenue\nPerrin Motors, 5 High Street, Leeds LS1 4AP\nOil change £89.00", "Perrin Motors"),
        ("LUMEO HOMEWARE\nReceipt 4410\n2 LIGHT BULBS 9.80\nTOTAL $9.80", "LUMEO HOMEWARE"),
        ("Your estimate of March 3\nMs. Rose Amiel\nWood flooring\nPrepared by Vidal & Sons Flooring LLC", "Vidal & Sons Flooring LLC"),
    ]
    /// PDFs give several lines as one: "Perrin Motors Invoice no. 1180".
    static func alone(_ name: String) -> String {
        // "Exe Valley Water Water and sewerage bill": the same word twice is two lines.
        let name = name.replacingOccurrences(of: "\\b(\\p{L}{3,}) \\1\\b.*$", with: "$1", options: [.regularExpression, .caseInsensitive])
        guard let cut = name.range(of: "(?<=\\p{L}[\\p{L}.])[ ,|-]+(?:(?:your |our |tax |sales )?(?:invoice|bill|receipt|quote|quotation|estimate|statement|proposal|order)\\b|(?:tel|phone|vat|reg(?:istered)?|company no|no\\.|account|acct|date|customer|client|p\\.?o\\.? box|www|est\\.|license|lic)\\b|\\d+[a-z]?,? (?:\\p{L}+ ){1,3}(?:street|st|road|rd|avenue|ave|lane|ln|drive|dr|way|court|ct|close|place|square|boulevard|blvd|park|row|highway|hwy|unit)\\b|\\d{3,}).*$", options: [.regularExpression, .caseInsensitive]) else { return String(name.prefix(48)) }
        return String(name[..<cut.lowerBound].prefix(48))
    }
    static func title(_ text: String) -> String {
        calm(text.split(separator: "\n").map(String.init).first { $0.filter(\.isLetter).count >= 4 && $0.range(of: "^(?:tax |sales |your )?(?:invoice|bill|receipt|quote|quotation|estimate|statement|customer|date|no\\.)", options: [.regularExpression, .caseInsensitive]) == nil }.map(alone) ?? "")
    }
    /// "PERRIN MOTORS" shouts, "BT" does not.
    static func calm(_ name: String) -> String {
        guard name.count > 5, name == name.uppercased() else { return name }
        return name.lowercased().split(separator: " ").enumerated().map { word in
            if word.offset > 0, ["of", "the", "and", "for", "at", "in", "on"].contains(String(word.element)) { return String(word.element) }
            return ["llc", "plc", "ltd", "inc", "llp", "uk", "usa"].contains(String(word.element)) && word.element != "ltd" && word.element != "inc" ? word.element.uppercased() : word.element.prefix(1).uppercased() + word.element.dropFirst()
        }.joined(separator: " ")
    }

    // MARK: What was asked

    /// What no model need be asked about: "how much did I spend on gas this year?"
    static func pileWish(_ request: String, now: Date) -> Pile.Wish? {
        let request = straight(withoutPoliteEnding(withoutPoliteOpening(request))), said = plain(request)
        func fits(_ pattern: String) -> Bool { said.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }
        guard !has(said, "page|site|website|email|tabs?|picture|photo|screen") else { return nil }
        let which = "(?:(?:all|both|each)(?: of)? )?(?:(?:the|these|those|my|our|this|every) )?(?:(?:two|three|four|five|six|\\d+) )?(?:\\p{L}+ ){0,2}?"
        let sheet = "(?:a |an |the |one )?(?:\\p{L}+ )?(?:table|spreadsheet|sheet|excel(?: file| sheet)?|numbers(?: file| sheet)?|csv|summary table)", make = "(?:put|make|create|build|turn|list|get|gather|enter|collect|prepare|draw up|set up|do|give|export|copy|pull|lay|drop|stick)(?: me| us)?"
        let app = has(said, "excel") ? "Excel" : "Numbers", when = when(request, now: now), about = billFor(request)
        for (kind, noun) in [(Pile.Kind.bills, "\(billWords)|expenses"), (.quotes, quoteWords)] {
            if fits("\(make) (?:up |out )?\(which)(?:\(noun))(?: .+)? (?:in|into|in to|to|on|as|onto)(?: to)? \(sheet)(?: .*)?|\(make) (?:up )?\(sheet) (?:of|from|with|out of|for|listing) \(which)(?:\(noun))(?: .*)?|compare \(which)(?:\(noun)) in \(sheet)(?: .*)?") {
                return .table(kind, about: kind == .quotes ? nil : about, when: when, app: app)
            }
        }
        if fits("how much (?:did|have|ve|has) (?:i|we)(?: \\w+)? (?:spent|spend|paid|pay)(?: .*)?|what (?:did|have|ve) (?:i|we)(?: \\w+)? (?:spent|spend|paid|pay)(?: .*)?|(?:add|tot|total)(?: up)? \(which)\(billWords)(?: up)?(?: .*)?|(?:what|how much)(?: s| is| are| do| does)? (?:the )?(?:total|sum)? ?(?:of |for |do |does )?\(which)\(billWords)(?: (?:come to|add up to|total|cost|make))?(?: .*)?")
            , !has(said, "which|when|biggest|largest|highest|cheapest|latest|last bill|most|least|deposit") { return .total(about: spentOn(request).flatMap { saysNothing($0) ? nil : $0 }, when: when) }
        if fits("compare(?: me| us)? \(which)\(quoteWords)(?: .*)?|(?:which|which one|who|what)(?: \(quoteWords))?(?: of \(which)\(quoteWords))?(?: is| s| comes out| works out)?(?: the)? (?:cheapest|best|best value|quickest|fastest)(?: .*)?"), has(said, quoteWords) { return .compare }
        // "What's the gap between the dearest fence and the cheapest one?"
        if fits("(?:what(?: s| is)? |how big(?: s| is) |tell me |give me )?(?:the )?(?:price )?(?:gap|difference|spread) (?:in price )?between the (?:dearest|priciest|most expensive|highest|cheapest|lowest)\\b.* and the (?:dearest|priciest|most expensive|highest|cheapest|lowest)\\b.*"), !has(said, "\(billWords)|expenses") { return .compare }
        return nil
    }

    // MARK: What comes out of it

    /// One sum for each money there is.
    static func summed(_ entries: [Pile.Entry]) -> String {
        var order: [Coin] = []
        for entry in entries where entry.cents != nil && !order.contains(entry.coin) { order.append(entry.coin) }
        return order.isEmpty ? Coin.of("£1").write(0) : order.map { coin in coin.write(entries.filter { $0.coin == coin }.compactMap(\.cents).reduce(0, +)) }.joined(separator: " and ")
    }
    private static func byPrice(_ entries: [Pile.Entry]) -> [Pile.Entry] { entries.sorted { ($0.cents ?? .max, $0.from) < ($1.cents ?? .max, $1.from) } }
    private static func many(_ count: Int, _ word: String) -> String { "\(count) \(word)\(count == 1 ? "" : "s")" }

    static func table(_ entries: [Pile.Entry], _ kind: Pile.Kind) -> PictureText.Table {
        func price(_ entry: Pile.Entry) -> String { entry.cents.map { entry.coin.write($0, always: true).replacingOccurrences(of: "\u{202F}", with: "") } ?? "" }
        if kind == .quotes {
            let sorted = byPrice(entries)
            var rows = [["Company", "Total", "Time", "Guarantee", "File"]] + sorted.map { [$0.from, price($0), $0.time ?? "", $0.warranty ?? "", $0.url.lastPathComponent] }
            for column in [3, 2] where rows.dropFirst().allSatisfy({ $0[column].isEmpty }) { for index in rows.indices { rows[index].remove(at: column) } }
            return PictureText.Table(rows: rows, unread: sorted.filter { $0.cents == nil }.count)
        }
        let rows = [["Date", "From", "Category", "Amount", "File"]] + entries.map { one in [one.day.map { short($0, one.coin) } ?? "", one.from, one.sort, price(one), one.url.lastPathComponent] }
        var coins: [Coin] = []
        for entry in entries where entry.cents != nil && !coins.contains(entry.coin) { coins.append(entry.coin) }
        let sums = coins.map { coin in ["", "Total", "", coin.write(entries.filter { $0.coin == coin }.compactMap(\.cents).reduce(0, +), always: true).replacingOccurrences(of: "\u{202F}", with: ""), ""] }
        return PictureText.Table(rows: rows + sums, unread: entries.filter { $0.cents == nil }.count)
    }

    static func total(_ entries: [Pile.Entry], when: Pile.When?, twice: Int, undated: Int) -> String {
        let priced = entries.filter { $0.cents != nil }, count = priced.count
        var said = "\(summed(priced))\(when.map { " " + $0.said } ?? ""), over \(many(count, "bill")):\n"
        said += priced.prefix(12).map { entry in "\(entry.day.map { short($0, entry.coin) } ?? "no date") · \(entry.from) · \(entry.coin.write(entry.cents ?? 0))" }.joined(separator: "\n")
        if count > 12 { said += "\n… and \(count - 12) more" }
        let unread = entries.filter { $0.cents == nil }
        if !unread.isEmpty { said += "\nNo amount found, not counted: " + unread.prefix(3).map { "“\($0.url.lastPathComponent)”" }.joined(separator: ", ") + "." }
        if undated > 0 { said += "\n\(many(undated, "bill")) without a date, not counted." }
        if twice > 0 { said += "\n\(many(twice, "duplicate")), counted once." }
        return said
    }

    static func compared(_ entries: [Pile.Entry]) -> String {
        let sorted = byPrice(entries)
        var said = sorted.map { quote in
            "\(quote.from): " + [quote.cents.map { quote.coin.write($0) } ?? "no price found", quote.time, quote.warranty.map { "\($0) guaranteed" }].compactMap { $0 }.joined(separator: ", ")
        }.joined(separator: "\n")
        let priced = sorted.filter { $0.cents != nil }
        if let least = priced.first, let most = priced.last, priced.count > 1, Set(priced.map(\.coin)).count == 1, let low = least.cents, let high = most.cents, high > low { said += "\nCheapest: \(least.from), \(least.coin.write(high - low)) less than \(most.from)." }
        let timed = sorted.compactMap { quote in Pile.days(quote.time).map { (quote, $0) } }.sorted { $0.1 < $1.1 }
        if timed.count > 1, timed[0].1 < timed[1].1 { said += "\nFastest: \(timed[0].0.from), \(timed[0].0.time ?? "")." }
        let covered = sorted.compactMap { quote in Pile.days(quote.warranty).map { (quote, $0) } }.sorted { $0.1 > $1.1 }
        if covered.count > 1, covered[0].1 > covered[1].1 { said += "\nLongest guarantee: \(covered[0].0.from), \(covered[0].0.warranty ?? "")." }
        return said
    }

    static func extreme(_ entries: [Pile.Entry], _ end: ToolPick.End) -> String? {
        let name = switch end { case .most: "The biggest"; case .least: "The smallest"; case .latest: "The latest"; case .oldest: "The oldest" }
        func line(_ one: Pile.Entry) -> String { "\(name): \(one.from)\(one.cents.map { ", " + one.coin.write($0) } ?? "")\(one.day.map { ", \(long($0))" } ?? "") (“\(one.url.lastPathComponent)”)." }
        if end == .latest || end == .oldest {
            let dated = entries.filter { $0.day != nil }
            return (end == .latest ? dated.max { $0.day! < $1.day! } : dated.min { $0.day! < $1.day! }).map(line)
        }
        // Pounds and dollars are not weighed against each other.
        let priced = Dictionary(grouping: entries.filter { $0.cents != nil }, by: \.coin).sorted { $0.value.count > $1.value.count }
        let found = priced.compactMap { _, these in end == .most ? these.max { $0.cents! < $1.cents! } : these.min { $0.cents! < $1.cents! } }
        return found.isEmpty ? nil : found.map(line).joined(separator: "\n")
    }
}
