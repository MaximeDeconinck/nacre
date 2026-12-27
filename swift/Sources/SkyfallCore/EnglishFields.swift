import Foundation

// ---------------------------------------------------------------------------
// EnglishFields: what goes where in "email paul at example dot com, subject
// Monday's meeting, tell him the room has changed"
//
// Same work as FieldTask.swift: the words that name a field part the request,
// what is given word for word goes in as it is, and only what is described is
// left to the writer.
// ---------------------------------------------------------------------------

extension FieldTask {
    private typealias W = Wording
    private static let mailNoun = "(?:e[- ]?mails?|mails?)"
    private static let chatApp = "whats ?app|slack|messages|imessage|messenger|telegram|signal|teams|discord|sms"
    /// How a text is announced, as verbs that open the request.
    private static let chatVerb = "(?:text|imessage|whats ?app|dm|ping|slack|message|sms)"

    // MARK: Addresses

    /// "Dana dot reyes at example dot com" as it is written.
    static func englishAddresses(_ text: String) -> String {
        func written(_ said: String) -> String {
            [("dot", "."), ("point", "."), ("dash", "-"), ("hyphen", "-"), ("minus", "-"), ("underscore", "_")].reduce(said) { W.cut("\\s+\($1.0)\\s+", $0, with: $1.1) }
        }
        let join = "(?:dot|point|dash|hyphen|minus|underscore)"
        var out = text
        // "Look at example.com" names a page.
        let local = "(?!(?:look|be|am|is|are|meet|shop|order|was|me|him|her|them|us|you|it|this|that|stay|work|buy|email|e-mail|mail|message|write|reply|site|page|website)\\s+at\\b)[\\w+-]+(?:\\.[\\w+-]+)*(?:\\s+\(join)\\s+[\\w+-]+)*"
        for hit in W.ranges("(?<![\\w@.])(\(local))\\s+at\\s+([\\w-]+(?:\\s+(?:dash|hyphen)\\s+[\\w-]+)*)((?:\\s+(?:dot|point)\\s+[a-z]{2,}|\\.[a-z]{2,})+)(?![\\w@])", text).reversed() {
            guard let all = hit[0], let who = hit[1], let place = hit[2], let end = hit[3] else { continue }
            out.replaceSubrange(all, with: written(String(text[who])) + "@" + written(String(text[place]) + " " + String(text[end]).trimmingCharacters(in: .whitespaces)).replacingOccurrences(of: " ", with: ""))
        }
        // "dot com" after an address half written.
        while true {
            let next = W.cut("(@[\\w.-]+)\\s+(?:dot|point)\\s+(\\w+)", out, with: "$1.$2")
            if next == out { return out }
            out = next
        }
    }

    // MARK: Which work it is

    static func readEnglish(_ request: String, place: Place, labels: [String]) -> FieldTask? {
        // "For the reply, put we'd love to come".
        let text = W.cut("^for (?:the|my|this) (?:reply|answer|response)[ ,:]+(?=(?:just )?(?:put|write|say)\\b)", englishAddresses(W.bare(request)), with: "reply ")
        // "Reply sounds good, then open Calendar": two orders, one at a time.
        // "The text is start dinner without me, and send it to Owen" gives one.
        let orders = W.has("\\b(?:text|body|message|content) (?:is|says|reads)\\b.*\\bsend (?:it|this|that)\\b[^,]*$", text) ? W.cut("\\b(?:text|body|message|content) (?:is|says|reads)\\b.*$", text, with: "") : text
        let after = Relay.englishClauses(orders).dropFirst().filter { !W.has("^(?:leave|keep) it (?:there|here|open|unsent|like that|in)\\b", $0) }.compactMap { Relay.englishOrder($0)?.verb }
        if !Set(after).isDisjoint(with: ["ouvrir", "lancer", "fermer", "quitter", "aller", "revenir", "supprimer", "archiver", "cliquer"]) { return nil }
        guard let kind = englishKind(text, place: place, labels: labels) else { return nil }
        var task = FieldTask(kind: kind)
        switch kind {
        case .mail, .reply, .chat:
            if kind == .chat {
                task.tool = (W.first("\\b(?:on|in|via|over|by|using|through) (\(chatApp))\\b", text)?[1] ?? W.first("\\b(whats ?app|slack|imessage|telegram|signal|teams|discord)\\b", text)?[1])
                    .map { $0.lowercased().replacingOccurrences(of: " ", with: "") }.map { ["imessage": "messages", "sms": "messages"][$0] ?? $0 }
            }
            task.readEnglishMessage(text)
        case .form: task.readEnglishForm(text, labels: labels)
        case .reminder, .note, .event: task.readEnglishEntry(text)
        }
        return task.isEmpty ? nil : task
    }

