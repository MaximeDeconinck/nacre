import Foundation

// ---------------------------------------------------------------------------
// Wording: what the English rules share to read a sentence
//
// Patterns that say which part of the request is what, English numbers in
// words, and how a day or an hour is said: "half past four", "the 18th of
// June at 7 pm", "every Sunday evening".
// ---------------------------------------------------------------------------

enum Wording {
    private static let options: NSRegularExpression.Options = [.caseInsensitive]
    private static let lock = NSLock()
    nonisolated(unsafe) private static var known: [String: NSRegularExpression] = [:]

    /// The same few patterns are asked for again at every request.
    private static func regex(_ pattern: String) -> NSRegularExpression? {
        lock.withLock {
            if let one = known[pattern] { return one }
            let one = try? NSRegularExpression(pattern: pattern, options: options)
            assert(one != nil, "not a pattern: \(pattern)")
            known[pattern] = one
            return one
        }
    }
    static func ranges(_ pattern: String, _ text: String) -> [[Range<String.Index>?]] {
        regex(pattern)?.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text) }
        } ?? []
    }
    static func has(_ pattern: String, _ text: String) -> Bool { regex(pattern)?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil }
    static func cut(_ pattern: String, _ text: String, with new: String = " ") -> String {
        regex(pattern)?.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: new) ?? text
    }
    /// What the groups of the first match hold, the whole match first.
    static func first(_ pattern: String, _ text: String) -> [String?]? {
        ranges(pattern, text).first.map { $0.map { $0.map { tidy(String(text[$0])) } } }
    }
    /// The same for a pattern that has to fit all of the request.
    static func whole(_ pattern: String, _ text: String) -> [String?]? { first("^(?:\(pattern))$", text) }
    static func tidy(_ text: String) -> String {
        cut("\\s+", text).trimmingCharacters(in: CharacterSet(charactersIn: " ,;:.\"\u{201C}\u{201D}\u{A0}\u{202F}"))
    }

    // MARK: Before and after the request

    private static let lead = "(?:um+|uh+|er+|erm+|ok(?:ay)?|right|alright|so|hey(?: nacre| survole)?|hi(?: nacre| survole)?|hello|nacre|survole|please|well|oh|now|just|quickly|go ahead and|(?:can|could|would|will) (?:you|we)(?: please)?|would you mind|(?:i|we)(?:'d| would) (?:like|love)(?: you)? to|(?:i|we) (?:want|need|have|wanna|gotta)(?: you)?(?: to)?(?= (?!a |an |the |some |my |it |this )\\S)|(?:i|we) wanna|let's|lets|let us|help me(?: to)?|can i|could i|may i|i'll have you|be a dear and|do me a favou?r and)"
    /// "Hey, could you please …" down to the order.
    static func bare(_ request: String) -> String {
        var text = request.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: .whitespacesAndNewlines)
        while true {
            let next = cut("^\\W*\(lead)(?:[ ,]+)(?=\\S)", text, with: "")
            if next == text { break }
            text = next
        }
        return cut("[ ,]*\\b(?:please|if you can|if you could|would you|will you)\\s*[.!?]*\\s*$", text, with: "")
    }

    // MARK: Numbers

    private static let ones = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
    private static let tens = ["twenty": 20, "thirty": 30, "forty": 40, "fourty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90]
    static let numberWord = "(?:" + (ones + tens.keys + ["hundred", "thousand", "million", "dozen"]).joined(separator: "|") + ")"

    /// "Twenty-five", "a hundred and ten", "two and a half", "1,250.50".
    static func number(_ said: String) -> Double? {
        let text = said.lowercased().replacingOccurrences(of: "-", with: " ").trimmingCharacters(in: .whitespaces)
        if let value = Double(text.replacingOccurrences(of: "(?<=\\d),(?=\\d{3}\\b)", with: "", options: .regularExpression)) { return value }
        if ["half", "a half", "half a", "half an"].contains(text) { return 0.5 }
        if ["a", "an", "a single"].contains(text) { return 1 }
        if let half = whole("(.+) and a half", text)?[1] { return number(half).map { $0 + 0.5 } }
        if let half = whole("(.+) and (?:a|three) quarters?", text)?[1] { return number(half).map { $0 + (text.contains("three quarters") ? 0.75 : 0.25) } }
        if let point = whole("(.+) point ([a-z0-9 ]+)", text), let before = number(point[1] ?? "") {
            let digits = (point[2] ?? "").split(separator: " ").compactMap { number(String($0)) }
            guard !digits.isEmpty else { return nil }
            return Double("\(Int(before)).\(digits.map { String(Int($0)) }.joined())")
        }
        var total = 0.0, part = 0.0, seen = false
        for word in text.split(separator: " ").map(String.init) {
            if let value = ones.firstIndex(of: word) { part += Double(value) } else if let value = tens[word] { part += Double(value) } else if let value = Double(word) { part += value } else {
                switch word {
                case "hundred": part = max(part, 1) * 100
                case "dozen": part = max(part, 1) * 12
                case "thousand", "million":
                    total += max(part, 1) * (word == "thousand" ? 1_000 : 1_000_000)
                    part = 0
                case "and", "a", "couple", "of": if word == "couple" { part += 2 }; continue
                default: return nil
                }
            }
            seen = true
        }
        return seen || text.contains("couple") ? total + part : nil
    }

    /// Numbers in words written in digits: "set it to fifty percent". "One"
    /// alone is a pronoun as often as a number.
    static func withDigits(_ text: String) -> String {
        let one = "(?:\(numberWord))", many = "\\b(?:an? (?=(?:hundred|thousand|million|dozen)\\b))?\(one)(?:(?:[ -]| and (?=\(one)))\(one))*\\b"
        var out = text
        for hit in ranges(many, text).reversed() {
            guard let range = hit[0], let value = number(String(text[range])), text[range].lowercased() != "one" else { continue }
            // "Two five" is two numbers, not seven.
            let words = text[range].lowercased().split { $0 == " " || $0 == "-" }.filter { $0 != "and" }
            let isRun = words.count > 1 && !words.contains { ["hundred", "thousand", "million", "dozen"].contains($0) } && !(words.count == 2 && tens[String(words[0])] != nil && (ones.firstIndex(of: String(words[1])) ?? 99) < 10)
            out.replaceSubrange(range, with: isRun ? words.compactMap { number(String($0)).map(shown) }.joined(separator: " ") : shown(value))
        }
        return out
    }
    private static func shown(_ value: Double) -> String { value == value.rounded() ? String(Int(value)) : String(value) }

    // MARK: Days and hours

    static let weekday = "(?:(?:mon|tues|wednes|thurs|fri|satur|sun)day)s?"
    static let month = "(?:january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|jun|jul|aug|sept?|oct|nov|dec)\\.?"
    private static let ordinal = "(?:first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|eleventh|twelfth|(?:thir|four|fif|six|seven|eigh|nine)teenth|twentieth|twenty[ -](?:first|second|third|fourth|fifth|sixth|seventh|eighth|ninth)|thirtieth|thirty[ -]first|\\d{1,2}(?:st|nd|rd|th))"
    private static let small = "(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)"
    private static let part = "(?:morning|afternoon|evening|night|lunchtime|lunch|noon|midday|midnight)"
    private static let half = "(?: ?(?:a\\.?m\\b\\.?|p\\.?m\\b\\.?)| o'?clock)"
    private static let when = "(?: in the (?:morning|afternoon|evening)| at night| sharp)?"
    /// "3 pm", "14:30", "half past four": an hour whatever is around it.
    static let clock = "(?:noon|midday|midnight|(?:half|a quarter|quarter|ten|twenty(?:[ -]five)?|five|5|10|20|25|\\d{1,2}(?= minutes))(?: minutes)? (?:past|to|after|before) (?:\(small)|\\d{1,2})\(half)?\(when)|(?:\\d{1,2}[:.]\\d{2}|(?:\\d{1,2}|\(small)) (?:fifteen|thirty|forty[ -]five))\(half)?\(when)|half (?:\(small)|\\d{1,2})\\b\(when)|(?:\\d{1,2}|\(small))\(half)\(when))"
    /// One that needs "at" or a day before it: "at 9", "tomorrow at six".
    static let hour = "(?:\(clock)|(?:\\d{1,2}|\(small))(?![\\d.,:]*\\d| (?:minutes?|hours?|days?|weeks?|months?|people|percent|euros?|dollars?|pounds?))\\b\(when))"
    static let length = "(?:half an hour|an hour and a half|(?:an?|\\d+(?:\\.\\d+)?|(?:a couple of|a few|\(numberWord))(?:[ -]\(numberWord))?(?: and a half)?) (?:seconds?|minutes?|mins?|hours?|hrs?|days?|weeks?|fortnights?|months?|years?))"
    private static let date = "(?:(?:the )?\(ordinal)(?: (?:of )?\(month)(?:,? \\d{4})?| of (?:the|next|this) month)?|\\d{1,2} \(month)(?:,? \\d{4})?|\(month) (?:the )?(?:\(ordinal)|\\d{1,2})(?!\\d)(?:,? \\d{4})?)"
    private static let day = "(?:the day after tomorrow|(?:today|tomorrow|tonight|yesterday)(?: \(part))?|(?:this|next|last|every|each) (?:\(weekday)|\(part)|day|week|weekend|month|year)(?: \(part))?|(?:early )?(?:in )?the (?:morning|afternoon|evening)|\(weekday)(?:,? \(part))?|(?:every ?day|daily|weekly|monthly|weekdays|weekends)|the (?:end|beginning|start) of (?:the|next|this) (?:week|month|year)|(?:this|the) weekend)"
    private static let into = "(?:at|on|by|before|after|around|about|from|until|till|starting|due)"

    /// A moment as people say it, all its parts together.
    static let moment: String = {
        let days = "(?:(?:\(into) )?(?:\(day)|\(date))(?:,? \(date))?(?: (?:to|until|till|through|and) (?:\(day)|\(date)))?|in (?:the next )?\(length)(?:'s? time)?|all day(?: long)?)"
        let hours = "(?:(?:at|by|before|after|around|about|until|till|from|between) (?:about |around )?\(hour)(?: (?:to|until|till|and|-) \(hour))?|\(clock)(?: (?:to|until|till|-) \(hour))?)"
        return "(?:\(days)(?:[ ,]+(?:\(days)|\(hours)|\(hour)))*|\(hours)(?:[ ,]+(?:\(days)|\(hours)))*)"
    }()

    /// The longest moment in the text.
    static func moment(in text: String) -> Range<String.Index>? {
        ranges("(?<![\\p{L}\\p{N}'])\(moment)(?![\\p{L}\\p{N}])", text).compactMap { $0[0] }.max { text[$0].count < text[$1].count }
    }

    /// Hours and minutes in "half past four", "7.30 pm", "noon". `isPast`:
    /// an hour nobody named the half of is the next one to come.
    static func time(_ said: String) -> (hour: Int, minute: Int, isSure: Bool)? {
        let text = cut("(?<=\\d)(?=[ap]m\\b)", said.lowercased().replacingOccurrences(of: ".m.", with: "m").replacingOccurrences(of: ".m", with: "m"))
        if text.contains("noon") && !text.contains("afternoon") || text.contains("midday") { return (12, 0, true) }
        if text.contains("midnight") { return (0, 0, true) }
        let one = "(\\d{1,2}|\(small))"
        func value(_ word: String?) -> Int? { word.flatMap { number($0) }.map { Int($0) } }
        var hour: Int?, minute = 0
        if let hit = first("(half|quarter|ten|twenty[ -]five|twenty|five|5|10|20|25|\\d{1,2}(?= minutes))(?: minutes)? (past|after|to|before) \(one)", text), let base = value(hit[3]) {
            let shift = hit[1] == "half" ? 30 : hit[1] == "quarter" ? 15 : value(hit[1]) ?? 0
            let back = ["to", "before"].contains(hit[2] ?? "")
            (hour, minute) = back ? (base == 0 ? 23 : base - 1, 60 - shift) : (base, shift)
        } else if let hit = first("(\\d{1,2})[:.](\\d{2})", text) {
            (hour, minute) = (value(hit[1]), value(hit[2]) ?? 0)
        } else if let hit = first("\\bhalf \(one)", text) {
            (hour, minute) = (value(hit[1]), 30)
        } else if let hit = first("\\b\(one) (fifteen|thirty|forty[ -]five)\\b", text) {
            (hour, minute) = (value(hit[1]), value(hit[2]) ?? 0)
        } else if let hit = first("\\b\(one)\\b", text) { hour = value(hit[1]) }
        guard var hour, hour < 24, minute < 60 else { return nil }
        let isLate = has("\\d ?pm\\b|\\bpm\\b|afternoon|evening|at night|tonight", text), isEarly = has("\\d ?am\\b|\\bam\\b|morning", text)
        if isLate, hour < 12 { hour += 12 }
        if isEarly, hour == 12 { hour = 0 }
        return (hour, minute, isLate || isEarly || hour > 12)
    }
}
