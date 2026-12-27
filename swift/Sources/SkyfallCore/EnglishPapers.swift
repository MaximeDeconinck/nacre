import Foundation

// ---------------------------------------------------------------------------
// EnglishPapers: Papers.swift and FileFinder.swift, for a request in English
//
// In French the paper comes first ("ma facture d'électricité"), in English
// last ("my electricity bill"): what names a paper is looked for further on.
// ---------------------------------------------------------------------------

extension English {
    // MARK: What a paper is called

    static let papers = "(?:bills?|invoices?|receipts?|quotes?|quotations?|estimates?|leases?|tenancy(?: agreements?)?|contracts?|agreements?|statements?|payslips?|pay ?(?:slips?|stubs?)|prescriptions?|(?:test |blood |lab |exam )?results|certificates?|warrant(?:y|ies)|guarantees?|manuals?|instructions|handbooks?|polic(?:y|ies)|insurance|tickets?|boarding pass(?:es)?|bookings?|reservations?|itinerary|cv|résumé|resume|cover letters?|letters?|recipes?|photos?|pictures?|images?|scans?|pdfs?|documents?|files?|papers?|paperwork|homework|exercises|reports?|report cards?|minutes|budget|tax (?:return|notice|form)s?|p60|p45|w-?2|1099|diplomas?|degree|passport|licen[cs]e|essay|presentation|timetable|schedule|plans?|proof of [\\p{L} ]+|reimbursements?|refunds?|deeds?|will|spreadsheets?)"
    private static let whose = "(?:my |our |the |that |this |an? )?(?:(?:last|latest|old|new|most recent|other|current) )?"
    /// "My last electricity bill", "the lease", "my car insurance".
    static func isPaper(called words: String) -> Bool {
        groups("^\(whose)(?:[\\p{L}\\d'&-]+ ){0,4}?\(papers)(?![\\p{L}-])", in: straight(words)) != nil && !has(words, notPapers)
    }
    /// Things of the Mac or of a page that have such a name.
    private static let notPapers = "button|menu|trash|bin|window|tabs?|app|application|settings|finder|internet|google|site|website|page|emails?|inbox|channel|videos?|calculator|folder|desktop|downloads"

    /// What d1 may not guess: "lease" is on no tenancy agreement.
    static let glossary = [
        ("lease", "a rental contract, a tenancy agreement"), ("rental agreement", "a lease"), ("mot", "the yearly MOT test certificate of a car"), ("p60", "a yearly tax certificate from an employer"), ("p45", "a paper given when leaving a job"),
        ("w 2", "a yearly wage and tax statement"), ("1099", "a tax form for income"), ("pay stub", "a payslip"), ("council tax", "a local tax bill"), ("cv", "a résumé"), ("resume", "a résumé"), ("budget", "a sheet of income and expenses"),
        ("report card", "a school report"), ("minutes", "a report of a meeting"), ("manual", "the instructions of an appliance"), ("instructions", "the manual of an appliance"),
    ]
    /// Short for what papers write in full.
    static func known(_ said: String) -> String {
        var said = said
        for (short, long) in [("lease", "lease (tenancy agreement, rental contract)"), ("vet", "vet (veterinary)"), ("elec(?:tric)?", "electricity"), ("wi-?fi|broadband", "broadband (internet)"), ("fridge", "fridge (refrigerator)"), ("physio", "physio (physiotherapy)"), ("meds", "medicines (prescription)"),
            ("pay ?slips?|pay ?stubs?", "payslip (pay stub)"), ("cv|résumé", "CV (resume)"), ("cell", "cell phone"), ("landlord", "landlord (owner)"), ("cancel", "cancel (cancellation, refund)"), ("docs", "documents"), ("(?:the |my )?(?:check|tab|bill) (?=from (?:the |my )?(?:restaurant|diner|cafe|bar|pub)\\b)", "the restaurant receipt ")] {
            said = said.replacingOccurrences(of: "\\b(?:\(short))\\b(?! \\()", with: long, options: [.regularExpression, .caseInsensitive])
        }
        return said
    }

    // MARK: Sorting, naming, finding

