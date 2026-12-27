import AppKit
import Foundation

// ---------------------------------------------------------------------------
// EnglishEveryday: "put the window on the left", "remind me to call the
// plumber tomorrow at nine", "how do I get to Euston by car"
//
// What the words alone settle, as Everyday.swift does it in French. A request
// that is not here goes on to the rules of both languages.
// ---------------------------------------------------------------------------

extension Everyday {
    private typealias W = Wording
    /// Around an order: "… a bit", "… for me please", "… I'm off to lunch".
    private static let tail = "(?:,? (?:please|thanks|for me|now|right now|then|again|instead|a bit|so .+|because .+|(?:i|i'm|i've|we're) .+))*"

    private static func key(_ keys: String) -> PlannedAction { .press(KeyCombo(machine: keys)!) }
    private static func control(_ control: MacControl) -> PlannedAction { .openURL(url: control.address, browser: nil) }
    private static func click(_ element: Element) -> PlannedAction { .click(element: element, x: element.center.x, y: element.center.y) }
    private static func opened(_ name: String, _ steps: [PlannedAction], _ note: String) -> InstantPlan? {
        AppIndex.shared.resolve(name).singleApp.map { plan([.open(app: $0)] + steps, note) }
    }
    private static func search(_ query: String?, _ note: String = "web search") -> InstantPlan? {
        query.flatMap { KnownSite.google.address(of: $0) }.map { plan([.openURL(url: $0, browser: nil)], note) }
    }

    static func instantEnglish(_ task: String, elements: [Element], front: FrontAppInfo?, now: Date) -> InstantPlan? {
        let text = W.bare(task).trimmingCharacters(in: CharacterSet(charactersIn: " .!?,"))
        guard !text.isEmpty else { return nil }
        let app = front?.bundleId?.lowercased(), isBrowser = isWebBrowser(front?.bundleId)
        func fits(_ pattern: String) -> Bool { W.whole("(?:\(pattern))\(tail)", text) != nil }
        // "… the files I don't need" are not the ones selected.
        func isAll(_ pattern: String) -> Bool { W.whole("(?:\(pattern))(?:,? (?:please|thanks|for me|now|then))*", text) != nil }
        if let time = Daily.englishClock(task, now: now) { return plan([.answer(text: time)], "clock") }
        switch Daily.readEnglish(task, now: now) {
        case .answer(let text)?: return plan([.answer(text: text)], "worked out here")
        case .steps(let steps, let note, let asks)?:
            var found = plan(steps, note)
            found.confirmation = asks
            return found
        case nil: break
        }
        if let cookies = englishCookies(text, elements) { return cookies }
        if englishTakesBack(task) { return plan([.answer(text: "OK, I won\u{2019}t do anything.")], "taken back") }
        if let desk = englishDesk(text, elements: elements, front: front) { return desk }
        if let own = englishInApp(text, elements: elements, app: app, isBrowser: isBrowser) { return own }
        if let media = englishMedia(text, elements: elements, front: front) { return media }
        // "Find the note where I put the door code": the search of that app.
        for (thing, name, keys) in [("notes?", "notes", "cmd+opt+f"), ("(?:e-?mails?|mails?)", "mail", "cmd+opt+f"), ("(?:photos?|pictures?|pics?)", "photos", "cmd+f")] {
            guard let query = W.whole("(?:find|search(?: for)?|look for|dig out|dig up|look up|where(?:'s| is| are)|get)(?: me)? (?:the |my |that |an? |any |all (?:the |my )?)\(thing) (?:where (?:i|we)(?:'ve| have|'d| had)? (?:put|wrote|noted|written|saved|kept|mentioned|talked about)|(?:that (?:says|mentions|talks about|has)|about|with|on|from|of|for|mentioning))(?: down)? (?:the |my )?(.+)", text)?[1],
                !W.has("\\b(?:internet|google|web|online|unsplash|pinterest)\\b", query) else { continue }
            return opened(name, [key(keys), .type(text: query, into: nil)], "search in \(name)")
        }
        // "Show me where I have to click for Bluetooth".
        if let thing = W.whole("(?:show|tell)(?: me)? where (?:(?:do )?(?:i|we)(?: have to| need to| should| must| can|'m supposed to| am supposed to)?|to) (?:click|press|tap|go|look)(?: (?:for|to (?:get|find|open|see|change|turn on)|if i want))* (?:the |my )?(.+)", text)?[1] { return guidancePlan(target: thing, elements: elements, highlight: false) }
        if isBrowser, fits("(?:reopen|bring back|restore|undo closing|get back)(?: me)? (?:the|that|my) (?:last )?(?:closed )?(?:tab|page)(?: (?:that )?(?:i|i've) just closed| i closed(?: by (?:mistake|accident))?| back)*|(?:reopen|undo) (?:the )?(?:last )?closed tab") { return plan([key("cmd+shift+t")], "window") }
        if fits("(?:minimi[sz]e|shrink) (?:the |this |my )?window|put (?:the |this )?window (?:in the dock|away|to one side)") { return plan([key("cmd+m")], "window") }
        if fits("hide (?:this|it|the window|this window|the app|this app)") { return plan([key("cmd+h")], "window") }
        if let made = englishNoted(text, task: task, elements: elements, front: front, now: now) { return made }
        if let here = englishHere(text, elements: elements, app: app, isBrowser: isBrowser) { return here }
        if let url = englishTravel(text) { return plan([.openURL(url: app == "com.apple.maps" ? inPlans(url) : url, browser: nil)], "directions") }
        // "What does Wikipedia say about Napoleon", "look on Amazon for …".
        let site = "(\(KnownSite.spoken))"
        if let hit = W.whole("what(?: does|'s| has)? \(site) (?:say|said|got)(?: to say)? (?:about|on) (?:the )?(.+)", text) ?? W.whole("(?:look|check|search|see|ask|have a look)(?: up)?(?: on| in| at)? \(site)(?: up)? (?:for|about|if|how|to see) (?:the |an? |some )?(.+)", text),
            let site = hit[1].flatMap({ KnownSite.named($0.lowercased()) }), let query = hit[2] {
            return open(query, on: site, tab: .unsaid, front: front, inFront: KnownSite.inFront(front, elements: elements))
        }
        if let hit = W.whole("(?:find|look for|look up|search(?: for)?|get|show|see|play|put on|watch|listen to)(?: me)? (?:some |an? |the )?(.+) on (.+?)", text), let what = hit[1], let place = hit[2], French.siteAddress(place) != nil, !W.has("^(?:play|put|listen)", text) || W.has("youtube", place), !W.has("^(?:it|this|that|these|those|them)$", what) {
            if let known = KnownSite.named(place.lowercased()) { return open(what, on: known, tab: .unsaid, front: front, inFront: KnownSite.inFront(front, elements: elements)) }
            return search("\(what) \(place)")
        }
        if let query = W.whole("(?:compare|check|look up|find)(?: me)? (?:the )?((?:prices?|cost) (?:of|for) .+)", text)?[1] { return search(query) }
        // "Check the train times from London to York for Saturday": nowhere but on the web.
        if !isBrowser || W.has("\\b(?:times?|tickets?|flights?|prices?)\\b", text), let query = W.whole("(?:look up|find|check|see|search(?: for)?|get)(?: me)?(?: up)? (?:the |an? |some )?((?:.+ )?(?:train|bus|coach|ferry|flight|film|cinema|opening|closing|tide|kick ?off)s? (?:times?|hours?|tickets?|prices?|timetables?)(?: .+)?|(?:[\\w-]+ )?(?:flights?|trains?|hotels?|tickets?) (?:to|from|in) .+)", text)?[1] { return search(query) }
        // "Find me a plumber in Leeds": one that nobody has seen yet, not a word of the page.
        if isBrowser || app == "com.apple.finder", Relay.englishClauses(text).count == 1, let query = W.whole("(?:find|look for|search for|get)(?: me| us)? ((?:an?|some) .+)", text)?[1] ?? W.whole("find (?:me|us) (?!the\\b|my\\b|our\\b|this\\b|that\\b|it\\b|all\\b|every|where\\b|when\\b|what\\b|how\\b|who\\b)(.+)", text)?[1],
            !W.has("\\b(?:page|site|tab|window|button|link|files?|folders?|documents?|downloads?|pdfs?|photos?|pictures?|screenshots?|e-?mails?|messages?|notes?|reminders?|apps?|words?|menu|section|seat|moment|minute)\\b", query), !elements.contains(where: { plain($0.label) == plain(W.cut("^(?:an?|some) ", query, with: "")) }) { return search(W.cut("^(?:an?|some) ", query, with: "")) }
        if W.has("\\b(?:near ?by|near me|near here|close by|closest|nearest|around here|round here|not (?:too )?far(?: from here)?|in the area|within walking distance)\\b", text), W.has("^(?:find|show|get|where|look|search|is there|are there|any|the|i|what|which|closest|nearest)\\b", text), !isBrowser || elements.allSatisfy({ !W.has("near(?:est| me)", $0.label) }) {
            return search(W.cut("^(?:(?:find|show|get|tell)(?: me| us)?|look for|search for|where(?:'s| is| are)?|is there|are there|i(?:'m| am) looking for)(?: (?:an?|the|some|any))?\\s+", text, with: ""))
        }
        if app == "com.apple.finder", isAll("(?:put|move|throw|chuck|send|stick|drag)(?: away)? (?:it|this|that|these|those|them|(?:this|the|that|these|those) (?:files?|folders?|documents?|selection|photos?|pictures?)) (?:in|into|to) the (?:bin|trash|rubbish|garbage)|(?:bin|trash|delete|throw away|chuck out) (?:it|this|that|these|those|them|(?:this|the|that|these|those) (?:files?|folders?|documents?|selection|photos?|pictures?))") {
            var bin = plan([key("cmd+delete")], "to the bin")
            bin.confirmation = true
            return bin
        }
        // In Mail its own command, which moves the message and can be undone.
        if app == "com.apple.mail", isAll("(?:bin|trash|delete|get rid of|throw away|chuck|throw out|remove) (?:it|this|that|(?:this|the|that) (?:e-?mail|message|mail)|this one|that one)|(?:put|move|throw|chuck|send|stick) (?:it|this|that|(?:this|the|that) (?:e-?mail|message|mail)) (?:in|into|to) the (?:bin|trash|rubbish)") {
            var bin = plan([control(.menu(["Édition › Supprimer", "Edit › Delete"]))], "to the bin")
            bin.confirmation = true
            return bin
        }
        if fits("empty (?:out )?(?:the |my )?(?:trash|bin|rubbish|garbage|recycle bin|trash can|wastebasket)(?: bin| can)?") {
            guard app == "com.apple.finder" || AppIndex.shared.resolve("finder").singleApp != nil else { return nil }
            var empty = plan((app == "com.apple.finder" ? [] : [.open(app: AppIndex.shared.resolve("finder").singleApp!)]) + [key("cmd+shift+delete")], "empty the bin")
            empty.confirmation = true
            return empty
        }
        return englishAsksTheWeb(text, front: front).flatMap { search($0, "question for the web") }
    }

