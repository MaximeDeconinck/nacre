import Foundation

// ---------------------------------------------------------------------------
// EnglishConversation: "again", "too loud", "and in Tokyo?", "no, make it six"
//
// The English of Conversation.swift: short words that lean on the request
// before them become a request that stands alone.
// ---------------------------------------------------------------------------

extension Conversation {
    private typealias W = Wording

    static func englishPlain(_ text: String) -> String {
        var said = French.plain(text).joined(separator: " ")
        let before = "^(?:(?:um|uh|ugh|oh|ah|ok|okay|right|well|so|no|nope|nah|actually|hmm|wait|hang on|please|thanks|and then|but|now|sorry|yeah|yes|go on|whoa|ooh|hey) )+(?=\\S)"
        let after = "(?: (?:please|thanks|thank you|now|then|though|actually|if you can|for me|i m .*|i can t (?:hear|see|read).*|i can hear .*))+$"
        said = W.cut(before, said, with: "")
        return W.cut(after, said, with: "").trimmingCharacters(in: .whitespaces)
    }
    private static func fits(_ pattern: String, _ text: String) -> Bool { W.whole(pattern, text) != nil }
    private static func has(_ pattern: String, _ text: String) -> Bool { W.has("\\b(?:\(pattern))\\b", text) }

    static func englishTopic(of request: String, answer: String?) -> Topic {
        let said = French.plain(W.bare(request)).joined(separator: " ")
        if has("timer|countdown", said) { return .timer }
        if let answer, let equals = answer.range(of: "[=≈] ", options: [.regularExpression, .backwards]), answer.first?.isNumber == true {
            let number = answer[equals.upperBound...].prefix { $0.isNumber || ",.-− ".contains($0) }.filter { $0.isNumber || $0 == "." || $0 == "-" }
            return .sum(Decimal(string: number.trimmingCharacters(in: CharacterSet(charactersIn: ".")), locale: Locale(identifier: "en_US_POSIX")))
        }
        if has("what time|the time", said), has("is it|s the time|is the time|it is", said) { return .clock }
        if has("volume|sound|louder|quieter|mute", said), !has("video|tab|settings?", said) { return .volume }
        if has("brightness|brighter|dimmer|dim", said) { return .light }
        if has("(?:dark|light|night|day) mode", said) { return .look }
        if has("music|song|track|playlist|album", said), !has("photos?|video|youtube", said) { return .music }
        if has("weather|forecast|rain|raining|snow|umbrella|degrees", said) { return .weather }
        if has("directions|route|way to|get to|how long .*(?:drive|walk|cycle|train|car)", said) { return .map }
        if fits("(?:scroll|go|move|page)(?: \\w+)* (?:down|up)(?: .*)?", said), !has("volume", said) { return .scroll }
        if has("zoom|bigger|smaller|enlarge", said) { return .zoom }
        if fits("(?:skip|go|jump|rewind|fast forward|wind)(?: \\w+)*(?: (?:ahead|back|forward|forwards|backwards|seconds|minutes?))?(?: .*)?", said), has("skip|rewind|ahead|seconds|minutes?|forward|bit", said) { return .seek }
        if fits("(?:pause|stop|put)(?: (?:it|this|that|the \\w+))?(?: on pause)?(?: .*)?", said), has("pause|video|film|movie", said) { return .pause }
        if let site = W.whole("(?:search|look|find|put|play|get|show)(?: .*)? (?:on|in) (youtube|google|wikipedia|amazon|the internet|ebay|etsy|reddit|the web)", said)?[1] { return .search(site) }
        if fits("(?:search|look|find|google)(?: .*)?", said) { return .search(nil) }
        return .other
    }

