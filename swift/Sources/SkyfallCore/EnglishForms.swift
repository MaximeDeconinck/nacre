import Foundation

// ---------------------------------------------------------------------------
// EnglishForms: PaperForm.swift, for a request in English
//
// "Fill in this form with my electricity bill". LFM3 says which words of the
// paper go in which field; postcodes, ZIP codes, states and names are put in
// their own box by the code, and only what stands in the paper is typed.
// ---------------------------------------------------------------------------

extension English {
    // MARK: What was asked

    private static let form = "(?:(?:this|the|that|my) (?:\\p{L}+ ){0,2}?(?:form|page|application|questionnaire|claim|registration|sheet|paperwork)|(?:all )?(?:the |these |those )?(?:fields|boxes|blanks|details)|it|this|that|everything|it all|all of (?:it|this))"
    private static let fills = "(?:can you |could you |please )?(?:fill(?: me)?(?: in| out| up)?|complete|populate|do)"
    private static let source = "(?:(?:it's |it is |they're |that's |you'll find (?:it|them|that|everything) |the (?:info|information|details|rest|answers?) (?:is|are) |it's all |all |everything(?:'s| is) )?(?:in|on)|with|using|from|based on|going by|off|out of|look (?:in|at)|have a look (?:in|at)|check|see|use|take (?:it|them|that) from|get (?:it|them|that) from)"
    private static let named = "((?:my |the |our |that )?(?:[\\p{L}\\d'&-]+ ).{0,60}?|(?:my|the) \\p{L}+)"

    static func formPaper(_ request: String) -> String? {
        let said = straight(withoutPoliteEnding(request)).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        let info = "(?:(?:the |my )?(?:info|information|details|data|stuff) (?:from|in|on|of) |what(?:'s| is) (?:in|on) )?"
        for pattern in ["\(fills) \(form)(?: in| out| up)?,? \(source) \(info)\(named)", "(?:copy|put|enter|transfer|move) (?:the |my )?(?:info|information|details|data) (?:from|in|on|of) \(named) (?:into|in|onto|on|to) \(form)", "use \(named) to (?:fill|complete)(?: in| out)? \(form)(?: in| out)?"] {
            guard let hit = groups("^\(pattern)$", in: said), let words = hit[1] else { continue }
            // "With my name and address" says what to write, not where it is.
            return PaperForm.isAll(words) || isPaper(called: words) ? words : nil
        }
        return nil
    }

    /// "Only fill in the name and address, they're on my last bill". Without a
    /// paper, it is looked for in all of them.
    static func formPart(_ request: String) -> (only: String, words: String, isStrict: Bool)? {
        let said = straight(withoutPoliteEnding(request)).trimmingCharacters(in: CharacterSet(charactersIn: " .!?")), strict = "(only |just |simply |nothing but )?"
        func part(_ only: String?, _ words: String, _ isStrict: Bool) -> (only: String, words: String, isStrict: Bool)? {
            guard let only = only?.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:")), !only.isEmpty, groups("^\(form)$", in: only) == nil, !has(only, "form|page|everything|it|this|rest") else { return nil }
            return (only, words, isStrict)
        }
        let fill = "(?:can you |could you |please )?\(strict)(?:fill(?: in| out)?|complete|do|enter|put in)(?: in)? \(strict)"
        if let hit = groups("^\(fill)(.{3,90}?)(?: only| and nothing else| and that's it)?(?: in| out)?[ ,;:]+(?:and )?\(source) \(named)$", in: said), let words = hit[4], PaperForm.isAll(words) || isPaper(called: words), let found = part(hit[3], words, hit[1] ?? hit[2] != nil || said.contains(" only") || said.contains("nothing else")) { return found }
        guard let hit = groups("^\(fill)(.{3,90}?)( only| and nothing else| and that's it)?$", in: said), hit[1] ?? hit[2] ?? hit[4] != nil, let only = hit[3], groups("\\b(?:with|using|from) ", in: only) == nil, has(said, "fill|complete|enter") else { return nil }
        return part(only, "my papers", true)
    }

    static func formHas(all words: String) -> Bool {
        groups("^(?:all )?(?:of )?(?:my|the|mes|les) (?:own )?(?:documents?|docs|papers?|paperwork|files?|papiers?|records|stuff|info(?:rmation)?|details)$", in: words) != nil
    }

