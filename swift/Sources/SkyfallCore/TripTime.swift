import Foundation

/// "Je pars à 14 h 20 et j'ai 2 h 55 de route, j'arrive vers quelle heure ?",
/// "je dois être à 9 h à Lyon, j'ai 2 h 10 de train, je pars à quelle heure ?":
/// one hour and one length of time, added or taken away. Left to the models,
/// it hung on how the hours were written.
enum TripTime {
    static func answer(_ task: String) -> String? {
        let isEnglish = Tongue.current == .english
        let said = isEnglish
            ? English.digits(English.plain(task.replacingOccurrences(of: "(?<=\\d)[:.](?=\\d{2})", with: "h", options: .regularExpression)))
            : Daily.withDigits(task)
        let words = isEnglish ? english : french
        guard let hour = first(words.hour, in: said), let at = minutes(hour.groups, isClock: true) else { return nil }
        // What is said around the two times, with a mark where each was.
        let rest = said.replacingCharacters(in: hour.range, with: " | ")
        guard first(words.hour, in: rest) == nil, let length = first(words.length, in: rest), let took = minutes(length.groups, isClock: false), took > 0 else { return nil }
        let left = rest.replacingCharacters(in: length.range, with: " | ")
        guard first(words.length, in: left) == nil else { return nil }
        // "Je pars à |" says which end the hour is, the question asks for the other.
        let before = said[..<hour.range.upperBound]
        let leaves = last(words.leaves, in: before), arrives = last(words.arrives, in: before) ?? last(words.events, in: before)
        guard leaves != nil || arrives != nil else { return nil }
        let isForward = (leaves ?? before.startIndex) > (arrives ?? before.startIndex) || arrives == nil
        let asked = isForward ? words.arrives : words.leaves
        guard left.split(separator: "|").contains(where: { first(words.when, in: String($0)) != nil && first(asked, in: String($0)) != nil }) else { return nil }
        let end = at + (isForward ? took : -took), minute = (end % 1440 + 1440) % 1440
        let other = end >= 1440 ? Tongue.say(", le lendemain", ", the next day") : end < 0 ? Tongue.say(", la veille", ", the day before") : ""
        return Tongue.say("Vers ", "At about ") + clock(minute, half: hour.groups[3]) + other + "."
    }

    private struct Words { var hour, length, leaves, arrives, events, when: String }

    private static let french = Words(
        hour: "\\b(?:a|vers|(?<!\\bai )(?<!\\ben a )pour|des|il est)(?: environ| pile)? (\\d{1,2}) ?(?:h|heures?)(?: ?(?:et )?(\\d{1,2}|quart|demie?))?()\\b(?! (?:de|d) )",
        length: "\\b(?:(\\d{1,2}) ?(?:h|heures?)(?: ?(?:et )?(\\d{1,2}|quart|demie?))?(?: ?(?:min|mn|minutes?))?|()()(\\d{1,3}) ?(?:min|mn|minutes?))\\b",
        leaves: "\\b(?:pars|part|partons|partez|parte|partir|quitte|quitter|decolle|decoller|commence|commencer|demarre|demarrer|debute|me mets|il est)\\b",
        arrives: "\\b(?:arrive|arrives|arriver|arrivera|arriverai|arrivons|arrivee|etre|sois|serai|rentre|rentrer|finis|finit|finir|fini|termine|terminer)\\b",
        events: "\\b(?:rendez vous|rdv|reunion|train|avion|vol)\\b",
        when: "\\b(?:quelle heure|quand)\\b"
    )
    private static let english = Words(
        hour: "\\b(?:at|by|for|around|about|it s|its|it is) (\\d{1,2})(?:h(\\d{2}))? ?(am|pm|a m|p m|o clock)?\\b(?! ?(?:h|hours?|hrs?|min|mins|minutes?|people)\\b)",
        length: "\\b(?:(\\d{1,2}) ?(?:h|hours?|hrs?)(?: ?(?:and )?(?:a )?(\\d{1,2}|half|quarter))?(?: ?(?:min|mins|minutes?))?|()()(\\d{1,3}) ?(?:min|mins|minutes?))\\b",
        leaves: "\\b(?:leave|leaving|left|set off|go|start|starts|starting|take off|takes off|it s|its|it is)\\b",
        arrives: "\\b(?:arrive|arriving|get there|get to|get home|be there|be at|be in|be home|finish|done|over|end|ends)\\b",
        events: "\\b(?:appointment|meeting|train|flight)\\b",
        when: "\\b(?:what time|when)\\b"
    )

    private static func minutes(_ groups: [String?], isClock: Bool) -> Int? {
        if groups.count > 5, let some = groups[5].flatMap(Int.init) { return some }
        guard let hours = groups[1].flatMap(Int.init), !isClock || hours < 25 else { return nil }
        let part = switch groups[2] {
        case "quart", "quarter": 15
        case "demi", "demie", "half": 30
        case let some: some.flatMap(Int.init) ?? 0
        }
        guard part < 60 else { return nil }
        let half = isClock ? groups[3]?.first : nil
        return (half == "p" && hours < 12 ? hours + 12 : half == "a" && hours == 12 ? 0 : hours) * 60 + part
    }

    /// Said back the way it was said: "17 h 15", "5:15 pm", "17:15".
    private static func clock(_ minute: Int, half: String?) -> String {
        let hours = minute / 60, part = String(format: "%02d", minute % 60)
        guard Tongue.current == .english else { return "\(hours) h" + (minute % 60 == 0 ? "" : " \(part)") }
        guard let first = half?.first, "ap".contains(first) else { return "\(hours):\(part)" }
        return "\((hours + 11) % 12 + 1):\(part) \(hours < 12 ? "am" : "pm")"
    }

    private static func first(_ pattern: String, in text: String) -> (range: Range<String.Index>, groups: [String?])? {
        guard let regex = try? NSRegularExpression(pattern: pattern), let hit = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let range = Range(hit.range, in: text) else { return nil }
        return (range, (0..<hit.numberOfRanges).map { Range(hit.range(at: $0), in: text).map { String(text[$0]) } })
    }

    private static func last(_ pattern: String, in text: Substring) -> String.Index? {
        let text = String(text)
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).last.flatMap { Range($0.range, in: text)?.lowerBound }
    }
}
