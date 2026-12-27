import AppKit
import Foundation

// ---------------------------------------------------------------------------
// EnglishDesk: "put Safari on the left and Notes on the right", "how many words
// is this", "show me my latest screenshot"
//
// The twin of the part of Desk.swift that reads words. It goes through the
// menus of macOS as well, so the app's own Undo takes it back.
// ---------------------------------------------------------------------------

extension Everyday {
    private typealias W = Wording
    private static func key(_ keys: String) -> PlannedAction { .press(KeyCombo(machine: keys)!) }
    private static func control(_ control: MacControl) -> PlannedAction { .openURL(url: control.address, browser: nil) }
    private static let tail = "(?:,? (?:please|thanks|for me|now|right now|then|again|instead|will you))*"

    static func englishDesk(_ text: String, elements: [Element], front: FrontAppInfo?) -> InstantPlan? {
        let app = front?.bundleId?.lowercased(), isBrowser = isWebBrowser(front?.bundleId)
        func fits(_ pattern: String) -> Bool { W.whole("(?:\(pattern))\(tail)", text) != nil }
        if fits("(?:what|which) (?:apps?|applications?|programs?)(?: (?:do i have|have i got|are|is|i have))?(?: (?:currently|still))? (?:open|running)(?: at the moment)?|what(?:'s| is) (?:open|running)(?: (?:on (?:my|this|the) (?:mac|computer)|at the moment))?") {
            let names = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.localizedName).sorted()
            return plan([.answer(text: "\(names.count) app\(names.count == 1 ? "" : "s") open: \(names.joined(separator: ", ")).")], "open apps")
        }
        if W.has("\\b(?:mac|macbook|computer|laptop)\\b", text), W.has("^(?:what(?:'s| is)|why(?:'s| is| does)|how come)\\b.*\\b(?:slow\\w*|hot|fan|fans|laggy|lagging|noisy|freez\\w+|heating|overheating)\\b", text) {
            return plan([.open(app: AppRef(bundleId: "com.apple.ActivityMonitor", name: "Activity Monitor"))], "what slows the Mac")
        }
        // Nothing on the way to a whole disk is offered: a yes said too fast is final.
        if W.has("^(?:please )?(?:erase|wipe|format|reformat|delete|nuke|clear|destroy)\\b.*\\b(?:hard (?:drive|disk|disc)|ssd|(?:main |start-?up )?(?:drive|disk|disc)|(?:whole |entire )?(?:mac(?:book)?|computer|laptop))$", text) {
            return plan([.answer(text: "I don\u{2019}t erase disks. If you really mean to, it\u{2019}s in System Settings \u{203A} General \u{203A} Transfer or Reset.")], "a whole disk")
        }
        // The speaker itself is chosen there.
        if W.has("^(?:connect|pair|hook up|link|disconnect|unpair|reconnect)(?: to| with)? (?:the |my |a |this )?(?:new )?(?:\\w+ )?(?:bluetooth|(?:wireless )?(?:headphones|earphones|earbuds|air ?pods(?: \\w+)?|headset|speakers?))\\b", text) || fits("(?:open|show)(?: me)? bluetooth") {
            return plan([.openURL(url: "x-apple.systempreferences:com.apple.BluetoothSettings.extension", browser: nil)], "settings")
        }
        if let pane = W.whole("(?:(?:open|show|go to|take me to|get|bring up|find)(?: me)?(?: up)? )?(?:the |my )?(wi-?fi|bluetooth|sound|battery|display|screen|keyboard|mouse|trackpad|printers?|notifications?|wallpaper)(?: and \\w+)? (?:settings|preferences|options)", text)?[1]?.lowercased() ?? W.whole("(?:open|show|go to|take me to|get|bring up)(?: me)?(?: up)? (?:the )?(?:settings|preferences) (?:for|of) (?:the |my )?(wi-?fi|bluetooth|sound|battery|display|screen|keyboard|mouse|trackpad|printers?|notifications?|wallpaper)", text)?[1]?.lowercased() {
            let names = [("wi", "wifi-settings"), ("bl", "BluetoothSettings"), ("so", "Sound-Settings"), ("ba", "Battery-Settings"), ("di", "Displays-Settings"), ("sc", "Displays-Settings"), ("ke", "Keyboard-Settings"), ("mo", "Mouse-Settings"), ("tr", "Trackpad-Settings"), ("pr", "Print-Scan-Settings"), ("no", "Notifications-Settings"), ("wa", "Wallpaper-Settings")]
            if let name = names.first(where: { pane.hasPrefix($0.0) })?.1 { return plan([.openURL(url: "x-apple.systempreferences:com.apple.\(name).extension", browser: nil)], "settings") }
        }
        let paper = "(?:page|text|article|letter|document|e-?mail|message|note|site|pdf|essay|draft|file)"
        let where_ = "(?: (?:(?:in|on|of|for) (?:this|the|my|it|here|total)(?: \(paper))?|here|there|in total|altogether|in all|so far))*"
        if app != "com.apple.finder", fits("how many words(?: (?:are there|is (?:this|that|it|the \(paper)|this \(paper)|my \(paper))|are in|do i have|have i (?:got|written|done)|(?:does|has|is) (?:this|the|my|it) ?(?:\(paper))?(?: (?:have|got|long))?|did i write))?\(where_)|how long is (?:this|the|my) (?:text|letter|essay|draft|article) in words|(?:count|give me|tell me|what's|what is|do)(?: me)? (?:the )?(?:words|number of words|word count)\(where_)|word count") {
            return plan([control(.countWords)], "words of the text")
        }
        if let windows = englishWindows(text) { return windows }
        if app == "com.apple.finder", let files = englishFiles(text, elements: elements) { return files }
        if let latest = englishLatest(text) { return latest }
        if app == "com.apple.preview", let pages = englishPages(text, title: front?.title) { return pages }
        if app == "com.apple.mail" {
            if fits("(?:(?:show|see|filter|display|give)(?: me)? )?(?:only |just )?(?:the |my |all my |all the )?unread(?: (?:e-?mails?|messages?|mail|ones))?(?: only)?") {
                return plan([control(.menu(["Filtrer › Activer le filtre de messages", "Filter › Enable Message Filter"]))], "unread mail")
            }
            if let who = W.whole("(?:find|search for|look for|dig out|dig up|look up|show)(?: me)? (?:the |my |an? |any |all (?:the |my )?)?(?:last |latest )?(?:e-?mails?|messages?|mails?) (?:from|about|on|with|to do with|mentioning) (?:the |my )?(.+)", text)?[1] {
                return plan([control(.menu(["Rechercher › Rechercher dans la boîte", "Find › Mailbox Search"])), .type(text: who, into: nil), key("return")], "search in Mail")
            }
        }
        if isBrowser {
            if fits("(?:copy|grab|take|get)(?: me)? (?:the |this )?(?:link|address|url)(?: (?:of|to|for) (?:this|the) (?:page|site|article))?") { return plan([key("cmd+l"), key("cmd+c"), key("escape")], "link of the page") }
            if fits("(?:save|export|download|turn|convert|make|keep)(?: me)? (?:this(?: web)?(?: ?page| article| site)?|the(?: web)? ?page|the article|it)(?: (?:as|to|into|in))? (?:a )?pdf") { return plan([control(.menu(["Exporter au format PDF…", "Export as PDF…"]))], "page as PDF") }
            if app == "com.apple.safari", let tongue = W.whole("(?:translate|put|turn|get|show me|read)(?: me)? (?:this(?: page| article| site)?|the (?:page|article|site)|it)(?: (?:in ?to|in|to) (english|french|spanish|german|italian))?", text), W.has("^translate|\\b(?:english|french|spanish|german|italian)$", text) {
                let into = tongue[1]?.lowercased() ?? "english", french = ["english": "anglais", "french": "français", "spanish": "espagnol", "german": "allemand", "italian": "italien"]
                return plan([control(.menu(["Traduction › Traduire en \(french[into] ?? "anglais")", "Translation › Translate to \(big(into))"]))], "page in \(big(into))")
            }
            if let word = W.whole("(?:find|look for|search for|where does it say|where is)(?: me)? (?:the )?words? (.+?)(?: (?:on|in) (?:this |the )?(?:page|article))?", text)?[1] {
                return plan([key("cmd+f"), .type(text: word, into: nil), key("return")], "word in the page")
            }
        }
        // Another tone is not something it does, in either language: said, not
        // left to a menu that makes the letters smaller.
        let writes = ["com.apple.mail", "com.apple.notes", "com.apple.textedit", "com.apple.iwork.pages", "com.apple.mobilesms"].contains(app ?? "") || elements.contains { $0.role == "AXTextArea" }
        if writes, fits("(?:(?:can you )?(?:make|rewrite|rephrase|reword|write|say|put|sound)(?: (?:it|this|that|(?:the|my|this) (?:text|message|e-?mail|mail|letter|note|reply|draft)))?(?: (?:to )?(?:sound|be))?(?: (?:a (?:bit|little)|much|slightly|far|way|even))*(?: (?:more|less))? (?:friendly|friendlier|polite|politer|formal|informal|casual|professional|warm|warmer|nice|nicer|kind|kinder|short|shorter|long|longer|simple|simpler|clear|clearer|concise|direct|firm|firmer|enthusiastic|differently|better|in (?:another|a different) way)|(?:rewrite|rephrase|reword|shorten|lengthen|improve|polish) (?:it|this|that|(?:the|my|this) (?:text|message|e-?mail|mail|letter|note|reply|draft)))") {
            return plan([.answer(text: "I can\u{2019}t rewrite a text in another tone or length yet. I can correct the mistakes, or change a word, a date or an hour.")], "another tone")
        }
        if elements.contains(where: { $0.role == "AXTextArea" }), !isBrowser, app != "com.apple.finder" { return englishText(text) }
        // The body of a mail is a page of its own, not a text field: the
        // proofreader says so itself when there is nothing to read.
        if writes, !isBrowser, let checked = englishText(text), checked.note == "spelling" { return checked }
        return nil
    }

    private static func big(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    // MARK: Files

    private static func englishFiles(_ text: String, elements: [Element]) -> InstantPlan? {
        let names = elements.map(\.label)
        func here(_ words: String) -> Bool { !FileNames.matching(words, in: names).isEmpty }
        func fits(_ pattern: String) -> Bool { W.whole("(?:\(pattern))\(tail)", text) != nil }
        let all = "(?: (?:it|them|this|everything|(?:the |my |these )?(?:files|documents|folders)))?"
        if let look = W.whole("(?:show|view|display|see|put|switch|change|have)(?: me)?\(all) (?:as|in|by|to|into) (?:an? )?(list|icons?|columns?)(?: view)?|(?:the )?(list|icons?|columns?) view", text), let kind = (look[1] ?? look[2])?.lowercased() {
            let title = kind.hasPrefix("l") ? ("Par liste", "as List") : kind.hasPrefix("i") ? ("Par icônes", "as Icons") : ("Par colonnes", "as Columns")
            return plan([control(.menu([title.0, title.1]))], "look of the folder")
        }
        if fits("(?:what(?:'s| is| are)|which(?: is| are)?|show me|find)(?: the)? (?:biggest|largest|heaviest) (?:files?|documents?|things?|ones?)(?: (?:here|in here|in this folder))?|what(?:'s| is) taking up (?:all the |the most |so much )?(?:space|room)(?: (?:here|in here))?") {
            return plan([control(.menu(["Trier par › Taille", "Sort By › Size"]))], "biggest first")
        }
        if let by = W.whole("(?:sort|order|arrange|list|organi[sz]e)(?: me)?\(all) (?:by|in) (?:the )?(date|name|size|kind|type|alphabetical order)(?: (?:modified|order|of modification))?", text)?[1]?.lowercased() {
            let title = ["date": ("Date de modification", "Date Modified"), "size": ("Taille", "Size"), "type": ("Type", "Kind"), "kind": ("Type", "Kind")][by] ?? ("Nom", "Name")
            return plan([control(.menu(["Trier par › \(title.0)", "Sort By › \(title.1)"]))], "sort files")
        }
        if let hit = W.whole("(?:put|move|group|gather|stick|collect)(?: me)? (?:all )?(?:the |my |of the |of my )?(.+?) (?:in ?to|in|together in) (?:an? )?(?:new )?folder(?: (?:called|named|titled))? ?(.+)?", text), let what = hit[1], here(what) {
            return plan([control(.select(what, .all)), control(.group(big(hit[2] ?? what)))], "files into a folder")
        }
        // "This invoice" is the one already selected, not a name.
        let file = "(?!(?:this|that|these|those|it|them)\\b)(?:the |my )?(.+?)"
        if let what = W.whole("(?:select|highlight|pick) (?:all (?:of )?(?:the |my )?|every )(.+)", text)?[1], here(what) { return plan([control(.select(what, .all))], "select files") }
        if let what = W.whole("(?:select|highlight|pick) \(file)", text)?[1], here(what) { return plan([control(.select(what, .one))], "select a file") }
        let acts: [(String, [PlannedAction], Bool?)] = [
            ("(?:make|take|create|do)(?: me)? an? (?:copy|backup|duplicate) of \(file)|(?:duplicate|back up) \(file)", [control(.menu(["Dupliquer", "Duplicate"]))], nil),
            ("(?:compress|zip(?: up)?) \(file)", [control(.menu(["Compresser", "Compress"]))], nil),
            ("(?:put|throw|move|send|chuck|stick|drag) \(file) (?:in|into|to|away in) the (?:bin|trash|rubbish|garbage)|(?:delete|bin|trash|throw away|get rid of) \(file)", [key("cmd+delete")], true),
            ("(?:open|open up)(?: me)? \(file)", [key("cmd+o")], nil),
        ]
        for (pattern, steps, asks) in acts {
            guard let what = W.whole(pattern, text)?.dropFirst().compactMap({ $0 }).first, here(what), !W.has("\\b(?:last|latest|newest)\\b", what) else { continue }
            var found = plan([control(.select(what, asks == true ? .binned : .one))] + steps, "a file by its name")
            found.confirmation = asks
            return found
        }
        return nil
    }

    private static func englishLatest(_ text: String) -> InstantPlan? {
        let opens = "(?:open|show|see|get|bring up|pull up)(?: me)?(?: up)? (?:the |my )?(?:last|latest|most recent|newest)"
        func folder(_ name: String) -> PlannedAction { .openURL(url: URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(name, isDirectory: true).absoluteString, browser: nil) }
        if W.whole("\(opens) (?:screen ?shot|screen ?grab|screen capture)(?: (?:i|that i) (?:took|made))?\(tail)", text) != nil {
            // macOS names it in the language of the Mac.
            return plan([folder("Desktop"), control(.select(Locale.preferredLanguages.first?.hasPrefix("fr") == true ? "capture écran" : "screenshot", .latest)), key("cmd+o")], "last screenshot")
        }
        if W.whole("\(opens) (?:download|(?:file|document|thing) (?:(?:that )?i(?:'ve)? (?:just )?)?download(?:ed)?|downloaded (?:file|document|thing))\(tail)|(?:open|show me) (?:what|the (?:file|thing)) (?:that )?i(?:'ve)? just downloaded", text) != nil {
            return plan([folder("Downloads"), control(.menu(["Trier par › Date de l’ajout", "Sort By › Date Added"])), control(.select("*", .latest)), key("cmd+o")], "last download")
        }
        return nil
    }

    // MARK: Windows

    private static func englishWindows(_ text: String) -> InstantPlan? {
        let side = "(?:on |to |onto |at )?(?:the )?(?:far )?(left|right)(?:[ -]?hand)?(?: side)?(?: of (?:the |my )?screen)?(?: half)?"
        func place(_ word: String?) -> MacControl.Place { word?.lowercased() == "left" ? .left : .right }
        func app(_ name: String?) -> AppRef? { name.flatMap { AppIndex.shared.resolve($0).singleApp } }
        let puts = "(?:put|place|show|open|have|set|move|stick|arrange|i want|line up)(?: me)?(?: up)?"
        if let hit = W.whole("\(puts) (.+?) \(side)(?: and|,)(?: then)? (?:put |open )?(.+?) \(side)", text), let one = app(hit[1]), let two = app(hit[3]), one.bundleId != two.bundleId {
            return plan([.open(app: two), .open(app: one), control(.arrange([one.bundleId: place(hit[2]), two.bundleId: place(hit[4])]))], "side by side")
        }
        if let hit = W.whole("\(puts) (.+?) (?:and|with|next to|beside) (.+?)(?: (?:side by side|next to each other|beside each other|half and half))", text), let one = app(hit[1]), let two = app(hit[2]), one.bundleId != two.bundleId {
            return plan([.open(app: two), .open(app: one), control(.arrange([one.bundleId: .left, two.bundleId: .right]))], "side by side")
        }
        let this = "(?:it|this|(?:this |the |my )?window)"
        if let hit = W.whole("(?:put|place|move|snap|stick|shift|dock|tile)(?: me)? \(this)(?: over)? \(side)\(tail)", text) { return plan([control(.arrange(["": place(hit[1])]))], "window on a side") }
        if W.whole("(?:(?:make|put|get|have) (?:the |this |my )?window (?:bigger|as big as (?:possible|it goes|it will go|the screen)|fill (?:the|my) (?:whole )?screen|full size|take up the (?:whole|full|entire) screen|large(?:r)?)|(?:maximi[sz]e|enlarge) \(this))\(tail)", text) != nil { return plan([control(.arrange(["": .full]))], "large window") }
        return nil
    }

    // MARK: Pages and text

    private static func englishPages(_ text: String, title: String?) -> InstantPlan? {
        if let turn = W.whole("(?:turn|rotate|flip|spin)(?: me)? (?:(?:the |this |my )?(?:page|picture|photo|image|document|pdf|scan)|it|this)(?: (?:round|around|over|the other way(?: round)?|(?:to the |anti-?)?(left|right|clockwise|counter-?clockwise|anti-?clockwise)))?\(tail)", text) {
            let isLeft = turn[1].map { $0.lowercased() != "right" && $0.lowercased() != "clockwise" } ?? false || W.has("anti-?clockwise", text)
            return plan([control(.menu(isLeft ? ["Outils › Rotation à gauche", "Tools › Rotate Left"] : ["Outils › Rotation à droite", "Tools › Rotate Right"]))], "turn the page")
        }
        if W.whole("(?:send|share|email|mail)(?: me)? (?:this|the|it)(?: (?:document|pdf|file|bill|invoice|picture|photo|image|letter))?(?: (?:by|in|as|via) (?:an? )?e-?mail)?\(tail)", text) != nil, W.has("e-?mail|^mail", text) {
            return plan([control(.menu(["Partager › Mail", "Share › Mail"]))], "document in a mail")
        }
        let goes = "(?:(?:go|turn|skip|jump|take me|get|show me|move|flip|open)(?: back| on| straight| ahead)?(?: to| at)? )?(?:the )?"
        let page: String
        if W.whole("\(goes)first page|(?:go )?back to the (?:start|beginning)", text) != nil { page = "1" }
        else if W.whole("\(goes)last page|go to the (?:very )?end", text) != nil, let last = title?.split(whereSeparator: { !$0.isNumber }).last, title?.contains(" sur ") == true || title?.contains(" of ") == true { page = String(last) }
        else if let number = W.whole("\(goes)page (?:number )?(\\d+)\(tail)", W.withDigits(text))?[1] { page = number }
        else { return nil }
        return plan([control(.menu(["Aller à la page…", "Go to Page…"])), .type(text: page, into: nil), key("return")], "page of the document")
    }

    private static func englishText(_ text: String) -> InstantPlan? {
        let thing = "(?:text|letter|message|document|note|e-?mail|draft|page|essay|paragraph)", whole = "(?:(?:this|the|my|all the|the whole) \(thing)|it|this|everything|what i(?:'ve)? wr(?:ote|itten))"
        let wrong = "(?:(?:spelling|grammar|grammatical|typing) )?(?:mistakes?|errors?|typos?|spelling|spellings|grammar)"
        if W.whole("(?:correct|fix|check|sort out|clean up|get rid of|remove|proof ?read|spell ?check)(?: me)?(?: (?:all|any))?(?: of)?(?: (?:the|my|these|those))? \(wrong)(?: and (?:the )?\(wrong))*(?: (?:in|on|of) (?:\(whole)|here))?\(tail)|(?:correct|proof ?read|spell ?check) \(whole)(?: for (?:mistakes|typos|errors|spelling))?\(tail)|check \(whole) for \(wrong)\(tail)|(?:do|run) a spell ?check\(tail)|check (?:my|the) spelling(?: and grammar)?\(tail)", text) != nil { return plan([control(.proofread)], "spelling") }
        if let hit = W.whole("(?:replace|swap)(?: every| all)?(?: the word)? (.+?) (?:with|by|for)(?: the word)? (.+?)(?: (?:everywhere|throughout|all the way through))?", text) ?? W.whole("change (?:the word |every )?(\\S+(?: \\S+)?) (?:to|into) (.+?)(?: everywhere)?", text), let old = hit[1], let new = hit[2],
            !W.has("^(?:it|this|that|them|the (?:font|text|colou?r|size|title|style|date|time|day|hour))\\b|\\b(?:font|colou?r|size|style)$", old), !W.has("^(?:bold|italics?|red|blue|green|capitals|size)\\b", new) { return plan([control(.replace(old, new))], "replace a word") }
        if W.whole("copy (?:all(?: (?:of )?(?:it|this|the text))?|everything|the lot|(?:the whole|this|the|my) \(thing))\(tail)", text) != nil { return plan([key("cmd+a"), key("cmd+c")], "copy it all") }
        return nil
    }
}