    private static func englishKind(_ text: String, place: Place, labels: [String]) -> Kind? {
        // What is there is opened, looked for, read or thrown away.
        if W.has("^(?:open|find|search|look|show|read|delete|trash|bin|archive|print|close|mark|move|star|flag|download|save|export|translate|summari[sz]e|sum up|copy|scroll|click|go|play|turn|switch|mute|unsubscribe|check|is|are|was|were|do(?! (?:me |us |up )*an? )|does|did|have|has|any|count|list|correct|fix|replace|rename|next|previous|pull up|bring up|undo|select|use|always|never|(?:tell|show|give|send|email|get|bring|read) me|what\\w*|who\\w*|when|where\\w*|why|how\\w*|which|repl(?:y|ies)(?: to)? all|forward (?:it|this|that)\\W*$)\\b", text),
            !W.has("^open (?:up )?(?:an? |my )?(?:new |blank )?(?:e?-?mail|message|draft)\\b(?! (?:from|about))", text) { return nil }
        let address = W.has("[\\w.+-]+@[\\w.-]+", text), mail = W.has("\\b\(mailNoun)\\b", text)
        if W.has("^(?:remind (?:me|us)\\b|\(W.moment)[, ]+(?:please )?remind (?:me|us)\\b|(?:set|add|create|make|put in|new|need|i need|give me)?(?: me)?(?: up)?(?: an?| another| the)?(?: new| quick)? ?reminder\\b|don't let me forget|make sure i (?:remember|don't forget)|help me remember)|\\bremind me(?: (?:about|of) (?:it|that|this))?(?:\\s+\(W.moment))?\\W*$", text) { return .reminder }
        if W.has("^(?:add|put|stick|pop|write|get|jot)(?: down)? (?!(?:this|that|it|these|those|them|everything|all)\\b|the (?:ingredients?|prices?|totals?|amounts?|address|numbers?|links?|names?|codes?|dates?|quantities|items|rest)\\b).+ (?:on|to|in|into|onto) (?:my |the |our )?(?:shopping|grocery|groceries|to-?do) list\\W*$", text), !address { return .reminder }
        if W.has("^(?:(?:make|take|add|write|create|keep|leave|new|jot|start|put)(?: me)?(?: down)?(?: an?| this| the| another)?(?: new| quick| little)* notes?\\b(?! (?:to|for) (?!self|me|my))|notes?\\b|(?:jot|write|note)(?: (?:this|that|it))? down\\b)|\\b(?:in|into|to) (?:my |the )?notes\\b", text), !address { return .note }
        // Two fields of the screen are named.
        if place == .other, labels.count(where: { !$0.isEmpty && W.has("\\b\(NSRegularExpression.escapedPattern(for: $0))\\b", text) }) >= 2 { return .form }
        if place != .chat, W.has("\\b(?:in|on|out|up|with|complete|submit|fill|the|this) (?:the |this |my )?form\\b|\\bthe (?:fields|boxes)\\b", text) { return .form }
        if place != .chat, !mail || !W.has("\\b(?:subject|recipient)\\b", text), W.has("^(?:fill|complete|enter|put|set|type|for the)\\b", text) {
            var form = FieldTask(kind: .form)
            form.readEnglishForm(text, labels: labels)
            if form.fields.count >= 2, form.fields.allSatisfy({ French.plain($0.field).count <= 4 && $0.text.count <= 60 }) { return .form }
        }
        if !address, W.has("^(?:(?:write|draft|send|prepare|compose|make|get|give|type|do)(?: (?:him|her|them|me|up))?(?: ready)?(?: an?| the| my)?(?: \\w+){0,2} )?(?:reply|response|respond|answer)\\b|\\b(?:write|get|email|mail|message|text)(?: (?:him|her|them|\\w+))? back\\b", text) { return place == .chat ? .chat : .reply }
        // "Tell him Tuesday is fine", in front of what was written: he wrote it.
        let toThem = "^(?:and |then )?(?:(?:tell|ask|let|thank|remind|warn|inform|invite) (?:him|her|them)|say (?!that aloud)|(?:politely |kindly )?(?:accept|decline|refuse|turn (?:it|this|that|them|him|her) down|thank))\\b"
        if place == .mail, !address, !W.has("\\b(?:an?|new) (?:\\w+ )?\(mailNoun)\\b", text), W.has(toThem, text) { return .reply }
        if !mail, !address {
            if place != .mail || W.has("^\(chatVerb)\\b|\\b(?:on|via|over) (?:\(chatApp))\\b", text),
                W.has("^\(chatVerb) (?!size|field|box|bubble|edit|to speech)\\S|\\b(?:text|message|line|dm|sms) (?:to|for)\\b", text) || W.has("\\b(?:\(chatApp))\\b", text) && W.has("^(?:send|write|tell|ask|let|say|drop|shoot|draft|type|thank|reply|answer|start)\\b", text) { return .chat }
            if W.has("\\b(?:calendar|diary|agenda|schedule)\\b|^(?:schedule|pencil in|block (?:out|off)|plan)\\b|\\b(?:new|an?|add|create) (?:\\w+ )?(?:event|appointment)\\b|^(?:set up|arrange|book|add) (?:an? )?(?:\\w+ )?(?:meeting|call|appointment)\\b", text) { return .event }
            // "Let Sam know I'm late", "write to Dr Whitfield asking if …": somebody by name.
            let someone = "(?:(?:my|our) (?:\(Self.kin.joined(separator: "|")))|(?!google|siri|chatgpt|wikipedia|nacre|survole)(?-i:\\p{Lu})[\\p{L}'.-]+)\\b"
            if place != .other, W.has("^(?:and |then )?(?:(?:tell|ask|let|thank|warn|inform|invite) \(someone)|(?:write|drop a line|get back) to \(someone))", text) { return place == .chat ? .chat : .mail }
            if place == .chat, W.has("\(toThem)|^(?:send|write|type|say|text|message)\\b|^(?:put|pop|stick) .+ in(?:to)? (?:this|the) (?:conversation|chat|thread|message|text box)\\b", text) { return .chat }
            if W.has("\\breminders?\\b", text) { return .reminder }
        }
        // "Book me an hour with Priya tomorrow from 2 to 3"; a table or a flight is booked elsewhere.
        if !mail, !address, W.has("^(?:book|block|keep|put|schedule|find)(?: (?:me|us|in|out|off|aside))* (?:\(W.length)|(?:some |a bit of )?time|a slot) (?:with|for|to)\\b", text), W.moment(in: text) != nil { return .event }
        if W.has("^(?:book|reserve)\\b.*\\b(?:table|flights?|hotel|room|tickets?|trains?|taxi|cab|seats?|car|holiday)\\b", text) { return nil }
        // "Put a haircut in for Friday at three": a day and an hour say where it goes.
        if !mail, !address, W.has("^(?:put|stick|pop|pencil|book|add)(?: me)? (?!the\\b|this\\b|that\\b|it\\b|my\\b).+? (?:in|down|on|at|for|this|next|tomorrow)\\b.*\\b(?:\(W.weekday)|tomorrow|tonight|today|\(W.month))\\b", text), W.has(" at (?:\(W.hour))|\\d ?[ap]m\\b|\\bnoon\\b|o'clock", text) { return .event }
        if mail || address { return W.has("^(?:\(mailNoun)|write|send|draft|compose|prepare|make|do|get|shoot|fire|drop|new|start|create|put|add|open|subject|to|cc|contact|invite|tell|ask|let|forward|title|reach|apologi[sz]e|thank)\\b|\\b(?:an?|new|quick|short) (?:\\w+ )?\(mailNoun)\\b", text) || address ? .mail : nil }
        if W.has("\\b(?:message|draft)\\b", text), W.has("^(?:write|send|draft|compose|prepare|start|new|open)\\b", text) { return place == .mail || W.has("\\b(?:subject|recipient|draft)\\b", text) ? .mail : .chat }
        if place == .mail, W.has("\\b(?:subject|cc)\\b", text) { return .mail }
        return nil
    }

