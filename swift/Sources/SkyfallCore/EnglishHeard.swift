import Foundation

// ---------------------------------------------------------------------------
// EnglishHeard: what a voice leaves in an English transcript and no one means
//
// "Um, remind me on Monday, no wait, Tuesday, to to call the bank" is "remind
// me on Tuesday to call the bank". The corrections that begin the order again
// ("open Mail, no, Notes") are in Corrections.swift; here one day, hour, sum
// or name takes the place of the one before it, wherever it is said.
// ---------------------------------------------------------------------------

extension Heard {
    private typealias W = Wording
    /// Said twice on purpose.
    private static let twiceOnPurpose: Set<String> = ["very", "really", "so", "that", "had", "no", "bye", "ha", "knock", "night", "yes", "yeah", "many", "far", "again", "blah", "tut", "there", "chop", "cha", "pretty", "much", "in", "is"]
    private static let dictates = "^(?:type|write|enter|jot down|dictate|note)\\b"

    static func englishCleaned(_ text: String) -> String {
        guard !text.contains(where: { "\"\u{201C}\n".contains($0) }) else { return text }
        var result = W.cut("(?:(?<=^)|(?<=[\\s,]))(?:um+|uh+|uhm+|er+m?|erm+|hmm+|mm+)(?:\\s*(?:,|\\.\\.\\.|\u{2026}))?(?:\\s+|(?=[.?!]*$))", text, with: "")
        guard !result.trimmingCharacters(in: CharacterSet(charactersIn: " ,.?!")).isEmpty else { return text }
        let isDictated = W.has(dictates, W.bare(result))
        if !isDictated { result = withoutFloorHolders(result) }
        result = takenBack(sameSoundInEnglish(result))
        var from = result.startIndex
        let twice = "(?<![\\p{L}\\p{N}'’\\-])([\\p{L}'’]+(?: [\\p{L}'’]+)?),? \\1(?![\\p{L}\\p{N}'’\\-])"
        while let hit = W.ranges(twice, String(result[from...])).first, let inAll = hit[0], let inOne = hit[1] {
            let rest = String(result[from...]), base = result.distance(from: result.startIndex, to: from)
            func place(_ index: String.Index) -> String.Index { result.index(result.startIndex, offsetBy: base + rest.distance(from: rest.startIndex, to: index)) }
            let all = place(inAll.lowerBound)..<place(inAll.upperBound), one = String(rest[inOne]), second = rest[inAll].dropFirst(one.count).drop { " ,".contains($0) }
            // "Duran Duran" is a name.
            let isName = all.lowerBound > result.startIndex && one.first?.isUppercase == true && second.first?.isUppercase == true && one != "I"
            if twiceOnPurpose.contains(one.lowercased()) || isName { from = all.upperBound; continue }
            if isDictated, all.lowerBound > result.startIndex { break }
            let start = result.distance(from: result.startIndex, to: all.lowerBound)
            result.replaceSubrange(all, with: one)
            from = result.index(result.startIndex, offsetBy: start)
        }
        return result
    }

    /// "Right, so, fill this in", "what was the total again?", "it's, like, ten".
    private static func withoutFloorHolders(_ text: String) -> String {
        var result = text
        for _ in 0..<3 { result = W.cut("^(?:so|right|right then|ok(?:ay)? so|okay|ok|alright|well|oh|ah|now|anyway|by the way|listen|look|basically|you know what|yeah),\\s*(?=\\S+\\s+\\S)", result, with: "") }
        result = W.cut(", (?:like|you know|sort of|kind of|i mean|basically),? (?=\\S)", result, with: " ")
        if W.has("^(?:what|when|where|who|how|which)\\b", result) { result = W.cut(",? (?:again|by the way|exactly|then)(?=\\s*[?.!]*$)", result, with: "") }
        return W.cut("(?<=\\S\\s\\S{1,40}),?\\s+(?:by the way|or whatever|you know|if that makes sense|if you like)(?=\\s*[?.!]*$)", result, with: "")
    }