    /// Which fields "the first section" or "the name and address" are.
    static func fields(_ said: String, in elements: [Element]) -> [String]? {
        let shown = PaperForm.labels(elements), words = French.plain(said)
        if has(said, "block|part|section|box|panel|paragraph|bit"), let found = PaperForm.blocks(elements, shown).nilIfEmpty {
            let ranks = ["first": 0, "1st": 0, "top": 0, "second": 1, "2nd": 1, "third": 2, "3rd": 2, "last": -1, "bottom": -1]
            if let rank = words.lazy.compactMap({ ranks[$0] }).first { return found.count < 2 || rank >= found.count ? nil : (rank < 0 ? found.last : found[rank])?.labels }
            return found.first { block in let own = French.plain(block.title).filter { $0.count > 3 }; return !own.isEmpty && own.contains(where: words.contains) }?.labels
        }
        let small: Set<String> = ["the", "my", "a", "an", "of", "for", "their", "field", "fields", "box", "boxes", "just", "only", "and", "in", "on", "s", "details"]
        // The same thing has several names on forms.
        let same: [[String]] = [["surname", "last name", "family name"], ["first name", "given name", "forename"], ["postcode", "post code", "postal code", "zip", "zip code"], ["phone", "telephone", "mobile", "cell"], ["town", "city"], ["birthday", "date of birth", "dob"], ["supplier", "provider", "company"], ["rent", "monthly rent"]]
        var taken: Set<String> = []
        for piece in straight(said).replacingOccurrences(of: ",? (?:and|then|or|plus) |, | & ", with: "|", options: [.regularExpression, .caseInsensitive]).split(separator: "|") {
            let named = French.plain(String(piece)).filter { !small.contains($0) }
            guard !named.isEmpty else { continue }
            let called = named.joined(separator: " "), names = [called] + (same.first { $0.contains(called) } ?? [])
            func fits(_ label: String) -> Bool {
                let own = French.plain(label)
                // "The name" is the person's, "the address" is no e-mail.
                if called == "name", !Set(own).isDisjoint(with: ["company", "business", "card", "user", "username", "file", "account", "bank", "employer", "landlord", "emergency"]) { return false }
                if called == "address" { return own.contains("address") && Set(own).isDisjoint(with: ["email", "mail", "e", "ip", "web"]) || !Set(own).isDisjoint(with: ["street", "city", "town", "postcode", "zip", "state", "county"]) || own == ["postal", "code"] }
                return names.contains { name in name.split(separator: " ").allSatisfy { word in own.contains { $0 == word || $0 + "s" == word || $0 == word + "s" } } }
            }
            let hits = shown.filter(fits)
            guard !hits.isEmpty else { return nil }
            taken.formUnion(hits)
        }
        return taken.isEmpty ? nil : shown.filter(taken.contains)
    }

    // MARK: The papers a person has at home

    static let sources: [PaperForm.Source] = [
        PaperForm.Source(name: "ID", means: "An identity card, a passport, a driving licence or a residence permit", near: ["passport", "identity", "nationality", "licence"], holds: "birth|born|dob|nationality|passport|licen[cs]e|id number|sex|gender|name|surname|forename"),
        PaperForm.Source(name: "energy bill", means: "A bill for electricity, gas, water, internet or a phone", near: ["electricity", "bill", "account", "usage"], holds: "address|street|city|town|postcode|post code|postal code|zip|state|county|name|surname|forename"),
        PaperForm.Source(name: "tax notice", means: "A tax notice or a tax return", near: ["tax", "income", "return", "taxable"], holds: "tax|taxable|gross income|adjusted|dependents|name|surname|address|postcode|zip|city|town|state"),
        PaperForm.Source(name: "payslip", means: "A payslip", near: ["payslip", "salary", "deductions", "earnings"], holds: "employer|company|job|job title|occupation|position|role|salary|wage|wages|net|gross|pay|income|start date|hired|hire|contract|national insurance|payroll|employee"),
        PaperForm.Source(name: "lease", means: "A lease or a rent receipt", near: ["tenancy", "lease", "rent", "landlord"], holds: "rent|landlord|landlady|tenant|tenancy|lease|property|letting"),
        PaperForm.Source(name: "bank details", means: "Bank details: an IBAN, a sort code, a routing number", near: ["account", "sort", "routing", "iban"], holds: "iban|bic|swift|sort code|routing|account|bank"),
        PaperForm.Source(name: "insurance certificate", means: "A certificate of insurance", near: ["insurance", "policy", "insured", "cover"], holds: "insurer|insurance|policy|insured|cover|coverage|birth|name|surname"),
    ]

