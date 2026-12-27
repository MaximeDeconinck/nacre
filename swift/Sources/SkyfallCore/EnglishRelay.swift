import Foundation

// ---------------------------------------------------------------------------
// EnglishRelay: "take the address in this email and open it in Maps"
//
// The verbs come out as the infinitives Relay.swift knows ("take" is
// "prendre"), so what one part hands to the next is decided the same way in
// both languages. The page has a language of its own: its dates, amounts and
// addresses are looked for as British, American and French pages write them.
// ---------------------------------------------------------------------------

extension Relay {
    private typealias W = Wording

    // MARK: Orders

    private static let englishVerbs: [String: String] = {
        var table: [String: String] = [:]
        for (infinitive, forms) in [
            "prendre": "take grab get fetch pull lift note_down", "copier": "copy", "extraire": "extract", "relever": "spot", "garder": "keep hold remember", "ouvrir": "open", "lancer": "launch start play run begin shuffle",
            "fermer": "close shut", "quitter": "quit exit leave", "mettre": "put stick pop place drop set turn switch slip", "ajouter": "add append insert include", "coller": "paste", "envoyer": "send forward email mail text message whatsapp dm shoot ping",
            "appeler": "call phone ring dial", "chercher": "search google look hunt", "trouver": "find locate", "verifier": "check verify", "regarder": "see watch view", "montrer": "show display", "aller": "go visit head navigate jump", "cliquer": "click tap",
            "appuyer": "press hit push", "descendre": "scroll", "ecrire": "write jot", "taper": "type", "saisir": "enter", "noter": "note", "dire": "say tell", "demander": "ask", "repondre": "reply answer respond", "rediger": "draft compose",
            "enregistrer": "save", "imprimer": "print", "telecharger": "download", "supprimer": "delete remove erase trash bin", "archiver": "archive", "deplacer": "move drag", "marquer": "mark flag tick star", "creer": "create", "faire": "make do draw", "traduire": "translate",
            "resumer": "summarise summarize sum", "couper": "mute cut silence", "pivoter": "rotate flip", "rappeler": "remind", "lire": "read listen", "choisir": "choose pick", "selectionner": "select highlight", "partager": "share", "programmer": "schedule plan",
            "reserver": "book reserve", "bloquer": "block pencil", "comparer": "compare", "agrandir": "zoom enlarge", "actualiser": "refresh reload", "annuler": "undo cancel", "renommer": "rename", "trier": "sort", "filtrer": "filter", "acheter": "buy order", "payer": "pay",
            "revenir": "return", "donner": "give", "epingler": "pin", "joindre": "attach", "convertir": "convert", "calculer": "calculate", "remplir": "fill", "organiser": "organise organize arrange", "corriger": "correct fix proofread", "activer": "enable activate", "desactiver": "disable deactivate",
            "entourer": "circle underline", "inviter": "invite", "remplacer": "replace swap", "baisser": "lower", "augmenter": "raise increase", "eteindre": "stop pause", "mesurer": "measure", "utiliser": "use",
        ] { for form in forms.split(separator: " ") { table[String(form)] = infinitive } }
        return table
    }()
    /// These name things as often as they order them: "the name and email".
    private static let alsoNouns: Set<String> = [
        "email", "mail", "text", "message", "call", "phone", "ring", "note", "book", "order", "mark", "print", "search", "copy", "play", "share", "set", "sort", "check", "look", "find", "watch", "place", "start", "show", "turn", "close", "open", "run", "push", "hit", "pick", "cut", "plan", "block", "draft", "answer", "reply", "star",
        "flag", "drop", "view", "visit", "return", "fix", "stop", "order", "move", "select", "click", "point", "stick", "pop", "spot", "hold", "leave", "keep", "bin", "head", "jump", "filter", "map", "whatsapp", "sum", "measure", "use", "swap", "pin", "circle", "remind", "read", "shoot", "ping", "display", "press", "save", "pause", "shuffle",
    ]
    private static let fillers = "(?:(?:and|then|also|now|next|after that|afterwards|once (?:that's|it's|you're|you've) (?:done|open|there|finished)|when (?:that's|it's|you're) (?:done|open|there|finished)|so|uh+|um+|er+|please|just|quickly|finally|first|you can|you could|can you|could you|would you|i'd like you to|i want you to|i need you to|go ahead and|try and|try to|and then|there|over there|in there|in it)[ ,]+)*"

    static func englishOrder(_ clause: String) -> (verb: String, pronoun: String?, rest: String)? {
        let text = W.cut("^\\W*\(fillers)", clause.replacingOccurrences(of: "\u{2019}", with: "'"), with: "")
        // "I'm taking the train", "the total is due": said, not ordered.
        guard let hit = W.ranges("^(\\p{L}+)(?![\\p{L}'-])(?: (it|them|him|her|that|this|these|those)(?=[ ,.!?:]|$))?[ ,:]*(.*)$", text).first, let word = hit[1], let tail = hit[3] else { return nil }
        let said = text[word].lowercased()
        // "Work out twelve times thirty-five" orders, "work is fine" does not.
        guard var verb = englishVerbs[said] ?? (["work", "figure"].contains(said) && W.has("^out\\b", String(text[tail])) ? "calculer" : nil) else { return nil }
        var pronoun = hit[2].map { text[$0].lowercased() }, rest = String(text[tail])
        // "Take that number": it goes with the noun.
        if let one = pronoun, ["that", "this", "these", "those", "her"].contains(one), let next = French.plain(rest).first, !["in", "into", "on", "onto", "to", "with", "down", "up", "from", "for", "as", "and", "the", "a", "an", "my", "off", "by", "at"].contains(next) {
            (pronoun, rest) = (nil, one + " " + rest)
        }
        let next = French.plain(rest).first
        if alsoNouns.contains(said), pronoun == nil {
            guard let next, !["is", "are", "was", "were", "of", "and", "or", "from", "s", "says", "said", "here", "there"].contains(next) || said == "search" && next == "from" else { return nil }
        }
        switch said {
        case "look", "watch": if next == "at" { verb = "regarder" }
        case "go", "get", "head": if next == "back" { verb = "revenir" }
        case "note": if next == "that" { rest = W.cut("^that ", rest, with: "") }
        case "give": if W.has("\\ba (?:call|ring|bell)\\b", rest) { verb = "appeler" }
        case "make": if W.has("^(?:a |the )?(?:phone )?call to\\b", rest) { verb = "appeler" }
        // "Pick up the kids" orders nothing here.
        case "pick": if next == "up" { return nil }
        case "turn", "switch", "set": if ["down", "up", "off", "on"].contains(next ?? "") || W.has(" (?:down|up|off|on)$", rest) { verb = "activer" }
        default: break
        }
        return (verb, pronoun, rest)
    }

