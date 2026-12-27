import Foundation

// ---------------------------------------------------------------------------
// The words Pilot goes by, in English
//
// d1 picks the step in either language; these are the few things the code has
// to be sure of: which words are to be written, where one part of a request
// ends, and what a button that keeps or sends something is called.
// ---------------------------------------------------------------------------

extension English {
    enum Steps {
        static let cues: [(name: String, id: String, words: String)] = [
            ("Mail", "com.apple.mail", "\\be-?mails?\\b|\\bmail\\b|\\binbox\\b"), ("Reminders", "com.apple.reminders", "\\bremind"), ("Notes", "com.apple.Notes", "\\bnotes?\\b"),
            ("Calendar", "com.apple.iCal", "\\bcalendar|\\bevents?\\b|\\bappointments?\\b"), ("System Settings", "com.apple.systempreferences", "\\bsettings\\b|wi-?fi|bluetooth|\\bnotifications\\b"),
            ("Photos", "com.apple.Photos", "\\balbums?\\b"), ("Music", "com.apple.Music", "\\bplaylists?\\b"), ("Contacts", "com.apple.AddressBook", "\\bcontacts?\\b"),
        ]
        static let searching = ["search", "look", "find", "type", "address", "google"]
        static let creating: Set<String> = ["create", "add", "new", "make", "write", "compose", "note", "remind", "jot"]
        static let dictations = [
            "(?:with |and )?(?:the |as |as the )?subject(?: line)?(?: is| of)? (.+)$", "\\b(?:called|named|titled|entitled) (.+)$",
            "\\b(?:saying|that says|which says|and say|and tell (?:him|her|them)|and reply|and answer)(?: that)? (.+)$", "^say (?:that )?(.+)$", "^rename .+? (?:to|as) (.+)$",
            "^(?:add|put|note|jot)(?: down)? (.+) (?:to|on|in|into|onto) (?:my |the )?(?:reminders?|shopping list|grocery list|to-?do list|list|notes|tasks)\\b", "^remind me (?:to |about |of )(.+)$",
        ].map { try! NSRegularExpression(pattern: $0, options: .caseInsensitive) }

        static let fillers: Set<String> = [
            "with", "into", "from", "this", "that", "these", "those", "message", "mail", "email", "note", "page", "file", "folder", "reminder", "event", "product", "item", "article", "photo", "button",
            "field", "everything", "please", "again", "back", "onto", "want", "would", "like", "cart", "basket",
        ]
        static let opening: Set<String> = ["open", "go", "show", "view", "read", "see", "look", "display"]
        static let kinds: Set<String> = [
            "book", "books", "category", "section", "ticket", "issue", "listing", "recipe", "video", "conversation", "chat", "result", "link", "first", "second", "third", "last", "latest", "next", "about", "called", "settings",
        ]
        static let committing = ["save", "submit", "send", "ok", "confirm", "apply", "keep", "done", "publish", "post", "finish", "validate"]
        static let thisOne = "\\b(?:this|that|it)\\b"
        static let browserItself = "\\btabs?\\b|bookmark|favou?rite|\\bbar\\b|reload|refresh|\\bback\\b|previous|browser|\\bwindow\\b"
        static let taking = "\\bcart\\b|basket|\\bbag\\b|\\bbuy\\b|\\border\\b|reserve|\\bbook now\\b|favou?rites|wish"

        /// "Turn off Wi-Fi and Bluetooth" is two things to switch off, "add the
        /// teapot and the lamp to the basket" two to put there, and "type Berlin
        /// in the city and 12 Oak Road in the street" two to type.
        static func parts(_ goal: String) -> [String] {
            var parts: [String] = []
            for piece in goalParts(goal, payload: nil).map({ $0.trimmingCharacters(in: .whitespaces) }) where !piece.isEmpty {
                let piece = piece.replacingOccurrences(of: "^(?:also|then|next|afterwards|after that) ", with: "", options: [.regularExpression, .caseInsensitive])
                let said = words(piece), first = said.first ?? ""
                // "Reply to Paul and say yes": what is said is part of the reply.
                if let last = parts.last, ["say", "tell"].contains(first), ["reply", "answer", "respond", "write", "send", "email", "message", "text"].contains(words(last).first ?? "") {
                    parts[parts.count - 1] = "\(last) and \(piece)"
                } else if let last = parts.last, !verbs.contains(first), let verb = verb(of: last) {
                    parts.append("\(verb) \(piece)")
                } else { parts.append(piece) }
            }
            let place = " (?:in|into|to|on|onto) (?:the|my|a|this|that) .+$"
            if let last = parts.last, parts.count > 1, let verb = words(last).first, puts.contains(verb), parts.allSatisfy({ words($0).first == verb }), let hit = last.range(of: place, options: .regularExpression) {
                parts = parts.map { $0.range(of: place, options: .regularExpression) == nil ? $0 + last[hit] : $0 }
            }
            return parts.isEmpty ? [goal] : parts.flatMap(each)
        }