    // MARK: A message

    private mutating func readEnglishMessage(_ request: String) {
        var text = request
        // Whether it goes out. "… and send it", "but don't send it yet".
        let never = "[ ,.;]*(?:\\b(?:but|and|just|so|please)\\b[ ,]*)*(?:\\b(?:do not|don't|dont|never) (?:actually )?send\\b(?: (?:it|that|this|anything|them|the \\w+))?(?: (?:yet|now|off|out|straight away|right away|for now))*|\\bwithout sending\\b(?: (?:it|anything))?|\\b(?:not yet|hold off(?: on)?(?: sending)?(?: it)?)\\b|\\bleave it (?:in|as) (?:my |the |a )?drafts?\\b|\\b(?:save|keep) it (?:as a draft|in (?:my |the )?drafts?)\\b|,\\s*(?:(?:and|but|just|then)\\s+)*(?:leave|keep) it (?:there|here|open|unsent|like that)(?: (?:so|until|till|for) [^,.;]*)?|\\b(?:and|but) (?:leave|keep) it (?:there|here|open|unsent|like that) (?:so|until|till|for) [^,.;]*|\\b(?:let me|i want to|i'd like to|i need to|so i can|for me to|show (?:it to )?me|i'll|i will) [^,.;]*\\b(?:before|first|myself|later|afterwards|after|over)\\b[^,.;]*)[ .!]*$"
        let held = W.has(never, text) || W.has("^(?:\\w+ ){0,3}draft\\b", text)
        while W.has(never, text) { text = W.cut(never, text, with: "") }
        // "The subject is late, the text is start without me, and send it to Owen".
        if let hit = W.ranges("[ ,.;]*\\b(?:and |then )+send (?:it|this|that|them)(?: off)? to ((?:my |the )?[\\p{L}'.-]+(?: (?-i:\\p{Lu})[\\p{L}'.-]+)?)[ .!]*$", text).first, let all = hit[0], let who = hit[1], !["me", "him", "her", "them", "us", "myself", "drafts"].contains(text[who].lowercased()) {
            to = [String(text[who])]
            text.replaceSubrange(all, with: " and send it")
        }
        let after = "[ ,.;]*(?:\\b(?:and|then|and then|you can|just|please)\\b[ ,]*)*\\bsend(?: (?:it|this|that|them|the (?:e-?mail|message|reply)))?(?: (?:now|off|right away|straight away|immediately|directly))?[ .!]*$"
        let ends = W.has(after, text) && !W.has("^\\W*send\\b[^,]*$", text)
        if ends { text = W.cut(after, text, with: "") }
        // An answer or a line in a conversation is meant to go out, unless only
        // its text is asked for.
        let goes = "^(?:and |then )?(?:send|shoot|fire|drop|\(Self.mailNoun)|\(Self.chatVerb)|get back|\(Self.chatVerb) back|forward)\\b"
        let answers = "^(?:and |then )?(?:reply|respond|answer|tell|ask|let|thank|say|write (?:(?:him|her|them) )?back|warn|inform|invite|remind)\\b"
        sends = !held && (ends || W.has(goes, text) || kind != .mail && W.has(answers, text))

        // Where it is written is no part of it.
        text = W.cut("^(\\W*(?:reply|respond|answer|say \\w+|write(?: back)?|get back))(?: to| on| in)+ (?:this|that|the|his|her|their|my|it)(?: (?:last|latest|open))?(?: (?:\(Self.mailNoun)|message|one|text|thread|conversation))?\\b", text, with: "$1 ")
        text = W.cut("(?: to| on| in)+ (?:this|the) (?:\(Self.mailNoun)|message|thread|conversation|chat|reply|message (?:field|box))(?=[ ,.:]|$)(?!\\s+(?:to|for|about|with|from)\\b)", text)
        text = W.cut("\\b(?:on|via|over|by|using|through) (?:\(Self.chatApp))\\b", text)

        // Quoted text is taken as it is, before anything else is read in it.
        var quoted: String?
        if let hit = W.ranges("[\u{201C}\"]\\s*([^\u{201D}\"]+?)\\s*[\u{201D}\"]", text).first, let inside = hit[1], let all = hit[0] {
            if W.has("\\b(?:subject|title)(?: line)?\\W*(?:is)?\\W*$", String(text[..<all.lowerBound])) { subject = String(text[inside]) } else { quoted = String(text[inside]) }
            text.replaceSubrange(all, with: " \u{1} ")
        }

        readEnglishAddresses(&text)
        if to.isEmpty { readEnglishName(&text) }
        readEnglishSubject(&text)

        if let quoted {
            body = quoted
            return
        }
        text = W.cut("[ ,;.\u{2}]+$", text, with: "")
        if let said = Self.englishWords(in: text, kind: kind) {
            body = said
            return
        }
        // Whatever is left that says something is what the text is about.
        let idle: Set<String> = [
            "email", "emails", "e", "mail", "message", "messages", "text", "note", "draft", "line", "new", "reply", "respond", "response", "answer", "send", "write", "compose", "prepare", "make", "start", "create", "open", "get", "ready",
            "shoot", "fire", "off", "drop", "dm", "ping", "back", "and", "then", "with", "as", "for", "to", "in", "on", "it", "its", "s", "is", "an", "a", "the", "i", "me", "him", "her", "them", "my", "this", "that", "please", "just", "up",
            "subject", "title", "address", "recipient", "short", "quick", "cc", "copy", "group", "chat", "conversation", "someone", "something", "addressed", "but", "not", "anything", "contact", "no", "put", "type", "say",
        ]
        let named = W.cut("\\b(tell|ask|let|thank|remind|warn|inform|invite|notify) \u{2}", text, with: "$1 them ")
        let left = W.tidy(W.cut("(?:\\b(?:to|for|and)\\s*)?\u{2}[ ,]*", named))
        if French.plain(left).contains(where: { $0.count > 2 && !idle.contains($0) }) { brief = left }
    }