    // MARK: What goes in each field

    static let formSystem = """
        You fill in a form with what a document says. For each field, copy word for word what the document says, changing nothing and adding nothing. \
        If the document does not say it, leave the field empty: "". \
        "Name", "First name", "Last name", "Address", "City", "Postcode", "ZIP code", "State", "Phone" and "Email", with nothing else said, are those of the person the document belongs to (customer, traveller, tenant, patient), never those of the company or the doctor.
        """
    static let formExamples = [(
        formAsking(["Last name", "First name", "Postcode", "Phone", "Invoice date", "Date of birth"], "Perrin Motors, 5 High Street, Leeds LS1 4AP, 0113 496 0001\nInvoice of 6 May 2025\nMr Karim Benali\n17 Lake Avenue, Harrogate HG1 2QP\nOil change: £89.00"),
        #"{"Last name":"Benali","First name":"Karim","Postcode":"HG1 2QP","Phone":"","Invoice date":"6 May 2025","Date of birth":""}"#
    ), (
        formAsking(["From", "To", "State", "Amount", "Phone"], "Lakeshore Coaches - Customer service: (555) 010-0109\nAlbany, NY - Burlington, VT\nFriday, March 6, 2026, 6:05 PM\nPassenger: Rose Amiel, 40 Pine Street, Albany, NY 12203\nTotal: $12.50"),
        #"{"From":"Albany, NY","To":"Burlington, VT","State":"NY","Amount":"$12.50","Phone":""}"#
    )]
    static func formAsking(_ labels: [String], _ text: String) -> String { "Document:\n\(text.prefix(5_000))\n\nFields: \(labels.joined(separator: "; "))" }

    private static let postcode = "\\b[A-Z]{1,2}\\d[A-Z\\d]? ?\\d[A-Z]{2}\\b", zip = "\\b\\d{5}(?:-\\d{4})?\\b"
    /// Not theirs: whom to call, and the firm's own address.
    private static let service = "service|support|helpline|help line|contact|call us|call|questions|enquiries|inquiries|reception|surgery|office|dr\\.? |switchboard|claims|emergency|head office|registered"