    private static let stuff = "(?:(?:all )?(?:of )?(?:the |these |those |my |this |that )?(?:\\p{L}+ )?(?:files|documents|docs|papers|paperwork|photos|pictures|images|pdfs|scans|stuff|things|bits|folder|mess|desktop|downloads|receipts|bills|invoices)|(?:all )?(?:of )?(?:this|these|that|them|it)(?: all| lot)?|them all|everything|it all|this lot)(?: (?:in|on|from) (?:this|the|my|that) (?:folder|desktop|downloads))?(?: (?:in )?here)?"

    static func paperTask(_ request: String, loosely: Bool) -> PaperTask? {
        let text = straight(withoutPoliteEnding(withoutPoliteOpening(request))), said = plain(text)
        func fits(_ pattern: String) -> [String?]? { groups("^(?:\(pattern))$", in: said) }
        let own = " (?:in|into|in to|to|with|using) (?:(?:my|the|their)(?: own| right| proper| correct| existing| matching)?(?: sub)? ?folders(?: (?:i have|i ve got|that (?:are|re) (?:already )?(?:there|here)|already there|that exist|i already have))?|the ones (?:i have|that are there|already there))"
        let good = "(?:proper|real|good|better|clear|clearer|decent|sensible|meaningful|readable|useful|correct|right|nicer?|normal)", named = "( (?:and|then|and then) (?:(?:give|find) (?:them|each(?: one)?|each of them)(?: all)?(?: an?| some)?(?: \(good))? ?(?:file ?)?names?|(?:re)?name (?:them|each(?: one)?)(?: all)?(?: (?:properly|clearly|correctly|too|as well))?))"
        let by = "(?: (?:by|according to|based on|going by|depending on|from) (?:their |the |its )?(?:contents?|subject|topic|theme|category|type|kind|what(?: s| is) (?:in|inside|on|written in|written on) (?:them|it|each(?: one)?)|what they (?:are|say|contain)))"
        if let hit = fits("(?:sort|tidy|organi[sz]e|file|arrange|clean up|put away|group|classify)(?: up| out| away)? \(stuff)(?: up| out| away)?(\(own))?\(by)?(?: (?:in|into|in to) (?:some |different |separate |neat )?(?:sub ?)?folders)?\(by)?\(named)?") { return .sort(own: hit[1] != nil, named: hit[2] != nil) }
        if fits("(?:do )?(?:some |a bit of )?(?:tidying|sorting|filing)(?: up)?(?: (?:in )?(?:here|this folder))?|(?:make|bring|put) (?:some )?(?:order|sense) (?:of|in|to|into) \(stuff)|put \(stuff) in order|put \(stuff) (?:in|into|in to) (?:\\w+ )?folders") != nil { return .sort(own: false) }
        if said.range(of: "^rename (?:it|this|that)$", options: .regularExpression) == nil, fits("(?:re)?name \(stuff)(?: all)?(?:\(by)| (?:properly|clearly|correctly|better|sensibly|(?:with|to) (?:something )?(?:\(good) )?(?:names?|something)?(?: \(good))?|so (?:that )?(?:i|we) can .+))?") != nil { return .rename }
        if fits("(?:give|find|get|pick) \(stuff)(?: all)?(?: an?| some)?(?: \(good))? (?:file ?)?names?(?:\(by))?|(?:give|find|get|pick|think of)(?: an?| some)?(?: \(good))? (?:file ?)?names? for \(stuff)(?:\(by))?") != nil { return .rename }

        // The words are kept as said, with their capitals.
        let thing = loosely ? "((?:the |my |our |that |what |how ).+?)" : "(\(whose)(?:[\\p{L}\\d'&-]+ ){0,4}?\(papers)(?![\\p{L}-]).*?)"
        for (pattern, opens) in [
            ("(?:find|locate|look for|search for|dig out|dig up|get|fetch|show)(?: me| us)? \(thing)(?: (?:in|among|from) (?:this folder|these files|my files|here|all this|these|all these))?", false), ("where(?:'s| is| are| did i put| have i put)(?: that)? \(thing)", false), ("(?:select|highlight|point (?:me )?to) \(thing)", false),
            ("(?:i'm looking for|i am looking for|i can't find|i cannot find|i can't see|i've lost|i need) \(thing)", false), ("which (?:one|file|of these)(?: of (?:these|them))? is \(thing)", false), ("(?:open|pull up|bring up)(?: up)? \(thing)", true),
        ] {
            guard let hit = groups("^\(pattern)$", in: text), let words = hit[1] else { continue }
            guard French.plain(words).count >= 2, words.count > 5, !words.contains(","), !words.contains("?"), !has(words, notPapers) else { return nil }
            return .find(words, open: opens)
        }
        return nil
    }