    private static let englishWriting: Set<String> = ["ecrire", "taper", "saisir", "noter", "repondre", "dire", "rediger", "demander", "rappeler"]
    /// What can follow a text that was dictated.
    private static let englishAfterText: Set<String> = [
        "ouvrir", "envoyer", "cliquer", "enregistrer", "fermer", "creer", "appuyer", "imprimer", "lancer", "chercher", "copier", "coller", "partager", "quitter", "aller", "revenir", "supprimer",
    ]

    static func englishMayBegin(_ clause: String, after first: String) -> Bool {
        guard let next = englishOrder(clause) else { return false }
        guard let own = englishOrder(first) else { return true }
        return !isMore(next, after: own, saying: first) && !(own.verb == "envoyer" && ["dire", "demander"].contains(next.verb))
    }
    /// What comes next still belongs to the order before it.
    private static func isMore(_ next: (verb: String, pronoun: String?, rest: String), after own: (verb: String, pronoun: String?, rest: String), saying before: String) -> Bool {
        // "Write we're off then sleep well": still the text. "Add call the
        // plumber, buy bread": a list of things to do.
        let isList = ["ajouter", "mettre"].contains(own.verb) && englishOrder(W.cut("^(?:(?:at|to|in|on) the (?:very )?(?:end|top|bottom|start|beginning)(?: of (?:the|my|this|that) \\w+)?|(?:to|in|on) (?:the|my|this|that) (?:note|list|reminders?|(?:to-?do|shopping) list))[ ,:]+", own.rest, with: "")) != nil && own.pronoun == nil
        if englishWriting.contains(own.verb) || isList, !own.rest.isEmpty, !englishAfterText.contains(next.verb) || isList && ["aller", "chercher"].contains(next.verb) { return true }
        // "Put it on the left and make it half the screen": the same thing.
        return next.verb == "faire" && next.pronoun == "it" && W.has("^(?:half|full|as|the|two|big|small|wide|fill|take up|cover)", next.rest) && W.has("\\bwindow\\b", before)
    }

    static let englishJoints = "\\s*[,;:.]\\s+(?:(?:and then|and after that|after that|and|then|next)\\s+)?|\\s+(?:and then|and after that|after that|and also|and|then)\\s+"

    static func englishClauses(_ text: String) -> [String] {
        // "Before you close the tab, add …": the other way round.
        if let hit = W.whole("before (?:you )?(\\w+)(ing)? ([^,]+), (.+)", text), let first = hit[1], let rest = hit[3], let order = hit[4], englishOrder(order) != nil {
            let verb = hit[2] == nil ? first : englishVerbs[first] != nil ? first : first + "e"
            if englishOrder(verb + " " + rest) != nil { return [order, verb + " " + rest] }
        }
        let quotes = W.ranges("\"[^\"]*\"|\u{201C}[^\u{201D}]*\u{201D}", text).compactMap { $0[0] }
        var found: [String] = [], start = text.startIndex
        for joint in W.ranges("\\s*[,;.]?\\s+(?:and then|then|and after that|after that|and also|and|once (?:that's|it's) (?:done|open),?)\\s+|\\s*[,;]\\s*|[.!?]\\s+", text).compactMap({ $0[0] }) where joint.lowerBound >= start && !quotes.contains(where: { $0.overlaps(joint) }) {
            let before = String(text[start..<joint.lowerBound]), after = String(text[joint.upperBound...])
            guard let next = englishOrder(after), let own = englishOrder(before) ?? englishOrder(found.last ?? "") else { continue }
            if W.has("\\b(?:saying|that says|which says|that reads)\\b", before), !englishAfterText.contains(next.verb) { continue }
            if isMore(next, after: own, saying: before) { continue }
            found.append(before)
            start = joint.upperBound
        }
        found.append(String(text[start...]))
        return found.map { clause in
            let said = clause.trimmingCharacters(in: CharacterSet(charactersIn: " ,;."))
            // "Afterwards go to Calculator" is asked for without its "afterwards"; "next song" is whole.
            let bare = W.cut("^(?:(?:and|then|also|now|next|after that|afterwards|finally|lastly|first)[ ,]+)+", said, with: "")
            return englishOrder(bare) != nil ? bare : said
        }.filter { !$0.isEmpty }
    }

    // MARK: Cutting

    static func readEnglish(_ request: String) -> Relay? {
        var text = W.bare(request).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        // "The address of the flat, open it in Google Maps".
        if englishOrder(text) == nil, let comma = text.firstIndex(of: ","), let second = englishOrder(String(text[text.index(after: comma)...])), second.pronoun != nil, let kind = englishNamed(String(text[..<comma]))?.0,
            kind != .email || text.lowercased().contains("address"), englishDateRange(String(text[..<comma])) == nil, englishPlace(second.rest) != nil || ["appeler", "garder", "noter", "copier"].contains(second.verb) {
            text = "take " + text.replacingCharacters(in: comma...comma, with: " and")
        }
        // "Don't accept the cookies, refuse all": what must not be done is no step.
        let all = englishClauses(text), wanted = all.filter { !W.has("^(?:do not|don't|never)\\b", $0) }
        if wanted.count == 1, wanted.count < all.count { return Relay(parts: [.step(wanted[0])]) }
        let parts = englishParts(wanted), takes = parts.contains { if case .take = $0 { true } else { false } }
        // One message with all it has to say is one thing to do.
        if !takes, englishOrder(text).map({ ["envoyer", "rediger", "ecrire", "repondre", "dire", "demander", "remplir"].contains($0.verb) }) ?? true, wanted.dropFirst().allSatisfy({ englishOrder($0).map { ["envoyer", "dire", "demander"].contains($0.verb) } ?? true }),
            let task = FieldTask.readEnglish(text, place: .other, labels: []), task.isFilledIn { return nil }
        guard parts.count >= 2 else { return englishPointsAtName(text) ? taken(.name, from: request) : nil }
        return Relay(parts: parts)
    }