    /// Who gets it and who gets a copy, by their addresses.
    private mutating func readEnglishAddresses(_ text: inout String) {
        let lead = "(?:\\b(?:to|for|at|and|or|it's|it is|is|his|her|their|the|address|addressed|recipients?|send|e-?mail|write|on)\\b[ ,:]*|\u{2}[ ,]*)*"
        while let hit = W.ranges("(\(lead))((?:\\b(?:and |with )?(?:cc|bcc|blind copy|copy(?:ing)?|copied)(?: in)?(?: to)?[ :]+)?)([\\w.+-]+@[\\w-]+(?:\\.[\\w-]+)+)((?:,? (?:in|on|as a|as) (?:copy|cc|bcc)| copied(?: in)?| cc'?d)?)", text).first,
            let all = hit[0], let before = hit[1], let mark = hit[2], let address = hit[3], let after = hit[4] {
            let how = String(text[mark]) + String(text[after])
            if W.has("bcc|blind", how) {
                // The mail has no line for it here: better said than put in sight of all.
                remark = "I left out the blind copy: add it before you send."
                sends = false
            } else if W.has("cc|cop", how) { copies.append(String(text[address])) } else { to.append(String(text[address])) }
            // "Email lucy@…": the verb stays, it says what is asked for.
            let verb = W.first("\\b(send|e-?mail|write)\\b", String(text[before])).flatMap { $0[1] } ?? ""
            text.replaceSubrange(all, with: " \(to.count + copies.count == 1 ? verb : "") \u{2} ")
        }
        if let hit = W.ranges("\\b(?:and |with )?(?:cc|copy(?:ing)? in|copying)(?: to)? ", text).first, let all = hit[0], let name = Self.englishPerson(in: text, from: all.upperBound) {
            copies.append(W.tidy(String(text[name])))
            text.replaceSubrange(all.lowerBound..<name.upperBound, with: " \u{2} ")
        }
    }

    /// Who it goes to, by a name: "text my sister happy birthday".
    private mutating func readEnglishName(_ text: inout String) {
        let noun = "(?:\(Self.mailNoun)|message|text|note|line|reply|response|answer|draft|dm|sms|something|word|slack)"
        let verb = "(?:\(Self.mailNoun)|\(Self.chatVerb)|tell|ask|let|thank|notify|inform|warn|answer|remind|invite)(?: back)?"
        for pattern in [
            // "Send Imani this on WhatsApp: …".
            "^\\W*(?:and |then )?send (?=(?:(?-i:\\p{Lu})[\\p{L}'.-]+ ){1,2}(?:this|the following)\\b)", "^\\W*(?:and |then )?(?:\(verb)) (?:to )?", "^\\W*(?:write|send|reply|respond|get back|write back|say \\w+)(?: (?:this|it|back|off))? to ", "^\\W*(?:(?:quickly|just) )?(?:send|shoot|drop|write|get|give) (?=(?:\\S+ ){1,3}(?:an?|another|the) (?:\\w+ ){0,2}\(noun)\\b)",
            "^\\W*(?:send|shoot|drop|write|fire off|draft|compose|prepare|make|do|new|start|create|get|open)?(?: me| up)?(?: an?| the| my| another)?(?: [\\w'-]+){0,3} ?\\b\(noun)(?: (?:ready|back|addressed))? (?:to |for (?!(?:my|our) (?!\(Self.kin.joined(separator: "|")))))", "\\b(?:addressed to|recipient(?: is|:)?|it's (?:to|for)) ",
        ] {
            guard let hit = W.ranges(pattern, text).first, let all = hit[0], let name = Self.englishPerson(in: text, from: all.upperBound) else { continue }
            let said = W.tidy(W.cut("'s$", String(text[name]), with: ""))
            // The group in front has no name to look for.
            to = W.has("^(?:the |my |our )?(?:group|chat|thread|conversation)(?: chat)?$", said) ? [] : [said]
            // "Reply to Henry's email".
            text = String(text[..<name.lowerBound]) + "\u{2} " + W.cut("^(?:'s)?(?: last| latest)? (?:\(Self.mailNoun)|message|text)\\b", String(text[name.upperBound...]), with: "")
            // "To Paul and Marie".
            if let more = W.ranges("\u{2}\\s*(?:and|,) ", text).first?[0], !to.isEmpty, let other = Self.englishPerson(in: text, from: more.upperBound), text[other].first?.isUppercase == true, !W.has("^(?:I|Tell|Ask|Say|Let|Subject)\\b", String(text[other])) {
                to.append(W.tidy(String(text[other])))
                text.replaceSubrange(more.lowerBound..<other.upperBound, with: "\u{2}")
            }
            return
        }
    }

    /// Words no name goes on with.
    private static let ending: Set<String> = [
        "that", "to", "saying", "say", "says", "about", "i", "i'm", "i'll", "i've", "i'd", "im", "ill", "we", "we're", "we'll", "we've", "you", "you're", "you'll", "if", "whether", "can", "could", "will", "would", "should", "what", "what's", "when", "where", "where's",
        "why", "how", "how's", "who", "who's", "which", "subject", "with", "on", "via", "and", "or", "for", "asking", "telling", "letting", "explaining", "inviting", "thanking", "it", "it's", "its", "the", "there", "there's", "a", "an", "is", "are", "am", "do", "don't", "does", "did", "have", "has", "had", "this", "these", "those",
        "please", "thanks", "thank", "sorry", "happy", "hi", "hello", "hey", "yes", "no", "not", "ok", "okay", "in", "by", "from", "at", "as", "re", "regarding", "title", "titled", "message", "body", "text", "because", "let's", "tomorrow", "tonight", "today", "see", "know", "good", "congratulations", "back", "just", "my", "your",
        "his", "their", "our", "was", "were", "be", "let", "tell", "ask", "so", "but", "then", "email", "mail", "cancelling", "canceling", "confirming", "applying", "off", "up", "out",
    ]
    private static let kin: Set<String> = ["mum", "mom", "mam", "dad", "mother", "father", "sister", "brother", "wife", "husband", "partner", "son", "daughter", "boss", "landlord", "landlady", "neighbour", "neighbor", "grandma", "grandpa", "gran", "nan", "granddad", "aunt", "uncle", "cousin", "friend", "flatmate", "roommate", "girlfriend", "boyfriend", "fiancé", "fiancée", "parents", "teacher", "doctor", "dentist", "manager", "babysitter", "plumber", "accountant"]

