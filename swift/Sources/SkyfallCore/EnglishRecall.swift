import Foundation

// ---------------------------------------------------------------------------
// EnglishRecall: "what did I ask you this morning", "when did I open Slack"
//
// The English of Recall.swift: which period and what about it, how a step of
// the history is told, and the sentences around it.
// ---------------------------------------------------------------------------

extension PastStep {
    /// The step after "you": "opened Slack". nil for a pause, and for keys that
    /// are part of something else.
    var englishSaid: String? {
        let verb = action.split(separator: " ").first.map(String.init) ?? "", what = target.map(Self.short) ?? ""
        switch verb {
        case "open":
            guard let target else { return nil }
            return target.contains("://") ? Self.englishVisited(target) : "opened \(what)"
        case "type":
            if target?.hasPrefix("http") == true { return Self.englishVisited(target!) }
            if target == PASSWORD_REDACTION { return "typed a password" }
            return "wrote “\(Self.short(action.dropFirst(5).trimmingCharacters(in: CharacterSet(charactersIn: "\" "))))”"
        case "click":
            let asked = Wording.whole("(?:click|press|tap|choose|select)(?: on)? (.+)", request)?[1]
            let name = what.count > 30 ? asked.map(Self.short) ?? what : what
            return name.isEmpty ? "clicked" : "clicked “\(name)”"
        case "point", "highlight": return "looked for “\(what)” on the screen"
        case "scroll": return "scrolled the page"
        case "answer": return "asked a question"
        case "undo:": return "undid the last action"
        case "press":
            return switch target {
            case "⌘L", "↩", "⎋": nil
            case "⌘W": "closed a tab or a window"
            case "⌘T": "opened a tab"
            case "⇧⌘T": "reopened a tab"
            case "⌘Q": "quit \(app ?? "an app")"
            case "⌘R": "reloaded the page"
            case "⌘[": "went back a page"
            case "⌘N": "opened a window"
            case "⌘Z": "undid an action"
            case "⌘C": "copied"
            case "⌘V": "pasted"
            case "⌘S": "saved"
            default: "pressed \(what)"
            }
        default: return nil
        }
    }

    /// "searched for “weather Leeds” on Google", "opened the Documents folder".
    private static func englishVisited(_ address: String) -> String {
        guard let url = URL(string: address) else { return "opened \(short(address))" }
        if url.isFileURL { return "opened the \(url.lastPathComponent) folder" }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { ["q", "k", "search", "search_query", "text", "search_text"].contains($0.name) }?.value
        let site = siteName(url) == "Wikipédia" ? "Wikipedia" : siteName(url)
        if let query, !query.isEmpty { return "searched for “\(short(query))” on \(site)" }
        return "opened \(site)"
    }
}

extension Recall {
    private typealias W = Wording
    private static let i = "(?:i|we|you)"
    private static let around = "(?: (?:with you|with (?:nacre|survole)|on (?:my|the|this) (?:mac|computer|laptop)|here|exactly|again|so far|in total|altogether|roughly|for me|please|then|together))*"