    private static let englishThings = "restaurant|hotel|museum|bar|pub|caf[eé]|shop|store|town|city|film|movie|book|novel|series|show|album|song|exhibition|artist|singer|actor|actress|author|writer|product|company|firm|brand|dish|recipe|game|band|group|wine|model|podcast|magazine|place|flat|apartment|venue|theatre|theater|cinema|neighbou?rhood|festival|concert|gig|doctor"
    static func englishThing(in text: String) -> String? { W.first("\\b(?:this|that) (?:\(englishThings))\\b", text)?[0]?.lowercased() }
    static func englishAnyThing(in text: String) -> String? {
        englishThing(in: text) ?? W.first("\\b(?:this|that) (?!evening|morning|afternoon|week|weekend|night|month|year|one|is|was|will|e-?mail|message|site|link|page|note|file|folder|document|photo|picture|tab|window|app|text|button)\\p{Ll}{3,}", text)?[0]?.lowercased()
    }
    private static func englishPointsAtName(_ text: String) -> Bool {
        guard let order = englishOrder(text), englishSearchers.contains(order.verb), englishDestination(text) != nil else { return false }
        return englishThing(in: text) != nil
    }

    private static let englishTakers: Set<String> = ["prendre", "copier", "recuperer", "relever", "extraire", "garder", "noter", "trouver", "chercher", "regarder", "lire", "selectionner", "verifier", "choisir"]
    private static let englishSearchers: Set<String> = ["chercher", "trouver", "regarder", "verifier", "montrer", "aller", "comparer", "faire"]
    private static let englishMovers: Set<String> = ["mettre", "ajouter", "coller", "envoyer", "partager", "ouvrir", "noter", "copier", "bloquer", "ecrire", "marquer", "programmer", "enregistrer", "taper", "saisir", "garder"]
    /// It is on the screen, and not a thing to look for in the world.
    private static let englishHere = "this|these|here|there|shown|selected|highlighted|mentioned|mentions?|recommend\\w*|talks? about|on (?:the|this) (?:page|screen|site)|(?:in|from|on|of) (?:the|this|my|that) (?:e ?mail|message|note|notes|article|bill|invoice|quote|letter|text|page|document|listing|booking|recipe|chat)|i wrote|i noted|\\w+ sent"

    private static let englishKinds: [(What, String)] = [
        (.email, "e ?mail address(?:es)?|(?:contact|support|work|personal) e ?mail|(?<= (?:his|her|their|s) )e ?mail"),
        (.link, "links?|url|web address"),
        (.address, "(?<!mail )(?<!web )address(?:es)?"),
        (.phone, "(?:(?:tele)?phone|mobile|cell|landline|office|emergency|contact|work|home) (?:phone )?numbers?|(?:tele)?phone|(?<!tracking )(?<!order )(?<!booking )(?<!customer )(?<!client )(?<!account )(?<!confirmation )(?<!flight )(?<!policy )(?<!case )(?<!ticket )(?<!invoice )(?<!bill )(?<!reservation )(?<!reference )(?<!serial )(?<!parcel )(?<!package )number"),
        (.code, "(?:\\w+ )?codes?|(?:\\w+ )?reference(?: number)?|ref|(?:tracking|order|booking|customer|client|account|confirmation|flight|policy|case|ticket|invoice|bill|reservation|reference|serial|parcel|package) (?:number|no|id)|password|pin"),
        (.amount, "(?:total )?amounts?(?: due)?|prices?|totals?|costs?|rent|fees?|deposit|balance|budget|salary|how much.*"),
        (.date, "(?:due |expiry |end |start |new |\\w+ )?dates?|(?:start |opening |arrival |departure )?times?|hours|day|appointments?|deadline|booking|reservation|meeting|event|concert|gig|party|departure|arrival|delivery"),
        (.title, "titles?|headline|subject(?: line)?"),
        (.summary, "summary|(?:key|main) points|gist"),
        (.selection, "selection|(?:selected|highlighted) \\w+|(?:text|passage|paragraph|sentence|words?|part|bit) i (?:ve |have )?(?:selected|highlighted)"),
        (.name, "names?|sender|contact|author"),
    ]

    /// The value a clause names and how it was said.
    static func englishNamed(_ text: String) -> (What, said: String)? {
        let words = " " + French.plain(text).joined(separator: " ") + " "
        if W.has(" (?:what|everything|the (?:text|part|bit)) (?:i|i ve|i have) (?:just )?(?:selected|highlighted) ", words) { return (.selection, text) }
        var best: (What, at: Int, length: Int)?
        for (what, pattern) in englishKinds {
            guard let hit = W.ranges(" (?:the|this|that|these|those|my|his|her|their|our|its|s|a|an|new) (?:\\w+ ){0,3}?(\(pattern))(?= )", words).first?[1] else { continue }
            let at = words.distance(from: words.startIndex, to: hit.lowerBound), length = words.distance(from: hit.lowerBound, to: hit.upperBound)
            // "The booking reference": the last word says what it is.
            if best == nil || at + length > best!.at + best!.length && at <= best!.at + best!.length + 1 || at + length < best!.at || at + length == best!.at + best!.length && length > best!.length { best = (what, at, length) }
        }
        if best == nil, W.has(" how much ", words) { return (.amount, text) }
        return best.map { ($0.0, text) }
    }

    /// Where something goes: "in Maps", "to my calendar", "on Google".
    static func englishPlace(_ text: String) -> (name: String, range: Range<String.Index>)? {
        let folded = text.replacingOccurrences(of: "\u{2019}", with: "'")
        var found: (String, Range<String.Index>)?
        // Each word like "in" may open the one that counts.
        for lead in W.ranges("(?:^|\\s)(?:in|into|on|onto|to|with|using|via|through|over|at)\\s+(?:(?:the|my|a|an|our)\\s+)?(?:new\\s+)?(?=[\\p{L}\\d])", folded).compactMap({ $0[0] }) {
            guard let end = W.ranges("^[\\p{L}\\d][\\p{L}\\d .']*?(?=$|[,;:?!]|\\s+(?:the|a|an|my|this|that|these|for|to|with|and|in|on|from|at|by|where|which|who|so|as|please|about|called)\\b)", String(folded[lead.upperBound...])).first?[0] else { continue }
            let name = String(String(folded[lead.upperBound...])[end])
            guard englishTool(name) != nil else { continue }
            let upper = folded.index(lead.upperBound, offsetBy: name.count)
            found = (name, lead.lowerBound..<upper)
        }
        return found
    }