    static func formValues(_ json: String, labels: [String], text: String) -> [(label: String, value: String)] {
        guard let reply = JSON.parseOptional(json) else { return [] }
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        func tidy(_ text: String) -> String { straight(text).replacingOccurrences(of: "[\u{A0}\u{202F}\\s]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
        let page = tidy(text), lines = text.split(separator: "\n").map { tidy(String($0)) }
        func said(for label: String) -> String { tidy(reply.get(label)?.stringValue ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " .,;:")) }
        func kind(_ label: String) -> String {
            let words = " " + plain(label.replacingOccurrences(of: "\\(.*\\)|\\*", with: "", options: .regularExpression)) + " "
            func fits(_ pattern: String) -> Bool { words.range(of: "^ (?:your |my |customer |applicant s |applicant |tenant s |tenant )?(?:\(pattern)) $", options: .regularExpression) != nil }
            if fits("first name|given names?|forenames?|first names?") { return "first" }
            if fits("last name|surname|family name") { return "last" }
            if fits("name|full name|name in full|full legal name") { return "full" }
            if fits("(?:zip|postal|post) ?code|zip|(?:zip|postal|post) code(?: \\w+)?|postcode") { return "postal" }
            if fits("(?:home |current )?(?:city|town|city or town|town or city|town city|city town|post town)") { return "town" }
            if fits("state|state province|province") { return "state" }
            if fits("(?:home |current |street |postal |mailing |present |billing )?(?:address|street)(?: line)?(?: 1)?|house number and street|street and number") { return "street" }
            return ""
        }
        let kinds = Dictionary(labels.map { ($0, kind($0)) }, uniquingKeysWith: { a, _ in a })
        func value(of kind: String) -> String? { labels.first { kinds[$0] == kind }.map(said(for:)) }

        // Whose paper it is: the one with a title, else as LFM3 read it.
        let title = "^(?:mr|mrs|ms|miss|mx|dr)\\.? "
        var first = (value(of: "first") ?? "").replacingOccurrences(of: title, with: "", options: options), last = (value(of: "last") ?? "").replacingOccurrences(of: title, with: "", options: options)
        if value(of: "first") != nil, value(of: "last") != nil {
            let words = last.split(separator: " ").map(String.init)
            if !first.isEmpty, last.count > first.count, last.lowercased().hasPrefix(first.lowercased() + " ") { last = String(last.dropFirst(first.count + 1)) }
            else if first.isEmpty, words.count == 2 { (first, last) = (words[0], words[1]) }
            else if last.isEmpty, case let both = first.split(separator: " ").map(String.init), both.count == 2 { (first, last) = (both[0], both[1]) }
            if let person = formPerson(in: text) { (first, last) = person }
            else if let person = formPerson(in: text, among: [first, last]) { (first, last) = person }
            // "LEROY Nadia" on a parcel: the name in capitals is the last one.
            else if first.count > 1, last.count > 1, first == first.uppercased(), last != last.uppercased(), page.contains("\(first) \(last)") || page.contains("\(last) \(first)") { (first, last) = (last, first) }
            // "BENALI, Karim" is a last name, then a first.
            if !first.isEmpty, !last.isEmpty, page.range(of: "\(NSRegularExpression.escapedPattern(for: first)), ?\(NSRegularExpression.escapedPattern(for: last))\\b", options: options) != nil, page.range(of: "\(first) \(last)", options: .caseInsensitive) == nil { (first, last) = (last, first) }
        }

        // The town and the state are those that go with the code.
        var postal = value(of: "postal").flatMap { code in (code.range(of: postcode, options: options) ?? code.range(of: zip, options: options)).map { String(code[$0]) } }
        if postal == nil, let street = value(of: "street"), !street.isEmpty, let at = lines.firstIndex(where: { $0.contains(street.split(separator: ",").first.map(String.init) ?? street) }) {
            postal = lines[at..<min(at + 4, lines.count)].lazy.compactMap { line in (line.range(of: postcode, options: .regularExpression) ?? line.range(of: "(?<=[A-Z]{2} )\\d{5}(?:-\\d{4})?\\b", options: .regularExpression)).map { String(line[$0]) } }.first
        }
        var town: String?, state: String?
        if let postal, let at = lines.firstIndex(where: { $0.contains(postal) }), let code = lines[at].range(of: postal) {
            var before = lines[at][..<code.lowerBound].trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
            if let hit = groups("(?:^|[ ,])([A-Z]{2})$", in: before), let two = hit[1], two == two.uppercased(), postal.first?.isNumber == true { (state, before) = (two, before.dropLast(2).trimmingCharacters(in: CharacterSet(charactersIn: " ,"))) }
            if before.isEmpty, at > 0 { before = lines[at - 1] }
            // "17 Lake Avenue, Harrogate"; a county may stand between.
            let parts = before.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && !$0.contains(where: \.isNumber) }
            let counties = "yorkshire|(?:north|south|east|west|greater) \\p{L}+|\\p{L}+shire|kent|essex|surrey|sussex|devon|cornwall|dorset|somerset|norfolk|suffolk|cumbria"
            town = parts.last { $0.range(of: "^(?:\(counties))$", options: options) == nil } ?? parts.last
        }

        return labels.compactMap { label in
            let words = Set(French.plain(label))
            var value = said(for: label)
            switch kinds[label] {
            case "first": value = first
            case "last": value = last
            case "full": value = value.replacingOccurrences(of: title, with: "", options: options)
            case "postal": value = postal ?? value
            case "town": value = town ?? value.components(separatedBy: ",")[0]
            case "state": value = state ?? value
            // The rest of the address has boxes of its own.
            case "street":
                if labels.contains(where: { ["town", "postal"].contains(kinds[$0]) }) {
                    for end in [town, postal].compactMap({ $0 }) { if let cut = value.range(of: "[ ,]+\(NSRegularExpression.escapedPattern(for: end))\\b", options: options), cut.lowerBound > value.startIndex { value = String(value[..<cut.lowerBound]) } }
                }
            default: break
            }
            // "1 March to 31 March 2026" is a period, not the date of anything.
            if words.contains("date"), value.range(of: "\\d.*(?:\\bto\\b|\\bthrough\\b|\\buntil\\b| [-\u{2013}] ).*\\d", options: options) != nil { return nil }
            if !words.isDisjoint(with: ["date", "born", "birth", "dob"]), let date = value.range(of: day, options: options) { value = String(value[date]) }
            // "88213 - Member no. 4 556 120" is a number and more.
            if !words.isDisjoint(with: ["number", "no", "reference", "ref", "id"]), let cut = value.range(of: " [-\u{2013}|] ", options: .regularExpression) { value = String(value[..<cut.lowerBound]) }
            if !value.isEmpty, words.count <= 3, !words.isDisjoint(with: ["phone", "telephone", "mobile", "cell", "email", "tel", "mail"]), words.isDisjoint(with: ["landlord", "employer", "company", "business", "agent"]) {
                if let line = lines.first(where: { $0.contains(value) }), line.range(of: "\\b(?:\(service))", options: options) != nil { return nil }
                // The number under the firm's name at the top is the firm's.
                if let at = lines.firstIndex(where: { $0.contains(value) }), at < 5, !first.isEmpty || !last.isEmpty, let own = lines.firstIndex(where: { $0.contains(last.isEmpty ? first : last) }), at < own { return nil }
            }
            guard !value.isEmpty, value != "-", !["n/a", "none", "not stated", "not specified", "unknown"].contains(value.lowercased()), PageTable.stands(value, in: page) else { return nil }
            return (label, value)
        }
    }
    private static let day = "\\b\\d{1,2}(?:st|nd|rd|th)? (?:of )?(?:\(anyMonth)|jan|feb|mar|apr|jun|jul|aug|sept?|oct|nov|dec)\\.?(?:,? \\d{4})?|\\b(?:\(anyMonth)|jan|feb|mar|apr|jun|jul|aug|sept?|oct|nov|dec)\\.? \\d{1,2}(?:st|nd|rd|th)?(?:,? \\d{4})?|\\b\\d{1,2}[/.-]\\d{1,2}[/.-]\\d{2,4}|\\b\\d{4}-\\d{2}-\\d{2}"