    // MARK: Yes to nothing

    /// "No, never mind actually", "don't buy anything": left to a model, the
    /// word that counts would be "buy".
    static func englishTakesBack(_ request: String) -> Bool {
        let said = English.plain(request)
        let no = "(?:no|nope|nah|wait|hang on|hold on|stop|actually|sorry|never ?mind(?: (?:that|it|about (?:it|that)))?|forget (?:it|that|about it|i said anything|what i(?: just)? said)|leave it(?: (?:there|alone|be))?|scrap that|scratch that|drop it|don t bother|it s fine|it s ok(?:ay)?|that s fine|thanks|thank you|ok(?:ay)?|cancel that|on second thoughts?|i ve changed my mind|i changed my mind|not now|well|oh|ah|please|then)"
        let not = "(?:i )?(?:don t|do not|won t|not going to|didn t mean to|never)(?: want(?: you)? to)? (?:buy|order|call|send|turn|restart|delete|remove|empty|pay|submit|log|close|start|do|touch|change|open)(?: (?:it|that|this|them|anything|off|out|on|any of (?:it|that)|yet|now|at all))*"
        func fits(_ pattern: String) -> Bool { said.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }
        return fits("(?:\(no) )*\(not)(?: \(no))*") || fits("(?:\(no) )+\(no)") && said.range(of: "\\b(?:no|nope|nah|never ?mind|forget|leave it|scrap|scratch|drop it|don t bother|cancel|second thought|changed my mind|not now)\\b", options: .regularExpression) != nil
            || fits("never ?mind(?: (?:that|it))?|forget (?:it|that|about it|what i(?: just)? said)|leave it|scrap that|scratch that|drop it|don t bother|no thanks|no thank you|not now")
    }

    private static func englishCookies(_ text: String, _ elements: [Element]) -> InstantPlan? {
        guard W.has("\\bcookies?\\b", text), !W.has("\\b(?:recipe|bake|baking|delete|clear|history|settings)\\b", text) else { return nil }
        let refuses = W.has("\\b(?:reject|refuse|decline|deny|don't accept|do not accept|no|without|get rid|close|dismiss|opt out|say no|disagree|only (?:the )?(?:necessary|essential))\\b", text)
        guard refuses || W.has("\\b(?:accept|allow|agree|ok|fine|yes)\\b", text) else { return nil }
        let names = refuses ? englishRefusals : ["accept all", "accept all cookies", "allow all", "allow all cookies", "accept cookies", "accept and close", "accept & close", "i accept", "i agree", "agree", "accept", "tout accepter", "accepter", "tout autoriser"]
        if let hit = consent(names, elements) { return plan([click(hit)], "cookies") }
        return plan([.answer(text: "I don\u{2019}t see a cookie banner on the screen.")], "cookies")
    }
    static let englishRefusals = [
        "reject all", "reject all cookies", "decline all", "refuse all", "deny all", "continue without accepting", "reject", "decline", "refuse", "deny", "necessary cookies only", "only necessary cookies", "essential cookies only", "use necessary cookies only", "accept only essential cookies", "reject non essential cookies", "only allow essential cookies", "no thanks", "i do not accept", "disagree",
        "tout refuser", "continuer sans accepter", "refuser",
    ]