    /// The name that starts there, if one does.
    private static func englishPerson(in text: String, from start: String.Index) -> Range<String.Index>? {
        let tokens = W.ranges("[^\\s,:;\u{1}\u{2}?!]+", String(text[start...])).compactMap { $0[0] }
        let rest = String(text[start...])
        func word(_ index: Int) -> String { rest[tokens[index]].lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".\"")) }
        /// Nothing but a space before the next one.
        func goesOn(_ index: Int) -> Bool { index + 1 < tokens.count && rest[tokens[index].upperBound..<tokens[index + 1].lowerBound].allSatisfy { $0 == " " } && !(rest[tokens[index]].hasSuffix(".") && rest[tokens[index]].count > 4) }
        guard !tokens.isEmpty, rest[..<tokens[0].lowerBound].allSatisfy({ $0 == " " }) else { return nil }
        var last = 0
        let first = word(0)
        if ["him", "them", "me", "us", "it", "this", "everyone", "everybody", "someone", "somebody", "back", "all", "yourself", "myself"].contains(first) { return nil }
        if ["my", "the", "our", "his", "her", "their", "your"].contains(first) {
            guard goesOn(0), !ending.contains(word(1)) || word(1) == "message" else { return nil }
            // "Tell her Tuesday is fine" has no sister in it.
            if ["his", "her", "their"].contains(first), !kin.contains(word(1).replacingOccurrences(of: "'s", with: "")) { return nil }
            last = 1
            if goesOn(1), word(2) == "in", goesOn(2), word(3) == "law" { last = 3 } else if !kin.contains(word(1)) {
                while goesOn(last), last < 3, !ending.contains(word(last + 1)) { last += 1 }
            }
        } else if ending.contains(first) || first.contains("@") || first.first?.isNumber == true {
            return nil
        } else if rest[tokens[0]].first?.isUppercase == true {
            while goesOn(last), last < 3, rest[tokens[last + 1]].first?.isUppercase == true, !ending.contains(word(last + 1)) { last += 1 }
            // "Ana's mum" is not Ana.
            if word(last).hasSuffix("'s"), goesOn(last), !W.has("^(?:last|latest|\(mailNoun)|message|text)$", word(last + 1)) { last += 1 }
        } else if !kin.contains(first), goesOn(0), goesOn(1), !ending.contains(word(1)), ["that", "to", "saying", "about", "asking", "if", "whether", "on"].contains(word(2)) {
            last = 1
        }
        let from = text.index(start, offsetBy: rest.distance(from: rest.startIndex, to: tokens[0].lowerBound))
        var end = text.index(start, offsetBy: rest.distance(from: rest.startIndex, to: tokens[last].upperBound))
        while end > from, text[text.index(before: end)] == ".", !W.has("\\b(?:dr|mr|mrs|ms|st)\\.$", String(text[from..<end])) { end = text.index(before: end) }
        // "Henry's email": he is the one.
        if text[from..<end].hasSuffix("'s") { end = text.index(end, offsetBy: -2) }
        return from..<end
    }

    private mutating func readEnglishSubject(_ text: inout String) {
        text = W.cut("(?:\\bwith )?\\bno (?:subject|title)(?: line)?\\b", text)
        guard subject == nil else { return }
        let cue = "(?:just )?(?:tell|say|ask|write|let|thank|explain|mention|remind|invite|propose|suggest|confirm|apologi[sz]e|complain|send|saying|asking|telling|(?:the |its )?(?:body|text|message|content)|that says|i want|cc|copy)\\b"
        let next = "(?=\\s*[,;.]?\\s*(?:\u{1}|\u{2}|$)|\\s*[,;.]\\s*(?:(?:and|then|with) )*(?:\(cue)|(?:i|i'm|i'd|i've|he|she|we|they|it|it's|there|please|don't|to)\\b)|\\s+(?:and|then|with)\\s+(?:then )?\(cue)|\\s+(?:saying|asking (?:if|him|her|them|for)|telling (?:him|her|them))\\b)"
        for pattern in [
            "\\b(?:put|with|use|set|have)\\s+([^\u{1}\u{2}]+?)\\s+(?:as|for|in) (?:the |its |a )?(?:subject|title)(?: line)?\\b(?: (?:of|for|in|on) (?:the|an?|my|this) (?:new )?(?:\(Self.mailNoun)|message))?",
            "(?:\\b(?:with|and|has|make|put|as|under)\\s+)*(?:\\b(?:the|a|its)\\s+)?\\b(?:subject|titled|title|headed)\\b(?:\\s*(?:\\bline\\b|\\bof the (?:\(Self.mailNoun)|message)\\b|'s\\b|\\bis\\b|\\bshould (?:be|say)\\b|:|,))*\\s+([^\u{1}\u{2}]+?)\(next)",
        ] {
            guard let hit = W.ranges(pattern, text).first, let value = hit[1], let all = hit[0] else { continue }
            let said = W.tidy(String(text[value]))
            guard !said.isEmpty else { continue }
            subject = said
            text.replaceSubrange(all, with: " \u{2} ")
            return
        }
    }

    /// The text when it is given word for word.
    private static func englishWords(in text: String, kind: Kind) -> String? {
        // These announce what the text is about, not its words.
        let tells = "(?!that\\b|to\\b|an?\\b|the (?:text|message|same)\\b|something\\b|how\\b|about\\b|if\\b|whether\\b|him\\b|her\\b|them\\b|me\\b|back\\b|down\\b|for\\b|yes to\\b|no to\\b|hello to\\b|hi to\\b|thanks? (?:you )?(?:to|for)\\b(?! (?:the|your))|\u{2})"
        let their = "\\b(?:he|she|him|her|his|hers|they|them|their)\\b(?!'re with)"
        var patterns: [(String, Bool)] = [
            // With a colon or named, everything after is the text.
            ("(?<=\\S)[ ,]*(?:\\b(?:with|and|the|its|a)\\s+)*\\b(?:body|content|text|message)\\b(?:\\s*(?:\\bof the (?:\(mailNoun)|message)\\b|\\bis\\b|\\bshould (?:be|say)\\b|\\bsays?\\b|:|,))+\\s*([^\u{1}]+)$", false),
            ("(?<=\\S)[ ,]*(?:\\b(?:with|and|the|its)\\s+)+(?:body|content|text)\\s+\(tells)([^\u{1}]+)$", false),
            ("[,\u{2}]\\s*(?:body|content|text)\\s+\(tells)([^\u{1}]+)$", false),
            ("^[^:]{3,90}?\\s?(?<!\\d):\\s*([^\u{1}]+)$", false),
            ("\\b(?:that|which) (?:says|reads)(?: just)?\\s+\(tells)([^\u{1}]+)$", true),
            ("\\b(?:saying|(?:just |simply |and )?say)(?: just| simply)?\\s+\(tells)([^\u{1}]+)$", true),
            ("(?:^|\\s)(?:write|type|put)(?: in)?\\s+\(tells)(?!the\\b|my\\b|down\\b|up\\b|this\\b)([^\u{1}\u{2}]+?)(?: in(?:to)? (?:the|this) (?:message|chat|field|box)\\b.*)?$", false),
        ]
        if kind != .mail {
            patterns.append(("^\\W*(?:reply|respond|answer|write back|get back)(?: \u{2})?[ ,]+(?:with |just |simply )*\(tells)(?!politely|nicely|kindly|yes and|no and|in\\b|on\\b|asking\\b|explaining\\b|telling\\b|because\\b|\\w+ing (?:him|her|them|that|to)\\b)([^\u{1}\u{2}]+)$", false))
            patterns.append(("^\\W*\(chatVerb) \u{2}[ ,]*\(tells)(?!asking\\b|telling\\b|letting\\b|reminding\\b|on\\b|and\\b|when\\b|where\\b|what\\b)([^\u{1}\u{2}]+)$", true))
            patterns.append(("^\\W*send\\s+\(tells)(?!the\\b|my\\b|it\\b|this\\b|\(mailNoun))([^\u{1}\u{2}]+)$", false))
        }
        for (pattern, isLoose) in patterns {
            guard let said = W.first(pattern, text)?[1].map({ W.cut("\\s+", $0.replacingOccurrences(of: "\u{2}", with: " ")).trimmingCharacters(in: CharacterSet(charactersIn: " ,;:")) }), !said.isEmpty else { continue }
            // "Saying I'm happy with his price": to be put to the one who reads.
            if isLoose, W.has(their, said) { return nil }
            return said
        }
        return nil
    }

    // MARK: Forms

    private static let formNames = "first name|given name|last name|family name|surname|middle name|full name|company name|name|post ?code|zip code|zip|postal code|date of birth|birthday|departure date|return date|phone number|telephone number|mobile number|phone|telephone|mobile|cell|e-?mail address|e-?mail|street address|address|street|city|town|county|state|province|country|company|organi[sz]ation|employer|departure|arrival|from|to|destination|origin|date|time|subject|message|comments?|job title|occupation|profession|role|quantity|number of (?:people|guests|passengers)|guests|passengers"

    private mutating func readEnglishForm(_ request: String, labels: [String]) {
        let submit = "[ ,.;]*(?:\\b(?:and|then|but)\\b[ ,]*)*(?:\\b(?:don't|do not)\\s+|\\bwithout\\s+)?\\b(?:submit|send|submitting|sending)\\b(?: (?:it|the form|this|that|anything))?(?: yet| now)?[ .!]*$"
        sends = W.has(submit, request) && !W.has("\\b(?:don't|do not|without)\\s+(?:submit|send)", request)
        var text = W.cut(submit, request, with: "")
        text = W.cut("[ ,]*\\b(?:put|enter|type|add|write|use)(?: (?:that|this|it|those|them|these|all that))+(?: (?:in|into|on|for))? (?:the|this) (?:form|page)\\W*$", text, with: "")
        text = W.cut("^\\W*(?:(?:fill(?: (?:in|out|up))?|complete|do)\\s+)?(?:(?:in|on|out|up)\\s+)?(?:the|this|that|my)(?: \\w+)? (?:form|page)\\b(?: (?:in|out))?[ ,:]*(?:with\\b)?[ ,:]*", text, with: "")
        text = W.cut("\\s+(?:in|on|into) (?:the|this) form\\b", text, with: "")
        let verb = "(?:fill (?:in|out)|enter|put|type|set|write|complete|add|use|and|then|with|also)"
        let own = "(?:the |my |a |an )?"
        text = W.cut("^\\W*(?:\(verb)\\s+)+(?=\(own)(?:\(Self.englishNames(labels)))\\b(?! (?:in|as|for|to)\\b))", text, with: "")
        for part in W.cut("\\s*[,;]\\s*(?:and\\s+)?|\\s+and\\s+", text, with: "\u{3}").components(separatedBy: "\u{3}").map(W.tidy) where !part.isEmpty {
            let isSet = W.has("^\(verb) \(own)[^,]+? to ", part)
            let part = W.cut("^(?:\(verb)\\s+)+", part, with: "")
            if isSet, let hit = W.whole("\(own)(.+?)(?: (?:field|box))? to (.+)", part), let name = hit[1], let value = hit[2] {
                fields.append(FieldText(text: value, field: name))
            } else if let hit = W.whole("for \(own)(\(Self.englishNames(labels)))(?: (?:field|box))?,? (?:(?:put|enter|type|write|use|it's|it is) )?(.+)", part), let name = hit[1], let value = hit[2] {
                fields.append(FieldText(text: value, field: name))
            } else if let hit = W.whole("(.+?) (?:as|in|into|under|for|on) (?:\(own)(?:field|box) )?\(own)([\\p{L}][\\p{L}' -]*?)(?: (?:field|box|bit|line))?", part), let value = hit[1], let name = hit[2] {
                fields.append(FieldText(text: value, field: name))
            } else if let hit = W.whole("\(own)(\(Self.englishNames(labels)))\\b(?: (?:field|box))?(?:\\s*(?::|=|is|to|'s|should be))?\\s+(.+)", part), let name = hit[1], let value = hit[2] {
                fields.append(FieldText(text: value, field: name))
            } else if let hit = W.whole("\(own)([\\p{L}][\\p{L}' -]*?)(?:\\s*[:=]\\s*| is | to )(.+)", part), let name = hit[1], let value = hit[2] {
                fields.append(FieldText(text: value, field: name))
            } else if !fields.isEmpty, !W.has("^\\d+ (?:people|passengers|guests)|passengers$", part) {
                // "12 Lime Street, Bristol" was one value.
                fields[fields.count - 1].text += ", " + part
            }
        }
        // "Name Moore first name Zoe city Austin", without a pause.
        guard fields.count < 2 || fields.contains(where: { $0.text.count > 60 }) else { return }
        let hits = W.ranges("\\b(\(Self.englishNames(labels)))\\b(?:\\s*(?::|is|put))?\\s+", text)
        guard hits.count > fields.count, hits.first?[0]?.lowerBound == text.startIndex else { return }
        fields = hits.enumerated().compactMap { index, hit in
            let end = index + 1 < hits.count ? hits[index + 1][0]!.lowerBound : text.endIndex
            guard let all = hit[0], let name = hit[1], all.upperBound < end else { return nil }
            let value = W.tidy(W.cut("[ ,]+and\\s*$", String(text[all.upperBound..<end]), with: ""))
            return value.isEmpty ? nil : FieldText(text: value, field: String(text[name]))
        }
    }

    private static func englishNames(_ labels: [String]) -> String {
        let shown = labels.map { W.tidy(W.cut("\\s*(?:\\*|\\(.*\\)).*$", $0, with: "")) }.filter { $0.count > 1 && $0.count < 40 }
            .sorted { $0.count > $1.count }.map(NSRegularExpression.escapedPattern(for:))
        return (shown + [formNames]).joined(separator: "|")
    }

    /// Names people and pages use for the same field, French pages included.
    static let englishFields: [Set<String>] = [
        ["mail", "email", "e"], ["phone", "telephone", "mobile", "cell", "tel", "portable"], ["company", "organisation", "organization", "employer", "business", "societe", "entreprise"], ["postcode", "zip", "postal", "postcodes"],
        ["first", "given", "forename", "prenom"], ["surname", "last", "family", "nom"], ["city", "town", "ville"], ["message", "comment", "comments", "notes"], ["birth", "birthday", "dob", "naissance"], ["job", "occupation", "profession", "role", "position", "fonction"],
        ["departure", "from", "origin", "leaving", "depart"], ["arrival", "to", "destination", "arrivee"], ["subject", "title", "objet"], ["country", "pays"], ["state", "province", "region", "county"], ["guests", "people", "passengers", "travellers", "travelers"], ["address", "street", "adresse"],
    ]

    // MARK: Reminders, notes, events

    private mutating func readEnglishEntry(_ request: String) {
        var text = request
        if kind != .note, let range = W.moment(in: text) {
            when = W.tidy(String(text[range]))
            text.replaceSubrange(range, with: " \u{2} ")
            text = W.cut("\\bfor\\s+\u{2}", text, with: "\u{2}")
        }
        if let said = W.first("[\u{201C}\"]\\s*([^\u{201D}\"]+?)\\s*[\u{201D}\"]", text)?[1] {
            title = said
            return
        }
        let place = "(?:calendar|diary|agenda|schedule|reminders?(?: list)?|notes?(?: app)?|(?:to-?do|shopping|grocery|groceries) list)"
        text = W.cut("[ ,.;]*\\b(?:and |can you |could you |please |so )*(?:put|add|note|stick|pop|get|write|save|pencil)(?: (?:it|that|this|them))(?: down)?(?: (?:in|into|to|on|onto) (?:my |the )?\(place))?\\W*$", text, with: "")
        text = W.cut("[ ,.;]*\\b(?:and |can you |could you |please |so )*(?:set (?:me )?a reminder|remind me)(?: (?:about|of|for) (?:it|that|this))?\\W*$", text, with: "")
        text = W.cut("\\s*\\b(?:in|into|to|on|onto) (?:my |the |our )?\(place)\\b", text)
        let thing = "(?:reminder|note|event|calendar event|entry|slot)"
        let verb = "(?:remind (?:me|us)|don't let me forget|make sure i (?:remember|don't forget)|help me remember|put|add|set|make|create|take|keep|write|jot|note|schedule|book|plan|pencil|block|stick|pop|i need|need|new|arrange|leave|save)"
        let small = "(?: (?:up|in|out|off|down|this|that|me|to self))*(?:(?: (?:an?|the|my|new|quick|little|another|down))+(?= \(thing)))?"
        let link = "(?:called|titled|named|entitled|saying|that says|that|about|to|for|of|on|:|,|\u{2}\(kind == .note ? "|with" : ""))"
        let lead = kind == .event ? "(?:(?!\(thing))\(verb)\(small) \(thing)|\(verb)(?: (?:up|in|out|off|me|for)| an?(?= ))*|\(thing))" : "(?:\(verb)\(small)(?: \(thing))?|\(thing)(?: to self)?)"
        text = W.cut("^[\\s,\u{2}]*\(lead)(?![\\p{L}'])(?:\\s*\(link)(?![\\p{L}]))*\\s*", text, with: "")
        // "I've got a haircut", "I have to renew my card".
        // "Block out Monday morning for the plumber".
        if kind == .event, W.has("^(?:block|keep|reserve|hold)\\b", request) { text = W.cut("^[\\s,\u{2}]*(?:for )?the ", text, with: "") }
        text = W.cut("^[\\s,\u{2}]*(?:i(?:'ve| have)(?: got)?(?: to(?= ))?|i(?:'m| am)|we(?:'ve| have)(?: got)?(?: to(?= ))?|we(?:'re| are)|there(?:'s| is)|i(?:'ve)? got to|i must|i need to)\\s+\(kind == .event ? "(?:an?\\s+)?" : "")", text, with: kind == .note ? "$0" : "")
        let said = W.tidy(W.cut("\\s+(?:for|on|at|by|to|from)\\s*$", text.replacingOccurrences(of: "\u{2}", with: " "), with: ""))
            .replacingOccurrences(of: " in$", with: kind == .event && W.has("^(?:put|stick|pop|pencil)\\b", request) ? "" : " in", options: .regularExpression)
        title = said.isEmpty ? nil : said
    }
}

