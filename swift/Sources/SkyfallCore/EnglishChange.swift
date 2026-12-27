import Foundation

// ---------------------------------------------------------------------------
// EnglishChange: "it's Saturday the 16th, change the date", "start with Dear
// Paul", "it's not the café, it's the restaurant", in front of a text
//
// The code writes a day or an hour the way the text does: "Thursday 14 January"
// becomes "Saturday 16 January", "January 14th" becomes "January 16th".
// ---------------------------------------------------------------------------

extension ToolPick {
    private typealias W = Wording

    static func englishMoved(_ request: String, in text: String) -> (old: String, new: String)? {
        guard W.has("\\b(?:mov(?:e|ed|ing)|postpon\\w*|push(?:ed)?|brought|bring|reschedul\\w*|chang\\w*|replac\\w*|make it|instead|rather|actually|shift\\w*|delay\\w*|put (?:it )?(?:back|off|forward)|swap|switch|correct|fix|update)\\b", request) else { return nil }
        return englishMoment(request, in: text)
    }

    private static let hello = "(?:dear|hello|hi|hey|good (?:morning|afternoon|evening)|greetings|to whom it may concern|bonjour|bonsoir|salut|chère?s?|cher)"
    /// "At the top put Dear Paul": the greeting the text has makes way for it.
    static func englishGreeting(_ request: String, in text: String) -> (old: String, new: String)? {
        let said = request.replacingOccurrences(of: "\u{2019}", with: "'"), puts = "(?:put|write|say|use|have|make it|change (?:it|the greeting) to|i'd rather (?:say|have)|i prefer)"
        let first = "(?:at the (?:very )?(?:top|start|beginning)|to (?:start|begin)(?: with)?|for the (?:greeting|start|opening)|instead of (?:hello|hi|hey|dear)(?: \\p{L}+)?|as (?:the|a) greeting)"
        guard let lead = W.ranges("(?:\\b\(first),? \(puts)|\\b\(puts)(?= .*\\b\(first))|\\b(?:start|begin|open)(?: (?:it|the (?:letter|email|message|note)))?(?: off)? (?:with|by saying)|\\b(?:change|replace) (?:the greeting|hello|hi|hey|dear \\p{L}+|hello \\p{L}+|hi \\p{L}+) (?:to|with|by))[ :,\"\u{201C}]+(?=\(hello)\\b)", said).first?[0],
            let end = W.ranges("^\(hello)(?: (?!at |to |instead |rather |for |as |please |and )[\\p{L}'.-]+){0,3}", String(said[lead.upperBound...])).first?[0],
            let old = W.ranges("^\\s*\(hello)\\b[^,\\n.!]{0,40}", text).first?[0] else { return nil }
        let was = text[old].trimmingCharacters(in: .whitespacesAndNewlines), wanted = String(said[lead.upperBound...])[end], new = wanted.prefix(1).uppercased() + wanted.dropFirst()
        // Said again further down, it would change there too.
        guard was != new, text.components(separatedBy: was).count == 2 else { return nil }
        return (was, new)
    }

    // MARK: A day or an hour

    private struct Day { var weekday: String?, number: Int, month: String? }
    private static let number = "(\\d{1,2})(st|nd|rd|th)?"
    /// "Thursday 14 January", "Thursday, January 14th", "the 14th of January", "Thursday the 14th".
    private static let day = "(?<![\\p{L}\\d/])(?:(\(W.weekday)),? (?:the )?)?(?:\(number)(?: of)? (\(W.month))|(\(W.month)) (?:the )?\(number)(?!\\d|[:.]\\d)|(?<=day |day, |the )\(number)(?! ?(?:am|pm|o'clock|people|euros?|pounds?|dollars?|%|£|€|\\$|floor|time|attempt|one|edition|anniversary|birthday|item|line|paragraph|page|row|door|street|st\\b|avenue|ave\\b|place|grade|year|week|century|class|level)|[:.]\\d|\\d))(?![\\p{L}\\d])"