    // MARK: The app in front

    private static func englishInApp(_ text: String, elements: [Element], app: String?, isBrowser: Bool) -> InstantPlan? {
        func fits(_ pattern: String) -> Bool { W.whole("(?:\(pattern))\(tail)", text) != nil }
        func press(_ keys: String, _ times: Int = 1, _ note: String) -> InstantPlan { plan(Array(repeating: key(keys), count: times), note) }
        if isBrowser {
            if fits("(?:bookmark|save|add|put|keep|stick)(?: (?:this|the)(?: (?:page|site|website|article|web page))?| it)?(?: (?:to|in|into|as|with)(?: my| the| a)? (?:bookmarks?|favou?rites?))|bookmark (?:it|this|that|this page|the page|this site)|add (?:a )?bookmark(?: here)?") { return press("cmd+d", 1, "bookmark") }
            if fits("(?:open|get|give|make|start|i need|need)(?: me)? (?:up )?(?:an?|another|one more|a new|a fresh) (?:new |fresh |blank )?tab") { return press("cmd+t", 1, "new tab") }
            // "Go back two pages".
            if let hit = W.whole("(?:(?:go|take me|jump|get|move|skip) )?(back|forward)s? (?:by )?(\\d|two|three|four|five|six|a couple(?: of)?) (?:pages?|steps?|times?)\(tail)", text), let said = hit[2], let times = said.hasPrefix("a couple") ? 2 : W.number(said).map({ Int($0) }), (1...9).contains(times) {
                return press(hit[1]?.lowercased() == "back" ? "cmd+[" : "cmd+]", times, "pages of this tab")
            }
            if app == "com.apple.safari" {
                if fits("(?:(?:put|open|show|switch|turn|view|read|display|get|go|use|enter)(?: me)?(?: (?:this|the|it|on|to|into|in|page|article|site|with))* )?reader(?: (?:mode|view))?(?: on)?") { return press("cmd+shift+r", 1, "the reader") }
                if fits("(?:mute|silence|(?:turn|switch) off the sound (?:of|on|in)|(?:cut|kill|turn off) the sound (?:of|on|in)|unmute) (?:this|the|the current) (?:tab|page|site)|(?:turn|switch) (?:this|the) tab(?:'s sound)? off") {
                    return plan([control(.menu(["Fenêtre › Couper le son de l’onglet actuel", "Window › Mute Current Tab"]))], "the sound of this tab")
                }
            }
            // A part of the page: its link in the contents, else the browser's own search.
            if let name = W.whole("(?:go|skip|jump|scroll|take me|get|move)(?: straight| down| up| on| back)* to (?:the )?(?:(?:part|section|bit|chapter|passage|paragraph|heading)(?: (?:about|on|where|that talks about|called|with))+ (?:the )?(.+)|(.+) (?:part|section|chapter|paragraph|heading|bit))", text)?.dropFirst().compactMap({ $0 }).first,
                !W.has("^(?:next|previous|last|first|same|other|top|bottom|comments?)$", name) {
                let wanted = plain(name)
                if let link = elements.first(where: { $0.role == "AXLink" && $0.enabled && $0.place == .navigation && plain($0.label).replacingOccurrences(of: "^[0-9. ]+", with: "", options: .regularExpression) == wanted }) { return plan([click(link)], "part of the page") }
                return plan([control(.heading(name))], "part of the page")
            }
        }
        switch app {
        case "com.apple.maps":
            if fits("zoom (?:right )?in(?: more| a bit| closer| on it)*|(?:get |go )?(?:a bit )?closer|closer in") { return press("cmd+=", 2, "in Maps") }
            if fits("zoom (?:right )?out(?: more| a bit)*|(?:go |move )?(?:a bit )?further (?:out|away)") { return press("cmd+-", 2, "in Maps") }
            if W.has("\\b(?:satellite|from (?:above|the sky|space)|aerial|real photos)\\b", text) { return press("cmd+4", 1, "in Maps") }
            if fits("(?:(?:go|switch|get|put it) (?:back )?to |show(?: me)? |back to )?(?:the )?(?:normal|standard|ordinary|plain|regular|usual|simple) (?:map|view)") { return press("cmd+1", 1, "in Maps") }
            guard let place = W.whole("(?:show|find|look for|search for|look up|take|get|where)(?: me)?(?:'s| is| are)?(?: (?:to|where))? (?:(?:an?|the|some) )?(.+?)(?: (?:is|are))?(?: on the map)?", text)?[1] ?? W.whole("where (?:is|are) (?:the )?(.+)", text)?[1],
                !W.has("\\b(?:internet|google|online|reviews?|photos?|hours|first|directions|route|way|map|view|button|it|this|that|position|location|favou?rites|guides|my)\\b|^(?:by|on|to|rid|me)\\b", place), KnownSite.named(place.lowercased()) == nil, French.split(place).count <= 7 else { return nil }
            var address = URLComponents(string: "maps://")!
            address.queryItems = [URLQueryItem(name: "q", value: W.tidy(W.cut("\\b(?:near ?by|near (?:me|here)|around here|close by|not (?:too )?far(?: from here)?)$", place)))]
            return address.url.map { plan([.openURL(url: $0.absoluteString, browser: nil)], "a place") }
        case "com.apple.weather":
            guard let place = (W.whole("(?:and )?(?:(?:look|check|show me|what's it like|how about|what about|show|go to|what's the weather(?: like)?|how's the weather)(?: up)?(?: the (?:weather|forecast))?)(?: (?:for|in|at|to))? (.+)", text) ?? W.whole("(?:and )?(?:in|for|at) (.+)", text))?[1], place.first?.isUppercase == true, French.split(place).count <= 4 else { return nil }
            return plan([key("cmd+f"), .type(text: place, into: nil), key("return")], "a place in Weather")
        case "com.apple.music": return englishInMusic(text)
        case "com.apple.ical": return englishInCalendar(text)
        case "com.apple.clock":
            guard fits("(?:reset|clear|zero)(?: (?:it|the (?:stopwatch|clock|timer)))?(?: (?:to|back to) zero)?|(?:set|put) (?:it|the stopwatch) (?:back )?to zero|back to zero") else { return nil }
            func button(_ names: [String]) -> Element? { elements.first { $0.enabled && $0.role == "AXButton" && names.contains(plain($0.label)) } }
            if let clear = button(["reset", "effacer"]) { return plan([click(clear)], "stopwatch") }
            if let stop = button(["stop", "arreter"]), let lap = button(["lap", "tour"]) { return plan([click(stop), .clickPoint(x: lap.center.x, y: lap.center.y, target: "Reset")], "stopwatch") }
            return nil
        default: return nil
        }
    }