    /// The request in full, or nil when it stands alone.
    func englishComplete(_ task: String, now: Double) -> String? {
        // "Show me where it says that": the number or the name of the answer.
        if let shown = lastAnswer, Self.fits("(?:show me |point (?:me )?to )?where(?: does)?(?: is)? (?:it|that)(?: s)?(?: is)? ?(?:say|says|written|said|shown)?(?: (?:that|this|so))?", Self.englishPlain(task)),
            let hit = shown.range(of: "\\d[\\d ,.]*\\d|\\p{Lu}[\\p{L}'-]+(?: \\p{Lu}[\\p{L}'-]+)+", options: .regularExpression) { return "circle \(shown[hit])" }
        guard now - startedAt < Self.window else { return nil }
        let said = Self.englishPlain(task), all = French.plain(task).joined(separator: " ")
        guard !said.isEmpty else { return nil }
        let before = French.plain(W.bare(request)).joined(separator: " ")
        func fits(_ pattern: String) -> Bool { Self.fits(pattern, said) || Self.fits(pattern, all) }

        // "Oh no, it's half past four": the same appointment, at another hour.
        let old = W.cut("^replace with ", request, with: "")
        if let entry = Everyday.englishEntry(old), [.reminder, .event].contains(entry.kind), all.split(separator: " ").count <= 10, W.has("^(?:oh |ah |no |sorry |actually |wait |and )*(?:it s |it is |make it |make that |at |rather |i meant? |that s |not .* but )|instead|\\bmake it\\b|^(?:no|sorry|actually)\\b", all),
            let found = W.ranges("(?:at )?(\(W.hour))", task).last?[1], !Everyday.isReminder(task), Everyday.englishEntry(task) == nil {
            let hour = String(task[found])
            if let time = W.ranges("\\b(?:at|for|by) (\(W.hour))|(\(W.clock))", old).last, let range = time[1] ?? time[2] { return "replace with " + old.replacingCharacters(in: range, with: hour) }
            return "replace with \(old.trimmingCharacters(in: CharacterSet(charactersIn: " .!"))) at \(hour)"
        }
        // "And if there are only six of us?", after a bill shared by seven.
        if let many = W.whole("(?:and |what )*(?:if )?(?:there are|there re|we re|we are|it s) (?:only |just |actually )?(\\w+)(?: of us)?(?: (?:instead|then|now|instead of .*))?", said)?[1], W.number(many) != nil,
            let place = W.ranges("\\b(?:there are|there're|we're|we are|between|by|for) (?:the )?(\\d+|\(W.numberWord))(?= (?:of us|people|friends)|\\b)", request).first?[1] { return request.replacingCharacters(in: place, with: many) }

        let again = "(?:(?:and )?(?:again|once more|one more time|(?:a (?:bit|little|touch|tad) |even |some |much |still )*more|(?:a )?(?:bit|little) more|keep going|carry on|go on|do it again|do that again|same again|more than that|not enough|that s not enough|further|and again))"
        let less = "(?:(?:a (?:bit|little|touch) |much )?less|(?:that s |it s |that is |it is )?(?:a bit |way |far |much |a little )?too (?:much|loud|high|bright|big|far|low|dark|small|fast|close)(?: now)?|(?:the )?other way(?: round| around)?|the opposite|not (?:that|so) much|back (?:a (?:bit|little))|go back a (?:bit|little)|(?:a bit|a little) too much)"
        switch englishTopic {
        case .volume:
            let wasUp = !Self.has("down|lower|quieter|reduce|less|decrease|mute", before)
            let up = "turn the volume up", down = "turn the volume down"
            if fits("(?:that s |it s )?(?:a bit |way |far |much |still )*too loud(?: now)?|(?:turn it |go )?down(?: a (?:bit|little))?|(?:a bit |a little |much )?(?:quieter|lower)|not so loud") { return down }
            if fits("(?:that s |it s )?(?:a bit |way |far |much |still )*too (?:quiet|low|soft)(?: now)?|(?:turn it |go )?up(?: a (?:bit|little))?|(?:a bit |a little |much |even )?(?:louder|higher)|i can t hear(?: .*)?") { return up }
            if fits(again) { return wasUp ? up : down }
            if fits(less) { return wasUp ? down : up }
        case .light:
            let wasUp = !Self.has("down|lower|dimmer|dim|reduce|less|decrease|darker", before), up = "turn the brightness up", down = "turn the brightness down"
            if fits("(?:that s |it s )?(?:a bit |way |far |much |still )*too bright(?: now)?|(?:turn it |go )?down(?: a bit)?|(?:a bit |a little )?(?:darker|dimmer|lower)") { return down }
            if fits("(?:that s |it s )?(?:a bit |way |far |much |still )*too (?:dark|dim)(?: now)?|(?:turn it |go )?up(?: a bit)?|(?:a bit |a little )?(?:brighter|lighter|higher)") { return up }
            if fits(again) { return wasUp ? up : down }
            if fits(less) { return wasUp ? down : up }
        case .look:
            if fits("(?:i (?:don t|do not) like (?:it|that|this)|that s (?:ugly|horrible|awful)|it s (?:ugly|horrible|awful)|put it back|go back|change (?:it )?back|undo|turn it back|back to (?:how it was|normal|before|light|dark|white|black)|make it (?:light|dark|white|black)(?: again)?|the other one|as (?:it was )?before|not that)(?: .*)?") {
                if Self.has("white|light|day|normal", said) { return "switch to light mode" }
                if Self.has("black|dark|night", said) { return "switch to dark mode" }
                return Self.has("(?:dark|night) mode", before) ? "switch to light mode" : "switch to dark mode"
            }
        case .timer:
            if fits("how (?:long|much|many minutes)(?: time)?(?: (?:is|have i|do i have|s))?(?: got)?(?: still)?(?: there)?(?: left)?(?: to go| on it)?|is it nearly (?:done|finished|over)|how much longer|where are we(?: at)?") { return "how long is left on the timer" }
            if let time = W.whole("(?:make|change|set|put|turn)?(?: ?(?:it|that))?(?: ?(?:to|for))? ?(?:rather )?(\(W.length))(?: (?:instead|rather))?", said)?[1], Daily.englishSeconds(time) != nil { return "change the timer to \(time)" }
            if fits("(?:stop|cancel|kill|forget|turn off)(?: (?:it|that|it all))?|turn it off") { return "cancel the timer" }
        case .sum(let last?):
            let number = last.description, digits = W.withDigits(said), lead = "(?:and |then |now |what )*(?:if )?(?:i |you |we )?"
            for (verbs, sign) in [("take away|takeaway|take off|minus|subtract|remove|less|knock off|deduct", "-"), ("add|plus|and add", "+"), ("divided? by|split (?:by|between|in|into)|share(?:d)? (?:by|between)|over", "/"), ("times|multipl(?:y|ied) by|multiply it by", "*")] {
                if let by = W.whole("\(lead)(?:\(verbs)) (?:it )?(?:by )?(?:another )?([0-9]+(?:[.,][0-9]+)?)(?: (?:pounds?|dollars?|euros?|more))?(?: (?:to|from) (?:it|that))?(?: (?:how much|what) (?:is|s) that)?", digits)?[1] { return "work out \(number) \(sign) \(by)" }
            }
            if Self.fits("\(lead)(?:half(?: of (?:it|that))?|halve (?:it|that)|divide (?:it|that) (?:by|in) 2)", digits) { return "work out \(number) / 2" }
            if Self.fits("\(lead)(?:double(?: (?:it|that))?|twice that)", digits) { return "work out \(number) * 2" }
        case .clock:
            if let place = W.whole("(?:and |what about |how about |and what about )*(?:in )?(?!(?:tomorrow|now|then)\\b)([\\w' -]+?)(?: then)?\\??", task.trimmingCharacters(in: CharacterSet(charactersIn: " ?!.")))?[1], W.has("^(?:and|what about|how about|in)\\b", said), place.split(separator: " ").count <= 3 { return "what time is it in \(place)" }
        case .scroll:
            // The letters, not the way down.
            if fits("(?:it s |that s |the text is |the writing is )?(?:much |way |far |a bit )*too small(?: to read)?(?: .*)?") { return "zoom in" }
            if fits("(?:it s |that s |the text is )?(?:much |way |far |a bit )*too big(?: .*)?") { return "reset the zoom" }
            if fits(again) { return request }
            if fits(less) || fits("too far(?: down| up)?|(?:go |scroll )?back(?: up| down)?(?: a (?:bit|little))?|up a (?:bit|little)|down a (?:bit|little)") { return Self.has("up", before) ? "scroll down a bit" : "scroll up a bit" }
        case .zoom, .page, .picture:
            let wasIn = !Self.has("zoom out|out|smaller|reduce|shrink", before)
            if Self.has("normal|before|back to|how it was|reset|original", said) { return "reset the zoom" }
            if fits(again) { return request }
            if fits(less) || fits("(?:zoom )?out(?: .*)?|further (?:out|away)|smaller") { return wasIn ? "zoom out" : "zoom in" }
        case .seek:
            if fits(again) { return request }
            if fits(less) || fits("(?:go )?back(?: a (?:bit|little))?") { return "go back a bit in the video" }
        case .music:
            if fits("(?:stop|pause|mute|silence|quiet|shut (?:it )?up|turn it off|cut|enough|that s enough|shush)(?: (?:it|that|the music))?") { return "pause the music" }
            if fits("(?:play|resume|put it back on|back on|turn it back on|start it again)(?: (?:it|again))?") { return "play the music" }
            if fits("(?:i don t like (?:it|this|that)(?: one)?|meh|change|skip|skip it|next|the next one|next one|another one|something else|not this one)(?: .*)?") { return "next song" }
            if fits("(?:go back to |put )?(?:the )?(?:one before|previous(?: one)?|last one)(?: back on)?|go back") { return "previous song" }
            if fits("(?:that s |it s )?(?:a bit |way )?too loud|quieter|(?:turn it )?down(?: a bit)?") { return "turn the volume down" }
            if fits("louder|(?:turn it )?up(?: a bit)?|i can t hear(?: .*)?") { return "turn the volume up" }
        case .pause:
            if fits("(?:play|resume|continue|carry on|go on|put it back on|start (?:it )?again|unpause|play it|back on|ok go|keep going)(?: (?:it|again))?") { return Self.has("music|song|track", before) ? "play the music" : "resume the video" }
        case .weather:
            let place = Self.englishPlace(in: request)
            let day = "(?:tomorrow|the day after tomorrow|this weekend|the weekend|tonight|this (?:evening|afternoon|morning)|(?:on )?(?:next )?\(W.weekday)|next week|today)(?: (?:morning|afternoon|evening|night))?"
            if let next = W.whole("(?:and |what about |how about )*(?:for |on )?(\(day))(?: then)?", said)?[1] { return "what's the weather like \(next)" + (place.map { " in \($0)" } ?? "") }
            if let city = W.whole("(?:and |what about |how about )+(?:in |for |at )?(.+?)", task.trimmingCharacters(in: CharacterSet(charactersIn: " ?!.")))?[1], city.first?.isUppercase == true, city.split(separator: " ").count <= 3 {
                let when = W.first("\\b(\(day))$", French.plain(request).joined(separator: " "))?[1]
                return "what's the weather like" + (when.map { " \($0)" } ?? "") + " in \(city)"
            }
        case .map:
            if let by = W.whole("(?:and |what about |how about )*(?:by |on |if i )?(train|car|foot|bike|bicycle|bus|public transport|tube|walking|driving|cycling|walk|drive|cycle)(?: (?:instead|then))?", said)?[1], let way = Self.englishWay(in: request) {
                let how = ["walking": "on foot", "walk": "on foot", "foot": "on foot", "driving": "by car", "drive": "by car", "cycling": "by bike", "cycle": "by bike"][by] ?? "by " + by
                return "directions \(way) \(how)"
            }
        case .search(let site):
            if let what = Self.englishInstead(said), !Self.englishNarrows(what) { return "search for \(what)" + (site.map { " on \($0)" } ?? "") }
        case .sum(nil), .other: break
        }
        return englishWithSubject(task)
    }