    /// Written another way than the order that sounds the same. Read at the
    /// start of a request, where only an order makes sense.
    private static let orders: [(String, String)] = [
        ("(?:right|rite) (?=(?:an?|the|to|back|him|her|them|down) )", "write "), ("cloth(?:e?s)? (?=(?:this|the|that|my|it|all|these)\\b)", "close "), ("paws (?=(?:it|the|this|my)\\b)", "pause "),
        ("(?:reed|red) (?=(?:it|this|the|me|out|that)\\b)", "read "), ("male (?=[A-Z]|(?:him|her|them|the|my)\\b)", "mail "), ("(?:serge|surge) (?=for\\b)", "search "),
    ]
    private static func sameSoundInEnglish(_ text: String) -> String {
        var result = text
        for (said, meant) in orders {
            guard let found = W.ranges("^(?:please |can you |could you )?(\(said))", result).first?[1] else { continue }
            let isFirst = found.lowerBound == result.startIndex && result.first?.isUppercase == true
            result.replaceSubrange(found, with: isFirst ? meant.prefix(1).uppercased() + meant.dropFirst() : meant)
        }
        for (said, meant) in [
            ("\\b((?:send|write|open|new|reply to|answer)(?: (?:an?|the|this|that|my|new|last|latest))*) male\\b", "$1 mail"), ("^((?:remind me|remember) to|add|note:?) by (?=(?:some |the |an? )?\\p{Ll})", "$1 buy "),
            ("\\b(what(?:'s| is|’s) the|how(?:'s| is|’s) the) whether\\b", "$1 weather"), ("\\b(timer|alarm|countdown) four (?=an?\\b|half|ten|twenty|\\d)", "$1 for "), ("\\bat ate\\b(?! \\p{Ll}{3,})", "at eight"), ("\\bfor o'?clock\\b", "four o'clock"), ("\\bin to (minutes|hours|days|weeks)\\b", "in two $1"),
        ] { result = W.cut(said, result, with: meant) }
        return result
    }

    private static let sure = "(?:no,? wait|wait,? no|no,? sorry|sorry,? no|sorry,? i mean(?:t)?|no,? i mean(?:t)?|i mean(?:t)?|no,? actually|actually,? no|actually|or rather|scratch that|make that|no,? make (?:it|that)|sorry)"
    /// "On Monday, no wait, Tuesday": the second one of a kind holds.
    static func takenBack(_ text: String) -> String {
        guard W.has("\\b(?:no|wait|sorry|mean|meant|actually|rather|scratch|make)\\b", text) else { return text }
        let day = "(?:the day after tomorrow|today|tomorrow|tonight|(?:next |this )?\(W.weekday)|(?:the )?\\d{1,2}(?:st|nd|rd|th)?(?: of)? \(W.month)|\(W.month) \\d{1,2}(?:st|nd|rd|th)?|the \\d{1,2}(?:st|nd|rd|th))"
        let number = "(?:\\d+(?:[.,]\\d+)?|\(W.numberWord)(?:[ -]\(W.numberWord))?)", money = "(?:[£$€] ?\\d+(?:[.,]\\d+)*|\(number) (?:pounds?|dollars?|euros?|quid|bucks))"
        let link = "(?:,| \u{2014}|\\.\\.\\.|\u{2026})? (?:\(sure))[, ]+(?:no,? |make (?:it|that) )?", soft = "(?:, (?:no|\(sure))[, ]+(?:make (?:it|that) )?| (?:no wait|no sorry|sorry i mean|or rather|no make that)[, ]+)"
        var out = text
        // One hour after another, one day after another; "at" is said once.
        for kind in [day, W.hour, W.length, money] {
            out = W.cut("(?<![\\p{L}\\p{N}])((?:at|on|for|in|by) )?(\(kind))\(soft)(?:at |on |for |in |by |the )?(\(kind))(?![\\p{L}\\p{N}])(?:,(?= ))?", out, with: "$1$3")
        }
        // "Set it to forty, no, fifty percent".
        out = W.cut("(?<![\\p{L}\\p{N}])(\(number))( percent|%)?\(soft)(?:to )?(\(number))(?![\\p{L}\\p{N}])", out, with: "$3")
        // "Email Paul, no wait, Anna": two names.
        if let regex = try? NSRegularExpression(pattern: "(?<= )(\\p{Lu}\\p{Ll}+)(?i:\(link))(?:(?i:to|for|with|from) )?(\\p{Lu}\\p{Ll}+)\\b(?:,(?= ))?") {
            out = regex.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out), withTemplate: "$2")
        }
        return out
    }
}

extension English {
    /// "Where's my address book? Open Contacts": the question was thinking
    /// aloud, the order is what is wanted.
    static func lastRequest(_ task: String) -> String {
        guard let mark = task.range(of: "? ", options: .backwards) else { return task }
        let last = task[mark.upperBound...].trimmingCharacters(in: .whitespaces), words = French.plain(last)
        guard words.count >= 2, !last.contains("?"), ["open", "click", "launch", "go", "show", "close"].contains(words[0]), !["it", "that", "this", "there", "them", "one"].contains(words.last!) else { return task }
        return last
    }
}
