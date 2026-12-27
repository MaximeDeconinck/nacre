import Foundation

// ---------------------------------------------------------------------------
// EnglishRoutine: "on the first of the month, sort my bills and make the table"
// ---------------------------------------------------------------------------

extension Routine {
    private typealias W = Wording

    private static let day = "(?:mon|tues|wednes|thurs|fri|satur|sun)day"
    private static let part = "(?:morning|lunchtime|noon|afternoon|evening|night)s?"
    private static let rank = "(?:first|1st|second|2nd|third|3rd|fourth|4th|last)"
    private static let nth = "(?:\\d{1,2}(?:st|nd|rd|th)?|first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|eleventh|twelfth|(?:thir|four|fif|six|seven|eigh|nine)teenth|twentieth|twenty[ -](?:first|second|third|fourth|fifth|sixth|seventh|eighth|ninth)|thirtieth|thirty[ -]first)"
    private static let month = "(?:of (?:the|each|every) month|each month|every month)"
    private static let odd = "\\b(?:every (?:other|second|third) (?:\(day)|day|week|month)|every (?:\\d+|two|three|four|five|six|ten|fifteen|twenty|thirty) (?:minutes|hours|days|weeks|months)|every (?:hour|minute|half hour)|once an hour|hourly|fortnightly|every fortnight)\\b"

    private static let days: String = {
        let list = "\(day)s?(?:(?:,| and|, and)(?: (?:every|on|each))? \(day)s?)*"
        return "(?:"
            + ["(?:on )?(?:the )?last day \(month)", "(?:at |by )?(?:the )?(?:end|start|beginning) \(month)", "(?:at )?month[ -]end", "(?:on )?(?:the |every )?\(rank) \(day) \(month)",
               "(?:on )?(?:the |every )\(nth)(?: day)? \(month)", "(?:every|each) month(?:,? on the \(nth))?", "monthly(?:,? on the \(nth))?", "once a (?:month|week|day)",
               "(?:(?:every|each) week|weekly)(?:,? on (?:a )?\(day)s?)?", "(?:on )?(?:every |each )?(?:week|work|working )days?(?: \(part))?", "(?:from )?monday (?:to|through) friday", "during the week",
               "(?:(?:on|at|every|each)(?: the)? )?week-?ends?", "(?:every|each)(?: single)? day(?:,? (?:at|around) (?:lunchtime|noon|midday))?", "daily", "(?:every|each)(?: single)? \(part)", "in the (?:mornings|afternoons|evenings)", "(?:at|on) (?:nights|lunchtimes|evenings)",
               "(?:every|each)(?: single)? \(list)(?: \(part))?", "(?:on )?\(day)s(?:(?:,| and|, and)(?: on)? \(day)s)*(?: \(part))?"].joined(separator: "|")
            + ")"
    }()
    private static let time = "(?:(?:at|around|about|by|from) (?:about |around )?\(W.hour)|\(W.clock))"

    static func englishRead(_ request: String, now: Date, calendar: Calendar) -> Change? {
        let text = W.cut("^\\W*(?:(?:from now on|going forward|starting now|starting today|from today)[ ,:]+)+", W.bare(options(request)), with: "")
        if let change = englishKept(text, now: now, calendar: calendar) { return change }
        guard let found = englishMoment(text, now: now, calendar: calendar) else {
            guard let hit = W.ranges(odd, text).first?[0], hit.lowerBound == text.startIndex || hit.upperBound == text.endIndex else { return nil }
            return isEnglishOrder(W.tidy(text.replacingCharacters(in: hit, with: " "))) && !isEnglishElsewhere(text) ? .unsupported : nil
        }
        guard !isEnglishElsewhere(text), isEnglishOrder(found.what), found.isFirst || !carriesEnglishText(found.what) else { return nil }
        let what = W.tidy(W.cut(",? *(?:and )?(?:without (?:asking(?: me)?|checking(?: with me)?)|don't ask(?: me)?|no need to ask(?: me)?)(?: first| again)?$", found.what, with: ""))
        guard !what.isEmpty, what.count <= 300 else { return nil }
        return .add(Routine(what: what, days: found.days, hour: found.hour, minute: found.minute, asks: what == W.tidy(found.what), made: now))
    }

    private static func isEnglishElsewhere(_ text: String) -> Bool {
        W.has("\\bremind(?: me| us)\\b|\\breminders?\\b|\\bwake me\\b|\\balarms?\\b|\\bdon't let me forget\\b", text)
            || W.has("\\b(?:put|add|create|book|schedule|set up|block|make|pencil|plan|arrange|enter|jot)\\b.*\\b(?:appointments?|meetings?|events?|calendar|diary|classe?s?|lessons?|sessions?|birthdays?|practice|training)\\b", text)
    }

