import Foundation
import NaturalLanguage

extension Tongue {
    /// The language of a text somebody works on, which need not be that of the
    /// request; "Drinks are at 7 pm" is too short to say, and goes with it.
    static func written(_ text: String) -> Tongue {
        guard French.plain(text).count > 2 else { return current }
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [.french, .english]
        recognizer.languageHints = current == .french ? [.french: 0.7, .english: 0.3] : [.french: 0.3, .english: 0.7]
        recognizer.processString(text)
        return recognizer.dominantLanguage.map { $0 == .french ? .french : .english } ?? current
    }
}

/// The English of `French.readings` and `French.typed`: the command inside what
/// is said around it, and the words that are to be typed as they are.
extension English {
    private typealias W = Wording

    private static let around = "(?:(?:actually|finally|in the end|no|nope|wait|hang on|hold on|oh|ah|oops|whoops|damn|darn|shoot|bother|argh|ugh|right|well|so|okay|ok|and|then|but|anyway|by the way|hmm+|um+|uh+|er+|rather|instead|you know what|tell you what|come on|go on|i was wondering(?: if)?|i was thinking|i'd rather|i would rather|i'd prefer(?: to)?|i'd like(?: you)?(?: to)?|i would like(?: you)?(?: to)?|i want(?: you)?(?: to)?|i need(?: you)?(?: to)?|it would be (?:good|nice|great)(?: to| if you could)?|keep (?:the|this) page and|leave (?:the|this) page and)[ ,]+)+"

    private static func bare(_ part: String) -> String {
        var rest = part.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;!?"))
        while true {
            let before = rest
            rest = withoutPoliteEnding(withoutPoliteOpening(W.cut("^\(around)", rest, with: "")))
            if rest == before || rest.isEmpty { return W.cut(" (?:instead|as well|real quick|quickly|if you (?:can|could|don't mind))$", rest, with: "") }
        }
    }

    /// "I've got a talk on dinosaurs" is about dinosaurs, "I've lost my licence" about the licence.
    private static func topic(_ part: String) -> String? {
        var text = bare(part)
        if let hit = W.whole("(?:my|i|i'm|i've|we|we're|he|she|there's|it's|it is)\\b.* (?:on|about|called) (.+)", text)?[1] { text = hit }
        if let hit = W.whole("(?:i|we)(?:'ve| have)? (?:got|lost|forgotten|had|have|heard about|heard of|need|fancy|miss|love|like) (.+)|(?:there's|there is|it's|it is|that's) (.+)", text) { text = hit[1] ?? hit[2] ?? text }
        text = W.cut("^(?:the|an?|my|our|this|that|some) ", text, with: "")
        let words = French.plain(text)
        return (1...8).contains(words.count) && Relay.englishOrder(text) == nil && !["i", "you", "we", "he", "she", "it", "they", "that"].contains(words[0]) ? text : nil
    }

    static func readings(_ task: String) -> [String] {
        let parts = W.cut("[,;.!?]+(?=\\s|$)", task.replacingOccurrences(of: "\u{2019}", with: "'"), with: "\u{1}").split(separator: "\u{1}").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let end = parts.last, parts.count <= 6 else { return [] }
        // Taken back: nothing of it is to be done.
        if W.whole("(?:no|nope|wait|no wait|never ?mind|forget (?:it|that)|leave it|scrap that|scratch that|don't bother|drop it|nothing|stop|cancel that)(?: actually| then| thanks)?", end) != nil { return [] }
        var found: [String] = []
        func add(_ reading: String?) {
            guard let reading, French.plain(reading) != French.plain(task), !found.contains(reading) else { return }
            found.append(reading)
        }
        for index in parts.indices.dropFirst() {
            let said = bare(parts[index])
            guard let topic = topic(parts[index - 1]) else { continue }
            if let page = W.whole("(?:(?:go to|get|see|read|open|show|bring up|pull up|find)(?: me)? )?(?:his|her|their|its|the) (wikipedia )?(?:page|entry|article)(?: on wikipedia)?", said) {
                add(page[1] == nil && !W.has("wikipedia", said) ? "va sur la page de \(topic)" : "va sur la page Wikipédia de \(topic)")
            } else if let place = W.whole("(?:look|search|check|find|see)(?: (?:for )?(?:it|that|them|him|her))?(?: up)? on (.+)", said)?[1], KnownSite.named(French.plain(place).joined(separator: " ")) != nil || siteAddress(place) != nil {
                add("cherche \(topic) sur \(place)")
            } else if W.whole("(?:look|search|find|google)(?: (?:for )?(?:it|that|them|him|her))(?: up)?(?: for me)?", said) != nil {
                add("cherche \(topic)")
            } else if W.whole("(?:(?:is there|have you got|do you have|got|find me|show me) )?(?:anything|something|any videos?|a video|some videos|an article|a page) (?:on|about) (?:it|that|them|him|her|this)", said) != nil {
                add(W.has("video", said) ? "cherche \(topic) sur youtube" : "cherche \(topic) sur internet")
            }
        }
        // The command by itself; the last one said counts first.
        for part in parts.reversed() {
            let said = bare(part), words = French.plain(said)
            guard !words.isEmpty else { continue }
            if parts.count > 1, words.count <= 3, AppIndex.shared.named(said) != nil { add("open \(said)") }
            if Relay.englishOrder(said) != nil || W.has("^(?:the )?(?:first|second|third|fourth|fifth|last|next|previous)\\b", said) { add(said) }
            if W.whole("note|write|type|write (?:this|that)(?: down)?|note (?:this|that)(?: down)?|take this down", said) != nil, let after = parts.firstIndex(of: part).map({ parts.dropFirst($0 + 1) }), !after.isEmpty {
                found.insert("type \(after.joined(separator: ", "))", at: 0)
            }
        }
        return found
    }

    /// "Write happy birthday mum": the words themselves, not a thing to write
    /// ("write a poem") nor a place to write in.
    static func typed(_ task: String) -> String? {
        let text = withoutPoliteEnding(withoutPoliteOpening(task))
        if let given = W.ranges("^(?:write|type|add|put|insert|note)(?: in| down)? (?:the (?:text|words?|sentence|phrase)|this (?:text|sentence)|the following)(?: text)?:? (.+)$", text).first?[1].map({ String(text[$0]) }), !W.has("^(?:in|on|to|bigger|smaller|bold|here|of|from|at)\\b", given) { return given }
        guard let range = W.ranges("^(?:write|type)(?: in| down| out)?:? (.+)$", text).first?[1] else { return nil }
        let given = String(text[range])
        guard !W.has("^(?:an?|the|my|your|our|his|her|their|some|to|on|in|it|this|that|these|those|them|him|back|about|down|up|out|me|us|something|what|how|another|two|three)\\b|^\\S+$", given) || given.first?.isUppercase == true && !W.has("^(?:An?|The|My|To|On|In|It|This|That|Me|Back)\\b", given),
            !W.has("\\b(?:e-?mail|letter|message|reply|note|poem|essay|review|comment) (?:to|for|about|saying)\\b| (?:in|into|on|under) (?:the |my |this )[^,.]*\\b(?:field|box|bar|note|document|page|cell|title|subject|body|search|message|screen|calendar|reminders?)$", given) else { return nil }
        return given.trimmingCharacters(in: CharacterSet(charactersIn: " \"\u{201C}\u{201D}"))
    }
}