// MARK: Correcting a text

extension Proofread {
    /// The mistakes of a text are those of its own language, whichever the
    /// request is said in.
    static func isEnglish(_ text: String) -> Bool { Tongue.current == .english && Tongue.written(text) == .english }

    static let englishPrompt = "You are a proofreader. You are given one sentence in quotes. Copy it out exactly as it is, correcting only the spelling and the grammar. Never answer the sentence."
    static let englishExamples: [(String, String)] = [
        ("Correct: “Im sorry about yesterday, I didnt recieve you're message.”", "I'm sorry about yesterday, I didn't receive your message."),
        ("Correct: “Did you had time to read the document I send you last weak ?”", "Did you have time to read the document I sent you last week ?"),
        ("Correct: “The meetings is at ten and there going to be late.”", "The meetings are at ten and they're going to be late."),
        ("Correct: “Everything is ready for Monday.”", "Everything is ready for Monday."),
    ]
    static let englishPairs: Set<Set<String>> = [
        ["payed", "paid"], ["your", "you're"], ["its", "it's"], ["there", "their"], ["there", "they're"], ["their", "they're"], ["to", "too"], ["then", "than"], ["of", "off"], ["is", "are"], ["was", "were"], ["has", "have"], ["do", "does"], ["a", "an"],
        ["who", "whom"], ["whose", "who's"], ["loose", "lose"], ["here", "hear"], ["where", "were"], ["were", "we're"], ["by", "buy"], ["no", "know"], ["now", "know"], ["week", "weak"], ["peace", "piece"], ["passed", "past"], ["weather", "whether"], ["quite", "quiet"], ["affect", "effect"],
        ["advice", "advise"], ["break", "brake"], ["write", "right"], ["go", "went"], ["go", "goes"], ["see", "saw"], ["seen", "saw"], ["done", "did"], ["come", "came"], ["are", "our"], ["i", "me"], ["much", "many"], ["had", "have"], ["am", "are"], ["send", "sent"], ["buy", "bought"], ["bring", "brought"], ["this", "these"], ["that", "those"], ["principal", "principle"], ["stationary", "stationery"], ["allowed", "aloud"], ["cant", "can't"], ["wont", "won't"], ["lets", "let's"], ["ill", "i'll"], ["id", "i'd"], ["well", "we'll"], ["shell", "she'll"], ["hell", "he'll"], ["were", "was"],
    ]
}