    static func englishQuestion(_ task: String, now: Date) -> Question? {
        var said = French.plain(withoutPoliteEnding(task)).joined(separator: " ")
        said = W.cut("^(?:(?:hey|nacre|survole|and|so|um|ok|okay|well|right|please|by the way|can you tell me|could you tell me|do you (?:know|remember)|you know|tell me|remind me|i wonder) )+(?=\\S)", said, with: "")
        let timed = englishPeriod(in: said, now: now)
        said = timed?.rest ?? said
        let today = englishPeriod(in: "today", now: now)!.period, period = timed?.period ?? today, ever = Period(start: .distantPast, end: now, name: "")
        func match(_ pattern: String) -> [String?]? { W.whole("(?:\(pattern))\(around)", said) }
        func ask(_ kind: Kind, _ period: Period) -> Question { Question(kind: kind, period: period) }
        let did = "(?:do|did|done|ask(?:ed)?|say|said|tell|told|get done|got done|achieve[d]?|accomplish(?:ed)?|been doing|get up to|got up to|been up to)(?: (?:you|for|to do|you to do|you for|you to|me))*"

        if match("(?:what (?:s|is|was) |remind me of |tell me |repeat )?(?:my|the|your) (?:very )?(?:last|latest|previous) (?:request|question|command|action|order|thing i (?:asked|did|said)(?: you)?(?: (?:to do|for))?|answer)(?: again)?") != nil
            || match("what (?:did|have|was) (?:i|you) (?:just|last)(?: (?:do|did|done|ask|asked|say|said|tell|told|doing|asking))?(?: you)?(?: (?:to do|for|just now|last|before that|before))*|what (?:did|do) i (?:just|last) .{2,12}|what was i (?:just )?(?:asking|saying)|what did (?:i|you) (?:do|ask|say)(?: you)? (?:last|just now|just before|before that|a moment ago|a second ago)") != nil { return ask(.last, ever) }
        if let hit = match("(?:when|what time|at what time|how long ago)(?: was it(?: that)?| did| have)? \(i)(?: have| did| ve)?(?: last)? (?:open|opened|look(?:ed)? (?:up|for|at)|search(?:ed)?(?: for)?|ask(?:ed)?(?: you)?(?: (?:about|for))?|write|wrote|close[d]?|click(?:ed)?(?: on)?|talk(?:ed)? about|launch(?:ed)?|start(?:ed)?|visit(?:ed)?|go(?:ne)? (?:on|to)|went (?:on|to)|watch(?:ed)?|see|saw|seen|quit|type[d]?|use[d]?|read)(?: (?:the|my|a|an|some))? (.+?)(?: (?:last|for the last time|the last time))?"), let name = hit[1] {
            return ask(.when(name), timed?.period ?? ever)
        }
        let used = "(?:visit(?:ed)?|open(?:ed)?|go(?:ne)?(?: (?:to|on))?|been (?:to|on)|look(?:ed)?(?: at)?|see|seen|use[d]?|view(?:ed)?|launch(?:ed)?|work(?:ed)?(?: in)?|been using|been in)"
        if match("(?:what|which) (?:web ?)?(?:sites?|pages?|web pages?)(?: have| did| was| were) \(i)(?: just)? \(used)|(?:show me |list )?(?:the|my) (?:web ?)?(?:sites|pages) (?:that )?\(i)(?: ve| have)? \(used)") != nil { return ask(.sites, period) }
        if match("(?:what|which) (?:apps?|applications?|programs?|programmes?)(?: have| did| was| were) \(i)(?: just)? \(used)|(?:show me |list )?(?:the|my) (?:apps|applications|programs) (?:that )?\(i)(?: ve| have)? \(used)") != nil { return ask(.apps, period) }
        if match("what (?:did|have) \(i) (?:look(?:ed)? (?:up|for)|search(?:ed)?(?: for)?|google[d]?|been (?:looking (?:up|for)|searching for|googling))|(?:what (?:are|were) |show me |list )(?:all )?my (?:last |latest |recent )?searches|what searches (?:did|have) \(i) (?:do|done|make|made)") != nil { return ask(.searches, period) }
        if match("(?:what (?:s|is|was) )?(?:the |my )?last (?:thing|search)(?: (?:that )?\(i)(?: ve| have)? (?:looked (?:up|for)|searched(?: for)?|googled|did))?") != nil { return ask(W.has("search|looked|googled", said) ? .lastSearch : .last, ever) }
        if match("what (?:did|have) \(i) (?:been )?(?:work(?:ing|ed)?|spen[dt])(?: (?:my|the) (?:day|morning|time|evening))?(?: on)?|what (?:have \(i) been|was i|were we) working on|what did i spend .+ on") != nil { return ask(.overview, period) }
        if match("what was i (?:doing|up to|in the middle of|working on)|where (?:was i|were we)|where did (?:i|we) (?:get to|leave off|stop)") != nil { return ask(.overview, timed?.period ?? englishPeriod(in: "in the last hour", now: now)!.period) }
        // "I did something wrong" and "what did he do" are no such question.
        if match("what (?:did|have|all did) \(i) (?:all )?(?:already )?\(did)|what (?:s|is) (?:been )?done|what (?:has )?happened|what went on|what all have \(i) \(did)") != nil, timed != nil || !W.has("happened|went on|is done|s done", said) { return ask(.overview, period) }
        let sum = "(?:sum up|summari[sz]e|recap|go over|run through|run me through|tell me about|list|show me|give me (?:a |an |the )?(?:quick |short )?(?:summary|recap|rundown|overview|list|round ?up)(?: of)?|(?:a |the )?(?:quick |short )?(?:summary|recap|rundown|overview) of)"
        let work = "(?:my|our|your) (?:day|morning|evening|afternoon|week|activity|activities|actions|requests|work|history with you)"
        if match("\(sum) (?:\(work)|(?:what|everything) \(i)(?: ve| have)? (?:did|done|asked(?: you)?(?: for)?|been doing))|what was \(work) like") != nil {
            return ask(.overview, timed?.period ?? (said.contains("morning") ? englishPeriod(in: "this morning", now: now) : said.contains("evening") ? englishPeriod(in: "this evening", now: now) : said.contains("week") ? englishPeriod(in: "this week", now: now) : nil)?.period ?? today)
        }
        if timed != nil, match(sum) != nil { return ask(.overview, period) }
        return nil
    }

