import Foundation

// ---------------------------------------------------------------------------
// Recall: "j'ai fait quoi cette dernière heure ?" is answered from the history
//
// The history holds what went through this app, nothing else. The code reads
// the period, joins the steps of one request, counts and says the times: a
// small model is poor at those. LFM3 then puts a longer list into sentences,
// and what it writes is kept only when its numbers and names are in the list.
// ---------------------------------------------------------------------------

/// One line of the history.
public struct PastStep: Sendable, Equatable {
    public var time: Date
    public var request: String
    public var action: String
    public var target: String?
    public var app: String?
    public var result: String

    public init(time: Date, request: String, action: String, target: String? = nil, app: String? = nil, result: String) {
        (self.time, self.request, self.action) = (time, request, action)
        (self.target, self.app, self.result) = (target, app, result)
    }

    /// The step in French, after "tu as": "ouvert Slack". nil for a pause,
    /// and for keys that are part of something else.
    public var said: String? {
        if Tongue.current == .english { return englishSaid }
        let verb = action.split(separator: " ").first.map(String.init) ?? ""
        let what = target.map(Self.short) ?? ""
        switch verb {
        case "open":
            guard let target else { return nil }
            return target.contains("://") ? Self.visited(target) : "ouvert \(Self.appName(target))"
        case "type":
            if target?.hasPrefix("http") == true { return Self.visited(target!) }
            if target == PASSWORD_REDACTION { return "écrit un mot de passe" }
            let text = action.dropFirst(5).trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
            return "écrit « \(Self.short(text)) »"
        case "click":
            // "Musique · Tendances Laylow 1 471 publications Plus": the
            // person said it shorter.
            let asked = request.range(of: "^(?:cliques?|appuies?|appuyer|cliquer)(?: sur)? (?:(?:le|la|les|mes|mon|ma) )?", options: [.regularExpression, .caseInsensitive])
                .map { String(request[$0.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: " .!?")) }
            let name = what.count > 30 ? asked.map(Self.short) ?? what : what
            return name.isEmpty ? "cliqué" : "cliqué sur « \(name) »"
        case "point", "highlight": return "cherché « \(what) » à l’écran"
        case "scroll": return "fait défiler la page"
        case "answer": return "posé une question"
        case "undo:": return "annulé la dernière action"
        case "press":
            return switch target {
            case "⌘L", "↩", "⎋": nil
            case "⌘W": "fermé un onglet ou une fenêtre"
            case "⌘T": "ouvert un onglet"
            case "⇧⌘T": "rouvert un onglet"
            case "⌘Q": "quitté \(app ?? "une app")"
            case "⌘R": "rechargé la page"
            case "⌘[": "reculé d’une page"
            case "⌘N": "ouvert une fenêtre"
            case "⌘Z": "annulé une action"
            case "⌘C": "copié"
            case "⌘V": "collé"
            case "⌘S": "enregistré"
            default: "appuyé sur \(what)"
            }
        default: return nil
        }
    }

    /// Apps of the Mac by the names it shows in French.
    private static let frenchNames = [
        "Calendar": "Calendrier", "Calculator": "Calculatrice", "System Settings": "Réglages Système", "Reminders": "Rappels", "Music": "Musique",
        "Maps": "Plans", "Preview": "Aperçu", "Weather": "Météo", "Contacts": "Contacts", "App Store": "App Store", "Clock": "Horloge",
        "Dictionary": "Dictionnaire", "Books": "Livres", "Stocks": "Bourse", "Home": "Maison", "Shortcuts": "Raccourcis", "Find My": "Localiser",
        "Activity Monitor": "Moniteur d’activité", "Voice Memos": "Dictaphone", "Passwords": "Mots de passe", "Stickies": "Aide-mémoire",
        "Photo Booth": "Photo Booth", "Disk Utility": "Utilitaire de disque", "Screenshot": "Capture d’écran", "Translate": "Traduire",
    ]
    private static func appName(_ name: String) -> String { frenchNames[name] ?? short(name) }

    static func short(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.count > 60 ? line.prefix(57).trimmingCharacters(in: .whitespaces) + "…" : line
    }