    /// "What's the rent in my lease?", "sum up my work contract".
    static func askedOfPaper(_ request: String) -> (question: String, words: String)? {
        let said = straight(withoutPoliteEnding(request)).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        let mine = "((?:my|our) (?:[\\p{L}\\d'&-]+ ){0,4}?\(papers)(?![\\p{L}-])[^,?]*?|(?:the|a) (?:file|document|pdf|scan)s? [^,?]+?|the (?:[\\p{L}\\d-]+ ){1,3}(?:file|document|pdf|scan))"
        func hit(_ pattern: String) -> [String]? { groups("^(?:can you |could you |please )?\(pattern)$", in: said)?.dropFirst().compactMap { $0 } }
        guard !has(said, "email|inbox") else { return nil }
        if let words = hit("(?:summari[sz]e|sum up|give me (?:a|the) (?:summary|gist|short version) of|tell me what's in|tell me what is in|what's in|what is in|what's|what are) \(mine) (?:about|say|says|all about)")?.last { return ("", words) }
        if let words = hit("(?:summari[sz]e|sum up|give me (?:a|the) (?:summary|gist|short version) of|(?:tell me )?what(?:'s| is) in|(?:tell me )?what does|(?:tell me )?what do) \(mine)(?: say| says)?")?.last { return ("", words) }
        let asks = "((?:(?:tell|give|remind|show) me (?:of )?|find (?:out )?)?(?:what|which|how|when|who|where|whose|is there|are there|does|do|is|am i|can i|until when|the |my ).+?)"
        if let parts = hit("\(asks),? (?:(?:it's |it is |that's |look |check |see )?(?:in|on|at)|according to|from|based on|going by|check|look at|see) \(mine)"), parts.count == 2 { return (parts[0], parts[1]) }
        if let parts = hit("(?:in|on|according to|from|based on|going by|looking at) \(mine),? \(asks)"), parts.count == 2 { return (parts[1], parts[0]) }
        return nil
    }

    static func anywhere(_ request: String) -> PaperTask.Wish? {
        let said = straight(withoutPoliteEnding(withoutPoliteOpening(request))).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        func hit(_ pattern: String) -> String? { groups("^\(pattern)$", in: said)?.dropFirst().compactMap { $0 }.first.flatMap { has($0, notPapers) ? nil : $0 } }
        let place = "(?: (?:(?:somewhere )?(?:on|in) (?:my|this|the) (?:mac|computer|laptop|files|documents|folders|papers|photos)|on here))"
        let own = "((?:my |the |our |that |this )?(?:[\\p{L}\\d'&-]+ ){0,4}?\(papers)(?![\\p{L}-]).*?)"
        let mine = "((?:my|our) (?:[\\p{L}\\d'&-]+ ){0,4}?\(papers)(?![\\p{L}-]).*?|(?:the|a|an|that|some) (?:file|document|pdf|scan|paper)s? .+?|(?:the|that) (?:[\\p{L}\\d-]+ ){1,3}(?:file|document|pdf|scan))"
        if let words = hit("(?:attach|add|include|enclose|put|stick) \(own) (?:to|in|into|on|with) (?:this|my|the|that|an?) (?:email|e-mail|mail|message|reply|draft)") ?? hit("(?:attach|add|include|send) \(own) as an attachment") ?? hit("(?:attach|enclose) \(own)") { return .attach(words) }
        let find = "(?:find|locate|look for|search for|dig out|dig up|get|fetch|show|pull out)(?: me| us)? |where(?:'s| is| are| did i (?:put|save|leave)| have i put) |i(?:'m| am) (?:looking for|trying to find) |i (?:can't|cannot|can not|don't know where i put) (?:find |see )?|i(?:'ve| have) lost "
        // "Find … again": they had it once.
        let again = "(?:i can't find|i cannot find|i(?:'ve| have) lost|where did i (?:put|save|leave)|where have i put) "
        if let words = hit("(?:\(find))\(own)\(place)") ?? hit("(?:\(find))\(mine)(?: again)?") ?? hit("\(again)\(own)") ?? hit("(?:\(find))\(own) again") { return .show(words) }
        if let words = hit("(?:open|pull up|bring up)(?: up)? \(own)\(place)") ?? hit("(?:open|pull up|bring up)(?: up)? \(mine)") { return .open(words) }
        return nil
    }

