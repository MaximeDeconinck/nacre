import Foundation

// ---------------------------------------------------------------------------
// English: what the French rules do with words, for a request in English
//
// The commands themselves need nothing here: Grammar.swift knows the plain
// ones and d1 the others. This finds the name in "could you pull up my
// calendar", tells a question from an order, and a fact from the page.
// ---------------------------------------------------------------------------

enum English {
    /// Words of one of the two languages only.
    static let telling: Set<String> = [
        "the", "an", "i", "my", "me", "you", "your", "it", "is", "are", "was", "of", "and", "to", "this", "that", "what", "who", "when", "where", "why", "how", "which", "for", "with",
        "open", "close", "click", "go", "show", "write", "find", "search", "do", "does", "did", "can", "could", "please", "much", "many", "in", "at", "from", "about", "up", "down", "s", "ve", "ll", "re",
    ]

    static func has(_ task: String, _ pattern: String) -> Bool {
        plain(task).range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil
    }
    /// "What's on?" is "what s on".
    static func plain(_ task: String) -> String { French.plain(task).joined(separator: " ") }

    // MARK: Questions

    static let questionWords: Set<String> = ["what", "whats", "which", "who", "whos", "whose", "when", "whens", "where", "wheres", "why", "how", "hows"]

    /// Speech recognition leaves out the question mark.
    static func asks(_ task: String) -> Bool {
        let words = French.plain(task)
        guard words.count >= 3, task.last != "?" else { return false }
        if questionWords.contains(words[0]) { return true }
        // "Can you close it" is an order.
        return ["is", "are", "was", "were", "does", "do", "did", "has", "have", "am"].contains(words[0]) && words[1] != "not" && words[1] != "it"
            || ["is it", "was it", "does it", "did it", "has it"].contains(words.prefix(2).joined(separator: " "))
    }

    /// "How much is it?", "when does it close?": about what is in front.
    static func pointsBack(_ task: String) -> Bool {
        if has(task, "(?:on|in) (?:this|the) (?:page|screen|document|tab|window)"), asks(task) { return true }
        let it = "(?:it|they|he|she|this|that|these|those|this one|that one)"
        let asks = "(?:how much|how many|how long|how old|how far|how big|when|where|why|what time|until when|since when)", verb = "(?:is|are|was|were|does|do|did|will|has|have|can)(?: not| n t)?"
        return plain(task).range(of: "^(?:and |so |ok |okay |well )?\(asks)(?: s| \(verb)) ?\(it)(?: \\p{L}+){0,3}$", options: .regularExpression) != nil
            && !has(task, "rain\\w*|snow\\w*|sunny|cold outside|hot outside|weather")
    }