    /// "cherché « météo Lyon » sur Google", "ouvert le dossier Documents".
    private static func visited(_ address: String) -> String {
        guard let url = URL(string: address) else { return "ouvert \(short(address))" }
        if url.isFileURL { return "ouvert le dossier \(url.lastPathComponent)" }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
            .first { ["q", "k", "search", "search_query", "text", "search_text"].contains($0.name) }?.value
        let site = siteName(url)
        if let query, !query.isEmpty { return "cherché « \(short(query)) » sur \(site)" }
        return "ouvert \(site)"
    }

    static func siteName(_ url: URL) -> String {
        let host = (url.host() ?? "").replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression)
        let known = [
            "wikipedia.org": "Wikipédia", "youtube.com": "YouTube", "google.com": "Google", "google.fr": "Google", "github.com": "GitHub",
            "amazon.fr": "Amazon", "leboncoin.fr": "Leboncoin", "vinted.fr": "Vinted", "reddit.com": "Reddit", "x.com": "X", "twitter.com": "X",
        ]
        return known.first { host == $0.key || host.hasSuffix("." + $0.key) }?.value ?? (host.isEmpty ? short(url.absoluteString) : host)
    }

    /// The site of an address opened or typed; nil for the rest.
    var site: String? {
        guard let target, target.hasPrefix("http"), let url = URL(string: target) else { return nil }
        return Self.siteName(url)
    }
}

/// A request and what came of it.
struct PastRequest: Equatable {
    enum Outcome { case done, stopped, failed }

    var time: Date
    var request: String
    var said: [String]
    var app: String?
    var outcome: Outcome
    var reply: String?
    var sites: [String]

    /// Joins the rows of each request. The questions about the history itself
    /// are left out, so that they do not fill it.
    static func all(_ steps: [PastStep]) -> [PastRequest] {
        var requests: [PastRequest] = [], last = Date.distantPast
        for step in steps {
            let isSame = requests.last.map { $0.request == step.request && step.time.timeIntervalSince(last) < 90 } ?? false
            last = step.time
            if !isSame {
                requests.append(PastRequest(time: step.time, request: step.request, said: [], app: step.app, outcome: .done, reply: nil, sites: []))
            }
            let index = requests.count - 1
            if step.result.hasPrefix("done") || step.result == "undone" {
                requests[index].outcome = .done
                if let said = step.said, requests[index].said.last != said { requests[index].said.append(said) }
                if let site = step.site { requests[index].sites.append(site) }
                if step.action == "answer" { requests[index].reply = step.target }
            } else {
                requests[index].outcome = step.result.hasPrefix("failed") ? .failed : .stopped
            }
        }
        return requests.filter { Recall.question($0.request, now: $0.time) == nil }
    }
}

enum Recall {
    enum Kind: Equatable {
        /// What was done in that time.
        case overview
        case last, lastSearch
        case sites, apps, searches
        /// "Quand est-ce que j'ai ouvert Slack ?"
        case when(String)
    }

    struct Question: Equatable {
        var kind: Kind
        var period: Period
    }

    struct Period: Equatable {
        var start: Date
        var end: Date
        /// "cette dernière heure"; it follows a sentence or begins one.
        var name: String
    }

    // MARK: Understanding

    private static let mine = "(?:j ai|on a|tu as|t as|nous avons|ai je|as tu|a t on|je t ai|tu m as)"
    private static let what = "(?:qu est ce que|qu est ce qu|c est quoi ce que|ce que|dis moi ce que|que|quoi|quelles choses)"
    private static let did = "(?:fait|demande|dit|fabrique|foutu|accompli)(?: faire| ensemble)?"
    private static let fillers = "(?: (?:avec toi|sur mon mac|sur le mac|sur l ordi|sur mon ordi|sur mon ordinateur|sur l ordinateur|ici|deja|au juste|exactement|en gros|au total|comme choses|de beau|en tout|pour moi|s il te plait|stp|toi))*"