    private static func days(_ text: String) -> [(range: Range<String.Index>, day: Day)] {
        W.ranges(day, text).compactMap { hit in
            func part(_ index: Int) -> String? { hit[index].map { String(text[$0]) } }
            guard let range = hit[0], let number = (part(2) ?? part(6) ?? part(8)).flatMap({ Int($0) }), (1...31).contains(number), part(1) != nil || part(4) != nil || part(5) != nil || part(9) != nil else { return nil }
            return (range, Day(weekday: part(1), number: number, month: part(4) ?? part(5)))
        }
    }
    /// "Noon" stays the word it is.
    private static func hourSaid(hour: (hour: Int, minute: Int, isSure: Bool), in said: String) -> String {
        hour.minute == 0 && [0, 12].contains(hour.hour) ? W.first("\\b(noon|midday|midnight)\\b", said)?[1]?.lowercased() ?? "" : ""
    }
    private static func ending(_ number: Int) -> String { (11...13).contains(number) ? "th" : ["st", "nd", "rd"].indices.contains(number % 10 - 1) ? ["st", "nd", "rd"][number % 10 - 1] : "th" }

    /// The one day or hour of the text makes way for the one that was said.
    static func englishMoment(_ request: String, in text: String) -> (old: String, new: String)? {
        let said = Daily.withOrdinals(W.withDigits(request.replacingOccurrences(of: "\u{2019}", with: "'")))
        let isFrench = Tongue.written(text) == .french
        // The hour that was said: "at six", "half past six", "6:30 pm".
        func hours(_ text: String, _ pattern: String) -> [Range<String.Index>] { W.ranges("(?<![\\p{L}\\d:.])\(pattern)(?![\\p{L}\\d]|[:.]\\d)", text).compactMap { $0[1] ?? $0[0] } }
        // "From 5 to 6": the first one is the old, the last one is what is wanted.
        let loose = "(?:\\b(?:at|to|for|by|until|till|from|make it|it's|say) (\(W.hour))|(\(W.clock)))"
        let wanted = W.ranges(loose, W.cut(day, said, with: " ")).compactMap { $0[1] ?? $0[2] }.map { String(W.cut(day, said, with: " ")[$0]) }
        if let hour = wanted.last, wanted.count == 1 || W.has("\\bfrom\\b|\\bnot (?:at )?\(NSRegularExpression.escapedPattern(for: wanted[0]))", said), let time = W.time(hour) {
            if isFrench {
                let found = "\(time.hour < 8 && !time.isSure ? time.hour + 12 : time.hour) h" + (time.minute > 0 ? String(format: " %02d", time.minute) : "")
                return Tongue.$fixed.withValue(.french) { moment("c'est à \(found)", in: text) }
            }
            let written = hours(text, "(\(W.clock))") + (hours(text, "(\(W.clock))").isEmpty ? W.ranges("\\bat (\(W.hour))", text).compactMap { $0[1] } : [])
            if written.count == 1, let was = W.time(String(text[written[0]])) {
                // The full stop of the sentence is not that of "p.m.".
                let old = W.cut("(?<=[ap]m)\\.$", String(text[written[0]]), with: "")
                // "Make it seven" in front of "6.30 pm" is in the evening too.
                let late = time.isSure ? time.hour >= 12 : was.isSure ? was.hour >= 12 : time.hour >= 12
                let half = W.has("[ap]\\.?m\\b", old), hour = half || !was.isSure && !time.isSure ? (time.hour + 11) % 12 + 1 : late && time.hour < 12 ? time.hour + 12 : time.hour
                let dot = old.contains(".") && W.has("\\d\\.\\d", old) ? "." : ":", minutes = time.minute > 0 || W.has("\\d[:.]\\d", old) ? "\(dot)\(String(format: "%02d", time.minute))" : ""
                let space = W.has("\\d [ap]", old) ? " " : "", mark = old.contains("PM") || old.contains("AM") ? (late ? "PM" : "AM") : old.contains(".m") ? (late ? "p.m." : "a.m.") : late ? "pm" : "am"
                let tail = half ? space + mark : !was.isSure && time.isSure ? " " + mark : ""
                let new = W.has("^(?:noon|midday|midnight)$", hourSaid(hour: time, in: said)) ? hourSaid(hour: time, in: said) : "\(hour)\(minutes)\(tail)"
                return old.lowercased() == new.lowercased() ? nil : (old, new)
            }
        }
        // "The 4th floor, not the 3rd" is no day either.
        guard wanted.isEmpty, !W.has("\\d(?:st|nd|rd|th) (?:floor|time|one|edition|item|line|page|row|door|street|grade|year|week|class|level)\\b", said), let new = days(said).last?.day, days(said).count == 1 || W.has("\\bfrom\\b", said) else { return nil }
        if isFrench {
            let names = ["monday": "lundi", "tuesday": "mardi", "wednesday": "mercredi", "thursday": "jeudi", "friday": "vendredi", "saturday": "samedi", "sunday": "dimanche"], short = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
            let month = new.month.flatMap { name in short.firstIndex(of: String(name.lowercased().prefix(3))) }.map { " " + PaperNames.months[$0] } ?? ""
            return Tongue.$fixed.withValue(.french) { moment("c'est \(new.weekday.flatMap { names[$0.lowercased()] } ?? "le") \(new.number)\(month)", in: text) }
        }
        let dates = days(text)
        guard dates.count == 1, let (range, was) = dates.first else { return nil }
        let old = String(text[range])
        var made = old
        // "The 24th" leaves no "Sunday" that may be wrong.
        if let name = was.weekday {
            if let wanted = new.weekday { made = made.replacingOccurrences(of: name, with: wanted.prefix(1).uppercased() + wanted.dropFirst().lowercased()) } else if new.number != was.number { made = W.cut("^\(name),? (?:the )?", made, with: W.has("^\(name),? the ", made) ? "the " : "") }
        }
        if let month = was.month, let wanted = new.month, month.prefix(3).lowercased() != wanted.prefix(3).lowercased() { made = made.replacingOccurrences(of: month, with: wanted.prefix(1).uppercased() + wanted.dropFirst()) }
        guard let digits = W.ranges("\\d{1,2}(?:st|nd|rd|th)?", made).first?[0] else { return nil }
        made.replaceSubrange(digits, with: "\(new.number)" + (W.has("\\d(?:st|nd|rd|th)", made) ? ending(new.number) : ""))
        return made == old ? nil : (old, made)
    }

