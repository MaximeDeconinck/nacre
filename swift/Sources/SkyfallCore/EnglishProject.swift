import Foundation

/// "Organise my weekend in Bath": the English of Project.swift.
extension Project {
    private typealias W = Wording

    static func englishMayBe(_ request: String) -> Bool {
        // What a rule carries out in one go is no project.
        guard Lesson.englishRead(request) == nil, Everyday.instantEnglish(request, elements: [], front: nil, now: Date()) == nil else { return false }
        let words = French.plain(W.bare(request))
        return (3...40).contains(French.plain(request).count) && (!request.contains("?") || W.has("\\b(?:can|could|would|will) you\\b", request)) && !request.contains("@")
            && (!["open", "click", "search", "show", "explain", "close", "type", "write", "send", "where", "which", "what", "how", "when", "who", "why", "is", "are", "does", "press", "scroll", "reply", "email", "remind", "set", "turn", "delete", "erase", "wipe", "remove", "clear", "empty", "bin"].contains(words.first ?? "") || words.prefix(2) == ["set", "up"])
    }

    /// "Weekend in Bath", in the person's words.
    static func englishSubject(_ request: String) -> String {
        var text = W.bare(request).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        // "…, get on with the research": what it is about comes before.
        let sides = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        if sides.count > 1 { text = sides.first { French.plain($0).count >= 2 } ?? text }
        let opening = "^(?:(?:i(?:'d| would) (?:like|love)(?: to)?|i(?:'m| am) (?:going|off|looking)(?: to| for| on)?|i (?:want|need|have|must)(?: to)?|i(?:'ve| have) got(?: to)?|we(?:'re| are)? (?:want|need|going|off|have|leaving)(?: to| for| on)?|help (?:me|us)(?: to)?|take care of|look after|deal with|handle|sort(?: out)?|get started on|start|find(?: me| us)?|organi[sz]e(?: me| us)?|plan(?: me| us)?|prepare|arrange|set up|put together|get|learn(?: how)?(?: to)?|take up|get into|everything for|all of it for|work out|research|go to|go|visit|to) )+(?:for )?"
        text = W.cut(opening, text, with: "")
        text = W.cut("^(?:my |our |the |an? |some |all )+", text, with: "")
        return W.cut(" (?:for me|for us|please|from (?:start to finish|a to z)|i'm counting on you)$", text, with: "").trimmingCharacters(in: .whitespaces)
    }

    static func englishQuery(_ request: String) -> String {
        W.cut(" (?:on |for |this |next |the )*(?:\(W.weekday)|tomorrow|the day after tomorrow)(?: (?:morning|afternoon|evening|night))?", englishSubject(request), with: "").trimmingCharacters(in: .whitespaces)
    }

    /// A place written with a capital after a place word.
    static func englishPlace(_ request: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: "(?<!\\p{L})(?:in|to|at|around|near|visit|for) ((?:the )?\\p{Lu}[\\p{L}'-]+(?: (?:of |on |upon |de |le |la |the )*(?!(?:Mon|Tues|Wednes|Thurs|Fri|Satur|Sun)day)\\p{Lu}[\\p{L}'-]+)*)"),
            let hit = regex.matches(in: request, range: NSRange(request.startIndex..., in: request)).lazy.compactMap({ Range($0.range(at: 1), in: request).map { String(request[$0]) } }).first(where: { !W.has("^(?:\(W.weekday)|\(W.month)|Christmas|Easter|Halloween|I|New Year)\\b", $0) }) else { return nil }
        return W.cut("^the ", hit, with: "")
    }

    // MARK: What LFM3 is asked

    static let englishSearchPrompt = "Write the most useful web search for this project, in 2 to 6 words, with the person's own words. Nothing else."
    static let englishSearches = [
        ("sort out my picnic on Sunday in Leeds, I'm counting on you", "picnic ideas Leeds"), ("I want to take up the guitar", "guitar lessons for beginners"),
        ("I've lost my driving licence, do whatever is needed", "lost driving licence replacement"), ("we're off to Rome in May, take care of everything", "things to do in Rome in May"),
    ]
    static let englishThingsPrompt = "Write the list of 4 to 6 things to do or to plan for this project. One per line, 2 to 6 words, without a number. Make up no name, no date and no price."
    static let englishThings = [
        ("sort out my picnic on Sunday in Leeds", "Choose the park\nCheck the weather\nBuy bread, cheese and fruit\nPack a blanket\nBring some water"),
        ("I want to take up the guitar", "Find a guitar\nChoose a beginner's method\nLearn three chords\nPlay fifteen minutes a day"),
    ]
}