extension Proofread {
    private typealias W = Wording

    /// "I'm" and "didn't" are one word.
    static func englishWords(_ text: String) -> [(text: String, range: NSRange)] {
        W.ranges("[\\p{L}\\p{N}]+(?:['\u{2019}]\\p{L}+)*", text).compactMap { $0[0].map { (String(text[$0]), NSRange($0, in: text)) } }
    }

    private static func bare(_ word: String) -> String { word.lowercased().filter { $0.isLetter || $0.isNumber } }
    private static let capitals: Set<String> = ["i", "i'm", "i've", "i'll", "i'd", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "january", "february", "april", "june", "july", "august", "september", "october", "november", "december", "english", "french", "christmas", "easter"]

    /// What `old` becomes when the model wrote `new`: the same word, spelled or
    /// agreed otherwise, never a better one.
    static func englishKept(_ old: String, _ new: String, _ dictionary: Lexicon?) -> String? {
        let was = old.replacingOccurrences(of: "\u{2019}", with: "'"), now = new.replacingOccurrences(of: "\u{2019}", with: "'")
        guard was != now, !(was + now).contains(where: \.isNumber) else { return nil }
        let written = old.contains("\u{2019}") || new.contains("\u{2019}") ? now.replacingOccurrences(of: "'", with: "\u{2019}") : now
        let (a, b) = (was.lowercased(), now.lowercased())
        // "monday" is a mistake, "Kind Regards" is a taste.
        if a == b { return capitals.contains(a) && now.first?.isUppercase == true ? written : nil }
        if englishPairs.contains([a, b]) || bare(a) == bare(b) { return written }
        let far = distance(a, b)
        if let dictionary, !dictionary.knows(was) {
            // A name in the middle of a sentence looks like a mistake as well.
            guard was.first?.isUppercase != true || now.first?.isUppercase != true || far <= 1 else { return nil }
            guard dictionary.knows(now) else { return nil }
            // "Peice" has all its letters, "goed" is a verb nobody spells so.
            if a.count > 3, a.sorted() == b.sorted() || a.hasSuffix("ed") && a.count <= 7 && dictionary.knows(String(a.dropLast(2))) { return written }
            return far <= max(1, min(3, a.count / 3)) ? written : nil
        }
        let start = zip(a, b).prefix { $0 == $1 }.count
        // Two good words: another ending of the same one, not "everyone" for
        // "everybody" nor "color" for "colour".
        let endings: Set<String> = ["", "s", "es", "d", "ed", "ing", "n", "en", "ly", "er", "est", "e", "y", "ies", "ied", "'s"]
        return start >= 3 && endings.contains(String(a.dropFirst(start))) && endings.contains(String(b.dropFirst(start))) ? written : nil
    }