    /// What is asked about the history; nil for everything else.
    static func question(_ task: String, now: Date = Date()) -> Question? {
        if Tongue.current == .english, let asked = englishQuestion(task, now: now) { return asked }
        var said = French.plain(withoutPoliteEnding(task)).joined(separator: " ")
        for opening in ["dis moi ", "rappelle moi ", "et ", "alors ", "euh ", "au fait ", "nacre ", "survole ", "survol ", "dis nacre ", "dis survole ", "tu peux me dire ", "est ce que tu peux me dire ", "tu sais ", "bon "] where said.hasPrefix(opening) {
            said = String(said.dropFirst(opening.count))
        }
        let timed = period(in: said, now: now)
        said = timed?.rest ?? said
        let today = Self.period(in: "aujourd hui", now: now)!.period
        let period = timed?.period ?? today
        func match(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: "^(?:\(pattern))\(fillers)$"),
                let hit = regex.firstMatch(in: said, range: NSRange(said.startIndex..., in: said)) else { return nil }
            return (1..<max(hit.numberOfRanges, 1)).compactMap { Range(hit.range(at: $0), in: said).map { String(said[$0]) } }
        }
        func ask(_ kind: Kind, _ period: Period) -> Question { Question(kind: kind, period: period) }
        let ever = Period(start: .distantPast, end: now, name: "")