    private static func englishPlace(in request: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: "\\b(?:in|at|for) (\\p{Lu}[\\p{L}’' -]*?)(?= (?:tomorrow|this|today|tonight|on|at|next|[Mm]on|[Tt]ue|[Ww]ed|[Tt]hu|[Ff]ri|[Ss]at|[Ss]un)|[ ?!.,]*$)"),
            let hit = regex.firstMatch(in: request, range: NSRange(request.startIndex..., in: request)), let place = Range(hit.range(at: 1), in: request) else { return nil }
        return W.has("^\(W.weekday)$", String(request[place])) ? nil : String(request[place])
    }
    /// "From Bordeaux to Toulouse", "to Euston station".
    private static func englishWay(in request: String) -> String? {
        W.first("\\b(from .+? to .+?|to .+?)(?: (?:by|on) \\w+)?[ ?!.]*$", request)?[1]
    }

    // MARK: What it was about

    /// "The Eiffel Tower", "Bath town hall": the words of the person for what
    /// they asked about.
    static func englishSubject(of request: String) -> String? {
        let text = Wording.bare(request).trimmingCharacters(in: CharacterSet(charactersIn: " ?!.,"))
        // The app is in front, not spoken of.
        if W.has("^what (?:is|does|'s) .+ (?:for|do)$", text) { return nil }
        // The folder just made.
        if let folder = W.first("\\bfolder (?:(?:on|in) .+ )?(?:called|named|for) (.+?)(?: (?:on|in) .+)?$", text)?[1] ?? W.first("\\bfolder\\b.*, (?:call|name) it (.+)$", text)?[1] { return "the \(folder) folder" }
        let sites = "Google|YouTube|Wikipedia|Amazon|Internet|Safari|Notes|Mail|Maps|Music|Photos|Finder|Ebay|eBay|Etsy|Reddit|Chrome|Reminders|Calendar|Messages|Clock|Nacre"
        let never = "I|I'm|I've|The|A|An|My|What|Who|Where|When|Why|How|Which|Is|Are|Was|Were|Does|Do|Did|Can|Could|Would|Will|And|Search|Find|Look|Open|Show|Go|Click|Play|Put|Get|Take|Tell|Give|Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday|January|February|March|April|May|June|July|August|September|October|November|December|Celsius|Fahrenheit"
        let name = "\\b(?!(?:\(sites)|\(never))\\b)\\p{Lu}[\\p{L}\\p{N}'’&.-]*\\p{L}(?: (?:(?:of|the|de|and|&|du|la|le|on|upon) )*\\p{Lu}[\\p{L}\\p{N}'’&.-]*\\p{L})*"
        let kind = "(?: (?:town hall|city hall|library|museum|station|council|university|hospital|airport|hotel|restaurant|cinema|theatre|theater|church|cathedral|castle|school|shop|store|bridge|festival))?"
        // "The capital of Australia", "the Eiffel Tower".
        if let regex = try? NSRegularExpression(pattern: "(?<![\\p{L}])(?:(?:[Tt]he )?(?:(?!(?:number|address|price|page|site|website|recipe|video|population|height|age|opening)\\b)\\p{Ll}{3,} of (?:the )?)?|[Tt]he )?(?:\(name))\(kind)") {
            for hit in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let range = Range(hit.range, in: text) else { continue }
                let found = W.cut("'s$|’s$", String(text[range]), with: "")
                if found.first?.isLowercase == true || range.lowerBound != text.startIndex || found.contains(" ") { return found }
                return found
            }
        }
        // Something to look for, without a name in it.
        guard let what = W.whole("(?:search(?: for)?|look (?:for|up)|find|show|get|put on|play|i(?:'m| am) looking for)(?: me)?(?: up)? (?:some |an? |the |my )?(.+?)(?: (?:on|in) (?:\(KnownSite.spoken)|the (?:internet|web))| online)?", text)?[1], what.split(separator: " ").count <= 8 else { return nil }
        switch englishTopic(of: request, answer: nil) {
        case .other, .music, .page, .search: return W.cut("^(?:recipes?|videos?|articles?|photos?|pictures?|pages?|numbers?|address) (?:for|of|on|about) (?:the |an? )?", what, with: "")
        default: return nil
        }
    }

    /// Whether the words may lean on what came before.
    static func englishMayLean(_ task: String) -> Bool {
        let said = englishPlain(task)
        guard French.plain(task).count <= 14 else { return false }
        // "It's raining", "what time is it", "turn it up": no one is meant.
        if has("(?:is|s|will|does|did) it (?:going to |gonna )?(?:rain|raining|snow|snowing|be (?:sunny|cold|hot|warm)|take|cost to|mean)|what time is it|it s (?:raining|too|a bit|fine|ok|late|early|not|just|time|done)|is it (?:raining|true|possible|ok|late|time)|how is it going", said) { return false }
        return has("he|she|they|his|their|theirs|her|him|them|there|over there|its", said) && !fits("(?:is|are|was|were) there .*|there (?:is|are|s) .*|(?:tell|send|write|email|text|message|ask|call|remind|give|reply)(?: to)? (?:him|her|them)\\b.*", said) && !has("(?:tell|send|write|email|text|message|ask|call|remind|give) (?:him|her|them)", said)
            || fits("(?:and |so )*(?:when|where|why|how(?: \\w+)?|who|what(?: \\w+)?|is|was|does|did|has|can|will) .*\\bit\\b.*", said)
            || fits("(?:search for|search|look up|look for|find|google|open|show me|look) (?:it|that|this|one)(?: up)?(?: (?:on|in) .*)?", said)
            || fits("(?:and )?(?:rather|preferably|make it|make that) .*|.* instead|in \\w+(?: \\w+)? (?:instead|if possible)", said)
            || W.has("^\\W*and\\b", task) && English.asks(said + ".")
    }

    private static func englishInstead(_ said: String) -> String? {
        W.whole("(?:(?:search|look)(?: for| up)? |find |put on |i want |i d like |show me |get me |try |play |make it |make that )?(?:some |an? |the )?(.+?) instead|(?:rather|preferably|make it|make that) (?:some |an? |the )?(.+)", said).flatMap { $0[1] ?? $0[2] }
    }
    private static func englishNarrows(_ what: String) -> Bool {
        fits("(?:in|without|with|for|not|less|more|under|over|around|before|after|from|cheaper|smaller|bigger|tomorrow|\(W.weekday))\\b.*|.*\\bone|.* (?:for|without) .*", what)
    }

    /// The new words with the subject of the last ones in the place of "it".
    func englishWithSubject(_ task: String) -> String? {
        guard let subject, Self.englishMayLean(task) else { return nil }
        let asked = task.trimmingCharacters(in: .whitespaces).hasSuffix("?")
        var said = Plainly.englishTidied(task).replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: .whitespaces)
        said = W.cut("^(?:(?:and|or|no|ah|oh|but|so|ok|okay|right),? (?:then |also )?)+(?=\\S)", said, with: "")
        func put(_ pattern: String, _ with: String) -> String? {
            guard let hit = W.ranges(pattern, said).first, let range = hit[1] ?? hit[0] else { return nil }
            let full = said.replacingCharacters(in: range, with: with)
            return full.prefix(1).uppercased() == full.prefix(1) || range.lowerBound != said.startIndex ? full : full.prefix(1).uppercased() + full.dropFirst()
        }
        let own = subject + (subject.hasSuffix("s") ? "'" : "'s"), first = subject.split(separator: " ").first.map(String.init) ?? "", bare = first.lowercased() == "the" ? String(subject.dropFirst(4)) : subject
        // "Preferably a stainless steel one": the same search, with that.
        if let what = Self.englishInstead(Self.englishPlain(task)), Self.englishNarrows(what) {
            return request.trimmingCharacters(in: CharacterSet(charactersIn: " ?.!")) + " " + W.cut("^(?:an? |the )| one$", what, with: "")
        }
        if let full = put("\\b((?:their|its|his|her) (?:official |real |own )?(?:web ?)?site)\\b(?:,? the real one)?", "the website of " + subject) { return full.replacingOccurrences(of: ", the real one", with: "") }
        // "Find his songs on YouTube", "and her husband, what was he called?"
        if let hit = W.whole("(?:his|her|their|its) ([^,]{2,30}), (.+)", said), let thing = hit[1], let rest = hit[2] {
            return W.cut("\\b(?:he|she|it|they)\\b", rest, with: NSRegularExpression.escapedTemplate(for: "\(own) \(thing)")) + (asked && !rest.hasSuffix("?") ? "?" : "")
        }
        if W.has("\\b(?:his|their|its)\\b|\\bher (?=\\p{L}+)", said), let full = put("\\b(his|their|its|her)(?= \\p{L})", own) { return full }
        if let full = put("(?<!\\b(?:is|are|was|were) )\\b((?:over )?there)\\b(?= ?\\??$| (?:on|at|in|for)\\b)", (bare.first?.isUppercase == true && !subject.lowercased().hasPrefix("the ") ? "in " : "in ") + subject) { return full }
        if let full = put("(?:\\b(?:of|about|by|from|on|with|for|like|to|see|search|look up|find|google|open)) (him|her|them|it|that|this)\\b", subject) { return W.cut("^look (?!up|for|at)(.+?) up\\b", full, with: "look up $1") }
        if let hit = W.whole("look (?:it|him|her|them|that|this) up( .+)?", said) { return "look up \(subject)\(hit[1].map { " " + $0 } ?? "")" }
        if let full = put("\\b(he|she|it|they)\\b", subject) { return full }
        // "And how long does that take in the oven?"
        if W.has("^\\W*and\\b", task), let full = put("\\b(that|this)\\b", subject) { return full }
        return nil
    }

    /// "Her date of birth", of the one spoken of: "Rafael Nadal's date of birth".
    func englishOwned(_ thing: String) -> String {
        guard let subject, let hit = W.whole("(?:his|her|their|its) (.+)", thing), let rest = hit[1] else { return thing }
        return subject + (subject.hasSuffix("s") ? "' " : "'s ") + rest
    }

    func englishExchange(before task: String, now: Double) -> Exchange? {
        guard now - startedAt < Self.window, let answer = lastAnswer, !answer.isEmpty, French.plain(task).count <= 14, W.has("^\\W*(?:and|what about|how about|for|with|without|if|what if)\\b", task),
            English.asks(request) || request.hasSuffix("?") || W.has("\\b(?:how|what|which|when|where|who)\\b", request) else { return nil }
        return Exchange(question: request, answer: answer)
    }
}