    static func englishTool(_ name: String) -> Tool? {
        let kinds: Set<String> = ["spreadsheet", "document", "file", "page", "site", "website", "app", "application", "sheet", "account"]
        let words = French.plain(name.replacingOccurrences(of: "'", with: "")), said = words.filter { !["the", "a", "an", "my", "our", "new"].contains($0) && !kinds.contains($0) }.joined(separator: " ")
        switch said {
        case "": return words.contains("spreadsheet") ? .app("Numbers") : nil
        case "maps", "map", "apple maps": return .maps
        case "google maps", "waze": return .googleMaps
        case "calendar", "diary", "google calendar", "apple calendar", "schedule", "agenda": return .calendar
        case "note", "notes", "apple notes", "notepad", "budget note": return .notes
        case "reminder", "reminders", "to do list", "todo list", "to do", "shopping list", "todos": return .reminders
        case "mail", "email", "gmail", "apple mail", "e mail", "outlook": return .mail
        case "messages", "message", "text", "imessage", "sms", "text message", "whatsapp", "signal", "telegram", "slack", "teams", "messenger": return .messages
        case "google translate", "translate", "deepl", "translator": return .translate
        case "web", "internet", "net", "google": return .site("google")
        default: break
        }
        // "My budget note": a note, whichever it is.
        if words.last == "note" || words.last == "notes" { return .notes }
        if KnownSite.named(said) != nil || ["tripadvisor", "booking", "airbnb", "ebay", "etsy", "spotify web", "imdb", "goodreads"].contains(said) { return .site(said) }
        guard words.count <= 4 else { return nil }
        if let app = AppIndex.shared.resolve(said).singleApp { return .app(app.name) }
        return English.siteAddress(said) != nil ? .site(said) : W.has("\\b(?:website|site)$", name) ? .site(said) : nil
    }

    /// The app, site or kind of thing a request names, wherever it stands.
    static func englishDestination(_ request: String) -> Tool? {
        let all = " " + French.plain(request).joined(separator: " ") + " "
        func says(_ pattern: String) -> Bool { W.has(" (?:\(pattern)) ", all) }
        if says("google maps") { return .googleMaps }
        if says("translate|translation") { return .translate }
        if let place = englishPlace(request), let tool = englishTool(place.name) { return tool }
        if says("directions|route|how (?:do|can|would) (?:i|we) get (?:to|there)|the way to") { return .maps }
        if says("calendar|diary|block out") { return .calendar }
        if says("reminders?|remind me") { return .reminders }
        if says("(?:an?|by|via) (?:\\w+ )?(?:e ?mail)|gmail") && !says("got|received|delete") || W.has("^(?:please )?e-?mail \\S", request) { return .mail }
        if says("(?:a|by|via) (?:text|message|sms)|whatsapp|signal|teams|messenger|telegram|slack|imessage") || W.has("^(?:please )?(?:text|message) \\S", request) { return .messages }
        if says("(?:a|my|new|the) (?:new |quick )?notes?") { return .notes }
        if says("spreadsheet|excel|numbers") { return .app(says("excel") ? "Microsoft Excel" : "Numbers") }
        for word in French.plain(request) where KnownSite.named(word) != nil && word != "x" { return .site(word) }
        if says("google (?:it|this|that|the)") { return .site("google") }
        return says("call|phone|ring|dial|give (?:\\w+ ){1,3}a (?:call|ring|bell)") ? .app("FaceTime") : nil
    }

    private static func englishRefersBack(_ clause: String) -> Bool {
        guard let order = englishOrder(clause) else { return false }
        return order.pronoun != nil || W.has("\\b(?:it|them|that|this|there)\\b(?! \\p{Ll}+ (?:is|was))", order.rest)
    }