        if match("(?:c etait quoi|c est quoi|quelle est|quelle etait|quel est|quel etait|rappelle) (?:deja )?(?:ma|mon|ta|la) (?:toute )?derniere? (?:demande|question|commande|action|chose que je t ai demandee?|chose que j ai faite?|reponse)(?: deja)?") != nil
            || match("\(what) (?:je viens de|tu viens de) (?:te |me )?(?:demander|dire|faire|repondre)|(?:je|tu) viens? de (?:te |me )?(?:faire|demander|dire|repondre) quoi") != nil
            || match("(?:\(what) )?\(mine) \(did)(?: quoi)? (?:juste avant|en dernier|a l instant|avant ca)") != nil {
            return ask(.last, ever)
        }
        if let hit = match("(?:quand|a quelle heure|c etait quand que|ca fait combien de temps que)(?: est ce que| c est que)? \(mine) (?:ouvert|cherche|demande|ecrit|ferme|clique sur|clique|parle de|parle|lance|consulte|visite|regarde|vu|quitte|tape)(?: pour)? (?:(?:le|la|les|l|un|une|des|du|de|d|mon|ma|mes) )*(.+?)(?: pour la derniere fois)?"), let name = hit.first {
            return ask(.when(name), timed?.period ?? ever)
        }
        let visited = "(?:ouverte?s?|visitee?s?|consultee?s?|utilisee?s?|regardee?s?|vue?s?|lancee?s?|faite?s?)"
        let how = "(?:est ce que )?(?:\(mine)|je suis alle|on est alle|suis je alle)(?: \(visited))?"
        if match("(?:sur |dans )?(?:quels|quel|quelles|quelle) (?:sites?|pages?)(?: web| internet)? \(how)|\(mine) \(visited) (?:quels|quel) sites?|je suis alle sur (?:quels|quel) sites?") != nil { return ask(.sites, period) }
        if match("(?:sur |dans )?(?:quelles|quelle|quels) (?:apps?|applis?|applications?|logiciels?) \(how)|\(mine) \(visited) (?:quelles|quelle) (?:apps?|applis?|applications?)") != nil { return ask(.apps, period) }
        if match("\(mine) (?:cherche|recherche) quoi|\(what) \(mine) (?:cherche|recherche)|quelles (?:recherches|choses) (?:est ce que )?\(mine) (?:faites?|cherchees?)|(?:c est quoi|quelles sont|montre moi|liste) mes (?:dernieres )?recherches") != nil {
            return ask(.searches, period)
        }
        if match("(?:sur )?quoi (?:est ce que )?\(mine) (?:bosse|travaille|passe)(?: (?:ma|mon) .+)?|\(mine) (?:bosse|travaille) sur quoi|(?:sur )?quoi j ai passe (?:ma|mon|la) .+") != nil { return ask(.overview, timed?.period ?? named(said, now: now) ?? today) }
        if match("(?:j etais en train de|je) (?:faire|faisais) quoi|\(what) (?:j etais en train de faire|je faisais)|(?:j en etais|on en etait|j en suis) ou") != nil {
            return ask(.overview, timed?.period ?? Self.period(in: "derniere heure", now: now)!.period)
        }
        if match("(?:c est quoi|c etait quoi|quelle? (?:est|etait)) (?:(?:le|la) derniere? (?:truc|chose|recherche) que \(mine) (?:cherche|cherchee|recherche|recherchee)|ma derniere recherche)") != nil { return ask(.lastSearch, ever) }
        if match("(?:c est quoi|c etait quoi|quel est) (?:le|la) derniere? (?:truc|chose|recherche) que \(mine) (?:cherche|cherchee|faite?|demandee?)") != nil { return ask(.last, ever) }
        let sum = "(?:resume|resumer|recapitule|recapituler|raconte|rappelle|montre|liste|donne|(?:fais|faire|donne|refais)(?: moi)? (?:un |le |une )?(?:petit |rapide )?(?:resume|recap|recapitulatif|point|bilan|synthese|liste)(?: de| sur| des| du)?)(?: moi)?"
        // "J'ai fait une erreur" and "j'ai fait quoi de mal" are no such question.
        if match("\(mine) (?:bien |deja |pu )?\(did)(?: de)? quoi|\(what) \(mine) (?:bien |deja |pu )?\(did)") != nil { return ask(.overview, period) }
        if timed != nil, match("\(sum)(?: de)?") != nil { return ask(.overview, period) }
        if timed != nil, match("(?:il s est passe|s est il passe) quoi|\(what) (?:il )?(?:s est|c est) passe|\(what) s est il passe|quoi de fait") != nil { return ask(.overview, period) }
        if match("\(sum) (?:(?:tout )?ce que \(mine) \(did)|(?:de )?(?:ma|mon|mes|notre|nos) (?:journee|matinee|soiree|activites?|actions|demandes|travail))|\(sum)? ?(?:ma|mon|mes) (?:activites?|demandes)|(?:un |le )?(?:resume|recap|bilan) de (?:ma|mon|mes) (?:journee|matinee|soiree|activites?|actions|demandes)") != nil {
            return ask(.overview, timed?.period ?? named(said, now: now) ?? today)
        }
        return nil
    }

    private static func named(_ said: String, now: Date) -> Period? {
        said.contains("matinee") ? period(in: "ce matin", now: now)?.period : said.contains("soiree") ? period(in: "ce soir", now: now)?.period : nil
    }

    private static let numbers = [
        "un": 1, "une": 1, "deux": 2, "trois": 3, "quatre": 4, "cinq": 5, "six": 6, "sept": 7, "huit": 8, "neuf": 9, "dix": 10, "douze": 12,
        "quinze": 15, "vingt": 20, "trente": 30, "quarante": 40, "quarante cinq": 45,
    ]

    /// The time named in the words, and the words without it.
    static func period(in said: String, now: Date) -> (period: Period, rest: String)? {
        let calendar = Calendar.current, day = calendar.startOfDay(for: now)
        func at(_ hour: Int, _ minute: Int = 0, on day: Date) -> Date { calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day }
        let yesterday = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        let count = "(\\d+|\(numbers.keys.sorted { $0.count > $1.count }.joined(separator: "|")))"
        func find(_ pattern: String) -> (groups: [String?], rest: String)? {
            guard let regex = try? NSRegularExpression(pattern: "(?:^| )(?:\(pattern))(?= |$)"),
                let hit = regex.firstMatch(in: said, range: NSRange(said.startIndex..., in: said)), let range = Range(hit.range, in: said) else { return nil }
            let groups = (0..<hit.numberOfRanges).map { Range(hit.range(at: $0), in: said).map { String(said[$0]) } }
            let rest = (said[..<range.lowerBound] + " " + said[range.upperBound...]).split(separator: " ").joined(separator: " ")
            return (groups, rest)
        }
        func number(_ text: String?) -> Int? { text.flatMap { Int($0) ?? numbers[$0] } }
        func since(_ seconds: Double, _ name: String, _ rest: String) -> (Period, String) {
            (Period(start: now.addingTimeInterval(-seconds), end: now, name: name), rest)
        }
        let within = "(?:(?:pendant|durant|dans|sur|depuis|au cours de|ces|les|cette|la|l) )*"
        if let hit = find("\(within)(?:derniere )?demi heure(?: derniere)?") { return since(1_800, "cette dernière demi-heure", hit.rest) }
        if let hit = find("\(within)(?:derniere heure|heure derniere|heure passee|heure qui vient de passer)|(?:depuis|il y a) une heure") { return since(3_600, "cette dernière heure", hit.rest) }
        if let hit = find("\(within)\(count) (?:dernieres |derniers )?(minutes?|min|heures?|h|jours?)(?: dernieres| derniers| passees| passes)?"), let n = number(hit.groups[1]), n > 0, n < 1_000,
            let unit = hit.groups[2]?.first, hit.groups[0]?.contains("dernie") == true || hit.groups[0]?.contains("passe") == true || said.contains("depuis") {
            switch unit {
            case "m": return since(Double(n) * 60, "ces \(n) dernières minutes", hit.rest)
            case "h": return since(Double(n) * 3_600, n == 1 ? "cette dernière heure" : "ces \(n) dernières heures", hit.rest)
            default: return since(Double(n) * 86_400, "ces \(n) derniers jours", hit.rest)
            }
        }
        if let hit = find("depuis (\\d{1,2})(?: ?h| heures?)(?: ?(\\d{2}))?"), let hour = number(hit.groups[1]), hour < 24 {
            let minute = number(hit.groups[2]) ?? 0
            var start = at(hour, min(minute, 59), on: day)
            if start > now { start = at(hour, min(minute, 59), on: yesterday) }
            return (Period(start: start, end: now, name: "depuis \(hour) h\(minute > 0 ? String(format: " %02d", minute) : "")"), hit.rest)
        }
        if let hit = find("(?:entre|de) (\\d{1,2})(?: ?h| heures?)?(?: (\\d{2}))? (?:et|a) (\\d{1,2})(?: ?h| heures?)(?: (\\d{2}))?"), let from = number(hit.groups[1]), let to = number(hit.groups[3]), from < 24, to <= 24, from < to {
            let on = at(from, on: day) > now ? yesterday : day
            return (Period(start: at(from, number(hit.groups[2]) ?? 0, on: on), end: to == 24 ? on.addingTimeInterval(86_400) : at(to, number(hit.groups[4]) ?? 0, on: on), name: "entre \(from) h et \(to) h"), hit.rest)
        }
        let parts: [(String, Date, Date, String)] = [
            ("avant hier", yesterday.addingTimeInterval(-86_400), yesterday, "avant-hier"),
            ("hier matin", yesterday, at(12, on: yesterday), "hier matin"),
            ("hier apres midi", at(12, on: yesterday), at(18, on: yesterday), "hier après-midi"),
            ("hier soir|cette nuit", at(18, on: yesterday), at(5, on: day), said.contains("nuit") ? "cette nuit" : "hier soir"),
            ("(?:la journee d )?hier", yesterday, day, "hier"),
            ("(?:depuis )?ce matin|dans la matinee", day, at(12, on: day), "ce matin"),
            ("(?:cet|cette|dans l) apres midi|depuis midi", at(12, on: day), now, "cet après-midi"),
            // After midnight the evening is that of the day before.
            ("ce soir|dans la soiree", calendar.component(.hour, from: now) < 5 ? at(18, on: yesterday) : at(18, on: day), now, "ce soir"),
            ("(?:depuis |pour |dans )?(?:aujourd hui|la journee)|ce jour|de la journee|depuis le debut de la journee", day, now, "aujourd’hui"),
            ("(?:cette|de la|dans la|la) semaine(?: derniere)?", day.addingTimeInterval(-6 * 86_400), now, "ces sept derniers jours"),
            ("tout a l heure|recemment|dernierement", now.addingTimeInterval(-3 * 3_600), now, "ces trois dernières heures"),
        ]
        for (words, start, end, name) in parts {
            guard let hit = find(words) else { continue }
            // Early in the night "aujourd'hui" means the evening that ends.
            if name == "aujourd’hui", calendar.component(.hour, from: now) < 5 {
                return (Period(start: now.addingTimeInterval(-86_400), end: now, name: "ces 24 dernières heures"), hit.rest)
            }
            // "Depuis ce matin" goes on until now.
            let goesOn = name == "ce matin" && said.contains("depuis")
            return (Period(start: start, end: goesOn ? now : min(end, now), name: goesOn ? "depuis ce matin" : name), hit.rest)
        }
        return nil
    }

    // MARK: Answering

    private static func clock(_ date: Date, now: Date) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "fr_FR")
        format.dateFormat = "H' h 'mm"
        let time = format.string(from: date), calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) { return "à \(time)" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) { return "hier à \(time)" }
        format.dateFormat = "d MMMM"
        return "le \(format.string(from: date)) à \(time)"
    }

    private static func joined(_ parts: [String]) -> String {
        parts.count < 2 ? parts.first ?? "" : parts.dropLast().joined(separator: ", ") + " et " + parts.last!
    }

    private static func capital(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    /// The names by how often they come, "Safari" before "Slack".
    static func ranked(_ names: [String]) -> [(name: String, count: Int)] {
        var counts: [String: Int] = [:], order: [String] = []
        for name in names {
            if counts[name] == nil { order.append(name) }
            counts[name, default: 0] += 1
        }
        return order.enumerated().sorted { (counts[$0.element]!, -$0.offset) > (counts[$1.element]!, -$1.offset) }.map { ($0.element, counts[$0.element]!) }
    }

    private static func line(_ past: PastRequest) -> String? {
        switch past.outcome {
        case .stopped: "arrêté « \(past.request) » en route"
        case .failed: "demandé « \(past.request) », sans succès"
        case .done: past.reply != nil ? "demandé « \(past.request) »" : past.said.isEmpty ? nil : joined(past.said)
        }
    }

    struct Reply: Equatable {
        /// True as it stands.
        var text: String
        /// What LFM3 may make a better text of; nil when `text` is good.
        var facts: String?
        /// Counted by the code, and said around the model's text.
        var lead = "", end = ""
    }

    static func reply(to question: Question, from steps: [PastStep], saves: Bool = true, now: Date = Date()) -> Reply {
        let all = PastRequest.all(steps)
        if Tongue.current == .english { return englishReply(to: question, all: all, saves: saves, now: now) }
        guard let latest = all.last else {
            return Reply(text: saves ? "Mon historique est vide pour l’instant." : "L’historique est désactivé dans Réglages › Confidentialité : je ne garde rien.")
        }
        let period = question.period
        let past = all.filter { $0.time >= period.start && $0.time <= period.end }
        let before = "La dernière demande date d\(clock(latest.time, now: now).hasPrefix("à") ? "e " + clock(latest.time, now: now).dropFirst(2) : (clock(latest.time, now: now).hasPrefix("hier") ? "’" : "u ") + clock(latest.time, now: now).replacingOccurrences(of: "^le ", with: "", options: .regularExpression)) : « \(latest.request) »."
        let nothing = Reply(text: "Rien avec moi \(period.name). \(before)")

        switch question.kind {
        case .lastSearch:
            for past in all.reversed() where past.outcome == .done {
                if let search = past.said.last(where: { $0.hasPrefix("cherché") && !$0.hasSuffix("à l’écran") }) {
                    return Reply(text: "\(capital(clock(past.time, now: now))), tu as \(search).")
                }
            }
            return Reply(text: "Je ne trouve aucune recherche dans mon historique.")
        case .last:
            var text = "\(capital(clock(latest.time, now: now))), tu m’as demandé « \(latest.request) »."
            switch latest.outcome {
            case .stopped: text += " Tu m’as arrêté en route."
            case .failed: text += " Je n’y suis pas arrivé."
            case .done:
                if let reply = latest.reply { text += " J’ai répondu : \(reply)" } else if !latest.said.isEmpty { text += " J’ai \(joined(latest.said))." }
            }
            return Reply(text: text)
        case .when(let name):
            let wanted = French.plain(name).filter { $0.count > 1 || $0 == "x" }
            func holds(_ past: PastRequest) -> Bool {
                let words = Set(French.plain(([past.request] + past.said + past.sites).joined(separator: " ")))
                return !wanted.isEmpty && wanted.allSatisfy { words.contains($0) }
            }
            let hits = all.filter { holds($0) && $0.time >= period.start && $0.time <= period.end }
            guard let hit = hits.last else { return Reply(text: "Je ne trouve pas « \(name) » dans mon historique.") }
            let first = "La dernière fois, c’était \(clock(hit.time, now: now)) : « \(hit.request) »."
            return Reply(text: hits.count > 1 ? first + " Tu me l’as demandé \(hits.count) fois en tout." : first)
        case .sites, .apps, .searches:
            guard !past.isEmpty else { return nothing }
            let names: [String]
            switch question.kind {
            case .sites: names = past.flatMap(\.sites)
            case .apps: names = past.flatMap { past in past.said.compactMap { $0.hasPrefix("ouvert ") && past.sites.isEmpty && !$0.contains("dossier") && !$0.contains(" un") ? String($0.dropFirst(7)) : nil } + [past.app].compactMap { $0 } }
            default: names = past.flatMap(\.said).filter { $0.hasPrefix("cherché") && !$0.hasSuffix("à l’écran") }.map { String($0.dropFirst(8)) }
            }
            let found = ranked(names)
            let noun = question.kind == .sites ? "aucun site ouvert" : question.kind == .apps ? "aucune app utilisée" : "aucune recherche"
            guard !found.isEmpty else { return Reply(text: "\(capital(period.name)), \(noun) avec moi.") }
            let shown = found.prefix(8).map { $0.count > 1 && question.kind != .apps ? "\($0.name) (\($0.count) fois)" : $0.name }
            let more = found.count > 8 ? ", et \(found.count - 8) de plus" : ""
            let lead = question.kind == .sites ? "tu as ouvert" : question.kind == .apps ? "tu as utilisé" : "tu as cherché"
            return Reply(text: "\(capital(period.name)), \(lead) \(joined(Array(shown)))\(more).")
        case .overview:
            guard !past.isEmpty else { return nothing }
            return overview(past, period: period, now: now)
        }
    }

    /// The overview for a question that only a model understood.
    static func overview(_ task: String, now: Date = Date()) -> Question {
        let said = French.plain(task).joined(separator: " ")
        if Tongue.current == .english { return Question(kind: .overview, period: (englishPeriod(in: said, now: now) ?? englishPeriod(in: "today", now: now)!).period) }
        return Question(kind: .overview, period: period(in: said, now: now)?.period ?? named(said, now: now) ?? period(in: "aujourd hui", now: now)!.period)
    }

    /// The steps by what they are, the most frequent first.
    private static let groups: [(name: String, lead: String, starts: [String], most: Int)] = [
        ("Recherches", "cherché", ["cherché "], 8), ("Questions posées", "demandé", ["demandé "], 5),
        ("Sites ouverts", "ouvert", ["ouvert "], 6), ("Dossiers ouverts", "ouvert le dossier", ["ouvert le dossier "], 3), ("Apps ouvertes", "ouvert", ["ouvert "], 6),
        ("Textes écrits", "écrit", ["écrit "], 3), ("Boutons cliqués", "cliqué sur", ["cliqué sur "], 4),
    ]

    private static func overview(_ past: [PastRequest], period: Period, now: Date) -> Reply {
        var parts: [String] = []
        for one in past where one.outcome == .done { parts += one.reply != nil ? ["demandé « \(one.request) »"] : one.said }
        // Scrolling, pointing and closing tabs are the way there.
        parts = parts.filter { !$0.hasSuffix("à l’écran") && !$0.hasPrefix("ouvert un") }
        func times(_ thing: (name: String, count: Int)) -> String { thing.count > 1 ? "\(thing.name) (\(thing.count) fois)" : thing.name }
        var facts: [String] = [], told: [String] = []
        let sites = Set(past.flatMap(\.sites))
        for group in groups {
            let found = ranked(parts.compactMap { part -> String? in
                guard let start = group.starts.first(where: { part.hasPrefix($0) }) else { return nil }
                let name = String(part.dropFirst(start.count))
                if start == "ouvert " {
                    let isSite = sites.contains(name)
                    guard !name.hasPrefix("le dossier "), isSite == (group.name == "Sites ouverts") else { return nil }
                }
                return name
            })
            guard !found.isEmpty else { continue }
            facts.append("\(group.name) : \(found.prefix(group.most).map(times).joined(separator: ", "))")
            told.append("\(group.lead) \(joined(found.prefix(3).map(times)))")
        }
        let failed = past.count { $0.outcome == .failed }
        let count = past.count == 1 ? "une demande" : "\(past.count) demandes"
        guard !told.isEmpty else {
            let others = ranked(past.flatMap(\.said)).prefix(3).map(times)
            return Reply(text: "\(capital(period.name)), tu m’as fait \(count)" + (others.isEmpty ? ", sans résultat." : " : tu as \(joined(others))."))
        }
        var text = "\(capital(period.name)), "
        text += past.count <= 3 ? "tu as \(joined(told))." : "tu m’as fait \(count). Tu as \(joined(Array(told.prefix(3))))."
        var end = ""
        if failed > 0 { end += " \(failed == 1 ? "Une demande n’a" : "\(failed) demandes n’ont") pas abouti." }
        guard past.count > 3 else { return Reply(text: text + end) }
        return Reply(text: text + end, facts: facts.joined(separator: "\n"), lead: "\(capital(period.name)), tu m’as fait \(count). ", end: end)
    }

    static func prompt(_ facts: String) -> String {
        Tongue.current == .english ? englishPrompt(facts) : """
        Tu es Nacre, un assistant sur ce Mac. Voici ce que la personne a fait avec toi :

        \(facts)

        Raconte-lui en deux phrases courtes et naturelles, en la tutoyant. Commence par « Tu as ». Ne garde que l'essentiel : trois ou quatre choses en tout. Regroupe ce qui parle du \
        même sujet, et reprends les noms tels quels. N'ajoute rien, ne devine pas pourquoi, et ne conclus pas.
        """
    }

    /// What of the model's text may be shown: without its conclusions, which
    /// it makes up; nil when a number or a name is not in the facts.
    static func kept(_ text: String, facts: String) -> String? {
        var sentences: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { part, _, _, _ in
            if let part = part?.trimmingCharacters(in: .whitespacesAndNewlines), !part.isEmpty { sentences.append(part) }
        }
        let shown = sentences.prefix(3).filter {
            $0.range(of: "^(?:In summary|In short|Overall|To sum up|All in all|In total|In conclusion|En résumé|En bref|Au final|Globalement|Bref|Le plus important|En somme|Ta journée)", options: .regularExpression) == nil
        }.joined(separator: " ")
        return holds(shown, to: facts) ? shown : nil
    }

    /// Whether every number and every name of the text is in the facts.
    static func holds(_ text: String, to facts: String) -> Bool {
        let known = Set(French.plain(facts))
        let words = text.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard words.count >= 6, words.count <= 110, Tongue.current == .english ? text.range(of: "\\byou\\b", options: [.regularExpression, .caseInsensitive]) != nil : text.localizedCaseInsensitiveContains("tu ") || text.localizedCaseInsensitiveContains("t’") || text.contains("t'") else { return false }
        var startsSentence = true
        for piece in text.split(whereSeparator: \.isWhitespace) {
            let ends = piece.last.map { ".!?:".contains($0) } ?? false
            for (index, word) in piece.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).enumerated() {
                let isName = word.first!.isUppercase && !(startsSentence && index == 0)
                if word.contains(where: \.isNumber) || isName {
                    let plain = French.plain(String(word))
                    // "l'Équipe" in a title; "Le" after a quotation mark.
                    guard plain.allSatisfy({ known.contains($0) || ["mac", "nacre", "survole", "l", "d"].contains($0) }) else { return false }
                }
            }
            startsSentence = ends
        }
        return true
    }
}
