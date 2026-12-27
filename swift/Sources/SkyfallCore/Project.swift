import Foundation

/// A goal the person hands over ("organise mon week-end à Lille"), worked out
/// as steps they agree to before the first one. Everything in it comes from
/// their own words and a list of steps known here; no page is read for it.
public struct Project: Equatable, Sendable {
    public var steps: [Relay.Part]
    /// In place of the list of steps.
    var asks: String?

    private static let options: String.CompareOptions = [.regularExpression, .caseInsensitive]

    /// Asked together; both have to lean the same way.
    static let gate = [
        "Is this a broad goal that takes several different steps, which the user leaves to the assistant to work out?",
        "Does the user hand over a whole project (an event, a trip, a purchase to research, something to learn) rather than one precise action on the Mac?",
    ]
    static let helps = [
        "Would watching a video tutorial help with this goal?", "Does this goal involve going to a place that the user named?",
        "Would a checklist of things to do or bring help with this goal?",
    ]

    /// Worth asking the model about.
    public static func mayBe(_ request: String) -> Bool {
        if Tongue.current == .english { return englishMayBe(request) }
        let words = French.plain(request)
        return (3...40).contains(words.count) && (!request.contains("?") || request.range(of: "\\b(?:tu|vous) (?:peux|pourrais|pouvez|pourriez|veux)\\b", options: options) != nil) && !request.contains("@") && !["ouvre", "clique", "cherche", "affiche", "explique", "ferme", "tape", "ecris", "envoie", "ou", "quel", "quelle", "comment", "combien"].contains(words[0])
    }

    /// What it is about, in the person's words: "week-end à Lille".
    static func subject(_ request: String) -> String {
        if Tongue.current == .english { return englishSubject(request) }
        var text = withoutPoliteEnding(withoutPoliteOpening(request)).replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " .!"))
        // "…, lance les recherches": what it is about comes before.
        let sides = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        if sides.count > 1 { text = sides.first { French.plain($0).count >= 2 } ?? text }
        let opening = "^(?:(?:je (?:veux|voudrais|dois|vais|pars|cherche)|j'aimerais|j'ai (?:envie|besoin) d(?:e |')|il faut que je|on (?:veut|voudrait|part|va)|aide[sz]?-(?:moi|nous) à|occupe-toi de|charge-toi de|commence à|(?:trouve|organise|prépare|planifie|déniche|monte)(?:-(?:moi|nous))?|prends en main|mets sur pied|il me faut|il nous faut|il faudrait|tu (?:peux|pourrais)|organiser|préparer|planifier|trouver|t'occuper de|gérer|m'occuper de|apprendre à|me mettre à|tout) )+(?:pour )?"
        text = text.replacingOccurrences(of: opening, with: "", options: options)
        text = text.replacingOccurrences(of: "^(?:mon |ma |mes |notre |nos |le |la |les |l'|un |une |des |du |de la )", with: "", options: options)
        return text.trimmingCharacters(in: .whitespaces)
    }

    /// Without the day, which only narrows a search.
    static func query(_ request: String) -> String {
        if Tongue.current == .english { return englishQuery(request) }
        return subject(request).replacingOccurrences(of: " (?:de |du |le |ce |pour )?(?:lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche|demain|après-demain)(?: (?:prochain|matin|midi|après-midi|soir))?", with: "", options: options)
            .trimmingCharacters(in: .whitespaces)
    }

    /// A search the model wrote; nil when it holds a name, a number or a month
    /// that was not said.
    static func kept(_ search: String, for request: String) -> String? {
        let search = search.components(separatedBy: "</think>")[0].trimmingCharacters(in: CharacterSet(charactersIn: " .\n"))
        let said = Set(French.plain(request)), words = search.split(separator: " ").map(String.init)
        let months: Set<String> = ["january", "february", "march", "april", "june", "july", "august", "september", "october", "november", "december", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "janvier", "fevrier", "mars", "avril", "mai", "juin", "juillet", "aout", "septembre", "octobre", "novembre", "decembre", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"]
        guard (2...8).contains(words.count), !search.contains("\n"), !search.contains("?") else { return nil }
        for (index, word) in words.enumerated() {
            for plain in French.plain(word) where !said.contains(plain) {
                if months.contains(plain) || plain.contains(where: \.isNumber) || index > 0 && word.first?.isUppercase == true { return nil }
            }
        }
        // It has to speak of the same thing.
        return French.plain(search).contains { word in word.count > 3 && said.contains { $0.count > 3 && $0.prefix(4) == word.prefix(4) } } ? search : nil
    }

    /// A place written with a capital after a place word.
    static func place(_ request: String) -> String? {
        if Tongue.current == .english { return englishPlace(request) }
        guard let hit = request.range(of: "(?<![\\p{L}])(?:à|au|aux|en|dans|vers|chez) (?:le |la |les |l')?\\p{Lu}[\\p{L}'-]+(?: (?:de |du |des |la |le |sur |en )*\\p{Lu}[\\p{L}'-]+)*", options: .regularExpression) else { return nil }
        return String(request[hit]).replacingOccurrences(of: "^\\p{L}+ (?:le |la |les |l')?", with: "", options: options)
    }

    /// `video`, `goes`, `list`: how much each kind of step would help.
    static func steps(_ request: String, video: Double, goes: Double, list: Double, things: [String], search: String? = nil, now: Date = Date()) -> [Relay.Part] {
        let about = search ?? query(request)
        guard !about.isEmpty else { return [] }
        func encoded(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? text }
        var steps: [Relay.Part] = []
        if let url = KnownSite.google.address(of: about) { steps.append(.visit(url, Tongue.say("Chercher « \(about) » sur Google", "Search Google for “\(about)”"))) }
        if video >= 0.7, let url = KnownSite.youtube.address(of: about) { steps.append(.visit(url, Tongue.say("Chercher des vidéos sur YouTube", "Look for videos on YouTube"))) }
        if goes >= 0.6, let place = place(request) { steps.append(.visit("maps://?q=" + encoded(place), Tongue.say("Montrer \(place) dans Plans", "Show \(place) in Maps"))) }
        if list >= 0.35, things.count >= 2 {
            let title = about.prefix(1).uppercased() + about.dropFirst()
            steps.append(.write(([title] + things.map { "- " + $0 }).joined(separator: "\n"), Tongue.say("Écrire une note : ", "Write a note: ") + things.map { $0.prefix(1).lowercased() + $0.dropFirst() }.joined(separator: ", ")))
        }
        if (Tongue.current == .english ? Relay.englishDate(request, now: now) : Relay.frenchDate(request, now: now)) != nil {
            steps.append(.event(request, title: about.prefix(1).uppercased() + about.dropFirst(), Tongue.say("Mettre la date dans Calendrier", "Put the date in Calendar")))
        }
        return steps
    }

    /// The model's list as lines to keep; what it made up is left out.
    static func things(_ written: String, for request: String) -> [String] {
        let said = Set(French.plain(request))
        return written.components(separatedBy: "</think>")[0].split(separator: "\n")
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " -•*.\t")) }
            .filter { line in
                let words = line.split(separator: " ")
                return (1...9).contains(words.count) && !line.contains("?") && !line.lowercased().contains("booking") && !line.contains(where: \.isNumber) && !line.contains(":") && !line.contains("**")
                    // A name nobody said.
                    && words.dropFirst().allSatisfy { $0.first?.isUppercase != true || said.contains(French.plain(String($0)).last ?? "") }
            }.reduce(into: [String]()) { kept, line in
                if !kept.contains(where: { line.hasPrefix($0) || $0.hasPrefix(line) }) { kept.append(line) }
            }.prefix(6).map { String($0) }
    }

    public static var ending: String { Tongue.say("Je commence ?", "Shall I start?") }
    public var question: String {
        asks ?? Tongue.say("Voici ce que je te propose :\n", "Here\u{2019}s what I suggest:\n") + steps.enumerated().map { "\($0.offset + 1). \($0.element.title)" }.joined(separator: "\n") + "\n" + Self.ending
    }
}

