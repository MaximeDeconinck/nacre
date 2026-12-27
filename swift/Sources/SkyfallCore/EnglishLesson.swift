import Foundation

/// "Teach me how to make a reminder": the steps are shown one after the
/// other, and the person carries them out.
extension Lesson {
    private typealias W = Wording

    static func englishRead(_ request: String) -> String? {
        let text = W.bare(request).trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?"))
        let show = "(?:teach|show|tell|explain(?: to)?|talk|walk|guide|help|coach|take)(?: me| us)?"
        if let hit = W.whole("(?:\(show) (?:through )?(?:step by step )?(?:how (?:to|you|i|we|do i|do you|can i|i can|you can|i could)|learn (?:how )?to)|teach (?:me|us) to|(?:i(?:'d| would) like|i want) to (?:learn|be shown) (?:how )?to|learn (?:me )?(?:how )?to) (?:do )?(.+?)(?: step by step| myself| on my own)?", text), let task = hit[1] { return taught(task) }
        // "Walk me through making a reminder".
        if let hit = W.whole("(?:walk|talk|guide|take|lead) (?:me|us) through (?:the steps (?:of|for|to) |how (?:to|i|you) )?(\\w+?)(ing)?( .+)", text), let verb = hit[1], let rest = hit[3] {
            guard hit[2] != nil else { return taught(verb + " " + rest) }
            // "Making" is of "make", "setting" of "set".
            let last = verb.last, before = verb.dropLast().last
            for one in [verb, verb + "e", last == before ? String(verb.dropLast()) : verb] { if let task = taught(one + " " + rest) { return task } }
            return nil
        }
        return englishHowTo(text)
    }

    private static func taught(_ task: String) -> String? {
        let known = "^(?:change|edit|customi[sz]e|share|install|update|connect|back up|scan|sign|crop|resize|merge|split|record|block|report|restore|recover|move|use|clean|free up|find|set)\\b"
        guard Relay.englishOrder(task) != nil || W.has(known, task), !W.has("^(?:it|this|that|these|you|we|they|the) (?:works?|does|is)\\b|^(?:be|have|work|use (?:it|this|that))\\b", task) else { return nil }
        return task
    }

    /// "How do I open a new tab in Safari?": what the Mac does by a command is
    /// shown, not done. "How do I tie a tie" is for the web.
    private static func englishHowTo(_ text: String) -> String? {
        guard let said = W.whole("how (?:do|can|would|should|could) (?:i|you|we|one) (.+)", text)?[1] ?? W.whole("how to (.+)", text)?[1] ?? W.whole("(?:what(?:'s| is) the (?:shortcut|way) (?:to|for)) (.+)", text)?[1] else { return nil }
        let task = W.cut(" (?:on|in|with|using) (?:my |the |an? )?(?:mac|macbook|computer|laptop|keyboard|safari|chrome|firefox|finder|browser)$", said, with: "")
        guard case .single(let command)? = parseRequest(task) else {
            // "How do I make a folder": what the rules do with keys or a menu can be shown.
            let steps = Everyday.instantEnglish(task, elements: [], front: nil, now: Date())?.steps ?? []
            let isShown = steps.contains { if case .press(let combo) = $0 { !combo.modifiers.isEmpty } else if case .openURL(let url, _) = $0 { url.hasPrefix("survole://menu") } else { false } }
            // The things of a Mac, whose app may have to be opened first; a tie or a cake is for the web.
            let thing = "(?:folder|tab|window|note|reminder|event|appointment|alarm|timer|screen ?shot|bookmark|wallpaper|volume|brightness|wi-?fi|bluetooth|pdf|text|paragraph|page|file|e-?mail|attachment|trash|bin|desktop|dock|widget)s?"
            return isShown || W.has("\\b\(thing)$", task) && Relay.englishOrder(task) != nil ? task : nil
        }
        switch command {
        case .openURL, .open, .type, .find, .point, .highlight, .repeatLast, .sessionControl, .scroll, .quitApp: return nil
        default: return task
        }
    }

    static func englishInstruction(for action: PlannedAction) -> String {
        switch action {
        case .click(let element, _, _):
            if let menu = element.menu { return "In the menu bar: " + (menu + [element.shownName]).joined(separator: " › ") }
            return "Click “\(element.shownName)”"
        case .clickPoint(_, _, let target): return "Click “\(target)”"
        case .press(let combo): return "Press \(combo.display)"
        case .type(let text, let into): return "Type\(into.map { $0.label.isEmpty ? "" : " in “\($0.label)”" } ?? ""): \(text)"
        case .scroll(let direction, _, _): return direction == .up ? "Scroll up" : "Scroll down"
        case .open(let app): return "Open \(app.name)"
        case .openURL(let url, _): return "Go to \(URL(string: url)?.host ?? url)"
        case .drag: return "Draw here"
        case .point(_, _, _, let target): return target
        case .highlight(let text, _, _, _, _), .annotate(_, let text): return text
        case .answer(let text), .decline(let text), .ask(let text): return text
        }
    }
}