    /// The time named in the words, and the words without it.
    static func englishPeriod(in said: String, now: Date) -> (period: Period, rest: String)? {
        let calendar = Calendar.current, day = calendar.startOfDay(for: now), yesterday = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        func at(_ hour: Int, _ minute: Int = 0, on day: Date) -> Date { calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day }
        func find(_ pattern: String) -> (groups: [String?], rest: String)? {
            guard let hit = W.ranges("(?:^| )(?:\(pattern))(?= |$)", said).first, let range = hit[0] else { return nil }
            return (hit.map { $0.map { String(said[$0]) } }, (said[..<range.lowerBound] + " " + said[range.upperBound...]).split(separator: " ").joined(separator: " "))
        }
        func since(_ seconds: Double, _ name: String, _ rest: String) -> (Period, String) { (Period(start: now.addingTimeInterval(-seconds), end: now, name: name), rest) }
        let within = "(?:(?:in|over|during|for|within|through) )?(?:the )?"
        if let hit = find("\(within)(?:last|past) half (?:an )?hour|(?:for |since )?half an hour ago") { return since(1_800, "in the last half hour", hit.rest) }
        if let hit = find("\(within)(?:last|past)(?: (?:one|1))? hour|(?:since )?an hour ago") { return since(3_600, "in the last hour", hit.rest) }
        if let hit = find("\(within)(?:last|past) (?:few|couple of) hours|recently|lately|earlier(?: on)?|a while ago|a (?:few|couple of) hours ago") { return since(3 * 3_600, "in the last three hours", hit.rest) }
        if let hit = find("\(within)(?:last|past) (\\d+|\(W.numberWord)(?: \(W.numberWord))?) (minutes?|mins?|hours?|days?)"), let n = hit.groups[1].flatMap({ W.number($0) }).map({ Int($0) }), n > 0, n < 1_000, let unit = hit.groups[2]?.first {
            return unit == "m" ? since(Double(n) * 60, "in the last \(n) minutes", hit.rest) : unit == "h" ? since(Double(n) * 3_600, "in the last \(n) hours", hit.rest) : since(Double(n) * 86_400, "in the last \(n) days", hit.rest)
        }
        // "Since two" at half past three is since two in the afternoon.
        func hour(_ text: String?) -> Date? {
            guard let text, let time = W.time(text) else { return nil }
            let first = at(time.hour, time.minute, on: day), late = at(min(time.hour + 12, 23), time.minute, on: day)
            return !time.isSure && time.hour < 12 && late <= now ? late : first <= now ? first : at(time.hour, time.minute, on: yesterday)
        }
        if let hit = find("since (\(W.hour)(?: \\d{2})?(?: ?[ap]m)?)"), let start = hour(hit.groups[1].map { W.cut("(\\d) (\\d{2})\\b", $0, with: "$1:$2") }) {
            return (Period(start: start, end: now, name: "since " + Daily.englishTime(start)), hit.rest)
        }
        if let hit = find("(?:between|from) (\\w+(?: ?[ap]m)?) (?:and|to|till|until) (\\w+(?: ?[ap]m)?)"), let start = hour(hit.groups[1]), let last = hour(hit.groups[2]) {
            let end = last > start ? last : min(start.addingTimeInterval(3_600 * 12), now)
            return (Period(start: start, end: end, name: "between \(Daily.englishTime(start)) and \(Daily.englishTime(end))"), hit.rest)
        }
        let isNight = calendar.component(.hour, from: now) < 5
        let parts: [(String, Date, Date, String)] = [
            ("the day before yesterday", yesterday.addingTimeInterval(-86_400), yesterday, "the day before yesterday"),
            ("yesterday morning", yesterday, at(12, on: yesterday), "yesterday morning"), ("yesterday afternoon", at(12, on: yesterday), at(18, on: yesterday), "yesterday afternoon"),
            ("yesterday (?:evening|night)|last (?:night|evening)", at(18, on: yesterday), at(5, on: day), said.contains("last night") ? "last night" : "yesterday evening"), ("(?:all (?:of )?)?yesterday", yesterday, day, "yesterday"),
            ("since this morning", day, now, "since this morning"), ("(?:all |in )?(?:this|the) morning", day, at(12, on: day), "this morning"),
            ("(?:this|in the) afternoon|since (?:noon|midday|lunch(?:time)?)", at(12, on: day), now, "this afternoon"),
            // After midnight the evening is that of the day before.
            ("(?:this|in the) evening|tonight", isNight ? at(18, on: yesterday) : at(18, on: day), now, "this evening"),
            ("(?:so far |earlier |for |all )*today|(?:all|the whole|for the) day|since the start of the day", day, now, "today"),
            ("\(within)(?:(?:this|last|past) week|week)|this week|last week|all week", day.addingTimeInterval(-6 * 86_400), now, "in the last seven days"),
        ]
        for (words, start, end, name) in parts {
            guard let hit = find(words) else { continue }
            // Early in the night "today" means the evening that ends.
            if name == "today", isNight { return (Period(start: now.addingTimeInterval(-86_400), end: now, name: "in the last 24 hours"), hit.rest) }
            return (Period(start: start, end: min(end, now), name: name), hit.rest)
        }
        return nil
    }