    /// "Mrs Camille Aubert", when nobody else is called so; `among`: the one of
    /// these names that stands with a title.
    private static func formPerson(in text: String, among: [String]? = nil) -> (first: String, last: String)? {
        let name = "\\p{Lu}[\\p{L}'-]+", search = try! NSRegularExpression(pattern: "(?<!\\p{L})(?:Mr|Mrs|Ms|Miss|Mx)\\.? (\(name))(?: \\p{Lu}\\.?)?((?: (?:de |van |von |O')?\(name)){1,2})(?!\\p{L})")
        let found = Set(text.split(separator: "\n").map { straight(String($0)) }.flatMap { line in
            search.matches(in: line, range: NSRange(line.startIndex..., in: line)).compactMap { hit in Range(hit.range(at: 1), in: line).flatMap { first in Range(hit.range(at: 2), in: line).map { [String(line[first]), line[$0].trimmingCharacters(in: .whitespaces)] } } }
        })
        if let among { return found.filter { one in among.contains { !$0.isEmpty && one[1].localizedCaseInsensitiveContains($0) } }.nilIfEmpty.flatMap { $0.count == 1 ? $0.first.map { ($0[0], $0[1]) } : nil } }
        return found.count == 1 ? found.first.map { ($0[0], $0[1]) } : nil
    }

    static func isWhatIsPaid(_ label: String) -> Bool {
        plain(label).range(of: "^(?:the )?(?:amount|total|sum|bill|invoice)(?: (?:amount|total|due|paid|payable|charged|to pay|of (?:the )?(?:bill|invoice)|incl?(?:uding)? (?:vat|tax)|in (?:pounds|dollars)|claimed|to (?:be )?(?:claim|claimed|reimbursed?)))*$", options: .regularExpression) != nil
    }
    /// A form whose fields are in English; a French one keeps its own rules.
    static func isForm(_ labels: [String]) -> Bool { labels.allSatisfy { Set(French.plain($0)).isDisjoint(with: ["nom", "prenom", "ville", "adresse", "codepostal", "postal", "telephone", "numero", "naissance"]) || French.plain($0) == ["postal", "code"] } }
}

extension Collection {
    var nilIfEmpty: Self? { isEmpty ? nil : self }
}