    // MARK: Any other words

    static let englishChangeSystem = "You are given a text and what the person wants to change in it. \"before\": the words of the text to replace, copied exactly, with their article. \"after\": what to put in their place, in the words of the request."
    static let englishChangeExamples = [
        ("Text:\nHi Mark, shall we have lunch on Tuesday at the station café.\n\nRequest: it's not the café it's the restaurant", #"{"before":"the station café","after":"the restaurant"}"#),
        ("Text:\nMrs Little, I confirm I will be coming with my husband on 12 June.\n\nRequest: I'm coming with my sister after all", #"{"before":"my husband","after":"my sister"}"#),
        ("Text:\nThe rent is $640 a month, bills included.\n\nRequest: the rent is 655", #"{"before":"$640","after":"$655"}"#),
        ("Text:\nHello Leah, thank you for the book. Love, Max\n\nRequest: her name's Lina not Leah", #"{"before":"Leah","after":"Lina"}"#),
    ]
    static var englishChangeSchema: JSONValue { .object([
        ("type", .string("object")), ("required", .array([.string("before"), .string("after")])), ("additionalProperties", .bool(false)),
        ("properties", .object(["before", "after"].map { ($0, .object([("type", .string("string")), ("maxLength", .int(80))])) })),
    ]) }
    static func englishChange(_ request: String, in text: String, model: any ChoosingModel) throws -> (old: String, new: String)? {
        if let found = englishMoment(request, in: text) { return found }
        guard let line = try model.write("Text:\n\(text.prefix(4_000))\n\nRequest: \(request)", system: englishChangeSystem, examples: englishChangeExamples, most: 80, schema: englishChangeSchema) else { return nil }
        if ProcessInfo.processInfo.environment["CHANGE_RAW"] != nil { print("  raw", line) }
        return englishChange(from: line, request: request, text: text)
    }
    static func englishChange(from line: String, request: String, text: String) -> (old: String, new: String)? {
        func said(_ key: String) -> String { (JSON.parseOptional(line)?.get(key)?.stringValue ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " \"\u{201C}\u{201D}.,")) }
        let old = said("before")
        var new = said("after")
        // "Sign it Camille and Hugo" adds a name, it takes none away.
        if !old.isEmpty, request.range(of: "\(old) and \(new)", options: .caseInsensitive) != nil { new = "\(old) and \(new)" }
        guard !old.isEmpty, !new.isEmpty, old != new, text.contains(old) else { return nil }
        // "655" in the money of the text, "Sixty people" in digits.
        let own = French.plain(request) + French.plain(W.withDigits(request)), known = Set(own + French.plain(old))
        guard French.plain(new).allSatisfy(known.contains), French.plain(new).contains(where: { own.contains($0) && !French.plain(old).contains($0) }) else { return nil }
        return (old, new)
    }

    static func englishMayPress(_ element: Element) -> Bool {
        element.role == "AXButton" && W.has("\\b(?:weeks?|months?|days?|years?|today|details?|learn more|earlier|later|expand|open)\\b", element.label)
    }
}
