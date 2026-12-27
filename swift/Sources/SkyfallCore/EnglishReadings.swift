import Foundation

// ---------------------------------------------------------------------------
// EnglishReadings: "look up online when the clocks go back" said as a command
// the rules know
//
// The rules carry out "cherche … sur internet" in any language of the request:
// what is written here is only the way English says it.
// ---------------------------------------------------------------------------

extension English {
    private static let options: String.CompareOptions = [.regularExpression, .caseInsensitive]

    /// The groups of a pattern that fits the whole request, without its ending.
    private static func match(_ text: String, _ pattern: String) -> [String?]? {
        guard let regex = try? NSRegularExpression(pattern: "^(?:\(pattern))$", options: .caseInsensitive), let hit = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<hit.numberOfRanges).map { Range(hit.range(at: $0), in: text).map { text[$0].trimmingCharacters(in: CharacterSet(charactersIn: " ,\"“”")) } }
    }

    /// "Never mind this, get Wikipedia up": the order comes after.
    static func withoutLead(_ task: String) -> String {
        let lead = "^(?:(?:never ?mind|forget|leave|enough of|bored of|done with|finished with)(?: (?:this|that|it|all this|about (?:this|that|it)))?|right(?: then)?|okay then|ok then|hang on|hold on|wait|actually|anyway|oh|listen|quick one)(?:,| then,?| and) +(?=\\S+ \\S)"
        // "I'm low on fuel, find me a gas station": the order is what follows.
        let why = "^(?:(?:i|we|he|she|they|it|that|this|there)(?:['’](?:m|re|s|ve|ll|d))?|my|our|the) [^,]{2,60}, (?:so |and |can you |could you |please )*(?=(?:find|get|put|open|show|look|search|play|go|take|turn|write|add|call|bring|pull|make|set|close|start|stop|check|book|order|send|tell)\\b)"
        let rest = task.replacingOccurrences(of: lead, with: "", options: options)
        return rest.replacingOccurrences(of: why, with: "", options: options)
    }

    /// "… for my homework", "… because I'm late" say why, not what.
    static func withoutReason(_ text: String) -> String {
        text.replacingOccurrences(of: ",? (?:for (?:my|our|the) (?:homework|essay|project|trip|holiday|kids?|sister|brother|mum|mom|dad|school|class|birthday)|so (?:that )?(?:i|we) |because |cos |'cause |since (?:i|we)|(?:i|we) (?:need|want|have) to ).*$|,? (?:please|thanks|will you|would you)$", with: "", options: options)
    }

    /// The request as a command the rules know; nil when it says nothing special.
    static func command(_ task: String, elements: [Element], front: FrontAppInfo?) -> String? {
        let bare = withoutLead(task), text = withoutPoliteEnding(withoutPoliteOpening(bare)).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        if match(text, "(?:(?:go|get|take me|scroll|jump|bring me) )?(?:right |all the way |straight )?(?:back )?(?:up )?to the (?:very )?(?:top|start|beginning)(?: of (?:the|this) \\w+)?") != nil { return "tout en haut" }
        if match(text, "(?:(?:go|get|take me|scroll|jump|bring me) )?(?:right |all the way |straight )?(?:down )?to the (?:very )?(?:bottom|end)(?: of (?:the|this) \\w+)?") != nil { return "tout en bas" }
        return fileCommand(text, front: front) ?? web(text) ?? answered(text, elements: elements) ?? lookedFor(text, elements: elements, front: front) ?? site(text, elements: elements)
            ?? (bare != task ? bare : nil)
    }

    // MARK: Looking things up

    private static let online = "(?:online|on ?line|on the (?:web|internet|net)|on google|the (?:web|internet|net))"

    private static func web(_ text: String) -> String? {
        let looks = "(?:look up|look for|look|search for|search|check|google|have a look|do a search|look up|look for|search for|find out|find me|find|see|get me)"
        if let film = match(text, "(?:find|get|show|play|put on|look for|search for|look up)(?: me)? (?:an?|some|any|the|that)? ?(?:good |short |quick )?(?:videos?|clips?|tutorials?|youtube videos?) (?:on|about|of|for|to|showing|that shows?|where)(?: me)? (.+)")?[1] { return "cherche \(film) sur youtube" }
        if let found = match(text, "(?:see|check|find out) if there(?:'s| is| are) (?:an? |any |some )?(.+?) \(online)( .+)?") { return "cherche \([found[1], found[2]].compactMap { $0 }.joined(separator: " ")) sur internet" }
        for pattern in ["\(looks) \(online)(?: for| to see| and see| about)? (.+)", "\(looks) (?:for )?(.+?) \(online)", "google (?!maps|docs|drive|chrome|translate|photos|calendar)(?:me |up |for )?(.+)", "(?:look up|find out|google|check online) ((?:what|when|where|who|whose|why|how|which|if|whether)\\b.+)"] {
            guard let found = match(text, pattern)?[1], found.count > 2 else { continue }
            return "cherche \(found) sur internet"
        }
        return nil
    }

    /// Words that go with a thing one looks for, and say nothing of it.
    private static func thing(_ said: String) -> String {
        var rest = said
        let kind = "(?:e-?mails?|mails?|messages?|letters?|photos?|pictures?|pics?|snaps?|images?|shots?|videos?|files?|documents?|notes?|ones?|stuff|things?|recipes?|songs?|tracks?|events?|appointments?|reminders?|posts?|articles?|anything|something|everything|all)"
        for pattern in [
            "^(?:me |us )", "^(?:all |any |some )?(?:of )?(?:the |that |this |those |these |my |an? |our )?(?:\\w+ )?(?:old |last |latest |recent )?\(kind) (?:about|with|from|of|on|for|by|where|mentioning|that (?:mentions?|has|have|says?)|to do with|called|named|containing|in) (?=\\S)",
            "^(?:the |that |this |those |these |my |an? |our |some |any )+", "(?: (?:in|on) (?:it|them|here|there)| in)$", "(?:,| that)? (?:i (?:got|had|took|sent|wrote|saved)|from (?:last|the other) \\w+|somewhere|again)$",
        ] { rest = rest.replacingOccurrences(of: pattern, with: "", options: options) }
        return rest.trimmingCharacters(in: CharacterSet(charactersIn: " ,.?!"))
    }

    private static func lookedFor(_ text: String, elements: [Element], front: FrontAppInfo?) -> String? {
        guard searchBox(elements) != nil else { return nil }
        let here = "(?: (?:on|in|from) (?:this|the|my|their|here)(?: (?:site|page|shop|store|app|mailbox|inbox|library|list|website|catalogue|menu|calendar))?| here| on here| in here| in stock)?"
        var wanted: String?
        if let found = match(text, "(?:find|search(?: for)?|dig out|dig up|hunt down|hunt for|track down|look for|look out|fish out|where(?:'s| is| are|'re)) (.+?)\(here)")?[1] {
            // "Find carrot on this page" is the Mac's own search in the text.
            if text.range(of: "\\bon (?:this|the) page$|^find (?:the word|where it says)\\b|^where", options: options) != nil { return nil }
            wanted = thing(found)
        } else if isWebBrowser(front?.bundleId), let found = match(
            text, "(?:(?:see|check|find out) (?:if|whether) )?(?:(?:have|has|do|does|did|is|are) )?(?:they|you|he|she|it|there|we|this (?:site|shop|place|store)|the (?:site|shop|store))(?:'ve|'s)? (?:also |even |ever )?(?:got |have |sell |do |stock |carry |make |any |got any )*(?:any|anything|something|some|a|an)\(here) (.+?)\(here)"
        )?[1] {
            wanted = thing(found.replacingOccurrences(of: "^(?:\\w+ )?(?:with|in|about|on|made (?:of|with)|for) ", with: "", options: options))
            // What the page shows, it can say.
            let words = French.plain(wanted ?? "").filter { $0.count > 3 }
            if words.isEmpty || elements.contains(where: { one in one.role != "AXSearchField" && words.allSatisfy { French.plain(one.label).contains($0) } }) { return nil }
        } else if isWebBrowser(front?.bundleId), let found = match(text, "do (?:they|you) (?:also )?(?:sell|stock|carry|do) (.+?)\(here)")?[1] {
            wanted = thing(found)
        } else if let found = match(text, "(?:see|check|find out|look at) (?:what|if) (?:their|the|your) (?:help|support|faq)(?: \\w+)* (?:says?|have|has|got) (?:about|on|for) (.+)")?[1] { wanted = found }
        guard let wanted, !wanted.isEmpty, French.plain(wanted).count <= 6, !has(wanted, "out|way|time") else { return nil }
        // One line of the list has all of it: that is what is meant.
        let needed = French.plain(wanted).filter { !small.contains($0) }
        guard !needed.isEmpty else { return nil }
        let shown = elements.filter { ["AXRow", "AXLink", "AXCell", "AXButton"].contains($0.role) && Set(French.plain($0.label)).isSuperset(of: needed) }
        return shown.isEmpty ? "cherche \(wanted)" : nil
    }

    // MARK: Writing and answering

    /// "Leave them a note saying it was lovely", "put Friday in the title".
    static func written(_ task: String, elements: [Element]) -> (text: String, field: Element)? {
        let text = withoutPoliteEnding(withoutPoliteOpening(withoutLead(task)))
        let blank = elements.first { $0.enabled && $0.role == "AXTextArea" } ?? elements.first { $0.enabled && $0.role == "AXTextField" && !isAddressBar($0.label) }
        // "Write back happy to help", in a chat.
        if let blank, elements.contains(where: { $0.role == "AXButton" && ["send", "envoyer"].contains(plain($0.label)) }) || ["message", "imessage", "reply", "text message"].contains(plain(blank.label)),
            let found = match(text, "(?:write|text|message|reply|answer|say|get)(?: back)?(?: to)?(?: (?:them|him|her))?(?: with| saying| that)? (.+)")?[1], French.plain(found).count > 1 { return (found, blank) }
        // "We need matches as well, put that down".
        if let blank, let found = match(text, "(?:we|i)(?:'re| are|'m| am)? (?:also )?(?:need|out of|running out of|short of|low on|have to get|should get) (.+?)(?: as well| too| also)?,? (?:and |so |can you |could you )?(?:put|add|write|jot|note|stick|pop) (?:that|it|them|those)(?: (?:down|in|on(?: (?:the|my) list)?|on there|to (?:the|my) list))?")?[1] { return (found, blank) }
        let fields = elements.filter { $0.enabled && ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"].contains($0.role) && !isAddressBar($0.label) }
        guard !fields.isEmpty else { return nil }
        if let found = match(text, "(?:leave|write|post|add|put|drop|pop|type)(?: (?:them|her|him|it|in|down|up))?(?: (?:an?|the|my|this|some))? (?:\\w+ )?(?:note|comment|review|message|reply|line|feedback)(?: (?:to|for) \\w+)?(?: (?:saying|that says|to say|which says|telling them|with)|:|,)(?: that)? (.+)")?[1] {
            // Not in the search field, which often comes first.
            let field = fields.first { $0.role == "AXTextArea" } ?? fields.first { $0.role != "AXSearchField" }
            return field.map { (found, $0) }
        }
        if let found = match(text, "(?:put|write|type|enter|stick|pop|add|set|fill in)(?: in| down)? (.+) (?:in|into|as|for|under|on) (?:the |my |this )?(.+?)(?: (?:field|box|bit|line|section))?"), let what = found[1], let place = found[2] {
            let named = French.plain(place).filter { !small.contains($0) }
            guard !named.isEmpty, let field = fields.first(where: { one in named.allSatisfy { word in French.plain(one.label).contains { $0 == word || $0.count > 3 && $0.hasPrefix(word.prefix(4)) } } }) else { return nil }
            return (what, field)
        }
        return nil
    }

    /// "Tell the dentist I can't make it" with the dentist's mail open.
    private static func answered(_ text: String, elements: [Element]) -> String? {
        guard let reply = elements.first(where: { $0.enabled && $0.menu == nil && $0.role == "AXButton" && ["reply", "repondre"].contains(plain($0.label)) }) else { return nil }
        if match(text, "(?:reply|answer|respond|write back|get back|message back|email back)(?: to)?(?: (?:them|her|him|it|this|that|this one|the \\w+|\\w+))?(?:,? (?:that|saying|to say|and say|and tell|with|telling|i|we|yes|no|no thanks)\\b.*)?") != nil { return "click \(reply.label)" }
        guard let who = match(text, "(?:tell|let|ask|remind|thank) (?:the |my )?(\\w+(?: \\w+)?) (?:know |that |i|we|if|to|for|it|yes|no|when|about)\\b.*")?[1] else { return nil }
        let told = French.plain(who).filter { !small.contains($0) }.map { $0.prefix(4) }
        if ["them", "him", "her"].contains(plain(who)) { return "click \(reply.label)" }
        let open = elements.filter { ["AXHeading", "AXStaticText"].contains($0.role) }.flatMap { French.plain($0.label) }
        return !told.isEmpty && told.contains { start in start.count > 2 && open.contains { $0.hasPrefix(start) } } ? "click \(reply.label)" : nil
    }

    /// "That's the radiators done", "I've paid the sweep": the box of that line.
    static func done(_ task: String, elements: [Element]) -> Element? {
        let text = withoutPoliteEnding(withoutPoliteOpening(withoutLead(task)))
        let said = ["(?:that(?:'s| is) )?(?:the |my )?(.+?)(?:(?:'s| is| are| have been| has been))?(?: all)? (?:done|sorted|finished|ticked off|taken care of|dealt with)(?: now| then)?", "i(?:'ve| have)(?: just| already| finally)? ((?:done|finished|sorted|called|phoned|bought|got|fixed|watered|returned|booked|sent|taken|cleaned|washed|fed) .+)", "(?:tick|check|cross)(?: off)? (?:the |my )?(.+?)(?: off)?(?: (?:the|my) list)?"]
            .lazy.compactMap { match(text, $0)?[1] }.first
        guard let said else { return nil }
        let words = French.plain(said).filter { $0.count > 3 && !small.contains($0) && !["done", "finished", "sorted", "bought", "fixed"].contains($0) }
        guard !words.isEmpty else { return nil }
        let boxes = elements.filter { one in one.enabled && one.role == "AXCheckBox" && one.on != true && words.contains { word in French.plain(one.label).contains { $0 == word || $0.prefix(5) == word.prefix(5) && word.count > 4 } } }
        return boxes.count == 1 ? boxes[0] : nil
    }

    // MARK: Sites

    private static let sites: [String: String] = [
        "bbc": "bbc.co.uk", "bbc news": "bbc.co.uk/news", "bbc weather": "bbc.co.uk/weather", "guardian": "theguardian.com", "new york times": "nytimes.com", "cnn": "cnn.com", "espn": "espn.com", "sky news": "news.sky.com",
        "ebay": "ebay.*", "amazon": "amazon.*", "etsy": "etsy.com", "ticketmaster": "ticketmaster.*", "tripadvisor": "tripadvisor.*", "booking": "booking.com", "airbnb": "airbnb.*", "expedia": "expedia.*", "skyscanner": "skyscanner.net",
        "trainline": "thetrainline.com", "national rail": "nationalrail.co.uk", "nhs": "nhs.uk", "gov uk": "gov.uk", "royal mail": "royalmail.com", "usps": "usps.com", "ups": "ups.com", "fedex": "fedex.com", "irs": "irs.gov",
        "rightmove": "rightmove.co.uk", "zoopla": "zoopla.co.uk", "zillow": "zillow.com", "craigslist": "craigslist.org", "gumtree": "gumtree.com", "tesco": "tesco.com", "sainsburys": "sainsburys.co.uk", "argos": "argos.co.uk",
        "john lewis": "johnlewis.com", "ikea": "ikea.com", "walmart": "walmart.com", "target": "target.com", "costco": "costco.*", "best buy": "bestbuy.com", "home depot": "homedepot.com", "currys": "currys.co.uk",
        "gmail": "mail.google.com", "google maps": "maps.google.com", "google docs": "docs.google.com", "google drive": "drive.google.com", "google translate": "translate.google.com", "google": "google.com", "outlook": "outlook.com",
        "facebook": "facebook.com", "instagram": "instagram.com", "linkedin": "linkedin.com", "pinterest": "pinterest.com", "tiktok": "tiktok.com", "reddit": "reddit.com", "twitter": "x.com", "wikipedia": "en.wikipedia.org",
        "youtube": "youtube.com", "github": "github.com", "netflix": "netflix.com", "disney plus": "disneyplus.com", "iplayer": "bbc.co.uk/iplayer", "bbc iplayer": "bbc.co.uk/iplayer", "spotify": "open.spotify.com", "imdb": "imdb.com",
        "rotten tomatoes": "rottentomatoes.com", "goodreads": "goodreads.com", "paypal": "paypal.com", "chatgpt": "chatgpt.com", "duolingo": "duolingo.com", "allrecipes": "allrecipes.com", "bbc good food": "bbcgoodfood.com", "strava": "strava.com",
    ]
    /// The address of a site by its name, with the shops of the person's country.
    static func siteAddress(_ name: String) -> String? {
        var said = French.plain(name.replacingOccurrences(of: "['’]", with: "", options: .regularExpression))
        while let first = said.first, ["the", "my", "on", "to"].contains(first) { said.removeFirst() }
        while let last = said.last, ["website", "site", "homepage", "page", "home", "com", "up", "web", "online"].contains(last), said.count > 1 { said.removeLast() }
        let ending = Locale.current.region?.identifier == "GB" ? "co.uk" : Locale.current.region?.identifier == "US" ? "com" : "com"
        return sites[said.joined(separator: " ")]?.replacingOccurrences(of: "*", with: ending)
    }

    private static func site(_ text: String, elements: [Element]) -> String? {
        guard let name = match(withoutReason(text), "(?:go (?:on |over )?to|go on|open(?: up)?|get|bring up|pull up|load(?: up)?|take me (?:over )?to|visit|show me|get me(?: on(?:to)?| to)?|head (?:over )?to|pop (?:over )?(?:to|on)|jump (?:over )?(?:to|on)|i(?:'d| would) like|check|put|stick|whack) (.+?)(?: up| open| on)?")?[1],
            let address = siteAddress(name) else { return nil }
        let words = French.plain(name), saysSite = !Set(words).isDisjoint(with: ["website", "site", "homepage", "page"])
        // The app of that name, or a link to it, when there is one.
        if !saysSite, AppIndex.shared.resolveHeard(plain(name)) != .none || elements.contains(where: { ["AXLink", "AXButton", "AXTab"].contains($0.role) && French.plain($0.label) == words }) { return nil }
        return "go to \(address)"
    }
}
