import Foundation

// ---------------------------------------------------------------------------
// EnglishOrders: "always sign my emails Max", "never use emojis", "use Gmail
// for my emails", "forget the instruction about the signature"
// ---------------------------------------------------------------------------

extension StandingOrders {
    private typealias W = Wording
    private static let englishVerbs = "(?:sign(?: off)?|write|reply|answer|respond|start|begin|open|end|finish|close|put|add|use|avoid|say|keep|be|make|stay|include|leave|address|call)"
    /// It is about words, so it can be kept to.
    private static let englishWriting = "\\b(?:sign\\w*|writ\\w*|repl\\w+|answer\\w*|respond\\w*|e-?mails?|mails?|messages?|texts?|letters?|emojis?|smileys?|greetings?|hello|hi|dear|regards|cheers|best wishes|in (?:english|french|spanish|german|italian|portuguese|dutch)|polite\\w*|formal\\w*|informal\\w*|casual\\w*|friendl\\w+|warm\\w*|tone|sentences?|exclamation|contractions?|short|brief\\w*|(?:british|american) (?:english|spelling))\\b"

    static func englishRead(_ request: String) -> Change? {
        let text = W.cut("^(?:please|hey|ok(?:ay)?|right|so|can you|could you)[ ,]+", withoutPoliteEnding(withoutPoliteOpening(request)).replacingOccurrences(of: "\u{2019}", with: "'"), with: "").trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        let mine = "(?:standing |permanent |saved )?(?:instructions?|orders?|standing orders?|rules?|preferences?)"
        if W.whole("(?:what(?:'s| is| are|'re)|show(?: me)?|list|tell me|read(?: me)?(?: out)?|remind me(?: of)?|give me) (?:all )?(?:my|the) \(mine)(?: (?:that )?(?:i(?:'ve| have)?|you(?:'ve| have)?) (?:gave|given|got|saved|kept)(?: you)?)?|what (?:have i|did i|do i) (?:told|tell|ask|asked)(?: you)? to always do", text) != nil { return .list }
        if let hit = W.whole("(?:forget|delete|remove|cancel|drop|clear|erase|scrap) (all (?:of )?)?(?:the |my |that )?(\(mine)|one)(?: (?:about|on|for|of|that says|which says|to|saying) (?:the |my )?(.+))?", text), W.has(mine, hit[2] ?? "") || hit[3] != nil {
            if let about = hit[3] { return .remove(about) }
            // One instruction, without saying which, is not all of them.
            return hit[1] == nil && !W.has("s$", hit[2] ?? "") ? .list : .remove("")
        }
        if let about = W.whole("forget (?:what|everything|all(?: that)?|the thing) i(?:'ve| have)? (?:said|told you|asked(?: you)?) about (?:the |my )?(.+)", text)?[1] { return .remove(about) }
        if let name = W.whole("(?:forget (?:that )?(?:i use|i want(?: to use)?|you (?:use|should use))|stop using|(?:don't|do not) use) (.+?)(?: (?:for|as) .+| any ?more| from now on)", text)?[1], !W.has("\\b(?:emojis?|smileys?|exclamation|contractions?|words?)\\b", name) { return .remove(name) }
        if W.has("^(?:stop|don't|do not|no longer|never) sign\\w*\\b.*(?:any ?more|no longer)?$", text), !W.has("^never", text) { return .remove("sign") }
        let opened = W.ranges("^(?:from now on|from now|starting now|in future|in the future|going forward|remember to|remember that|remember|keep in mind(?: that)?|bear in mind(?: that)?|every time(?: you write(?: an? (?:email|message))?)?|whenever you write(?: (?:an? )?(?:e-?mails?|messages?))?|(?:for|in) all (?:of )?my (?:e-?mails|messages))[ ,:]+", text).first?[0]
        for said in [text, opened.map { String(text[$0.upperBound...]) }].compactMap({ $0 }) where AppChoice.englishRead(said) != nil { return .add(big(said)) }
        var order = opened.map { String(text[$0.upperBound...]) } ?? text
        // "Sign my emails Max from now on".
        let closed = W.whole("(.+?),? (?:from now on|in future|in the future|every time|each time|going forward|always)", order)?[1]
        order = W.cut("^(?:you (?:should|must|have to|need to) |i(?:'d| would) like you to |i want you to |to )", closed ?? order, with: "")
        let always = W.has("^(?:(?:please )?always \(englishVerbs)|\(englishVerbs) always|(?:never|don't ever|do not ever) \\w+)\\b", order)
        guard always || (opened != nil || closed != nil) && W.has("^(?:\(englishVerbs)|no|don't|do not|never)\\b", order) else { return nil }
        // "Never write to Paul" would forbid an action, which is not kept to.
        guard W.has(englishWriting, order), order.count <= 200 else { return .unsupported }
        // "Remember to answer Paul's email" is a thing to do.
        if let opened, W.has("^remember", String(text[opened])), !always { return nil }
        return .add(big(order))
    }