// MARK: Writing the text

extension FieldTask {
    var englishPrompt: String {
        let form = switch kind {
        case .chat: "a short message to someone they know: one or two plain sentences, with no greeting and no sign-off"
        case .reply: "the reply to an email: \"Hello,\", then one to three sentences"
        default: "an email: \"Hello,\", then one to three sentences"
        }
        let always = orders.writing.isEmpty ? "" : "\nAlways follow these wishes: " + orders.writing.joined(separator: "; ") + "."
        return """
            You write in the place of a person, who tells you what their text has to say. Write \(form), speaking to whoever will read it.
            Say "I" as if you were that person. "Him", "her" and "they" are the reader: "ask her if she's coming" becomes "Are you coming?".
            Keep the exact meaning. Keep every date, number and name, and add none. Say only what you are told to, nothing more.
            No subject, no signature, no brackets, no explanation: only the text.\(always)
            """
    }

    /// "Send an email to the council to complain about …" is about the rest.
    static func englishRequest(_ brief: String, kind: Kind) -> String {
        let says = "(?:tell|say|ask|let|explain|thank|inform|invite|propose|suggest|confirm|apologi[sz]e|complain|cancel|decline|refuse|accept|apply|report|remind|request|offer|find out|check|see|know|dispute|book|order|warn|turn down|congratulate|wish|give|mention|get|arrange|move|reschedule)"
        let doing = "(?:telling|saying|asking|letting|explaining|thanking|informing|inviting|proposing|suggesting|confirming|apologi[sz]ing|complaining|cancell?ing|declining|refusing|accepting|applying|reporting|reminding|requesting|offering|warning|turning down|congratulating|wishing|giving|mentioning)"
        let brief = W.cut("[ ,]*\\b(?:i'll (?:add|send|check|read) [^,]*|by (?:email|text))[ .?!]*$", brief, with: "")
        // What is asked for is before it: "a thank you email for the lessons".
        let ask = W.cut("^\\W*(?:and |then )?(?:(?:quickly |politely )?(?:send|write|draft|compose|prepare|shoot|fire off|drop|make|do|get|start|create|e-?mail|\(chatVerb)|reply|respond|answer|get back)\\b)(?: (?:back|off|up|ready|me|him|her|them))*\\s*(?:to(?= (?:the|my|a|an|our)\\b(?! \\w+ing)))?\\s*", brief, with: "")
        var gist = W.tidy(ask)
        if let hit = W.ranges("\\b(?:to (?:\\w+ly )?\(says)|\(says)|\(doing)|that|whether|if|because|about|i|i'm|i've|we)\\b", gist).first?[0], !W.has("^(?:an?|the|my) (?:[\\w-]+ ){0,3}(?:\(mailNoun)|message|note|text|reply|word|line)\\b", gist) {
            gist = String(gist[hit.lowerBound...])
        }
        // "An email to asking", "ready for the gym cancelling": the name went.
        gist = W.cut("^(?:to|for)\\s+(?=\\w+ing\\b|for\\b|to\\b)", W.cut("^ready for [^,]*?(?=\(doing))", gist, with: ""), with: "")
        let thing = kind == .chat ? "a message" : kind == .reply ? "a reply" : "an email"
        if W.has("^(?:an?|the|my) (?:[\\w-]+ ){0,3}(?:\(mailNoun)|message|note|text|reply|word|line)\\b", gist) { return "Write \(gist)" }
        if W.has("^(?:that|i|i'm|i've|i'll|we)\\b", gist) { gist = "to say " + W.cut("^that ", gist, with: "") }
        if W.has("^\(says)\\b", gist) { gist = "to " + gist }
        return "Write \(thing) \(W.tidy(gist))"
    }