    // MARK: Names of folders and files

    static let folders: [(name: String, means: String)] = zip(["Bills", "Bank and tax", "Contracts and insurance", "Work", "Health", "Travel", "Recipes", "School and studies", "Manuals and warranties"], Folders.frenchUsual.map(\.means)).map { ($0, $1) }

    static let nameSystem = "You give a document a clear file name, in English: 2 to 5 words, what it is, then whose or about what. Never a date, an amount, a time or a number. Answer with that name alone."
    static let nameExamples = [
        ("Perrin Motors\nINVOICE 1180, 6 May 2025\nOil and filter change £89.00\nTotal inc VAT £89.00", "Invoice Perrin Motors oil change"),
        ("Vegetable lasagne\n12 lasagne sheets\n2 courgettes\n1 aubergine\nBake for 40 minutes", "Recipe vegetable lasagne"),
        ("Riverside Judo Club\nMedical certificate\nNo reason was found not to practise judo\nSeptember 2, 2024", "Medical certificate judo"),
        ("Item;Quantity;Price\nTents;4;320\nSleeping bags;8;200", "Table camping gear"),
        ("MSI-4410\nUser manual\nLumeo clock radio\n1. Set the time", "Manual Lumeo clock radio"),
    ]
    static let looking = (system: "You always answer in English, with a few words, no sentence.", ask: "What does this photo show? Give it a title of 2 to 5 words.")
    /// What papers are called, when they do not say it themselves.
    static let nameKinds: Set<String> = [
        "invoice", "bill", "receipt", "quote", "estimate", "recipe", "manual", "contract", "lease", "statement", "certificate", "prescription", "results", "result", "test", "report", "ticket", "booking", "itinerary", "trip", "train", "flight", "letter", "cover", "application", "cv", "resume", "lesson",
        "exercises", "payslip", "pay", "stub", "meeting", "minutes", "notes", "warranty", "guarantee", "insurance", "policy", "subscription", "table", "budget", "expenses", "list", "shopping", "photo", "photos", "plan", "tax", "return", "document", "boarding", "pass", "restaurant", "electricity", "water", "internet", "phone",
        "maths", "math", "history", "school", "bank", "rental", "tenancy", "agreement", "employment", "medical", "reservation", "hotel", "instructions", "for", "from", "with",
    ]
    static let nameNoise: Set<String> = ["total", "vat", "gbp", "usd", "eur", "your", "our", "mr", "mrs", "ms", "miss", "ltd", "llc", "inc", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
    static let nameLoose: Set<String> = ["of", "the", "a", "an", "and", "for", "from", "to", "in", "on", "at", "by", "with", "no"]

    /// With what the paper calls itself at its top, in English, and its month.
    static func whole(_ name: String, text: String) -> String {
        var name = name
        let top = text.prefix(200).lowercased(), own: [(String, String, String)] = [
            ("boarding pass|carte d'embarquement", "Boarding pass", "boarding"), ("prescription|ordonnance", "Prescription", "prescription"), ("invoice|facture", "Invoice", "invoice|bill|receipt"), ("quote|quotation|devis", "Quote", "quote|estimate"), ("estimate", "Estimate", "quote|estimate"),
            ("receipt|ticket de caisse", "Receipt", "receipt|invoice|bill"), ("payslip|pay stub|earnings statement|bulletin de paie", "Payslip", "payslip|pay"), ("statement|relevé", "Statement", "statement"), ("certificate|certificat|attestation", "Certificate", "certificate"),
            ("tenancy agreement|lease|contrat de location", "Lease", "lease|tenancy|rental"), ("contract|contrat", "Contract", "contract|agreement"), ("tax (?:calculation|return|summary|bill)|(?:council|property) tax", "Tax", "tax"), ("bill", "Bill", "invoice|bill"),
        ]
        if let (_, called, known) = own.first(where: { top.range(of: "(?<!\\p{L})(?:\($0.0))(?!\\p{L}|ed to| to\\b)", options: .regularExpression) != nil }), !has(name, "\(known)|manual|recipe|report|letter|photo") { name = called + " " + name }
        return Pile.day(in: text).map { "\(name) \(months[$0.month - 1].capitalized) \($0.year)" } ?? name
    }

    // MARK: What is said before and after

    private static func files(_ number: Int) -> String { "\(number) file\(number == 1 ? "" : "s")" }
    static func question(_ tidy: Tidy) -> String {
        let moves = tidy.moves, stays = tidy.left == 0 ? "" : "\n\(files(tidy.left)) will stay where \(tidy.left == 1 ? "it is" : "they are"): I can't tell what \(tidy.left == 1 ? "it is" : "they are")."
        let renamed = moves.filter { $0.from.lastPathComponent != $0.to.lastPathComponent }, ending = Tongue.say(Project.ending, "Shall I start?")
        if tidy.isRename {
            return "Rename \(files(moves.count)):\n\(moves.prefix(4).map { "\($0.from.lastPathComponent) → \($0.to.lastPathComponent)" }.joined(separator: "\n"))\(moves.count > 4 ? "\n… and \(moves.count - 4) more" : "")\(stays)\n\(ending)"
        }
        let folders = Dictionary(grouping: moves) { $0.to.deletingLastPathComponent().lastPathComponent }.map { ($0.key, $0.value.count) }.sorted { ($1.1, $0.0) < ($0.1, $1.0) }
        let shown = renamed.isEmpty ? "" : "\n" + renamed.prefix(2).map { "\($0.from.lastPathComponent) → \($0.to.lastPathComponent)" }.joined(separator: "\n")
        return "Sort\(renamed.isEmpty ? "" : " and rename") \(files(moves.count)):\n" + folders.map { "\($0.0): \($0.1)" }.joined(separator: "\n") + shown + stays + "\n" + ending
    }
    static func done(_ tidy: Tidy) -> String {
        let isNamed = !tidy.isRename && tidy.moves.contains { $0.from.lastPathComponent != $0.to.lastPathComponent }
        return "\(files(tidy.moves.count)) \(tidy.isRename ? "renamed" : "sorted")\(isNamed ? " and renamed" : "") · say “undo” to put them back"
    }

    // MARK: Looking for a file

    static let findSmall: Set<String> = small.union([
        "file", "files", "document", "documents", "paper", "papers", "pdf", "thing", "last", "latest", "old", "new", "recent", "most", "his", "her", "its", "our", "said", "got", "sent", "photo", "photos", "picture", "pictures", "image", "had", "has", "was", "were", "one", "where", "when", "how", "from", "about", "with", "for", "please", "dig", "locate",
    ])
    static let nearSystem = "You help find a document on a computer. You are told which one. Answer with 6 words that are surely written in that document, separated by commas, no sentence."
    static let nearExamples = [("my rent receipt", "rent, receipt, tenant, landlord, property, paid"), ("the bill from the garage", "garage, invoice, service, vehicle, tyres, repair")]
}

extension FileFinder {
    /// The bills of the Mac that speak of `about`: a shop calls them receipts.
    public static func bills(_ about: String, in scope: [URL]) -> [URL] {
        guard Tongue.current == .english else { return find("facture \(about)", in: scope, most: 60).filter(\.isWhole).map(\.url) }
        var seen: Set<String> = []
        return ["bill", "invoice", "receipt", "facture"].flatMap { find("\($0) \(about)", in: scope, most: 60).filter(\.isWhole).map(\.url) }.filter { seen.insert($0.path).inserted }
    }
}