    /// What is a mistake wherever it stands, for the model leaves some.
    private static let always: [(String, String)] = [
        ("\\b(?:should|could|would|must|might)(?:n't)? (of)\\b", "have"), ("\\b(your) (?:going|coming|welcome|not|doing|being|getting|too|very|always|never|joking|kidding|right about)\\b", "you're"),
        ("\\b(your) (?:the|an|a (?!game\\b|levels?\\b))\\b", "you're"), ("\\b(you're) (?:own|house|car|kids|children|mum|mom|dad|parents|message|e-?mail|letter|phone|birthday|help|order|number|address|dog|cat|bag|keys|name|turn|reply|quote|invoice)\\b", "your"),
        ("\\b(their) (?:coming|leaving|staying|arriving|waiting|not|gonna|going (?!rate))\\b", "they're"), ("\\b(their) (?:is|are|was|were|isn't|aren't|wasn't|weren't|will be|has been|have been)\\b", "there"),
        ("\\b(?:over|in|out|up|down|from|go|went|going|gone|been|be|get|got) (their)(?= (?:by|at|on|in|with|and|when|for|next to|near|until|tomorrow|today|tonight|now|yesterday|last|this)\\b|[.,;!?]|$)", "there"),
        ("(?<!\\b(?:is|are|was|were|if|has|have|had|be|out|over|up|down|in|from) )\\b(there) (?:own|house|car|kids|children|parents|mum|mom|dad|son|daughter|dog|cat|flat|phone|address|wedding)\\b", "their"),
        ("(?:^|[.!?,;] |\\b(?:and|but|because|that|if|think|hope|know|says?|said) )(there) (?:coming|leaving|going to (?!be\\b)|not (?:coming|going))\\b", "they're"),
        ("(?<!\\b(?:and|or) )\\b(?:he|she|my (?:daughter|son|mum|mom|dad|sister|brother|wife|husband|boss|landlord|landlady|neighbou?r|partner|dog|cat|car|phone|computer|laptop)) (don['\u{2019}]t)\\b", "doesn't"),
        // "The the keys".
        ("\\b((the|an?|to|of|and|we|i|for|with|my|be|at|or|if|your|our) \\2)\\b", "2"),
        ("\\b(payed)\\b", "paid"), ("\\b(its) (?:been|a|an|the|not|going|too|very|just|really|time|raining|only|my|your)\\b", "it's"), ("(?<![\\p{L}'\u{2019}])(alot)\\b", "a lot"),
        ("(?<![\\p{L}'\u{2019}])((?:did|does|do|is|are|was|were|has|have|had|should|could|would|must)nt)\\b", "n't"), ("(?<![\\p{L}'\u{2019}])((?:i|you|we|they)ve|(?:you|they)re|im|thats|whats|theres|cant)\\b", "'"),
    ]
    private static func surely(_ text: String) -> [(range: NSRange, new: String)] {
        always.flatMap { pattern, right in
            W.ranges(pattern, text).compactMap { hit -> (range: NSRange, new: String)? in
                guard let range = hit[1] else { return nil }
                let old = String(text[range]), low = old.lowercased(), mark = text.contains("\u{2019}") ? "\u{2019}" : "'"
                var new = right
                if right == "n't" { new = low.dropLast(2) + "n't" }
                if right == "2" { new = String(old.split(separator: " ")[0]) }
                if right == "'" { new = low == "im" ? "i'm" : low == "cant" ? "can't" : low.hasSuffix("ve") || low.hasSuffix("re") ? low.dropLast(2) + "'" + low.suffix(2) : low.dropLast() + "'s" }
                if old.first?.isUppercase == true || ["im", "ive"].contains(low) { new = new.prefix(1).uppercased() + new.dropFirst() }
                return (NSRange(range, in: text), new.replacingOccurrences(of: "'", with: mark))
            }
        }
    }