    /// Requests of the same sort with their texts, for the writer.
    var englishExamples: [(String, String)] {
        kind == .chat
            ? [
                ("Write a message to tell her I'll be ten minutes late", "I'll be ten minutes late."), ("Write a message to ask him if he found his bag", "Did you find your bag?"),
                ("Write a message to suggest a pizza on Tuesday", "How about a pizza on Tuesday?"), ("Write a message to congratulate her on her driving test", "Congratulations on passing your driving test!"),
            ]
            : [
                ("Write an email to tell him I'll be away on Monday", "Hello,\n\nI'll be away on Monday.\n\nBest wishes"), ("Write a short test email", "Hello,\n\nThis is a test message.\n\nBest wishes"),
                ("Write an email to ask if she got my quote", "Hello,\n\nDid you get my quote?\n\nMany thanks"), ("Write an email to order ten loaves of rye bread", "Hello,\n\nI'd like to order ten loaves of rye bread.\n\nMany thanks"),
                ("Write an email to say my sink is still leaking, ask him when he can come", "Hello,\n\nMy sink is still leaking. When can you come?\n\nMany thanks"),
                ("Write a reply to turn down the invitation to the concert", "Hello,\n\nThank you for the invitation to the concert, but I won't be able to come.\n\nBest wishes"),
            ]
    }