    private static func englishParts(_ clauses: [String]) -> [Part] {
        var parts: [Part] = []
        for (index, clause) in clauses.enumerated() {
            guard let order = englishOrder(clause) else { parts.append(.step(clause)); continue }
            let words = " " + French.plain(clause).joined(separator: " ") + " "
            func says(_ pattern: String) -> Bool { W.has(" (?:\(pattern)) ", words) }
            if parts.contains(where: { if case .take = $0 { true } else { false } }) {
                let names = englishNamed(order.rest).map { $0.0 != .title && !says("an?") } ?? false
                parts.append(englishRefersBack(clause) || names || ["coller", "appeler", "traduire"].contains(order.verb) && French.plain(clause).count <= 5 ? .use(clause) : .step(clause))
                continue
            }
            var value = englishNamed(order.rest)
            // "The meeting" alone is no date to take, unless a calendar wants it.
            let place = englishPlace(order.rest), tool = place.flatMap { englishTool($0.name) }
            let isVague = value?.0 == .date && !says("dates?|times?|deadline|hours|when|day")
            if isVague, tool != .calendar && tool != .reminders { value = nil }
            if clause.contains("@") { value = nil }
            let isHere = says(englishHere) || value?.0 == .selection
            let goesOn = clauses.dropFirst(index + 1).contains { englishRefersBack($0) && !W.has("^\\W*(?:shuffle|play)(?: it| them)?\\W*$", $0) && !["selectionner", "cliquer", "fermer", "supprimer", "lire", "imprimer", "telecharger", "enregistrer", "agrandir", "corriger", "faire"].contains(englishOrder($0)?.verb ?? "") }

            if order.verb == "resumer" || order.verb == "faire" && value?.0 == .summary {
                parts.append(.take(.summary, said: clause))
                if let place { parts.append(.use("put it in " + place.name)) }
                continue
            }
            let isDefinite = says("the|this|that|these|my|his|her|their|its|s|what|how much|when|where")
            let opens = French.plain(order.rest).first ?? ""
            // "Take the address in this email": something else says what it is for.
            if englishTakers.contains(order.verb), index + 1 < clauses.count, isDefinite, !(order.verb == "chercher" && W.has("^for (?!the |this |that )", order.rest)),
                value != nil && !(englishSearchers.contains(order.verb) && !isHere && !goesOn) || goesOn && order.pronoun == nil && !opens.isEmpty && !["a", "an", "some", "screenshot"].contains(opens),
                !(value == nil && ["regarder", "lire", "verifier", "selectionner", "choisir"].contains(order.verb)), !(value == nil && says("a|an") && !isHere), place == nil || tool == .mail || isHere {
                parts.append(.take(value?.0 ?? .other, said: clause))
                continue
            }
            // "Text Charlie the rent is paid": a sentence, not a value.
            if ["ecrire", "envoyer", "dire", "repondre", "taper", "noter"].contains(order.verb), W.has(" (?:the|my|this) \\w+ (?:is|are|was|were|has|have|will|starts?|ends?) | (?:i|we|he|she|they) (?!sent|wrote|noted|selected|highlighted|mention|recommend)", words), !isHere {
                parts.append(.step(clause))
                continue
            }
            // "Add this date to my calendar", "email the reference to Leo".
            let isSent = tool == .mail || tool == .messages || order.verb == "envoyer" || says("by (?:email|text|message)")
            if isDefinite, let value, !givesIt(value.0, clause), place != nil || isSent || ["appeler", "traduire", "garder", "noter"].contains(order.verb) || order.verb == "montrer" && value.0 == .address,
                isHere || englishMovers.contains(order.verb) && (![.title, .date, .name, .summary].contains(value.0) || value.0 == .date && (tool == .calendar || tool == .reminders)) || order.verb == "appeler" {
                parts += [.take(value.0, said: clause), .use(clause)]
                continue
            }
            // "Set a reminder for the payment deadline".
            if let value, value.0 == .date, !isVague, ["activer", "mettre", "faire", "creer", "ajouter"].contains(order.verb), says("reminder|event"), says("for the \\w+(?: \\w+){0,3}|on the \\w+ date") {
                parts += [.take(.date, said: clause), .use(clause)]
                continue
            }
            // "Look on Amazon for the book the article talks about".
            if value == nil, place != nil, englishSearchers.contains(order.verb) || englishMovers.contains(order.verb), says("mentions?|mentioned|talks? about|talking about|recommends?") {
                parts += [.take(.other, said: clause), .use(clause)]
                continue
            }
            parts.append(.step(clause))
        }
        let takes = parts.contains { if case .take = $0 { true } else { false } }, uses = parts.contains { if case .use = $0 { true } else { false } }
        // "Copy the number then open the calculator": the copy was the purpose.
        let isCopy = parts.contains { if case .take(_, let said) = $0 { copies(said) } else { false } }
        if takes, !uses, case .step(let last)? = parts.last, !isCopy || !["ouvrir", "lancer", "cliquer", "appuyer", "fermer", "quitter"].contains(englishOrder(last)?.verb ?? "") { parts[parts.count - 1] = .use(last) }
        return parts
    }

    // MARK: What the model is asked about

    static func englishLeavesOut(_ request: String) -> Bool {
        let plain = " " + French.plain(request).joined(separator: " ") + " "
        let shown = "(?:this|that|these|those) (?!evening|morning|afternoon|week|weekend|night|month|year|is|was|one|mac|computer|e ?mail|message|note|page|site|file|folder|document|photo|picture|tab|window|app|text|button|link|field|conversation|list|video|with|in|on|to|and|for)\\w+"
        let known = "(?:the|his|her|their|its|s) (?:\\w+ )?(?:reference|date|code|number|address|price|amount|total|title|name|link|slot|times?|hours|deadline|balance|phone)"
        return W.has(" (?:\(shown)|\(known)|until when|due date) ", plain) || englishDestination(request) != nil && W.has(" (?:what (?:day|time)|how much|when (?:the|it|they)) ", plain)
    }

    static func englishNeeded(_ request: String, on page: String) -> What? {
        let plain = " " + French.plain(request).joined(separator: " ") + " "
        let isCall = !plain.contains(" remind me ") && !W.has("^ (?:please )?(?:add|put|write|note|jot|stick|pop) ", plain) && W.has(" (?:call|phone|ring|dial|give (?:\\w+ ){1,3}a (?:call|ring|bell)) ", plain)
        let what: What? = switch englishDestination(request) {
        case .calendar?: .date
        case .maps?, .googleMaps?: .address
        case .mail?: .email
        default: isCall ? .phone : nil
        }
        guard let what, !givesIt(what, request), !candidates(what, in: page).isEmpty else { return nil }
        // "Lunch on Monday at 3": said, not to be read.
        if what == .date, W.moment(in: request) != nil || !W.has(" (?:put|add|note|block|schedule|remind|pencil|pop|stick|save|mark|create|make|set|book|enter) ", plain) { return nil }
        // "From Bath station to the cathedral": the places are said.
        if what == .address, French.split(request).dropFirst().contains(where: { word in request[word.range].first?.isUppercase == true && !["maps", "google", "waze", "mac", "i", "apple"].contains(word.plain) }) { return nil }
        // Someone by name: who that is, the mail app knows.
        if what == .email, W.has("(?-i:\\b(?:to|for|[Ee]mail) \\p{Lu})", request) { return nil }
        return what
    }

    static func englishKind(in request: String) -> What? {
        let plain = " " + French.plain(request).joined(separator: " ") + " "
        if W.has(" (?:(?:tele)?phone|mobile|cell) numbers? ", plain) { return .phone }
        if W.has(" (?:password|reference|(?:door|gate|pickup|booking|entry|promo|discount|access|wifi) code|(?:tracking|order|booking|customer|client|account|confirmation|flight|policy|case|ticket|invoice|reservation|serial) (?:number|reference|id)) ", plain) { return .code }
        return nil
    }

    static func englishMayTake(_ request: String) -> Bool {
        // "Remind me on Friday to pick up the package": the day is said.
        if W.has("^(?:please )?remind (?:me|us)\\b", request), W.moment(in: request) != nil, !W.has("\\b(?:this|that|these|those|it|due|deadline|expir\\w+)\\b", request) { return false }
        return French.plain(request).count >= 4 && !englishIsAsked(request) && !request.contains("@") && !W.has("\\bat \\w+ dot \\w+", request) && englishDestination(request) != nil && !FieldTask.saysItsText(request) && !englishLooksUpAName(request)
    }