        /// "Turn off", "switch on", "type".
        private static func verb(of part: String) -> String? {
            let said = part.split(separator: " ").map(String.init)
            guard let first = said.first, verbs.contains(words(first).first ?? "") else { return nil }
            return said.count > 1 && ["on", "off", "up", "down"].contains(said[1].lowercased()) ? "\(first) \(said[1])" : first
        }
        private static let verbs: Set<String> = [
            "open", "close", "click", "press", "tap", "turn", "switch", "set", "go", "type", "write", "say", "tell", "reply", "answer", "respond", "send", "add", "put", "create", "make", "rename", "delete", "remove", "choose", "pick", "select",
            "search", "find", "look", "show", "mark", "check", "tick", "untick", "uncheck", "save", "move", "copy", "paste", "share", "forward", "archive", "invite", "enable", "disable", "scroll", "drag", "take", "buy", "pay", "give", "read",
            "play", "pause", "print", "export", "start", "stop", "undo", "confirm", "continue", "submit", "get", "book", "apply", "keep", "email", "message", "text", "call", "fill", "enter", "compose", "note", "remind", "sort", "download",
            "upload", "install", "quit", "launch", "hide", "zoom", "log", "sign", "is", "are", "do", "don", "please", "leave", "change", "replace", "clear", "empty", "bring", "expand", "collapse", "filter", "order", "attach", "insert", "draw", "circle", "mute", "unmute",
        ]
        private static let puts: Set<String> = ["put", "add", "move", "copy", "drag", "place", "note", "send", "paste", "drop"]

        private static let counts = ["two": 2, "three": 3, "four": 4, "five": 5, "2": 2, "3": 3, "4": 4, "5": 5]
        /// "Put two candles in my basket": the same button, twice.
        private static func each(_ part: String) -> [String] {
            let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
            guard part.range(of: " (?:in|into|to) (?:the |my )?(?:cart|basket|bag)\\b", options: options) != nil, let hit = part.range(of: " (?:two|three|four|five|[2-5]) (?!times)\\p{L}+", options: options) else { return [part] }
            let said = part[hit].split(separator: " ").map(String.init)
            guard said.count == 2, let count = counts[said[0].lowercased()] else { return [part] }
            return Array(repeating: part.replacingCharacters(in: hit, with: " 1 " + (said[1].hasSuffix("s") ? String(said[1].dropLast()) : said[1])), count: count)
        }

        static let wordingSystem = "You are given a request and a field to fill in. You copy only the words of the request that go into that field, and add nothing. If the request says nothing for that field, you answer: nothing."
        static let wordingExamples = [
            ("Request: add call the garage to my reminders\nField: new reminder", "call the garage"),
            ("Request: write an email to Lucy with the subject Holidays\nField: To", "Lucy"),
            ("Request: write an email to Lucy with the subject Holidays\nField: Subject", "Holidays"),
            ("Request: forward the train ticket to Sam\nField: To", "Sam"),
            ("Request: write an email to Lucy with the subject Holidays\nField: Message body", "nothing"),
            ("Request: put 8 Mill Lane in the address and save\nField: Address", "8 Mill Lane"),
            ("Request: reply to Paul that I'll be late\nField: Message body", "I'll be late"),
            ("Request: search for a desk lamp and open the first one\nField: Search", "a desk lamp"),
            ("Request: rename the photo of the dog to Rex at the beach\nField: name", "Rex at the beach"),
        ]
        /// "To Dana with the subject Lunch": who it goes to, as it was said.
        static func recipient(_ goal: String) -> String? {
            let name = "(?!the |my |a |an |me\\b|it\\b|say |tell |do )(?:\\S+@\\S+|\\p{L}+(?: \\p{Lu}[\\p{L}'’-]+)*)"
            for pattern in ["\\b(?:to|for|with) \(name)", "\\b(?:[Aa]dd|[Ii]nvite) \(name)(?= as | to |$)"] {
                if let hit = goal.range(of: pattern, options: .regularExpression) { return goal[hit].split(separator: " ").dropFirst().joined(separator: " ") }
            }
            return nil
        }

        /// LFM3 likes to copy the order along with what is to be written.
        static func withoutOrder(_ said: String) -> String {
            said.replacingOccurrences(of: "^(?:type|write|enter|put|add|say|fill in) (?=.)", with: "", options: [.regularExpression, .caseInsensitive])
        }

        /// "Add milk to my reminders" is for Reminders, whatever is in front.
        static func namesPlace(_ goal: String) -> Bool {
            goal.range(of: "\\b(?:to|in|on|into) (?:my |the )?(?:reminders?|notes|calendar|contacts|playlists?|albums?)(?: app)?$", options: [.regularExpression, .caseInsensitive]) != nil
        }

        static func asking(_ goal: String, field: String) -> String { "Request: \(goal)\nField: \(field.isEmpty ? "text" : field)" }
    }
}