    /// Without what comes after it: the writer now and then starts again.
    static func onlyOnce(_ lines: [String]) -> [String] {
        let start = "^(?:hello|hi|dear|good (?:morning|afternoon|evening))\\b.{0,40},$"
        guard let first = lines.firstIndex(where: { W.has(start, $0) }) else { return lines }
        let again = lines.indices.first { $0 > first && (W.has(start, lines[$0]) || W.has("^(?:let me|let's|here(?:'s| is)|or|alternatively|note)\\b.*:$", lines[$0])) }
        let kept = again.map { Array(lines[..<$0]) } ?? lines
        // Nothing comes after "Many thanks".
        let end = kept.indices.first { $0 > first && W.has("^(?:sincerely|yours(?: \\w+)?|(?:best|kind|warm) (?:regards|wishes)|(?:many )?thanks|thank you|cheers|regards|all the best)[,.!]*$", kept[$0]) }
        return end.map { Array(kept[...$0]) } ?? kept
    }

    /// The model speaks of itself, not for the person.
    static func isNoEnglishText(_ text: String) -> Bool {
        W.has("\\b(?:as an ai|i'?m an ai|language model|i (?:can't|cannot|can ?not|am unable to|'m not able to) (?:send|write|access|help with) (?:e-?mails?|messages?|that|this|your)|here(?:'s| is) (?:the|a|an|your) (?:\\w+ )?(?:e-?mail|message|reply|draft|text)|please provide|write (?:an?|the) (?:e-?mail|message|reply))\\b", text)
    }
}