    private static func englishInMusic(_ text: String) -> InstantPlan? {
        func fits(_ pattern: String) -> Bool { W.whole("(?:\(pattern))\(tail)", text) != nil }
        func press(_ key: String) -> InstantPlan { plan([.press(KeyCombo(modifiers: [], key: key))], "media key") }
        let song = "(?:song|track|one|tune|number|music)"
        if fits("(?:play|start|put on|resume|carry on|unpause|continue)(?: (?:it|the music|some music|music|the song|playing|again))*|(?:stop|pause)(?: (?:it|that|this|the music|music|the song|everything|playing))*") { return press("playpause") }
        if fits("(?:(?:i don't like|i hate|not) (?:this|that|it)(?: \(song))?,? )?(?:(?:play|go to|put on|skip to) )?(?:the )?next(?: \(song))?|skip(?: (?:this|that|it|this \(song)|the \(song)))?|(?:i don't like|i hate) (?:this|that)(?: \(song))?|change (?:it|the \(song)|this)") { return press("nexttrack") }
        if fits("(?:(?:play|go back to|put on|back to) )?(?:the )?(?:previous|last)(?: \(song))|go back (?:a|one) \(song)|(?:the )?\(song) before(?: (?:that|this)(?: one)?)?|play that(?: one)? again") { return press("previoustrack") }
        guard let what = W.whole("(?:play|put on|find|search for|look for|listen to|i want to hear|hear)(?: me)? (?:(?:some|something by|the song|the track|the album|songs? by|music by|a bit of|the) )?(.+)", text)?[1],
            !W.has("\\b(?:volume|sound|loud(?:er)?|pause|playlist|queue|lyrics|shuffle|repeat|loop|favou?rites?|window|library|screen|mode|settings|mac|computer|hotel|restaurant|cheap|videos?|photos?|film|movie|recipes?|app|tab|site|internet|google|youtube|wikipedia|directions|weather|tickets?|trains?|flights?|timer|it|this|that|online|speakers?|album cover)\\b|^(?:next|previous|last)\\b", what) else { return nil }
        // The store of the Mac's own country; Music shows its library beside it.
        var address = URLComponents(string: "music://music.apple.com/\((Locale.current.region?.identifier ?? "US").lowercased())/search")!
        address.queryItems = [URLQueryItem(name: "term", value: what)]
        return address.url.map { plan([.openURL(url: $0.absoluteString, browser: nil)], "music to find") }
    }

    private static func englishInCalendar(_ text: String) -> InstantPlan? {
        func fits(_ pattern: String) -> Bool { W.whole("(?:\(pattern))\(tail)", text) != nil }
        func press(_ keys: String) -> InstantPlan { plan([key(keys)], "in the calendar") }
        let see = "(?:(?:show|give|let me see|see|switch|go|change|get|view|look at|display|back|take me|put it|open)(?: me)?(?: back)?(?: (?:to|by|in|on))? )?(?:the |my |a )?(?:whole |full |entire )?"
        for (name, keys) in [("day", "cmd+1"), ("week", "cmd+2"), ("month", "cmd+3"), ("year", "cmd+4")] where fits("\(see)\(name)(?: (?:view|at a glance|by \(name)|at a time))?|(?:by|per) \(name)") { return press(keys) }
        if fits("(?:(?:go |take me |get |come )?back |(?:go|take me|jump|get) )?(?:to )?today(?:'s date)?|show(?: me)? today|back to now") { return press("cmd+t") }
        let span = "(?:day|week|month|year)"
        if fits("(?:(?:go|move|skip|show|take|jump)(?: me)?(?: on| forward| ahead)?(?: to| by)? )?(?:the )?(?:next|following)(?: (?:one|\(span)))?|(?:the )?\(span) after(?: (?:that|this)(?: one)?)?|(?:go |move )?(?:on|forward|ahead) (?:a|one) \(span)") { return press("cmd+right") }
        if fits("(?:(?:go|move|show|take|jump)(?: me)?(?: back)?(?: to| by)? )?(?:the )?(?:previous|last)(?: (?:one|\(span)))?|(?:the )?\(span) before(?: (?:that|this)(?: one)?)?|(?:go |move )?back (?:a|one) \(span)") { return press("cmd+left") }
        return nil
    }

    // MARK: Sound and video

    private static func englishMedia(_ text: String, elements: [Element], front: FrontAppInfo?) -> InstantPlan? {
        func fits(_ pattern: String) -> Bool { W.whole("(?:\(pattern))\(tail)", text) != nil }
        func keys(_ key: String, _ times: Int = 1) -> InstantPlan { plan(Array(repeating: .press(KeyCombo(modifiers: [], key: key)), count: times), "media key") }
        let title = plain(front?.title ?? ""), isBrowser = isWebBrowser(front?.bundleId)
        let playsYouTube = isBrowser && title.hasSuffix("youtube") && title != "youtube"
        let thing = "(?:(?:the|this|my|that) )?(?:video|film|movie|clip|music|song|track|playback|podcast|episode|sound|show|programme)"
        if isBrowser, title.range(of: "youtube|dailymotion|netflix|twitch|vimeo|iplayer|disney|hulu|video|replay", options: .regularExpression) != nil || elements.contains(where: { $0.label.hasSuffix("(k)") }) {
            let count = W.has("\\b(?:lot|thirty|30|minute|loads|way)\\b", text) ? 6 : W.has("\\b(?:twenty|20)\\b", text) ? 4 : W.has("\\b(?:five|5)\\b", text) ? 1 : 2
            let far = "(?: \(thing))?(?: (?:a (?:bit|little|lot)|(?:by )?(?:\\d+|\(W.numberWord)|a few|half a|a) (?:seconds?|secs?|minutes?)|more|again|in \(thing)|on|further))*"
            if fits("(?:skip|go|fast|jump|move)(?: \(thing))?(?: it)? ?(?:forwards?|ahead|on)\(far)|skip\(far) (?:forwards?|ahead)|fast ?forward\(far)|skip (?:a (?:bit|little)|(?:\\d+|\(W.numberWord)) (?:seconds?|secs?))") { return plan(keys("right", count).steps, "video") }
            if fits("(?:skip|go|jump|move|wind)(?: \(thing))?(?: it)? (?:back(?:wards?)?)\(far)|rewind\(far)") , W.has("second|minute|bit|little|lot|rewind|video|film|backward", text) { return plan(keys("left", count).steps, "video") }
        }
        if fits("(?:(?:leave|exit|quit|get out of|come out of|close|stop|turn off|no more) )(?:the )?full[ -]?screen(?: mode)?") {
            if let out = button(["exit full screen", "quitter le plein ecran", "quitter le mode plein ecran"], elements) { return out }
            if isBrowser { return plan([key("escape")], "out of full screen") }
        }
        if fits("(?:(?:put|play|make|show|watch|go|open|switch|turn)(?: \(thing)| it| this)? ?(?:in |to |on |into )?)?(?:the )?full[ -]?screen(?: mode| \(thing))?|(?:make|put) \(thing) (?:bigger|full size|as big as (?:possible|the screen))") {
            return button(["full screen", "plein ecran"], elements) ?? (playsYouTube ? keys("f") : nil)
        }
        if fits("(?:pause|stop|hold)(?: (?:it|that|this|\(thing)|playing))|pause|(?:put|set) (?:it|\(thing)) on (?:pause|hold)") {
            return button(["pause", "pause k", "mettre en pause"], elements) ?? keys("playpause")
        }
        if fits("(?:play|resume|unpause|restart|carry on(?: with)?|continue|start|keep playing)(?: (?:it|this|\(thing)|playing|some music|music|again|back))*") , !W.has("^(?:restart|start|continue|carry on|carry on with)(?: (?:it|this|again))*$", text) {
            return button(["play", "play k", "lecture", "lire"], elements) ?? keys("playpause")
        }
        if fits("(?:(?:play|go to|put on|skip to|show me) )?(?:the )?next (?:song|track|tune|video|episode)|skip (?:this|that|the) (?:song|track|tune|video|episode)|change (?:the )?(?:song|track|music)") {
            return button(["next", "next track", "next video", "suivant", "suivante", "morceau suivant", "piste suivante", "video suivante"], elements) ?? keys("nexttrack")
        }
        if fits("(?:(?:play|go back to|put on|back to) )?(?:the )?(?:previous|last) (?:song|track|tune|video|episode)") { return button(["previous", "previous track", "previous video", "precedent", "precedente"], elements) ?? keys("previoustrack") }
        return nil
    }