    private static func isEnglishOrder(_ what: String) -> Bool {
        guard !what.isEmpty, !W.has("\\?$", what), !ToolPick.onlyAsks(what) else { return false }
        if W.has("^(?:i(?:'d| would) like you to|i want you to|you (?:should|can|could)) ", what) { return true }
        guard let first = French.plain(what).first else { return false }
        return !["i", "it", "he", "she", "we", "they", "you", "my", "the", "a", "an", "this", "that", "there", "is", "are", "was", "were", "do", "does", "did", "always", "never", "no", "yes", "not", "in", "on", "at", "for", "with", "because", "if", "when", "and", "or", "but", "his", "her", "their", "our", "your", "every", "each", "what", "who", "how", "where", "why", "which"].contains(first)
            && first.count > 1 && !W.has("^\\p{L}+(?:'s|s) (?:is|are|on|at|closed|open)\\b", what) && Tongue.of(what + " the") == .english
    }

    private static func carriesEnglishText(_ what: String) -> Bool {
        W.has("^(?:write|draft|note|jot|type|reply|answer|respond|tell|ask|let|message|text|translate|search|look up|look for|google|find|correct|sign|explain|say|check (?:if|whether))\\b", what)
            || W.has("^(?:send|email|e-mail)\\b.*(?:\\bthat\\b|:|\u{201C}|\"|\\bsaying\\b|\\bto say\\b|\\btelling\\b)", what)
    }

    private static func englishMoment(_ text: String, now: Date, calendar: Calendar) -> (what: String, days: Days, hour: Int, minute: Int, isFirst: Bool)? {
        let whole = "(?<![\\p{L}\\p{N}'])(?:\(time),? (?:on )?)?\(days)(?:,? \(time))?(?![\\p{L}\\p{N}'])"
        let hits = W.ranges(whole, text).compactMap { $0[0] }
        guard let hit = hits.first(where: { text[..<$0.lowerBound].allSatisfy { !$0.isLetter } }) ?? hits.last(where: { W.has("^\\W*(?:please|thanks|(?:and )?(?:without (?:asking|checking).*|don't ask.*|no need to ask.*))?\\W*$", String(text[$0.upperBound...])) }) else { return nil }
        let isFirst = text[..<hit.lowerBound].allSatisfy { !$0.isLetter }, when = String(text[hit])
        guard let days = englishDays(when, now: now, calendar: calendar) else { return nil }
        var what = W.tidy(isFirst ? String(text[hit.upperBound...]) : text[..<hit.lowerBound] + " " + text[hit.upperBound...])
        var said = W.ranges(time, W.cut("(?:the |every )\(nth)(?: day)? \(month)|month,? on the \(nth)", when)).compactMap { $0[0] }.isEmpty ? nil : W.first(time, W.cut("(?:the |every )\(nth)(?: day)? \(month)|month,? on the \(nth)", when))?[0]
        // "Every Monday, tidy my downloads at 9".
        if said == nil, let end = W.ranges(",? ?(?:at|around|about|by) (?:about |around )?\(W.hour)$", what).first?[0], !W.has("\\b(?:timer|until|between)\\b", what) {
            said = String(what[end])
            what = W.tidy(String(what[..<end.lowerBound]))
        }
        what = W.cut("^(?:and |then |,|:)+\\s*", what, with: "")
        let late = W.has("evening|night", when), noon = W.has("lunchtime|midday|noon(?!s?.*\\d)", when) && !W.has("afternoon", when)
        var hour = W.has("evening", when) ? 18 : W.has("night", when) ? 21 : W.has("afternoon", when) ? 14 : noon ? 12 : 9, minute = 0
        if let said, let clock = W.time(W.cut("^(?:at|around|about|by|from) (?:about |around )?", said, with: "")) {
            (hour, minute) = (clock.hour, clock.minute)
            // Nobody has their files sorted at five in the morning without saying so.
            if !clock.isSure, !W.has("morning", when), hour > 0, hour < 7 || late && hour < 12 || W.has("afternoon", when) && hour < 12 { hour += 12 }
        }
        return (what, days, hour, minute, isFirst)
    }

    private static func englishDays(_ when: String, now: Date, calendar: Calendar) -> Days? {
        let said = when.lowercased(), names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        let list = W.ranges(day, said).compactMap { $0[0] }.compactMap { names.firstIndex(of: String(said[$0])).map { $0 + 1 } }
        if W.has("last day|\\bend \(month)|month[ -]end", said) { return .monthly(0) }
        if W.has("\\b(?:start|beginning) \(month)", said) { return .monthly(1) }
        if let hit = W.first("(\(rank)) \(day) \(month)", said), let first = list.first {
            let ranks = ["last": 0, "first": 1, "1st": 1, "second": 2, "2nd": 2, "third": 3, "3rd": 3, "fourth": 4, "4th": 4]
            return ranks[hit[1] ?? ""].map { .monthlyWeekday($0, first) }
        }
        if W.has("\\bmonth(?:ly)?\\b", said) {
            guard let hit = W.first("(\(nth))(?: day)? \(month)", said)?[1] ?? W.first("month(?:ly)?,? on the (\(nth))", said)?[1] else { return .monthly(calendar.component(.day, from: now)) }
            return ordinal(hit).flatMap { (1...31).contains($0) ? .monthly($0) : nil }
        }
        if W.has("monday (?:to|through) friday|(?:week|work|working )days?\\b|during the week", said) { return .workdays }
        if W.has("week-?end", said) { return .weekend }
        if !list.isEmpty { return .weekly(Array(Set(list)).sorted()) }
        if W.has("\\bweek(?:ly)?\\b", said) { return .weekly([calendar.component(.weekday, from: now)]) }
        return .daily
    }