    /// "Search for Simon and Garfunkel on Spotify": the name is said.
    static func englishLooksUpAName(_ request: String) -> Bool {
        let text = W.bare(request)
        guard englishNamed(text) == nil, let hit = W.ranges("^(?:search|look|find|google|play|open|show me|put on|go to|get)(?: (?:for|up|on))* (.+?) (?:on|in|with|using) \\S+(?: \\S+)?$", text).first?[1] else { return false }
        let words = text[hit].split(separator: " ")
        guard Set(words.map { $0.lowercased() }).isDisjoint(with: ["this", "that", "these", "those", "it", "them", "their", "his", "her", "its"]) else { return false }
        return words.contains { $0.first?.isUppercase == true }
    }

    static func englishIsAsked(_ request: String) -> Bool {
        let text = W.bare(request)
        guard request.hasSuffix("?") && englishOrder(text) == nil || English.asks(text) || W.has("^(?:what|which|who|when|where|why|how|is|are|was|does|do|did|has|have)\\b", text) else { return false }
        // "How much is it? Put the price in my note": an order comes after.
        return text.split(whereSeparator: { ",.;:?!".contains($0) }).allSatisfy { englishOrder(String($0)) == nil }
    }

    static func englishMayBeAny(_ request: String) -> Bool { French.plain(request).count >= 4 && !FieldTask.saysItsText(request) && !englishIsAsked(request) }

    static func englishCallsAPlace(_ request: String) -> Bool {
        !givesIt(.phone, request) && W.has("\\b(?:call|phone|ring) (?:up )?the \\p{L}+|\\bgive the (?:\\w+ ){1,3}a (?:call|ring|bell)\\b", request)
    }

    // MARK: Finding it

    private static let monthName = "(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\\b\\.?"
    private static let dayName = "(?:(?:mon|tue(?:s)?|wed(?:nes)?|thu(?:rs)?|fri|sat(?:ur)?|sun)(?:day)?)\\b\\.?"
    private static let hourName = "(?:\\d{1,2}(?:[:.]\\d{2})? ?(?:am|pm|a\\.m\\.|p\\.m\\.)|\\d{1,2}:\\d{2}|noon|midday|midnight)(?![\\d])"