    // MARK: Answering

    private static func when(_ date: Date, now: Date) -> String {
        let time = Daily.englishTime(date), calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) { return "at \(time)" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) { return "yesterday at \(time)" }
        return "on \(Daily.englishDay(date, isShort: true)) at \(time)"
    }
    private static func listed(_ parts: [String]) -> String { parts.count < 2 ? parts.first ?? "" : parts.dropLast().joined(separator: ", ") + " and " + parts.last! }
    private static func big(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }
    private static func times(_ thing: (name: String, count: Int)) -> String { thing.count > 1 ? "\(thing.name) (\(thing.count == 2 ? "twice" : "\(thing.count) times"))" : thing.name }

    static func englishReply(to question: Question, all: [PastRequest], saves: Bool, now: Date) -> Reply {
        guard let latest = all.last else {
            return Reply(text: saves ? "My history is empty for now." : "The history is turned off in Settings › Privacy: I don\u{2019}t keep anything.")
        }
        let period = question.period, past = all.filter { $0.time >= period.start && $0.time <= period.end }
        let nothing = Reply(text: "Nothing with me \(period.name). Your last request was \(when(latest.time, now: now)): “\(latest.request)”.")
        func isSearch(_ said: String) -> Bool { said.hasPrefix("searched for") }
        switch question.kind {
        case .lastSearch:
            for past in all.reversed() where past.outcome == .done {
                if let search = past.said.last(where: isSearch) { return Reply(text: "\(big(when(past.time, now: now))), you \(search).") }
            }
            return Reply(text: "I can\u{2019}t find any search in my history.")
        case .last:
            var text = "\(big(when(latest.time, now: now))), you asked me “\(latest.request)”."
            switch latest.outcome {
            case .stopped: text += " You stopped me on the way."
            case .failed: text += " I couldn\u{2019}t do it."
            case .done: if let reply = latest.reply { text += " I answered: \(reply)" } else if !latest.said.isEmpty { text += " I \(listed(latest.said))." }
            }
            return Reply(text: text)
        case .when(let name):
            let wanted = French.plain(name).filter { $0.count > 1 || $0 == "x" }
            let hits = past.filter { one in
                let words = Set(French.plain(([one.request] + one.said + one.sites).joined(separator: " ")))
                return !wanted.isEmpty && wanted.allSatisfy(words.contains)
            }
            guard let hit = hits.last else { return Reply(text: "I can\u{2019}t find “\(name)” in my history.") }
            let first = "The last time was \(when(hit.time, now: now)): “\(hit.request)”."
            return Reply(text: hits.count > 1 ? first + " You\u{2019}ve asked me \(hits.count == 2 ? "twice" : "\(hits.count) times") in all." : first)
        case .sites, .apps, .searches:
            guard !past.isEmpty else { return nothing }
            let names: [String]
            switch question.kind {
            case .sites: names = past.flatMap(\.sites).map { $0 == "Wikipédia" ? "Wikipedia" : $0 }
            case .apps: names = past.flatMap { past in past.said.compactMap { $0.hasPrefix("opened ") && past.sites.isEmpty && !$0.hasSuffix(" folder") && !$0.hasPrefix("opened a ") ? String($0.dropFirst(7)) : nil } + [past.app].compactMap { $0 } }
            default: names = past.flatMap(\.said).filter(isSearch).map { String($0.dropFirst(13)) }
            }
            let found = ranked(names)
            guard !found.isEmpty else { return Reply(text: "\(big(period.name)), \(question.kind == .sites ? "no site opened" : question.kind == .apps ? "no app used" : "no search") with me.") }
            let shown = found.prefix(8).map { question.kind == .apps ? $0.name : times($0) }
            let lead = question.kind == .sites ? "you opened" : question.kind == .apps ? "you used" : "you searched for"
            let list = found.count > 8 ? shown.joined(separator: ", ") + " and \(found.count - 8) more" : listed(Array(shown))
            return Reply(text: "\(big(period.name)), \(lead) \(list).")
        case .overview:
            guard !past.isEmpty else { return nothing }
            return englishOverview(past, period: period)
        }
    }

    /// The steps by what they are, the most frequent first.
    private static let englishGroups: [(name: String, lead: String, starts: String, most: Int)] = [
        ("Searches", "searched for", "searched for ", 8), ("Questions asked", "asked", "asked ", 5), ("Sites opened", "opened", "opened ", 6),
        ("Folders opened", "opened", "opened the ", 3), ("Apps opened", "opened", "opened ", 6), ("Texts written", "wrote", "wrote ", 3), ("Buttons clicked", "clicked", "clicked ", 4),
    ]

    private static func englishOverview(_ past: [PastRequest], period: Period) -> Reply {
        var parts: [String] = []
        for one in past where one.outcome == .done { parts += one.reply != nil ? ["asked “\(one.request)”"] : one.said }
        // Scrolling, pointing and closing tabs are the way there.
        parts = parts.filter { !$0.hasSuffix("on the screen") && !$0.hasPrefix("opened a ") && $0 != "asked a question" }
        let sites = Set(past.flatMap(\.sites).map { $0 == "Wikipédia" ? "Wikipedia" : $0 })
        var facts: [String] = [], told: [String] = []
        for group in englishGroups {
            let found = ranked(parts.compactMap { part -> String? in
                guard part.hasPrefix(group.starts) else { return nil }
                let isFolder = part.hasPrefix("opened the ") && part.hasSuffix(" folder"), name = String(part.dropFirst(group.starts == "opened the " ? 7 : group.starts.count))
                switch group.name {
                case "Folders opened": return isFolder ? name : nil
                case "Sites opened": return !isFolder && sites.contains(name) ? name : nil
                case "Apps opened": return !isFolder && !sites.contains(name) ? name : nil
                default: return name
                }
            })
            guard !found.isEmpty else { continue }
            facts.append("\(group.name): \(found.prefix(group.most).map(times).joined(separator: ", "))")
            told.append("\(group.lead) \(listed(found.prefix(3).map(times)))")
        }
        let failed = past.count { $0.outcome == .failed }, count = past.count == 1 ? "one request" : "\(past.count) requests", start = big(period.name)
        guard !told.isEmpty else {
            let others = ranked(past.flatMap(\.said)).prefix(3).map(times)
            return Reply(text: "\(start), you made \(count)" + (others.isEmpty ? ", without a result." : ": you \(listed(others))."))
        }
        let text = past.count <= 3 ? "\(start), you \(listed(told))." : "\(start), you made \(count). You \(listed(Array(told.prefix(3))))."
        let end = failed > 0 ? " \(failed == 1 ? "One request" : "\(failed) requests") didn\u{2019}t work out." : ""
        guard past.count > 3 else { return Reply(text: text + end) }
        return Reply(text: text + end, facts: facts.joined(separator: "\n"), lead: "\(start), you made \(count). ", end: end)
    }

    static func englishPrompt(_ facts: String) -> String {
        """
        You are Nacre, an assistant on this Mac. Here is what the person did with you:

        \(facts)

        Tell them about it in two short, natural sentences. Start with "You". Keep only what matters: three or four things in all. Put together what is about the same subject, and \
        keep the names as they are. Add nothing, don't guess why, and draw no conclusion.
        """
    }
}