    /// "Where's the basket?": the thing to point at.
    static func placeWanted(_ task: String) -> String? {
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive], text = withoutPoliteEnding(task).trimmingCharacters(in: CharacterSet(charactersIn: " ?.!"))
        let place = "(?:where(?:['’]s| is| are)|(?:show me|point (?:me )?to|tell me) where|i (?:can['’]?t|cannot|can not|don['’]t) (?:find|see)|whereabouts (?:is|are))"
        guard let lead = text.range(of: "^(?:so |ok |okay |hey )?\(place) (?:the |my |a |an |that |this )?", options: options) else { return nil }
        let name = text[lead.upperBound...].replacingOccurrences(of: " (?:is|are|again|gone|on (?:this|the) (?:page|screen)|here|anymore|any more)$", with: "", options: options)
        // "Where is Marie Curie from", "where are they": a fact, or nothing to look for.
        guard !name.isEmpty, French.plain(name).count <= 6, !has(name, "it|they|he|she|from|born|buried|located|made|held|playing|i|we|you|to|can|do|did|does") else { return nil }
        return name
    }

    /// Only the web can know, whatever is on the screen.
    static func isWorldQuestion(_ task: String) -> Bool {
        guard !has(task, "page|screen|document|text|article|email|mail|message|note|contract|bill|invoice|recipe|list|meeting|here|this|that|these|those|my|our") else { return false }
        return plain(task).range(
            of: "^(?:who (?:won|invented|discovered|wrote|sang|sings|directed|painted|built|plays?|played) .+|what(?: s| is) the (?:capital|population|definition|meaning|currency|time) (?:of|in) .+"
                + "|how do (?:you|i) (?:say|spell|make|cook|get to|remove|clean|fix|boil) .+|what does .+ mean|how long does it take to .+|how (?:much|expensive) (?:is|are|does|do) (?:a|an|some) .+"
                + "|how (?:tall|old|big|high|deep|far|heavy) (?:is|was|are) .+|what(?: s| is) (?:on tv|on the telly|on at the (?:cinema|movies)|the weather) ?.*|is it going to (?:rain|snow).*|will it (?:rain|snow).*)$",
            options: .regularExpression
        ) != nil
    }

    // MARK: Names

    private static let around: Set<String> = [
        "i", "d", "ll", "m", "ve", "s", "re", "we", "you", "me", "us", "my", "our", "your", "to", "a", "an", "the", "some", "any", "this", "that", "these", "those", "of", "on", "in", "at", "for", "from", "about", "into",
        "with", "over", "out", "up", "through", "by", "want", "wanna", "would", "like", "love", "need", "gotta", "got", "gonna", "have", "has", "had", "can", "could", "please", "let", "lets", "go", "going", "get", "getting", "take",
        "bring", "show", "see", "look", "looking", "read", "open", "opening", "launch", "start", "fire", "pull", "find", "search", "searching", "google", "check", "and", "then", "now", "ok", "okay", "so", "well", "um", "uh", "er", "hey", "just",
        "quick", "quickly", "page", "pages", "article", "site", "website", "web", "internet", "app", "application", "program", "folder", "something", "anything", "stuff", "thing", "things", "more", "info", "information", "know",
        "learn", "tell", "give", "switch", "head", "jump", "visit", "there", "is", "are", "it", "be", "wikipedia", "online", "actually", "maybe", "back", "time", "do", "help", "called", "copy", "bit", "browse", "were", "was", "who", "which", "directions", "watch", "play",
    ]
    private static let after: Set<String> = [
        "please", "thanks", "thank", "you", "for", "me", "now", "quickly", "then", "up", "open", "app", "site", "website", "folder", "online", "on", "the", "web", "internet", "google", "wikipedia", "again", "would", "could", "if", "can",
        "will", "real", "quick", "instead", "somewhere", "page", "to", "mate", "ta", "cheers",
    ]
    /// These say what is looked for: "directions to the station" stays whole.
    private static let kept: Set<String> = ["directions", "watch", "play"]

    /// "Could you pull up the Marie Curie page" -> "Marie Curie". A question
    /// keeps its words: a search engine wants them.
    static func subject(_ task: String) -> String? {
        let text = withoutPoliteEnding(withoutPoliteOpening(task)).trimmingCharacters(in: CharacterSet(charactersIn: " .!?,"))
        let all = French.split(text)
        guard !all.isEmpty else { return nil }
        if let start = all.prefix(5).firstIndex(where: { questionWords.contains($0.plain) && $0.plain != "which" }), all.count - start >= 3 {
            return String(text[all[start].range.lowerBound...])
        }
        let isName: (French.Word) -> Bool = { text[$0.range.lowerBound].isUppercase && $0.plain != "i" }
        var words = all[...]
        while let first = words.first, words.count > 1, around.contains(first.plain), !kept.contains(first.plain) || words.count > 2 && words.dropFirst().first?.plain != "to",
            words.startIndex == 0 || !isName(first) { words.removeFirst() }
        while let last = words.last, words.count > 1, after.contains(last.plain), !isName(last) || ["internet", "google", "wikipedia", "web"].contains(last.plain) { words.removeLast() }
        guard let from = words.first, let to = words.last, words.count > 1 || !around.contains(from.plain) else { return nil }
        return String(text[from.range.lowerBound..<to.range.upperBound])
    }

    /// "Put down milk and eggs" -> "milk and eggs".
    static func dictated(_ task: String) -> String? {
        let text = withoutPoliteOpening(task), options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        if let colon = text.range(of: ":") {
            let rest = text[colon.upperBound...].trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { return rest }
        }
        guard let lead = text.range(
            of: "^(?:write|type|put|add|enter|note|jot|insert|fill in|key in|say|answer|reply|respond)(?: (?:down|in|here|there|that|this|the|text|words?|phrase|sentence|line|saying|says?|something like|with|back|out|a|an|note|reply|comment))* ", options: options
        ) else { return nil }
        let rest = text[lead.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: " \"“”"))
        return rest.isEmpty ? nil : rest
    }

    /// The sum in "take 37 off 200", for the calculator the rules have.
    static func sum(_ task: String) -> String? {
        let said = plain(task.replacingOccurrences(of: "(?<=\\d),(?=\\d{3}\\b)", with: "", options: .regularExpression).replacingOccurrences(of: "(?<=\\d)\\.(?=\\d)", with: "point", options: .regularExpression)
            .replacingOccurrences(of: "%", with: " percent ")).replacingOccurrences(of: "(?<=\\d)point(?=\\d)", with: ".", options: .regularExpression)
        let number = "([0-9]+(?:\\.[0-9]+)?)", unit = "(?: (?:dollars?|pounds?|quid|bucks?|euros?|people|minutes?|hours?|kilos?|miles?|kg|km|g))?"
        func find(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: pattern), let match = regex.firstMatch(in: said, range: NSRange(said.startIndex..., in: said)) else { return nil }
            return (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: said).map { String(said[$0]) } }
        }
        for (pattern, write) in [
            ("(?:take|takes?|knock|subtract|deduct)(?: away)? \(number)\(unit) (?:off|from|away from|out of) \(number)", { "\($0[1]) - \($0[0])" }),
            ("\(number)\(unit) (?:minus|less|take away) \(number)", { "\($0[0]) - \($0[1])" }),
            ("(?:add|plus) \(number)\(unit) (?:to|and|with) \(number)", { "\($0[1]) + \($0[0])" }), ("\(number)\(unit) (?:plus|and) \(number)", { "\($0[0]) + \($0[1])" }),
            ("(?:split|divide|share)s? \(number)\(unit) (?:by|between|among|amongst|into|in|with) \(number)", { "\($0[0]) / \($0[1])" }),
            ("\(number)\(unit) (?:divided by|split by|split between|split into|split|over) \(number)", { "\($0[0]) / \($0[1])" }),
            ("multiply \(number)\(unit) by \(number)", { "\($0[0]) * \($0[1])" }), ("\(number)\(unit) (?:times|multiplied by|x) \(number)", { "\($0[0]) * \($0[1])" }),
            ("half (?:of )?\(number)", { "\($0[0]) / 2" }), ("third of \(number)", { "\($0[0]) / 3" }), ("quarter of \(number)", { "\($0[0]) / 4" }),
            ("(?:double|twice) \(number)", { "\($0[0]) * 2" }), ("(?:triple|three times) \(number)", { "\($0[0]) * 3" }),
            ("\(number) ?(?:percent|per cent)(?: \\w+)? (?:of|on|off|tip on) (?:a )?\(number)", { "\($0[0]) % de \($0[1])" }),
        ] as [(String, ([String]) -> String)] {
            if let found = find(pattern), !found.isEmpty { return write(found) }
        }
        return nil
    }

    // MARK: What is not for the web

    /// Paying, sending and the like are never guessed.
    static let bold = "send|empty|delete|remove|erase|quit|buy|pay|purchase|order|submit|share|move|rename|archive|forward|transfer|reset|export|publish|post|shut|restart|accept|confirm|approve|refuse|install|uninstall|cancel|block|sign|book|subscribe|unsubscribe|donate|wipe|bin|trash|discard|format"
    /// "Correct the mistakes" half sounded like taking the last change back.
    static func saysUndo(_ task: String) -> Bool { has(task, "undo|undone|back|oops|whoops|revert|cancel|by mistake|a mistake|wrong|before|didn t mean|didn't mean|not what i") }
    static func mayGuess(_ task: String) -> Bool { !isForSomeoneElse(task) && !has(task, bold) && !has(task, "(?:the|that|this|those) (?:thing|things|stuff|thingy|one) (?:from|of|we|i|you)") && plain(task).range(of: "^(?:and |no |not )*(?:the|that|this) (?:\\w+ ){0,2}ones?$", options: .regularExpression) == nil }

    static func mayLookUp(_ task: String) -> Bool {
        if has(task, "basket|cart|bag|favou?rites|add|tick|untick|check the box|click|press|tap|button|tab|key|field|box|selection|section|form|account|session|my|our|already|keep|forward|send|chuck|bin|trash|skip|stop|leave|book|reserve|sign me") {
            return has(task, "videos?|search|google|internet|online|youtube|recipes?|look up|directions")
        }
        // "Hang on, the phone's ringing" tells something, it asks nothing.
        if plain(task).range(of: "^(?:(?:hang on|hold on|wait|one sec(?:ond)?|just a (?:sec|minute|moment)|oh) )?(?:the|my|our|that|this|it|i|we|he|she|they)(?: \\w+)? (?:s|is|are|m|am|re|ve|have|has|ll|will|just|can t|don t|won t|doesn t)\\b", options: .regularExpression) != nil, !has(task, "wonder\\w*|looking for|need|after|want") { return false }
        return !has(task, "forget it|sick of|get rid|turn it|there will be|there ll be")
    }

    static func isForSomeoneElse(_ task: String) -> Bool {
        plain(task).range(of: "^(?:(?:hey|oh|no|yes|thanks|hi|hello|wait) )?(?:mum|mom|mummy|mommy|dad|daddy|honey|darling|love|babe|sweetie|kids|granny|grandma|grandad|grandpa)\\b", options: .regularExpression) != nil
    }

    static func isAboutThePast(_ task: String) -> Bool {
        !has(task, "undo|redo|delete|erase|copy|paste")
            && has(task, "(?:did|have|had|was|were) (?:i|we) (?:\\w+ )?(?:do|done|doing|open(?:ed)?|look(?:ed|ing)?|search(?:ed|ing)?|ask(?:ed)?|work(?:ed|ing)?|visit(?:ed)?|read(?:ing)?|watch(?:ed|ing)?|use|used|up to|on)|(?:what|everything) i (?:did|ve done|was doing|asked|looked|opened|searched)|my history|recap|my (?:day|morning|afternoon|evening|week)|yesterday")
    }

    static func isAboutAPicture(_ task: String) -> Bool {
        has(task, "pictures?|photos?|images?|drawings?|drawn|graphs?|charts?|curves?|diagrams?|logos?|illustrations?|colou?rs?|screenshots?|posters?|icons?|characters?|animals?|looks? like|what do you see|can you see")
    }
    static func pointsAtTheScreen(_ task: String) -> Bool { has(task, "this|that|these|those|here|screen|showing|shown|displayed") || isAboutAPicture(task) }

    /// Words that carry nothing of what is looked for.
    static let small: Set<String> = around.union(["very", "too", "not", "don", "t", "he", "she", "they", "them", "him", "her", "his", "their", "what", "when", "where", "how", "why", "or", "but", "if", "as", "one", "else", "other", "another", "same", "will", "should", "might", "really"])
}