    private static func big(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    /// "Sign my emails Max", "always sign off with Max", "end my emails with Max".
    static func englishSignature(in order: String) -> String? {
        let mails = "(?: (?:all )?(?:of )?(?:my|the|every|any) (?:e-?mails?|mails?|messages?|letters?))"
        guard let name = W.whole("(?:always )?(?:sign(?: off)?(?: always)?\(mails)?(?: off)?(?: (?:with|as|by|using))?(?: (?:the name|my name))?|(?:end|finish|close)\(mails) (?:with|by saying)) (.+)", order)?[1] else { return nil }
        return name.count > 60 || W.has("^(?:my|the|all|every|them|it|e-?mails?)\\b", name) ? nil : name.trimmingCharacters(in: CharacterSet(charactersIn: " \"\u{201C}\u{201D}"))
    }

    static func englishListed(_ all: [String]) -> String {
        all.isEmpty ? "You haven\u{2019}t given me any instructions to keep. Say “always sign my emails Max”, for example." : "Your instructions:\n" + all.map { "• \($0)" }.joined(separator: "\n")
    }
}

extension AppChoice {
    private typealias W = Wording
    private static let englishTasks: [(Task, String)] = [
        (.search, "search(?:es|ing)?|look(?:ing)? things up|googling"), (.mail, "e-?mails?|mails?|e-?mailing"), (.maps, "maps?|directions?|routes?|addresses|sat ?nav|navigation|places"),
        (.notes, "notes?|note-taking"), (.reminders, "reminders?|tasks?|to-?dos?|shopping|groceries"), (.messages, "messages?|messaging|texts?|texting|sms"), (.web, "links?|web ?sites?|sites?|internet|web|browsing|pages"),
    ]

    /// nil when it is not a choice of app, or for this once only.
    static func englishRead(_ order: String) -> AppChoice? {
        let text = order.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " .!")), use = "(?:use|go with|go through|choose|pick|open|take)"
        var found: (name: String, task: String)?
        if let hit = W.whole("(?:always )?\(use)(?: always)? (.+?)(?: always| from now on)? (?:for|when(?:ever)? (?:i|you)|to|as) (.+?)(?: always| from now on)?", text) { found = (hit[1] ?? "", hit[2] ?? "") }
        else if let hit = W.whole("(?:for|when it comes to) (.+?),? (?:always )?(?:\(use)|it's)(?: always)? (.+?)(?: from now on| always)?", text) { found = (hit[2] ?? "", hit[1] ?? "") }
        else if let hit = W.whole("always (?:open|put|write|search|look things up|do|send|create|note|make)(?: them)? ?(.*?) ?(?:in|on|with|via) (.+)", text) { found = (hit[2] ?? "", (hit[1] ?? "").isEmpty ? "search" : hit[1]!) }
        guard var found, !found.name.isEmpty else { return nil }
        // "Use Chrome for this link", "for the email to Paul" are for once.
        let words = found.task.split(separator: " ")
        guard words.count <= 5, !W.has("\\b(?:this|that|these|those|to|now|tomorrow|today|an?)\\b", W.cut("^look things up", found.task, with: "search")) else { return nil }
        let bare = W.cut("^(?:all (?:of )?)?(?:my |the )?|^(?:search|look) (?:for )?(?:things|the web|online)(?: up)?$", found.task, with: "")
        guard let task = englishTasks.first(where: { _, names in W.has("(?:^|\\s)(?:\(names))(?:\\s|$)", bare.isEmpty ? "search" : bare) })?.0 else { return nil }
        found.name = W.cut("^(?:the |my )?(?:app |application )?(?:called )?| (?:by default|app|instead)$", found.name, with: "")
        guard !found.name.isEmpty, French.plain(found.name).count <= 4, !W.has("\\b(?:emojis?|word|words|tone)\\b", found.name) else { return nil }
        return AppChoice(task: task, name: found.name)
    }
}