extension Relay.Part {
    var title: String {
        switch self {
        case .visit(_, let title), .write(_, let title), .event(_, _, let title): title
        case .take(_, let said): said
        case .use(let text), .step(let text): text
        case .redo(let step): step.title
        }
    }
}

extension Project {
    /// The page does not say it, the web may: asked, since the words leave
    /// this Mac.
    public static func lookUp(_ task: String, insteadOf text: String, elements: [Element] = []) -> Project? {
        guard text == notOnScreen(task) else { return nil }
        if Everyday.hidesPage(elements) {
            return Project(steps: [.step(Tongue.say("refuse les cookies", "reject the cookies")), .step(task)], asks: Tongue.say("Un bandeau de cookies cache la page. Je peux le refuser, puis te répondre. \(ending)", "A cookie banner is hiding the page. I can reject the cookies, then answer you. \(ending)"))
        }
        guard French.plain(task).count >= 3, !Conversation.mayLean(task),
            Set(French.plain(task)).isDisjoint(with: ["laquelle", "lequel", "lesquels", "lesquelles", "celui", "celle", "ici", "cet", "cette", "ces"] + (Tongue.current == .english ? ["this", "these", "here", "those"] : [])) else { return nil }
        let words = Plainly.tidied(task).trimmingCharacters(in: CharacterSet(charactersIn: " ?"))
        guard let url = KnownSite.google.address(of: words) else { return nil }
        return Project(steps: [.visit(url, Tongue.say("Chercher « \(words) » sur Google", "Search Google for “\(words)”"))], asks: Tongue.say("Je ne le vois pas à l’écran. Je peux chercher « \(words) » sur Google. \(ending)", "I don\u{2019}t see that on the screen. I can search Google for “\(words)”. \(ending)"))
    }
}