    /// What English pages write; the French ways come after.
    static func englishPattern(_ what: What) -> String? {
        switch what {
        case .phone:
            return "(?<![\\d.#-])(?:\\+\\d{1,3}(?:[ .-]?\\(?\\d{1,4}\\)?){2,5}|\\(\\d{2,5}\\)[ .-]?\\d{3,4}[ .-]?\\d{3,4}|(?:1[ .-])?[2-9]\\d{2}[ .-]\\d{3}[ .-]\\d{4}|0\\d{2,4}[ .-]?\\d{3,4}[ .-]?\\d{3,4})(?![\\d-])"
        case .amount:
            let number = "\\d{1,3}(?:,\\d{3})+(?:\\.\\d{1,2})?|\\d+(?:\\.\\d{1,2})?"
            return "(?:(?:US|CA|AU?|NZ)?\\$|£|€)\\s?(?:\(number))(?![\\d,]*\\d)(?: ?(?:million|billion|bn|m|k)\\b)?|(?<![\\d,.])(?:\(number)) ?(?:pounds|dollars|euros|USD|GBP|EUR)\\b"
        case .address:
            let kind = "(?:street|st|road|rd|avenue|ave|lane|ln|drive|dr|way|court|ct|place|pl|square|sq|terrace|crescent|close|gardens|grove|hill|park|row|mews|walk|parade|boulevard|blvd|highway|hwy|parkway|pkwy|plaza|circle|trail|quay|wharf|green|broadway|yard)"
            let city = "(?:,?\\s+(?-i:[A-Z][\\w'’.-]+(?: (?:[A-Z][\\w'’.-]+|upon|on|of|the))*))"
            let end = "(?:,?\\s+(?-i:[A-Z]{2}) \\d{5}(?:-\\d{4})?|,?\\s+(?-i:[A-Z]{1,2}\\d[A-Z\\d]? ?\\d[A-Z]{2})\\b)"
            return "(?:(?:flat|apt\\.?|apartment|suite|unit) \\w+,? )?(?<![\\d£$€.,/])\\d{1,5}[a-z]?(?:[-–]\\d+)? (?:(?-i:[A-Z][\\w'’.]*) ){1,4}?(?-i:\(kind.replacingOccurrences(of: "(?:", with: "(?i:")))\\b\\.?(?:,? (?:apt|suite|unit|floor|#) ?\\w+)?(?:\(city){0,2}\(end)|,(?: (?-i:[A-Z][\\w'’-]+)){1,3}(?=\\s*(?:\\n|$|[.;|(])))?"
        case .date:
            let date = "(?:\(dayName),? )?(?:the )?(?:\\d{1,2}(?:st|nd|rd|th)?(?: of)? \(monthName)|\(monthName) \\d{1,2}(?:st|nd|rd|th)?(?!\\d))(?:,? \\d{4})?|\\d{1,2}/\\d{1,2}/\\d{2,4}|\\d{4}-\\d{2}-\\d{2}"
            let hours = "(?:,? ?(?:(?:at|from|between|by|·|-|–|doors(?: open)?(?: at)?|starts?(?: at)?) ?)?\(hourName)(?: ?(?:to|until|till|-|–|and) ?\(hourName))?)?"
            return "(?<!\\d)(?:\(date))\(hours)|(?:next |this )?\(dayName),? (?:at |from |between |by )?\(hourName)(?: ?(?:to|until|till|-|–|and) ?\(hourName))?|\\b(?:tomorrow|tonight|today)(?: (?:at|from|by) \(hourName))?"
        default: return nil
        }
    }

    /// A line that says when the page or the mail came.
    static let englishOwnDate = "^(?:received|sent|published|posted|updated|modified|date ?:|on .{6,60} wrote)|\\bpublished\\b"

    static func englishKind(of name: String) -> What {
        let plain = " " + French.plain(name).joined(separator: " ") + " "
        for (words, what) in [
            ("phone|telephone|mobile", What.phone), ("e ?mail", .email), ("address|location", .address), ("dates?|day|time|hours?|deadline|appointment|due", .date), ("price|amount|totals?|cost|balance|sum|rent|fee", .amount), ("code|reference|number", .code),
        ] where W.has(" (?:\(words)) ", plain) { return what }
        return .other
    }

    // MARK: Using it

    static func useEnglish(_ clause: String, _ what: What, _ value: String) -> Use {
        let order = englishOrder(clause) ?? (verb: "", pronoun: nil, rest: clause)
        let words = " " + French.plain(clause).joined(separator: " ") + " "
        func says(_ pattern: String) -> Bool { W.has(" (?:\(pattern)) ", words) }
        func query(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? text }
        let digits = value.filter { $0.isNumber || $0 == "+" }
        let place = englishPlace(order.rest)
        var tool = place.flatMap { englishTool($0.name) } ?? englishDestination(clause)
        let isFaceTime = tool == .app("FaceTime")
        if what == .phone, isFaceTime || order.verb == "appeler" { return .url("tel:" + digits) }
        if isFaceTime { tool = nil }
        if value.contains("://"), !value.contains(where: \.isWhitespace), tool.map({ if case .site = $0 { true } else { false } }) ?? false { return .url(value) }
        if order.verb == "copier", tool == nil { return .copy }
        if order.verb == "traduire" || tool == .translate {
            let to = [("french", "fr"), ("spanish", "es"), ("german", "de"), ("italian", "it"), ("portuguese", "pt"), ("dutch", "nl"), ("polish", "pl"), ("japanese", "ja"), ("chinese", "zh-CN")].first { says($0.0) }?.1 ?? "en"
            return .url("https://translate.google.com/?sl=auto&tl=\(to)&op=translate&text=\(query(value))")
        }
        // To someone: the messages' own rules fill it in and ask before sending.
        let isMail = tool == .mail || says("e ?mail") && what != .email
        if order.verb == "envoyer" || order.verb == "partager" || tool == .mail || tool == .messages || says("(?:a|an|the) (?:\\w+ )?(?:message|e ?mail|text)") && ["faire", "lancer", "ecrire", "rediger", "creer", "prendre"].contains(order.verb) {
            // "Text it to Sam": an address is a value like another then.
            let toWhom = englishReceiver(clause, tool: place?.name)
            if what == .email, toWhom == nil {
                let rest = W.cut("^(?:an? |the )?(?:short |new |quick )?(?:e-?mail|message)\\b ?(?:to (?:them|him|her|it|this address|that address))?|^(?:it|them|him|her)\\b|\\b(?:to|at) (?:it|them|that address)\\b", order.rest, with: "")
                return .request(W.tidy("\(order.verb == "envoyer" ? "send" : "write") an email to \(value) \(W.has("^\\W*(?:to|saying|telling|asking|about|and)\\b", rest) ? rest : "")"))
            }
            let channel = W.first("\\b(?:on|via|by|over) (whats ?app|signal|teams|slack|messenger|telegram|imessage)\\b(?: in .+)?", clause)?[0].map { " " + $0 } ?? ""
            return .request("send \(isMail ? "an email" : "a message")\(toWhom.map { " to " + $0 } ?? "")\(channel): \(value)")
        }
        if says("directions|route|get there|the way|how (?:do|can) (?:i|we) get") { return .url("maps://?daddr=\(query(value))") }
        switch tool {
        case .maps?: return .url("maps://?q=\(query(value))")
        case .googleMaps?: return .url("https://www.google.com/maps/search/?api=1&query=\(query(value))")
        case .calendar?: return .event(value)
        case .notes?, .reminders?: return .new(tool!, value)
        case .site(let name)?:
            if let url = KnownSite.named(name)?.address(of: value) { return .url(url) }
            return KnownSite.google.address(of: value + " " + name).map { .url($0) } ?? .request("search for \(value) on \(name)")
        case .app(let name)?: return .new(.app(name), value)
        default: break
        }
        if says("appointment|event|calendar") { return .event(value) }
        if says("notes?") || order.verb == "noter" { return .new(.notes, value) }
        if says("reminders?|remind me") { return .new(.reminders, value) }
        switch order.verb {
        case "coller", "ecrire", "taper", "saisir", "mettre", "remplir", "ajouter": return .type(value)
        case "garder": return .new(.notes, value)
        case "chercher", "trouver", "verifier", "regarder", "faire", "comparer":
            return what == .address ? .url("maps://?q=\(query(value))") : KnownSite.google.address(of: value).map { .url($0) } ?? .request("search for \(value)")
        case "ouvrir", "aller", "montrer", "lancer":
            if what == .address { return .url("maps://?q=\(query(value))") }
            if what == .link { return .url(value.contains("://") ? value : "https://" + value) }
            if what == .email { return .request("write an email to \(value)") }
            return KnownSite.google.address(of: value).map { .url($0) } ?? .request("search for \(value)")
        default: return .ask("I found \u{201C}\(value)\u{201D}, but I don't know what to do with it.")
        }
    }

    /// Who gets it: "to Sasha", "text Camille the code".
    private static func englishReceiver(_ clause: String, tool: String?) -> String? {
        let name = "(?:(?:my|the|our) )?[\\p{L}'-]+(?: (?-i:\\p{Lu})[\\p{L}'-]+)?"
        let isPerson: (String) -> Bool = { said in
            let word = said.lowercased()
            return word != tool?.lowercased() && !["it", "them", "him", "her", "me", "the", "this", "that", "a", "an", "my", "address", "number", "code", "link"].contains(word) && !W.has("^(?:the|my|our|this|that) (?:\\w+ )*(?:address|number|code|link|date|price|total|amount|reference|summary|e-?mail|message|note|calendar|channel|quote|file|page|text)$|'s$", said)
        }
        let direct = W.first("^\\W*(?:and |then )?(?:text|message|e-?mail|send|whatsapp|ping|dm|forward) (\(name)) (?=(?:the|this|that|it|my|what|how|his|her|their)\\b)", clause)?[1]
        let to = W.ranges("\\bto (\(name))(?=(?: (?:on|by|via|in|over|through|with|please)\\b|[,.?!]|$))", clause).compactMap { $0[1].map { String(clause[$0]) } }.filter(isPerson)
        return to.last { $0.split(separator: " ").last?.first?.isUppercase == true } ?? to.last ?? direct.flatMap { isPerson($0) ? $0 : nil }
    }

    // MARK: Events

    static func englishDateRange(_ text: String) -> Range<String.Index>? { W.ranges(englishPattern(.date)!, text).first?[0] }

    /// "Wednesday 13 January at 2:30 pm", "01/14/2027", "next Tuesday": the next such day.
    static func englishDate(_ value: String, now: Date) -> Date? {
        let text = value.lowercased(), calendar = Calendar.current
        var day = DateComponents()
        func number(_ text: String?) -> Int? { text.flatMap { Int($0) } }
        func month(_ name: String?) -> Int? { name.flatMap { name in ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"].firstIndex(of: String(name.prefix(3))).map { $0 + 1 } } }
        if let hit = W.first("(\\d{4})-(\\d{2})-(\\d{2})", text) {
            (day.year, day.month, day.day) = (number(hit[1]), number(hit[2]), number(hit[3]))
        } else if let hit = W.first("(\\d{1,2})(?:st|nd|rd|th)?(?: of)? (\(monthName))(?:,? (\\d{4}))?", text) {
            (day.day, day.month, day.year) = (number(hit[1]), month(hit[2]), number(hit[3]))
        } else if let hit = W.first("(\(monthName)) (\\d{1,2})(?:st|nd|rd|th)?(?!\\d)(?:,? (\\d{4}))?", text) {
            (day.day, day.month, day.year) = (number(hit[2]), month(hit[1]), number(hit[3]))
        } else if let hit = W.first("(\\d{1,2})/(\\d{1,2})(?:/(\\d{2,4}))?", text), let one = number(hit[1]), let two = number(hit[2]) {
            // Only one order may be possible; else as the Mac's own region has it.
            let isMonthFirst = one > 12 ? false : two > 12 ? true : Locale.current.region?.identifier == "US"
            (day.day, day.month) = isMonthFirst ? (two, one) : (one, two)
            day.year = number(hit[3]).map { $0 < 100 ? 2000 + $0 : $0 }
        } else if let ahead = Daily.englishAhead(value, now: now) {
            day = calendar.dateComponents([.year, .month, .day], from: ahead)
        } else if let hit = W.first("(?:\\b(sun|mon|tue|wed|thu|fri|sat)[a-z]*,? )?\\bthe (\\d{1,2})(?:st|nd|rd|th)(?=$|[,.]| (?:at|from|around|by|before|after|in the|for|to|until|noon|\\d))", text), let number = number(hit[2]) {
            // "Tuesday the 12th": the next month where both are right.
            let weekday = hit[1].flatMap { ["sun", "mon", "tue", "wed", "thu", "fri", "sat"].firstIndex(of: $0) }.map { $0 + 1 }
            func next(_ weekday: Int?) -> Date? {
                (0..<13).lazy.compactMap { ahead in
                    guard let month = calendar.date(byAdding: .month, value: ahead, to: calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now), let date = calendar.date(bySetting: .day, value: number, of: month), calendar.component(.month, from: date) == calendar.component(.month, from: month) else { return nil }
                    return date >= calendar.startOfDay(for: now) && (weekday == nil || calendar.component(.weekday, from: date) == weekday) ? date : nil
                }.first
            }
            guard let date = next(weekday) ?? next(nil) else { return nil }
            day = calendar.dateComponents([.year, .month, .day], from: date)
        } else if let hit = W.first("\\b(day after tomorrow|tomorrow|tonight|today|this (?:morning|afternoon|evening))\\b", text) {
            let later = calendar.date(byAdding: .day, value: hit[1] == "day after tomorrow" ? 2 : hit[1] == "tomorrow" ? 1 : 0, to: now) ?? now
            day = calendar.dateComponents([.year, .month, .day], from: later)
        } else if let hit = W.first("\\b(sun|mon|tue|wed|thu|fri|sat)(?:s|nes|rs|ur)?(?:day)?\\b", text), let weekday = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"].firstIndex(of: hit[1] ?? ""),
            let next = calendar.nextDate(after: now, matching: DateComponents(weekday: weekday + 1), matchingPolicy: .nextTime) {
            day = calendar.dateComponents([.year, .month, .day], from: next)
        } else { return nil }
        if day.year == nil {
            day.year = calendar.component(.year, from: now)
            if let date = calendar.date(from: day), date < calendar.startOfDay(for: now) { day.year! += 1 }
        }
        if let first = englishHours(value).first { (day.hour, day.minute) = first }
        guard (1...12).contains(day.month ?? 0), (1...31).contains(day.day ?? 0) else { return nil }
        return calendar.date(from: day)
    }

    /// Its hours: "between 9 AM and 1 PM", "7-9pm".
    static func englishHours(_ value: String) -> [(Int, Int)] {
        let isLate = W.has("\\d ?p\\.?m", value)
        let clock = "(?:\\d{1,2}(?:[:.]\\d{2})? ?(?:am|pm|a\\.m\\.|p\\.m\\.)|\\d{1,2}:\\d{2}|noon|midday|midnight|(?<=[-–] ?)\\d{1,2}(?![\\d/:]))|(?<=(?:from|at|between) )\\d{1,2}(?=\\s*(?:-|–|to|and|until|till|$))|\\d{1,2}(?= ?[-–] ?\\d{1,2} ?[ap]\\.?m)"
        return W.ranges(clock, W.cut("\\d{4}|\\d{1,2}/\\d{1,2}(?:/\\d+)?", value)).compactMap { hit -> (Int, Int)? in
            guard let range = hit[0] else { return nil }
            let text = String(W.cut("\\d{4}|\\d{1,2}/\\d{1,2}(?:/\\d+)?", value)[range])
            guard let time = W.time(text) else { return nil }
            // "7-9pm": both are in the evening; "at 6" is, for people.
            let bare = !W.has("[ap]\\.?m|:|noon|midday|midnight", text)
            return (bare && time.hour < 12 && (isLate || time.hour < 8) ? time.hour + 12 : time.hour, time.minute)
        }
    }

    /// Where the calendar puts it, and whether it has an hour.
    static func englishSpan(_ value: String, now: Date) -> (start: Date, end: Date, hasTime: Bool)? {
        guard let start = englishDate(value, now: now) else { return nil }
        let hours = englishHours(value)
        guard !hours.isEmpty else { return (start, start.addingTimeInterval(86_400), false) }
        let end = hours.count > 1 ? Calendar.current.date(bySettingHour: hours[1].0, minute: hours[1].1, second: 0, of: start).flatMap { $0 > start ? $0 : nil } : nil
        return (start, end ?? start.addingTimeInterval(3_600), true)
    }
}