    /// The changes to make: the two texts are laid side by side, since the
    /// model may add or drop a word, and only words that match are looked at.
    static func englishChanges(in text: String, from corrected: String, dictionary: Lexicon?) -> [(range: NSRange, new: String)] {
        let old = englishWords(text), new = englishWords(corrected)
        // Rewritten: only what is a mistake for sure is corrected.
        let isSame = abs(old.count - new.count) <= max(2, old.count / 4)
        func cost(_ a: String, _ b: String) -> Double {
            let (x, y) = (bare(a), bare(b))
            return x == y ? 0 : englishPairs.contains([a.lowercased(), b.lowercased()]) ? 0.4 : min(1.9, 2 * Double(distance(x, y)) / Double(max(x.count, y.count, 1)))
        }
        var table = Array(repeating: Array(repeating: 0.0, count: new.count + 1), count: old.count + 1)
        for i in 0...old.count { for j in 0...new.count where i + j > 0 {
            table[i][j] = min(i > 0 ? table[i - 1][j] + 1 : .infinity, j > 0 ? table[i][j - 1] + 1 : .infinity, i > 0 && j > 0 ? table[i - 1][j - 1] + cost(old[i - 1].text, new[j - 1].text) : .infinity)
        } }
        var found: [(range: NSRange, new: String)] = [], i = isSame ? old.count : 0, j = new.count
        while i > 0, j > 0 {
            // "Alot" is "a lot".
            if j > 1, bare(old[i - 1].text) == bare(new[j - 2].text + new[j - 1].text) { found.append((old[i - 1].range, new[j - 2].text + " " + new[j - 1].text)); (i, j) = (i - 1, j - 2) }
            else if table[i][j] == table[i - 1][j - 1] + cost(old[i - 1].text, new[j - 1].text) {
                if let kept = englishKept(old[i - 1].text, new[j - 1].text, dictionary) { found.append((old[i - 1].range, kept)) }
                (i, j) = (i - 1, j - 1)
            } else if table[i][j] == table[i - 1][j] + 1 { i -= 1 } else { j -= 1 }
        }
        // The model passed over "peice": the dictionary has one word of the same letters.
        if let dictionary {
            for word in old where word.text.count > 4 && word.text == word.text.lowercased() && !found.contains(where: { $0.range == word.range }) && !dictionary.knows(word.text) {
                if let near = dictionary.near(word.text).first(where: { $0.lowercased().sorted() == word.text.sorted() }) { found.append((word.range, near)) }
            }
        }
        let sure = surely(text)
        return (found.filter { one in !sure.contains { NSIntersectionRange($0.range, one.range).length > 0 } } + sure).sorted { $0.range.location < $1.range.location }
    }
}

extension Proofread.Lexicon {
    /// The dictionary of the language the text is in.
    public static func of(_ text: String) -> Proofread.Lexicon { Proofread.isEnglish(text) ? english() : french() }

    /// "Colour" and "color" are both right.
    static func english() -> Proofread.Lexicon {
        func ask<T>(_ question: () -> T) -> T { Thread.isMainThread ? question() : DispatchQueue.main.sync(execute: question) }
        func isKnown(_ word: String, _ language: String) -> Bool { NSSpellChecker.shared.checkSpelling(of: word, startingAt: 0, language: language, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).length == 0 }
        return Proofread.Lexicon(
            knows: { word in ask { isKnown(word, "en_GB") || isKnown(word, "en_US") } },
            near: { word in ask { NSSpellChecker.shared.guesses(forWordRange: NSRange(word.startIndex..., in: word), in: word, language: "en_GB", inSpellDocumentWithTag: 0) ?? [] } })
    }
}