    // MARK: Reminders, notes and appointments

    /// What the Mac's own Reminders, Notes or Calendar is to hold, whatever words it holds.
    static func englishEntry(_ request: String) -> FieldTask? {
        FieldTask.readEnglish(request, place: .other, labels: []).flatMap { [.reminder, .note, .event].contains($0.kind) ? $0 : nil }
    }

    /// The Mac's own language reads "tomorrow at 10:00" or "demain à 10:00".
    static func englishDated(_ when: String, now: Date = Date(), inFrench: Bool = Locale.preferredLanguages.first?.hasPrefix("fr") == true) -> String {
        let calendar = Calendar.current
        func hour(_ date: Date) -> String {
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            return inFrench ? String(format: "%d:%02d", parts.hour ?? 0, parts.minute ?? 0) : Daily.englishTime(date)
        }
        func day(_ date: Date) -> String {
            if calendar.isDate(date, inSameDayAs: now) { return inFrench ? "aujourd'hui" : "today" }
            if calendar.date(byAdding: .day, value: 1, to: now).map({ calendar.isDate(date, inSameDayAs: $0) }) == true { return inFrench ? "demain" : "tomorrow" }
            let format = DateFormatter()
            (format.locale, format.dateFormat) = (Locale(identifier: inFrench ? "fr_FR" : "en_GB"), "d MMMM")
            return (inFrench ? "le " : "on ") + format.string(from: date)
        }
        let at = inFrench ? "à" : "at"
        if let left = W.first("\\bin (.+?)(?:'s? time)?$", when)?[1], let seconds = Daily.englishSeconds(left) {
            let then = now.addingTimeInterval(Double(seconds))
            return "\(day(then)) \(at) \(hour(then))"
        }
        let said = Daily.withOrdinals(W.withDigits(when))
        // "Every Tuesday evening": the day comes back, with the hour people mean.
        if let every = W.first("\\b(?:every|each) (\(W.weekday)|day|weekday|week|month|morning|evening|night|afternoon)(?: (\(#"(?:morning|afternoon|evening|night)"#)))?", said) ?? W.first("\\bon (\(W.weekday)s)(?: (\(#"(?:morning|afternoon|evening|night)"#)))?", said), let what = every[1]?.lowercased() {
            let time = moments(said, now: now), part = every[2]?.lowercased() ?? (["morning", "evening", "night", "afternoon"].contains(what) ? what : nil)
            let usual = part.map { ["morning": (9, 0), "afternoon": (14, 0), "evening": (19, 0), "night": (20, 0)][$0] ?? (9, 0) }
            let shown = (time ?? usual).flatMap { calendar.date(bySettingHour: $0.0, minute: $0.1, second: 0, of: now) }.map { " \(at) " + hour($0) } ?? ""
            let names = ["monday": "lundis", "tuesday": "mardis", "wednesday": "mercredis", "thursday": "jeudis", "friday": "vendredis", "saturday": "samedis", "sunday": "dimanches", "day": "jours", "morning": "jours", "evening": "jours", "night": "jours", "afternoon": "jours"]
            let one = what.hasSuffix("days") ? String(what.dropLast()) : what
            if inFrench { return (one == "week" ? "toutes les semaines" : one == "month" ? "tous les mois" : one == "weekday" ? "en semaine" : "tous les \(names[one] ?? "jours")") + shown }
            return "every \(["morning", "evening", "night", "afternoon"].contains(one) ? "day" : one.hasSuffix("day") && one != "day" && one != "weekday" ? one.prefix(1).uppercased() + one.dropFirst() : one)" + shown
        }
        guard let date = Relay.englishDate(said, now: now) ?? moments(said, now: now).flatMap({ time in calendar.nextDate(after: now, matching: DateComponents(hour: time.0, minute: time.1), matchingPolicy: .nextTime) }) else { return when }
        // "From 2 to 3", "between 9 and 11 in the morning": both ends, never two minutes to three.
        let one = "(\\d{1,2}(?:[:.]\\d{2})?|noon|midday)(?: ?([ap])\\.?m\\b\\.?)?"
        if let span = W.first("(\\b(?:from|between) )?(?<![\\d:.])\(one) ?(to|until|till|and|-) ?\(one)(?![\\d:.]*\\d)", said), let from = span[2], let to = span[5],
            // "At ten to five" is one hour, "2 pm to 3" two.
            span[1] != nil || ["-", "until", "till"].contains(span[4] ?? "") || span[4] == "to" && (span[3] != nil || W.has("[:.]|noon|midday", from)) {
            let part = W.has("\\bmorning\\b", said) ? "a" : W.has("\\b(?:afternoon|evening|tonight)\\b", said) ? "p" : nil
            func time(_ said: String, _ half: String?) -> (Int, Int)? { moments("at \(said)" + (half.map { " \($0)m" } ?? ""), now: now) }
            if let first = time(from, span[3] ?? part ?? (span[6] == "p" && !W.has("noon|midday", from) ? "p" : nil)), let last = time(to, span[6] ?? part ?? (first.0 >= 12 ? "p" : nil)), let start = calendar.date(bySettingHour: first.0, minute: first.1, second: 0, of: date), let stop = calendar.date(bySettingHour: last.0, minute: last.1, second: 0, of: date), stop > start {
                return inFrench ? "\(day(date)) de \(hour(start)) à \(hour(stop))" : "\(day(date)) from \(hour(start)) to \(hour(stop))"
            }
        }
        guard let time = moments(said, now: now), let start = calendar.date(bySettingHour: time.0, minute: time.1, second: 0, of: date) else { return day(date) }
        return "\(day(date)) \(at) \(hour(start))"
    }