extension English {
    /// "How much is it in all?", "how much cheaper": a sum to work out.
    static func soundsLikeSum(_ question: String) -> Bool {
        let count = "(?:two|three|four|five|six|seven|eight|nine|ten|both|\\d+)"
        return has(question, "how (?:much|many)|what (?:is|s|would be|will be|does|do|would) (?:the |my |our )?(?:total|price|cost|sum|difference|gap|average|it|that|all|everything)|what (?:is|s) (?:the )?(?:total|average|difference)|(?:and|what about|how about) (?:for|with) \(count)|(?:does|will|would|do) (?:it|that|they|this|all of it|everything) (?:come to|cost|add up to|make)")
            && has(question, "in all|in total|altogether|total|sum|all together|come to|comes to|add up|more than|less than|cheaper|dearer|left(?: over)?|remaining|missing|short|(?:per|a|each|every) (?:person|head|day|month|year|week|night|ticket|seat|piece)|each|apiece|save|saving|gap|difference|discount|average|half|double|(?:for|with|and|if there (?:are|were)) \(count)")
    }
    /// "And with the glasses?" after a price is one more sum.
    static func goesOnCounting(_ question: String, after last: Exchange) -> Bool {
        has(last.question, "how much|price|cost|costs|total|come to|how many") && last.answer.rangeOfCharacter(from: .decimalDigits) != nil
            && question.range(of: "^\\W*(?:and|what about|how about|what if) (?:for|with|without|if|in|on|at|just|only|there)\\b", options: [.regularExpression, .caseInsensitive]) != nil
    }
}