    private static func ordinal(_ said: String) -> Int? {
        if let digits = Int(said.prefix { $0.isNumber }) { return digits }
        let units = ["first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6, "seventh": 7, "eighth": 8, "ninth": 9, "tenth": 10, "eleventh": 11, "twelfth": 12, "thirteenth": 13, "fourteenth": 14, "fifteenth": 15, "sixteenth": 16, "seventeenth": 17, "eighteenth": 18, "nineteenth": 19, "twentieth": 20, "thirtieth": 30]
        let words = said.lowercased().split { $0 == " " || $0 == "-" }.map(String.init)
        if words.count == 2, let unit = units[words[1]] { return (words[0] == "thirty" ? 30 : 20) + unit }
        return words.first.flatMap { units[$0] }
    }

    private static func englishKept(_ text: String, now: Date, calendar: Calendar) -> Change? {
        if W.whole("(?:what(?:'s| is| are|'re)|show(?: me)?|list|tell me|read(?: me)?(?: out)?|do i have) (?:all )?(?:of )?(?:my|the|any) routines? ?\\??|what routines (?:do i have|have i got)(?: set up)? ?\\??", text) != nil { return .list }
        let which = "(?:all (?:of )?)?(?:my|the|that|this) (?:(.+?) )?routines?(?: (?:about|for|on|of|to|that) (?:the |my )?(.+?))?"
        if let hit = W.whole("(?:forget|delete|remove|cancel|drop|clear|stop|scrap|switch off|turn off|get rid of) \(which)", text) {
            return .remove(hit[1] ?? hit[2] ?? (W.has("\\broutines\\b", text) ? "" : "?"))
        }
        if let hit = W.whole("(?:stop|quit) (\\p{L}+ing .+)", text)?[1], let old = englishMoment(hit, now: now, calendar: calendar) { return .remove(old.what) }
        if let hit = W.whole("(?:run|start|do|launch|play|kick off) (?:my|the|that) (?:(.+?) )?routine(?: (?:about|for|on|of) (?:the |my )?(.+?))?(?: now| right now| straight away)?", text) { return .start(hit[1] ?? hit[2] ?? "?") }
        if let hit = W.whole("(?:move|change|shift|switch|put|set|push(?: back)?|bring forward) (?:my|the|that) (?:(.+?) )?routine(?: (?:about|for|of) (?:the |my )?(.+?))?(?: back| forward)? (?:to|for|on|at) (.+)", text), let to = hit[3] {
            let full = W.has("^\(day)\\b", to) ? "every " + to : W.has("^\(nth) \(month)", to) ? "the " + to : to
            let new = W.first(days, full).flatMap { $0[0] }.flatMap { englishDays($0, now: now, calendar: calendar) }
            let clock = W.first(W.hour, W.cut("\(nth)(?: day)? \(month)", to)).flatMap { $0[0] }.flatMap { W.time($0) }
            guard new != nil || clock != nil else { return nil }
            let hour = clock.map { !$0.isSure && $0.hour > 0 && $0.hour < 7 ? $0.hour + 12 : $0.hour }
            return .move(hit[1] ?? hit[2] ?? "?", days: new, hour: hour, minute: clock?.minute ?? 0)
        }
        return nil
    }

    var englishWhen: String {
        let names = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
        let shown = hour % 12 == 0 ? 12 : hour % 12
        let time = "at \(shown)" + (minute == 0 ? "" : String(format: ":%02d", minute)) + (hour < 12 ? " am" : " pm")
        func nth(_ day: Int) -> String { "\(day)" + ((11...13).contains(day) ? "th" : [1: "st", 2: "nd", 3: "rd"][day % 10] ?? "th") }
        switch days {
        case .daily: return "every day \(time)"
        case .workdays: return "Monday to Friday \(time)"
        case .weekend: return "at weekends \(time)"
        case .weekly(let list):
            let days = list.sorted { ($0 + 5) % 7 < ($1 + 5) % 7 }.map { names[$0 - 1] }
            return "every " + (days.count > 1 ? days.dropLast().joined(separator: ", ") + " and " + days.last! : days.first ?? "day") + " \(time)"
        case .monthly(0): return "on the last day of the month \(time)"
        case .monthly(let day): return "on the \(nth(day)) of each month \(time)"
        case .monthlyWeekday(let rank, let day): return "on the \(["last", "first", "second", "third", "fourth"][min(rank, 4)]) \(names[day - 1]) of the month \(time)"
        }
    }
}