    /// The hour in what is said: "at three" is in the afternoon, "tomorrow
    /// evening" at seven.
    private static func moments(_ said: String, now: Date) -> (Int, Int)? {
        if let hit = W.first("(?:\\b(?:at|by|before|from|around|about|until|till|for) (\(W.hour))|(\(W.clock))|(?:today|tomorrow|tonight|day|\(W.weekday)|morning|evening|afternoon) (\(W.hour)))", said), let text = hit.dropFirst().compactMap({ $0 }).first, let time = W.time(text + (W.has("\\b(?:evening|tonight|afternoon)\\b", said) && !W.has("[ap]\\.?m\\b", text) ? " pm" : W.has("\\bmorning\\b", said) ? " am" : "")) {
            return (!time.isSure && time.hour < 8 && time.hour > 0 ? time.hour + 12 : time.hour, time.minute)
        }
        for (part, hour) in [("morning", 9), ("afternoon", 14), ("evening|tonight", 19), ("night", 20), ("lunchtime|lunch", 12)] where W.has("\\b(?:\(part))\\b", said) { return (hour, 0) }
        return nil
    }

    private static func big(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    private static func englishNoted(_ text: String, task: String, elements: [Element], front: FrontAppInfo?, now: Date) -> InstantPlan? {
        let app = front?.bundleId?.lowercased()
        func new(_ line: String, in bundle: String, app name: String) -> InstantPlan? {
            let write: [PlannedAction] = [key("cmd+n"), .type(text: line, into: nil)]
            return app == bundle ? plan(write, "a new line") : opened(name, write, "a new line")
        }
        func fits(_ pattern: String) -> Bool { W.whole("(?:\(pattern))\(tail)", text) != nil }
        if fits("(?:put|add|make|create|book|schedule|set up)(?: me)?(?: in)? (?:an?|the) (?:new )?(?:appointment|event|meeting)(?: (?:in|to|on) my (?:calendar|diary))?") { return plan([.ask(question: "What appointment, and when? For example: “dentist Tuesday at 3 pm”.")], "an appointment without a day") }
        if fits("(?:set|add|make|create|give)(?: me)? (?:an?|the) (?:new )?reminder|remind me(?: (?:about|of|to do) (?:the|a|that|this) (?:thing|stuff)| about (?:it|that|this))?") { return plan([.ask(question: "Remind you of what, and when? For example: “take the bins out tomorrow at 9”.")], "a reminder of nothing") }
        if fits("(?:set|start|put|make|give|i need|i want)(?: me)?(?: on)? (?:an?|the) (?:new )?(?:timer|countdown)(?: on)?") { return plan([.ask(question: "For how long? For example: \u{201C}set a timer for ten minutes\u{201D}.")], "a timer without a length") }
        // The lines of the note as boxes to tick.
        if app == "com.apple.notes", fits("(?:make|turn|change|put)(?: (?:it|this|that|them|these|the list|everything|all of (?:it|them)))?(?: (?:into|in|as))? (?:an? )?(?:checklist|to-?do list|tick ?list|list (?:of|with) (?:tick ?boxes|check ?boxes)|tick ?boxes|check ?boxes)|add (?:tick|check) ?boxes(?: to (?:it|the list|every line))?") {
            return plan(["cmd+up", "down", "shift+cmd+down", "shift+cmd+l"].map(key), "the lines of this note")
        }
        // "Write in it, hello, I'll be late": in the message that is open.
        if let said = W.whole("(?:write|put|add|type|say)(?: (?:in|inside) (?:it|there|the (?:email|message|body|mail)|the body of the (?:email|message)))[,:]? (?:that )?(.+)", text)?[1] {
            if let body = FieldTask.message(in: elements).body { return plan([.type(text: big(said), into: body)], "in this message, not sent") }
            let pages = elements.filter { $0.enabled && $0.role == "AXTextArea" }
            if pages.count == 1 { return plan([.type(text: big(said), into: pages[0])], "in this page") }
        }
        if ["com.apple.mobilesms", "net.whatsapp.whatsapp", "com.tinyspeck.slackmacgap", "ru.keepcoder.telegram", "org.whispersystems.signal-desktop"].contains(app ?? ""),
            let said = W.whole("(?:reply|answer|respond|say|tell (?:them|him|her)|write(?: back)?|text back|message back)(?: (?:to )?(?:them|him|her))?(?: with| saying| that)? (.+)", text)?[1], !W.has("^(?:to|on|in|this|that|the)\\b", said) {
            let fields = elements.filter { $0.enabled && ["AXTextArea", "AXTextField"].contains($0.role) && !W.has("search|recherch", $0.label) }
            return plan([.type(text: said, into: fields.count == 1 ? fields[0] : nil)], "an answer, not sent")
        }
        // "Add milk" to the note or the list in front.
        if app == "com.apple.notes" || app == "com.apple.reminders", let said = W.whole("(?:and |oh |ah |oh and |also )*(?:add|put|stick|pop)(?: on| in| down| also)? (.+?)(?: (?:to|on) (?:it|the list|this list|my list|this note|the note|there))?(?: as well| too| also)?", text)?[1],
            !W.has("\\b(?:note|folder|table|photo|picture|link|title|heading|image|drawing|tag|box(?:es)?|column|row|section|date|time|list|subtask|flag|location|attachment|reminder|it|this|that|appointment|event|calendar)\\b", said) {
            if app == "com.apple.reminders" { return new(big(said), in: "com.apple.reminders", app: "reminders") }
            if let page = elements.filter({ $0.enabled && $0.role == "AXTextArea" }).max(by: { $0.width * $0.height < $1.width * $1.height }) {
                // "Milk, eggs and some bread" are three things to buy, "call Ana and Paul" is one.
                let things = said.components(separatedBy: ",").flatMap { $0.components(separatedBy: " and ") }.map { W.tidy(W.cut("^\\s*(?:and|some|an?) ", $0, with: "")) }.filter { !$0.isEmpty }
                let lines = things.count > 1 && things.allSatisfy({ $0.split(separator: " ").count <= 3 }) && things.first?.split(separator: " ").count ?? 9 <= 2 ? things : [said]
                return plan([click(page), key("cmd+down")] + lines.flatMap { [key("return"), .type(text: $0, into: nil)] }, "a line in this note")
            }
        }
        // The hour was wrong: the event just made goes, another takes its place.
        if let whole = W.whole("replace with (.+)", text)?[1], let entry = englishEntry(whole) {
            if entry.kind == .reminder { return plan([.ask(question: "I can\u{2019}t change the time of a reminder yet. Click the small “i” to the right of the reminder, then change the time.")], "a reminder already made") }
            guard app == "com.apple.ical", entry.kind == .event, var made = instantEnglish(whole, elements: [], front: front, now: now) else { return nil }
            made.steps.removeAll { if case .open = $0 { true } else { false } }
            made.steps.insert(key("cmd+z"), at: 0)
            return made
        }
        guard let entry = englishEntry(task), let title = entry.title, !title.isEmpty else { return nil }
        // In front of a calendar on the web, FieldTask fills its form.
        switch entry.kind {
        case .reminder:
            let when = entry.when.map { englishDated($0, now: now) }
            guard var made = new([big(title), when].compactMap { $0 }.joined(separator: " "), in: "com.apple.reminders", app: "reminders") else { return nil }
            // Reminders proposes the day and the hour it reads: Down and Return
            // take them, or nothing would ring. Then Return ends the line, and
            // Escape leaves the empty one that follows.
            if when?.range(of: "\\d:\\d{2}", options: .regularExpression) != nil { made.steps += [key("down"), key("return")] }
            made.steps += [key("return"), key("escape")]
            return made
        case .note:
            guard !W.has("^(?:in|on|to|shared|blank|empty|new|this|that|it)$", title) else { return nil }
            return new(big(title), in: "com.apple.notes", app: "notes")
        case .event:
            guard let when = entry.when else { return nil }
            let line = "\(big(title)) \(englishDated(when, now: now))", steps = [key("cmd+n"), .type(text: line, into: nil), key("return")]
            return app == "com.apple.ical" ? plan(steps, "a new event") : opened("calendar", steps, "a new event")
        default: return nil
        }
    }

    // MARK: On this screen

    private static func englishHere(_ text: String, elements: [Element], app: String?, isBrowser: Bool) -> InstantPlan? {
        func fits(_ pattern: String) -> Bool { W.whole("(?:\(pattern))\(tail)", text) != nil }
        let usable = elements.filter { $0.enabled && !$0.label.isEmpty }
        if fits("forward (?:this|that|it|the|this (?:email|message|mail)|the (?:email|message|mail))(?: (?:email|message|mail))?(?: to .+)?") {
            let buttons = usable.filter { $0.role != "AXStaticText" && ["forward", "forward message", "transferer", "faire suivre"].contains(plain($0.label)) }
            if buttons.count == 1 { return plan([click(buttons[0])], "forwards this message") }
        }
        // A value said with the name of its field: "my postcode is BA1 2QF".
        if let hit = W.whole("(?:and )?(?:my|the) (.+?)(?:'s| is| should be| will be) (.+)", text), let name = hit[1].map(plain), let value = hit[2] {
            let fields = usable.filter { ["AXTextField", "AXTextArea", "AXComboBox"].contains($0.role) && !isAddressBar($0.label) }
            let same = fields.filter { plain($0.label) == name }
            let found = same.isEmpty ? fields.filter { plain($0.label).hasPrefix(name + " ") } : same
            if found.count == 1 { return plan([.type(text: value, into: found[0])], "the field \(found[0].label)") }
        }
        // "The bins are done", "tick off buy milk": the box of that reminder,
        // never the list of those that are done.
        if app == "com.apple.reminders", let name = (W.whole("(?:the |my )?(.+?)(?:'s| is| are)? (?:done|sorted|finished|taken care of)", text) ?? W.whole("(?:tick(?: off)?|check(?: off)?|cross(?: off| out)?|mark|complete)(?: the| my)? (.+?)(?: (?:as (?:done|complete[d]?)|off(?: (?:the|my) list)?|done))?", text) ?? W.whole("i(?:'ve| have)? (?:done|finished|did|sorted) (?:the |my )?(.+)", text))?[1] {
            let wanted = plain(name).split(separator: " ").filter { $0.count > 2 }
            let boxes = usable.filter { box in box.role == "AXCheckBox" && !wanted.isEmpty && wanted.allSatisfy { plain(box.label).split(separator: " ").contains($0) } }
            if boxes.count == 1 { return plan([click(boxes[0])], "this reminder is done") }
        }
        if fits("(?:(?:go|move|skip|jump) (?:on )?(?:to )?)?(?:the )?(?:next|previous|last) (?:field|box|cell)") { return plan([key(W.has("\\bnext\\b", text) ? "tab" : "shift+tab")], "the next field") }
        if let made = englishFolder(text, app: app) { return made }
        let reads = isBrowser || ["com.apple.preview", "com.apple.iwork.pages", "com.apple.textedit"].contains(app ?? "")
        if reads, let end = W.whole("(?:(?:go|scroll|jump|take me|get|move|skip)(?: right| all the way| back| straight| up| down)* )?to the (?:very )?(start|beginning|top|end|bottom)(?: of (?:the |this )?(?:page|article|text|document|story|recipe|letter|pdf))?", text)?[1]?.lowercased() {
            return plan([key(["start", "beginning", "top"].contains(end) ? "cmd+up" : "cmd+down")], "the \(["start", "beginning", "top"].contains(end) ? "start" : "end") of the page")
        }
        if reads, let end = W.whole("(?:scroll|go)(?: right| all the way| straight)+ (down|up)", text)?[1]?.lowercased() { return plan([key(end == "up" ? "cmd+up" : "cmd+down")], "the \(end == "up" ? "start" : "end") of the page") }
        if isBrowser, fits("(?:show(?: me)? |read(?: me)? |see |what's )?(?:the rest|the next bit|what's next|what comes next|further down)(?: of (?:the |this )?.+)?|keep (?:going|scrolling|reading)"),
            !usable.contains(where: { ["AXLink", "AXButton"].contains($0.role) && ["read more", "next page", "continue reading", "next"].contains(plain($0.label)) && !isToolbar($0, among: usable) }) {
            return plan([.scroll(direction: .down, amount: 1, at: nil)], "further down the page")
        }
        return nil
    }

    private static let places = ["desktop": "Desktop", "documents": "Documents", "downloads": "Downloads"]

    /// "Make a folder called holidays on the desktop".
    static func englishFolderName(_ text: String) -> (name: String, place: String?)? {
        let place = "(?:(?:in|on|inside|to) (?:the |my )?(desktop|documents|downloads)(?: folder)?)"
        guard let hit = W.whole("(?:make|create|add|new|put|set up|start|do)(?: me)? ?(?:an? |another )?(?:new |empty )?folder(?: \(place))?,? (?:(?:and |then )?(?:called|named|call it|name it|titled|labelled|labeled|with the name|for)) (?:the )?(.+?)(?: \(place))?", text), let name = hit[2] else { return nil }
        return (name, (hit[1] ?? hit[3])?.lowercased())
    }
    private static func englishFolder(_ text: String, app: String?) -> InstantPlan? {
        if let (name, place) = englishFolderName(text) {
            let isHere = app == "com.apple.finder" && place == nil
            let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(places[place ?? ""] ?? "Desktop", isDirectory: true).absoluteString
            return plan((isHere ? [] : [.openURL(url: folder, browser: nil)]) + [key("cmd+shift+n"), .type(text: big(name), into: nil), key("return")], "a new folder")
        }
        guard app == "com.apple.finder", W.whole("(?:make|create|add|give me|i need|start|do)(?: me)? (?:an? |another )?(?:new |empty )*folder(?: (?:here|in here|in this folder))?\(tail)|new folder(?: here)?", text) != nil else { return nil }
        return plan([key("cmd+shift+n")], "a new folder here")
    }

    // MARK: The way there

    private static let ways = "(by car|driving|in the car|on foot|walking|by bike|by bicycle|cycling|by train|by bus|by tube|by subway|by metro|by public transport|on the (?:train|bus|tube)|by transit)"
    private static func way(_ said: String?) -> String? {
        said.map { W.has("car|driv", $0) ? "driving" : W.has("foot|walk", $0) ? "walking" : W.has("bi(?:ke|cycle)|cycl", $0) ? "bicycling" : "transit" }
    }

    /// "How do I get to Euston by car", "directions from Leeds to York".
    static func englishTravel(_ text: String) -> String? {
        func coded(_ place: String?) -> String? { place.flatMap { KnownSite.google.address(of: W.cut("^(?:the |my )(?=\\S)", $0, with: "")) }?.components(separatedBy: "q=").last }
        func address(_ from: String?, _ to: String?, _ by: String?) -> String? {
            guard let to = coded(to) else { return nil }
            let start = from.flatMap { W.has("^(?:here|my (?:place|house|location|home)|home|where i am)$", $0) ? nil : coded($0) }
            return "https://www.google.com/maps/dir/?api=1" + (start.map { "&origin=\($0)" } ?? "") + "&destination=\(to)" + (way(by).map { "&travelmode=\($0)" } ?? "")
        }
        let lead = "(?:(?:show|give|get|find|tell|plan|work out|look up|check|i need|i want)(?: me| us)? )?(?:the |a |my |our )?(?:quickest |best |fastest |shortest )?"
        if let hit = W.whole("\(lead)(?:directions|route|way|journey|trip|itinerary)(?: \(ways))? (?:from|between) (.+?) (?:to|and) (.+?)(?: \(ways))?", text) { return address(hit[2], hit[3], hit[4] ?? hit[1]) }
        if let hit = W.whole("how (?:long|far)(?: (?:(?:does|will|would|should) it take(?: me| us| you)?|is it|is the (?:drive|walk|journey|trip|train)|to (?:drive|walk|get|cycle)))*(?: to (?:drive|walk|get|cycle|go))?(?: from (.+?))? to (.+?)(?: from (?:here|my place|home))?(?: \(ways))?", text), let to = hit[2], !W.has("^(?:\\w+ (?:an?|the|some) |boil|cook|make|learn|read|get over|heal|dry|bake|charge)", to) {
            return address(hit[1], to, hit[3] ?? W.first("\\b(drive|walk|cycle)\\b", text)?[1].map { ["drive": "by car", "walk": "on foot", "cycle": "by bike"][$0.lowercased()] ?? $0 })
        }
        if let hit = W.whole("(?:(?:show|tell)(?: me)? )?(?:how (?:do|can|would|should) (?:i|we|you) (?:get|go|walk|drive|cycle)|how to (?:get|go|walk|drive|cycle)|(?:show me )?the way|\(lead)(?:directions|route|way|journey)|(?:get|take|navigate|drive|walk)(?: me| us)?)(?: there)?(?: from (.+?))? to (.+?)(?: from (.+?))?(?: \(ways))?", text), let to = hit[2],
            !W.has("\\b(?:page|site|website|tab|top|bottom|end|start|beginning|settings|email|folder|menu|section|part|next|previous|link|online|app|screen|inbox|sleep|work out|know|top)\\b|^(?:it|that|this|there)$", to), French.siteAddress(to) == nil || W.has("^(?:how|directions|the (?:way|route))|\(ways)$", text) {
            // "Take me to Wikipedia" is a site, "take me to Boots" may be too.
            guard W.has("^(?:how|(?:show|give|find|get|tell|plan|work)(?: me| us)? (?:how|the|directions|a )|the |directions|route|navigate|drive|walk)|\(ways)$", text) else { return nil }
            return address(hit[1] ?? hit[3], to, hit[4] ?? W.first("\\b(drive|walk|cycle)\\b", text)?[1].map { ["drive": "by car", "walk": "on foot", "cycle": "by bike"][$0.lowercased()] ?? $0 })
        }
        return nil
    }

    /// Weather, news and scores are not on the screen in front.
    private static func englishAsksTheWeb(_ text: String, front: FrontAppInfo?) -> String? {
        guard front?.bundleId != "com.apple.weather" else { return nil }
        let sky = "(?:rain|snow|be (?:sunny|cold|hot|warm|nice|windy|wet|dry|freezing|foggy)|freeze|thunder)(?:ing)?"
        let asked = W.whole("(?:what(?:'s| is| will)|how(?:'s| is)|show me|tell me|check|give me|look at|look up|get me)(?: the)?(?: latest| current)? (?:weather|forecast|temperature|news|headlines|score|football scores?|football results?|scores|traffic)(?: .+)?|(?:the )?(?:weather|forecast)(?: (?:for|in|today|tomorrow|this|at|on) ?.*)?|(?:is it (?:going to|gonna)|will it|is it) \(sky)(?: .+)?|is it (?:raining|snowing|cold|hot|sunny|warm|windy)(?: (?:outside|out|in|today|tomorrow).*)?|(?:do i|will i|should i|shall i) (?:need|take|bring|wear) (?:an? |my )?(?:umbrella|coat|brolly|jacket|raincoat)(?: .+)?|how (?:hot|cold|warm) (?:is it|will it be)(?: .+)?", text) != nil
        guard asked, !W.has("\\b(?:page|screen|document|text|here|oven|water|soup)\\b", text) else { return nil }
        if W.has("umbrella|coat|brolly|jacket", text) { return "weather" + (W.has("tomorrow", text) ? " tomorrow" : W.first("\\bin \\p{Lu}.*", text)?[0].map { " " + $0 } ?? "") }
        let query = W.cut("^(?:what(?:'s| is)|how(?:'s| is)|show me|tell me|check|give me|look at|look up|get me)(?: the)? ", text, with: "")
        return W.tidy(W.cut("\\b(?:going to be |looking )?like\\b", query))
    }
}
