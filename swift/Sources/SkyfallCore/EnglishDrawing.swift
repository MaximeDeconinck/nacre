import Foundation

// ---------------------------------------------------------------------------
// EnglishDrawing: "draw a red circle around the total", "underline the dates",
// "draw two small blue stars at the top right", "do it again but bigger"
// ---------------------------------------------------------------------------

extension Drawing {
    private typealias W = Wording
    /// The drawings know their colours by their French names.
    private static let tints = ["red": "rouge", "pink": "rose", "blue": "bleu", "green": "vert", "yellow": "jaune", "orange": "orange", "purple": "violet", "violet": "violet", "black": "noir", "white": "blanc"]
    private static let tint = "(?:" + tints.keys.sorted().joined(separator: "|") + ")"
    private static let screen = "(?: (?:on|across|over|onto|to|all over|right across|on top of|in) (?:my |the |your |this |the whole |the entire )?(?:whole )?screen)"
    private static let counts = ["two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "some": 3, "several": 4, "few": 3, "couple": 2, "lots": 8, "loads": 8]
    private static let strokes: [(String, ScreenMark.Shape)] = [
        ("smiley|smiley face|smile|happy face|smiling face|face|happy smiley|smiling smiley", .smiley), ("sad face|sad smiley|frown|frowny face|unhappy face|crying face", .sad), ("wink|winking face|winking smiley|winky face", .wink),
        ("sun|sunshine", .sun), ("house|home|little house", .house), ("flower|daisy", .flower), ("cloud", .cloud), ("person|stick man|stickman|stick figure|man|little man|stick person|character|woman|guy", .person),
        ("triangle", .triangle), ("spiral|swirl|whirl", .spiral), ("circle|ring|round", .circle), ("square|box|rectangle|frame", .box), ("star", .star), ("heart|love heart", .heart), ("tick|check mark|checkmark|tick mark", .check), ("cross|x", .cross), ("line|stroke", .line), ("arrow", .arrow),
    ]

    static func readEnglish(_ request: String) -> Drawing? {
        var text = W.bare(request).replacingOccurrences(of: ":-?\\)|🙂|😀|😊", with: "smiley", options: .regularExpression).replacingOccurrences(of: ";-?\\)|😉", with: "wink", options: .regularExpression)
            .replacingOccurrences(of: ":-?\\(|🙁|😢", with: "sad face", options: .regularExpression).replacingOccurrences(of: "<3|❤️?", with: "heart", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        text = W.cut("^(?:do you know how to|are you able to|i(?:'d| would) like you to|i want you to|you) |,? (?:for me|please)$", text, with: "")
        if let erased = erases(text) { return erased }
        if let words = writtenInEnglish(text) { return words }
        if let figure = englishFigure(text) { return figure }
        // "Label the total: to check", "write to check next to the total".
        if let hit = W.whole("(?:annotate|label|comment on|tag) (.+?)(?: ?: ?| with (?:the (?:word|note|words) )?| saying )[\"\u{201C}]?(.+?)[\"\u{201D}]?", text) ?? W.whole("(?:write|put) [\"\u{201C}](.+)[\"\u{201D}] (?:next to|beside|by|over|above|under) (.+)", text).map({ [$0[0], $0[2], $0[1]] }), let what = hit[1], let note = hit[2] {
            let target = englishAim(what)
            return target == .nothing ? nil : Drawing(shape: .box, target: target, note: String(note.prefix(80)))
        }
        for (verb, shape) in [("circle|ring|draw round|draw around|put a ring round", ScreenMark.Shape.circle), ("box(?: in)?|frame|outline", .box), ("underline|underscore", .underline)] {
            guard var left = W.whole("(?:\(verb))(?: me)? (.+)", text)?[1], !W.has("^(?:back|to|with)\\b", left) else { continue }
            var color: String?
            if let hit = W.first(" in (\(tint))(?= |$)", left)?[1]?.lowercased() { color = tints[hit]; left = W.tidy(W.cut(" in \(tint)(?= |$)", left, with: "")) }
            var drawing = Drawing(shape: shape, target: englishAim(left))
            drawing.color = color
            return drawing.target == .nothing ? nil : drawing
        }
        // "Put an arrow pointing at the reply button", "a red circle around the total".
        guard let hit = W.whole("(?:draw|sketch|trace|make|do|put|add|stick|place)(?: me)? (?:an? |the |some )?(?:(?:big|large|small|little|nice|tiny|huge) )?(?:(\(tint)) )?(?:(?:big|large|small|little) )?([a-z]+(?: mark)?) (?:(?:that |which )?(?:pointing|points|showing|shows|going|goes|leading|round|around|over|under|underneath|next to|beside|by|near|to|at|on|above|in front of)(?: (?:to|at|towards|me|where|on|around|round))*) (.+)", text),
            let name = hit[2]?.lowercased(), let shape = strokes.first(where: { $0.0.components(separatedBy: "|").contains(name) })?.1, let what = hit[3] else { return nil }
        // "Put a cross in the box" and "add a line to the note" are for the app.
        guard W.has("^(?:draw|sketch|trace)", text) || [.circle, .box, .arrow, .underline, .star].contains(shape) && W.has("\\b(?:round|around|point\\w*|show\\w*|next to|beside)\\b", text) else { return nil }
        let place = englishAim(what)
        guard place != .nothing else { return nil }
        var drawing = Drawing(shape: shape == .line && W.has("\\bunder(?:neath)?\\b", text) ? .underline : shape, target: place)
        drawing.color = hit[1].flatMap { tints[$0.lowercased()] } ?? W.first(" in (\(tint))$", text)?[1].flatMap { tints[$0.lowercased()] }
        return drawing
    }

    private static func erases(_ text: String) -> Drawing? {
        let mine = "(?:drawings?|doodles?|annotations?|circles?|rings?|arrows?|lines?|marks?|scribbles?|stars?|hearts?|cross(?:es)?|smileys?|figures?|suns?|boxe?s?|pictures? you drew|drawn stuff|things? you drew|(?:everything|what|all|anything|the thing|whatever)(?: that)? you(?:'ve| have)? (?:drawn|drew|written|circled|underlined|put (?:there|on the screen)))"
        let hit = W.whole("(?:erase|clear|remove|wipe(?: off| away| out)?|delete|get rid of|rub out|take(?: off| away| down)?|undo|hide)(?: just| only)? (?:all )?(?:of )?(?:the |my |your |that |this |those |these )?(?:last |whole )?\(mine)(?: (?:off|away|(?:off|from|on) (?:the |my )?screen))*", text)
        return hit == nil && W.whole("(?:clear|wipe|clean)(?: off)? (?:the|my) screen|(?:clear|wipe) (?:it|that|everything) off the screen", text) == nil ? nil : Drawing(shape: .circle, target: .nothing)
    }

    private static func englishSpot(_ said: String) -> Target? {
        guard W.has("\\b(?:middle|cent(?:er|re)|top|bottom|left|right)\\b", said) else { return nil }
        return .spot(x: W.has("\\bleft\\b", said) ? 0.2 : W.has("\\bright\\b", said) ? 0.8 : 0.5, y: W.has("\\btop\\b", said) ? 0.25 : W.has("\\bbottom\\b", said) ? 0.75 : 0.5)
    }

    private static func englishAim(_ said: String) -> Target {
        let plain = W.tidy(W.cut("\\s+(?:on|in) (?:the|this|my) (?:screen|page)$", said, with: ""))
        guard !plain.isEmpty else { return .nothing }
        if let many = W.whole("(?:(?:all|each|every(?: one)?)(?: of)?(?: the| my| these)? |(?:the|my) (?=\\S+(?: \\S+)?s$))(.+)", plain)?[1] {
            func all(_ words: String) -> Bool { W.whole(words, many) != nil }
            if all("prices?|amounts?|sums?|figures?|costs?") { return .all(.amount) }
            if all("dates?|days?") { return .all(.date) }
            if all("(?:tele)?(?:phone )?numbers?") { return .all(.phone) }
            if all("e-?mail(?: address(?:es)?)?s?") { return .all(.email) }
            if all("address(?:es)?") { return .all(.address) }
            if all("buttons?") { return .controls(["AXButton", "AXPopUpButton", "AXMenuButton"]) }
            if all("links?") { return .controls(["AXLink"]) }
            if all("fields?|boxes|text boxes|box") { return .controls(["AXTextField", "AXTextArea", "AXComboBox", "AXCheckBox", "AXSearchField"]) }
            if all("titles?|headings?|headlines?") { return .controls(["AXHeading"]) }
        }
        return .named(plain.trimmingCharacters(in: CharacterSet(charactersIn: " \"\u{201C}\u{201D}")))
    }

    /// The word itself in "the sign in button", "the word total".
    static func englishBare(_ name: String) -> String {
        W.tidy(W.cut(" (?:button|link|tab|field|icon|word|heading|title|box)$", W.cut("^(?:the |an? |my |this |that )?(?:(?:words?|text|title|link|button|tab|field|heading|sentence|phrase) (?:(?:of|that says|saying|called) )?)?", name, with: ""), with: ""))
    }

    // MARK: Pictures of its own

    private static func englishFigure(_ request: String) -> Drawing? {
        // "Draw a heart, no, a big pink heart".
        let text = W.cut("^((?:draw|sketch|doodle|scribble)(?: me)? ).+?,? (?:no|actually|or rather|i mean|sorry)(?: wait)?,? (?=an? |some |two |three )", request, with: "$1")
        guard let verb = W.ranges("^(?:re)?(?:draw|sketch|doodle|scribble|trace|do|make|put|add|show|stick)(?: me| us)? ", text).first?[0] else { return nil }
        let said = String(text[verb.upperBound...]), saysScreen = W.has("\(screen)$", " " + said), onlyDraws = W.has("^(?:re)?(?:draw|sketch|doodle|scribble)", text)
        if !onlyDraws, !saysScreen {
            // "Make me a house with a red roof": only what is drawn by hand, and nothing an app may hold.
            guard W.has("^(?:do|make|trace)", text), !W.has(" (?:in|on|for|to|at|out|up|from) (?!(?:the )?(?:left|right|middle|cent|top|bottom)|top\\b)", said) else { return nil }
        }
        var name = W.tidy(W.cut("\(screen)$", " " + said, with: ""))
        let crosses = W.has("\\bto (?:split|cut|divide|separate) ", name)
        name = W.cut("(?: that has|,)? with (an? [^,]+?)(?= (?:right |just )?(?:next to|beside|inside|in it|underneath|below|above|alongside)\\b)", name, with: " and $1")
        name = W.cut("(?: that has|,)? with .*$| to (?:split|cut|divide|separate|decorate|make it|cheer) .*$", name, with: "")
        // "A sun in the top left corner and a cloud next to it", "with a triangle inside".
        name = W.cut(" (?:right |just )?(?:next to it|beside it|inside(?: it)?|in it|underneath(?: it)?|below(?: it)?|above(?: it)?|around it|alongside(?: it)?)(?= and |, |$)", name, with: "")
        var target = Target.spot(x: 0.5, y: 0.5)
        let place = "(?: (?:right |down |up )?(?:in|at|on|to|down|across|towards|near|over) (?:the )?(?:(?:very )?(?:middle|cent(?:er|re)|top|bottom|left|right)\\b[ -]?)+(?:(?:hand )?(?:side|corner|edge|part|half))?(?: ?of (?:the |my )?(?:screen|page))?)"
        if let hit = W.ranges(place, name).first?[0] {
            target = englishSpot(String(name[hit])) ?? target
            name.removeSubrange(hit)
            // Around something: the rules for marks know it.
        } else if W.has(" (?:round|around|on|next to|beside|over|under|above|near|to|pointing|that points|showing|at|in|by)(?: |$)", name) { return nil }
        // "A smiley and a sun", but not "a smiley and open Notes".
        let parts = name.components(separatedBy: " and ").flatMap { $0.components(separatedBy: ", ") }.map(W.tidy).filter { !$0.isEmpty }
        let drawings = parts.map { englishOne($0) }
        guard var first = drawings.first.flatMap({ $0 }), !drawings.contains(where: { $0 == nil }) else {
            // A bare "draw …" is for Nacre, who says what it can do.
            guard onlyDraws, parts.count == 1, drawings[0] == nil, W.has("^(?:an?|the|some|me|my) ", name) else { return nil }
            return Drawing(shape: .emoji, target: .unknown(name))
        }
        // By hand only: "make a coffee" is no drawing.
        if !onlyDraws, !saysScreen, first.shape == .emoji, !W.has("christmas tree", name) { return nil }
        if crosses, first.shape == .line { first.size = 4_000 }
        first.target = target
        first.also = drawings.dropFirst().compactMap { $0 }
        return first
    }

    /// "Two small blue stars", "a big pink heart".
    private static func englishOne(_ said: String) -> Drawing? {
        var words = French.plain(said), drawing = Drawing(shape: .emoji, target: .spot(x: 0.5, y: 0.5))
        while let first = words.first, words.count > 1 {
            if let count = counts[first] ?? Int(first) { drawing.count = min(max(count, 1), 12) }
            else if ["small", "little", "tiny", "mini", "wee"].contains(first), words.prefix(2) != ["little", "man"] { drawing.size = 90 }
            else if ["big", "large", "huge", "giant", "enormous", "great", "massive"].contains(first) { drawing.size = 300 }
            else if let color = tints[first] { drawing.color = color }
            else if !["a", "an", "the", "my", "of", "nice", "pretty", "lovely", "beautiful", "cute", "bright"].contains(first) { break }
            words.removeFirst()
        }
        // "A heart in pink".
        if words.count > 2, words.dropLast().last == "in", let color = words.last.flatMap({ tints[$0] }) { drawing.color = color; words.removeLast(2) }
        guard !words.isEmpty else { return nil }
        let whole = words.joined(separator: " "), last = words.last ?? ""
        let single = (words.dropLast() + [last.count > 3 && last.hasSuffix("s") && !last.hasSuffix("ss") ? String(last.dropLast()) : last]).joined(separator: " ")
        for name in [whole, single, last.hasSuffix("es") ? String(whole.dropLast(2)) : whole] {
            if let stroke = strokes.first(where: { $0.0.split(separator: "|").contains(Substring(name)) }) { drawing.shape = stroke.1; return drawing }
            if let picture = Pictures.namedInEnglish(name) { drawing.note = picture; return drawing }
        }
        return nil
    }

    /// "Write well done in big letters on the screen".
    private static func writtenInEnglish(_ text: String) -> Drawing? {
        // "Write back in five minutes across the screen in big letters": said the other way round.
        let text = W.cut("^(.+?)(\(screen))( in (?:very |really )?(?:big|large|huge|giant)(?: (?:letters|writing|text|type))?)$", text, with: "$1$3$2")
        guard let hit = W.whole("(?:write|put|print|display)(?: me)? (?:the words? |the text )?(.+?)\(screen)", text), var words = hit[1] else { return nil }
        var drawing = Drawing(shape: .words, target: .spot(x: 0.5, y: 0.45))
        let big = " (?:in (?:very |really )?(?:big|large|huge|giant)(?: (?:letters|writing|text|type))?|big|(?:very |really )big)$"
        if W.has(big, words) { words = W.cut(big, words, with: ""); drawing.size = 300 } else if !W.has("^(?:write|print)", text) { return nil }
        words = words.trimmingCharacters(in: CharacterSet(charactersIn: " \"\u{201C}\u{201D}:"))
        guard !words.isEmpty, words.count <= 120, !W.has("^(?:the|my|an?|some|all)\\b", words) || W.has("^write", text) else { return nil }
        drawing.note = words.prefix(1).uppercased() + words.dropFirst()
        return drawing
    }

    /// "Do it again but bigger and in green", "higher up", about the drawing on
    /// the screen; nil when it is about something else.
    func englishChanged(by request: String) -> Drawing? {
        let text = W.bare(request).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        let more = "(?:(?:much |a (?:bit|little|lot) |even |way )*(?:bigger|larger|smaller|higher|lower|further (?:up|down|left|right)|more to the (?:left|right)|tinier))(?: up| down)?"
        let there = "(?:(?:up|down|over)? ?(?:to|at|in|on) (?:the )?(?:very )?(?:top|bottom|left|right|middle|cent(?:er|re))(?: (?:left|right))?(?: corner| of the screen| side)?|up|down|left|right)"
        let change = "(?:(?:but|and|,|a bit|a little|much|make it|this time)[ ,]*)*(?:\(more)|(?:in )?\(Self.tint)|\(there))"
        let again = "(?:(?:do|draw|redraw|redo|make|move|put|change|turn|have|try|paint|colou?r|shift)(?: (?:it|that|this|them|one))?(?: (?:again|over))?(?: to be| to)? ?)?"
        guard W.whole("\(again)(?:,? ?\(change) ?)+(?: please| instead)?", text) != nil, case .spot(var x, var y) = target else { return nil }
        var drawing = self
        if W.has("\\b(?:bigger|larger)\\b", text) { drawing.size = min(size * 1.8, 700) }
        if W.has("\\b(?:smaller|tinier)\\b", text) { drawing.size = max(size * 0.55, 40) }
        if W.has("\\b(?:higher|further up|up)\\b", text) { y = max(y - 0.2, 0.1) } else if W.has("\\btop\\b", text) { y = 0.25 }
        if W.has("\\b(?:lower|further down|down)\\b", text) { y = min(y + 0.2, 0.9) } else if W.has("\\bbottom\\b", text) { y = 0.75 }
        if W.has("\\bleft\\b", text) { x = W.has("further|more|a (?:bit|little)", text) ? max(x - 0.2, 0.1) : 0.2 }
        if W.has("\\bright\\b", text) { x = W.has("further|more|a (?:bit|little)", text) ? min(x + 0.2, 0.9) : 0.8 }
        if W.has("\\b(?:middle|cent(?:er|re))\\b", text) { (x, y) = (0.5, 0.5) }
        drawing.target = .spot(x: x, y: y)
        if let color = W.first("\\b(\(Self.tint))\\b", text)?[1].flatMap({ Self.tints[$0.lowercased()] }) { drawing.color = color }
        return drawing
    }
}

extension Pictures {
    private static let english: [String: String] = {
        let file = "/System/Library/PrivateFrameworks/CoreEmoji.framework/Resources/en.lproj/AppleName.strings"
        guard let names = NSDictionary(contentsOfFile: file) as? [String: String] else { return [:] }
        return Dictionary(names.map { (French.plain($0.value).joined(separator: " "), $0.key) }, uniquingKeysWith: min)
    }()
    private static let common = [
        "ball": "⚽️", "football": "⚽️", "soccer ball": "⚽️", "cake": "🎂", "birthday cake": "🎂", "union jack": "🇬🇧", "british flag": "🇬🇧", "american flag": "🇺🇸", "flag": "🚩", "thumbs up": "👍", "thumb": "👍", "moon": "🌙", "lightning": "⚡️", "lightning bolt": "⚡️",
        "boat": "⛵️", "skull": "💀", "fire": "🔥", "flame": "🔥", "rainbow": "🌈", "train": "🚆", "fish": "🐟", "bird": "🐦", "christmas tree": "🎄", "xmas tree": "🎄", "tree": "🌳", "present": "🎁", "gift": "🎁", "balloon": "🎈", "snowman": "⛄️", "cat": "🐈", "dog": "🐕", "car": "🚗", "ghost": "👻", "pumpkin": "🎃", "coffee": "☕️",
    ]
    static func namedInEnglish(_ name: String) -> String? {
        if let known = common[name] ?? english[name] { return known }
        // "A slice" is the start of a longer name.
        guard name.count >= 4 else { return nil }
        return english.filter { $0.key.hasPrefix(name + " ") }.min { ($0.key.count, $0.key) < ($1.key.count, $1.key) }?.value
    }
}
