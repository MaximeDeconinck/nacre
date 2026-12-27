import Foundation

// ---------------------------------------------------------------------------
// Routine: "le 1er du mois, range mes factures et fais le tableau"
//
// The request is kept as it was said, without its date, and made again when the
// day comes. Nacre asks before it starts, unless it was told not to; whatever
// cannot be taken back is asked about at that step, as always.
// "Rappelle-moi tous les lundis" and appointments stay with Rappels and
// Calendrier, which ring even when Nacre is closed.
// ---------------------------------------------------------------------------

public struct Routine: Codable, Equatable, Sendable, Identifiable {
    public enum Days: Codable, Equatable, Sendable {
        /// 1 is Sunday, as in Calendar.
        case weekly([Int])
        /// 0 is the last day; 31 in a shorter month too.
        case monthly(Int)
        /// "Le premier lundi du mois"; 0 is the last one.
        case monthlyWeekday(Int, Int)
        public static let daily = Days.weekly(Array(1...7)), workdays = Days.weekly(Array(2...6)), weekend = Days.weekly([1, 7])
    }

    public var id: String
    public var what: String
    public var days: Days
    public var hour: Int
    public var minute: Int
    /// The folder or the page in front when it was said: "ce dossier" is that one.
    public var place: URL?
    /// Ask before starting.
    public var asks: Bool
    public var made: Date
    /// The last occurrence dealt with, done or not.
    public var seen: Date?

    public init(id: String = UUID().uuidString, what: String, days: Days, hour: Int = 9, minute: Int = 0, place: URL? = nil, asks: Bool = true, made: Date = Date(), seen: Date? = nil) {
        (self.id, self.what, self.days, self.hour, self.minute) = (id, what, days, hour, minute)
        (self.place, self.asks, self.made, self.seen) = (place, asks, made, seen)
    }

    // MARK: When

    private func isOn(_ day: Date, _ calendar: Calendar) -> Bool {
        let weekday = calendar.component(.weekday, from: day), date = calendar.component(.day, from: day)
        let length = calendar.range(of: .day, in: .month, for: day)?.count ?? 31
        switch days {
        case .weekly(let list): return list.contains(weekday)
        case .monthly(let wanted): return date == (wanted == 0 ? length : min(wanted, length))
        case .monthlyWeekday(let rank, let wanted): return weekday == wanted && (rank == 0 ? date > length - 7 : (date - 1) / 7 + 1 == rank)
        }
    }

    private func moment(on day: Date, _ calendar: Calendar) -> Date? { calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) }

    public func next(after now: Date, calendar: Calendar = .current) -> Date? {
        (0...70).lazy.compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now)) }
            .filter { isOn($0, calendar) }.compactMap { moment(on: $0, calendar) }.first { $0 > now }
    }

    public func last(before now: Date, calendar: Calendar = .current) -> Date? {
        (0...70).lazy.compactMap { calendar.date(byAdding: .day, value: -$0, to: calendar.startOfDay(for: now)) }
            .filter { isOn($0, calendar) }.compactMap { moment(on: $0, calendar) }.first { $0 <= now }
    }

    /// How long after its hour it is still worth offering: the Mac was closed.
    private var grace: TimeInterval {
        switch days {
        case .weekly(let list): list.count > 2 ? 8 * 3600 : 36 * 3600
        case .monthly, .monthlyWeekday: 5 * 24 * 3600
        }
    }

    /// The occurrence to deal with now, or nil.
    public func due(at now: Date, calendar: Calendar = .current) -> Date? {
        guard let last = last(before: now, calendar: calendar), last > made, seen.map({ last > $0 }) ?? true, now.timeIntervalSince(last) < grace else { return nil }
        return last
    }

    // MARK: In words

    public var spokenWhen: String { spokenWhen(in: Tongue.current) }
    public func spokenWhen(in tongue: Tongue) -> String { tongue == .english ? englishWhen : frenchWhen }

    private var frenchWhen: String {
        let names = ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"]
        let time = "à \(hour) h" + (minute == 0 ? "" : String(format: " %02d", minute))
        switch days {
        case .daily: return "tous les jours \(time)"
        case .workdays: return "du lundi au vendredi \(time)"
        case .weekend: return "le week-end \(time)"
        case .weekly(let list):
            let days = list.sorted { ($0 + 5) % 7 < ($1 + 5) % 7 }.map { names[$0 - 1] }
            return "chaque " + (days.count > 1 ? days.dropLast().joined(separator: ", ") + " et " + days.last! : days.first ?? "jour") + " \(time)"
        case .monthly(0): return "le dernier jour du mois \(time)"
        case .monthly(let day): return "le \(day == 1 ? "1er" : "\(day)") de chaque mois \(time)"
        case .monthlyWeekday(let rank, let day): return "le \(["dernier", "premier", "deuxième", "troisième", "quatrième"][min(rank, 4)]) \(names[day - 1]) du mois \(time)"
        }
    }

    // MARK: Asking

    /// The question when the hour comes; a yes starts it.
    public var question: String {
        Tongue.say("C’est l’heure de ta routine : « \(what) ». \(Project.ending)", "Time for your routine: “\(what)”. \(Project.ending)")
    }

    public enum Change: Equatable, Sendable {
        case add(Routine)
        case remove(String)
        /// To another hour or other days, whichever was said.
        case move(String, days: Days?, hour: Int?, minute: Int)
        case start(String)
        case list
        /// Every other week, every hour.
        case unsupported
    }

    // MARK: Reading a request

    private typealias W = Wording

    static func options(_ text: String) -> String { text.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " .!").union(.whitespacesAndNewlines)) }

    public static func read(_ request: String, now: Date = Date(), calendar: Calendar = .current) -> Change? {
        if Tongue.current == .english { return englishRead(request, now: now, calendar: calendar) }
        let text = options(request)
        if let change = frenchKept(text, now: now, calendar: calendar) { return change }
        guard let found = frenchMoment(text, now: now, calendar: calendar) else {
            // "Un lundi sur deux", "toutes les heures".
            guard let hit = W.ranges(frenchOdd, text).first?[0], hit.lowerBound == text.startIndex || hit.upperBound == text.endIndex else { return nil }
            return isOrder(W.tidy(text.replacingCharacters(in: hit, with: " "))) && !isElsewhere(text) ? .unsupported : nil
        }
        guard !isElsewhere(text), isOrder(found.what), found.isFirst || !carriesText(found.what) else { return nil }
        let (what, asks) = alone(found.what)
        guard !what.isEmpty, what.count <= 300 else { return nil }
        return .add(Routine(what: what, days: found.days, hour: found.hour, minute: found.minute, asks: asks, made: now))
    }

    /// "… sans me demander".
    private static func alone(_ what: String) -> (String, Bool) {
        let cut = W.tidy(W.cut(",? *(?:et )?sans (?:me |rien me |même me )?(?:demander|poser de questions?)(?: la permission| mon avis| confirmation| avant)?$", what, with: ""))
        return (cut, cut == W.tidy(what))
    }

    /// Rappels, Calendrier and Horloge ring by themselves.
    private static func isElsewhere(_ text: String) -> Bool {
        Everyday.isReminder(Plainly.said(text)) || W.has("^\\W*(?:\\p{L}+\\W+){0,3}(?:rappelle|rappelez|fais)-(?:moi|nous) (?:penser|de |d')|\\brappelle-(?:moi|nous)\\b|\\b(?:réveille|reveille)[ -]moi\\b|\\b(?:un|mon|le) (?:réveil|reveil)\\b|\\balarmes?\\b|\\b(?:un|des) rappels?\\b", text)
            || W.has("\\b(?:mets|mettre|ajoute|ajouter|crée|cree|créer|note|noter|planifie|planifier|bloque|bloquer|prévois|programme|inscris|cale)\\b.*\\b(?:rendez-vous|rdv|réunions?|événements?|évènements?|agenda|calendrier|créneaux?|anniversaires?|cours|séances?)\\b", text)
    }

    private static let frenchOrders: Set = [
        "va", "fais", "mets", "remets", "ouvre", "rouvre", "ferme", "lance", "relance", "range", "trie", "classe", "vide", "nettoie", "coupe", "baisse", "monte", "augmente", "passe", "active", "desactive",
        "allume", "eteins", "joue", "arrete", "prepare", "imprime", "sauvegarde", "copie", "verifie", "compte", "calcule", "additionne", "affiche", "montre", "lis", "resume", "telecharge", "actualise",
        "exporte", "synchronise", "envoie", "ajoute", "cree", "deplace", "renomme", "supprime", "efface", "jette", "remplis", "regarde", "donne", "prends", "archive", "quitte", "enregistre", "rassemble", "regroupe",
    ]

    private static func isOrder(_ what: String) -> Bool {
        let isPolite = W.has("^(?:est-ce que )?(?:tu (?:peux|pourrais|veux bien)|peux-tu|pourrais-tu)\\b", what)
        guard !what.isEmpty, isPolite || !ToolPick.onlyAsks(what) && !what.hasSuffix("?") else { return false }
        if isPolite { return true }
        if W.has("^(?:(?:je (?:veux|voudrais|souhaite|aimerais)|j'aimerais|il faudrait|il faut) que )?tu (?:me |nous |m')?\\p{L}+(?:es|s|x)\\b", what) { return true }
        guard let first = French.plain(Plainly.said(what)).first else { return false }
        return French.infinitive(first) != nil || frenchOrders.contains(first)
    }

    /// "Écris à Zoé que je suis là tous les mardis": the date is in the text.
    private static func carriesText(_ what: String) -> Bool {
        W.has("^\\W*(?:\\p{L}+\\W+){0,3}?(?:écris|ecris|écrire|rédige|note|noter|réponds|reponds|répondre|dis|demande|préviens|traduis|tape|cherche|chercher|recherche|trouve|corrige|google|signe|explique|annonce|propose)\\b", what)
            || W.has("^(?:envoie|envoyer).*(?:\\bque\\b|\\bqu'|:|«|\\bpour (?:dire|lui dire|leur dire)\\b|\\bdisant\\b)", what)
    }

    // MARK: The moment, in French

    private static let jour = "(?:lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche)s?"
    private static let part = "(?:matin|midi|après-midi|apres-midi|soir)s?"
    private static let rank = "(?:1er|premier|deuxième|deuxieme|second|troisième|troisieme|quatrième|quatrieme|dernier)"
    private static let mois = "(?:du mois|de chaque mois|de tous les mois|des mois|chaque mois|tous les mois)"
    private static let nombre = "(?:\\d{1,2}(?:er)?|premier|deux|trois|quatre|cinq|six|sept|huit|neuf|dix|onze|douze|treize|quatorze|quinze|seize|dix-sept|dix-huit|dix-neuf|vingt(?:[ -]et[ -]un|[ -](?:deux|trois|quatre|cinq|six|sept|huit|neuf))?|trente(?:[ -]et[ -]un)?)"
    private static let frenchOdd = "\\b(?:un \(jour) sur (?:deux|trois)|(?:une semaine|un mois|un jour) sur (?:deux|trois)|(?:toutes|tous) les (?:(?:\\d+|deux|trois|quatre|cinq|six|dix|quinze|vingt|trente) )(?:minutes|heures|jours|semaines|mois)|toutes les (?:heures|minutes|demi-heures)|chaque (?:heure|minute))\\b"

    private static let frenchDays: String = {
        let list = "\(jour)(?:(?:,| et| puis|, et)(?: tous)?(?: les| le| chaque)? \(jour))*"
        let week = "(?: (?:de la semaine|de semaine|en semaine|ouvrés?|ouvrables?|du lundi au vendredi))"
        return "(?:"
            + ["(?:(?:à|a) (?:la |chaque |toutes les )?|en |au |chaque |tous les |la )?(?:fins? (?:du|de|des|de chaque|de tous les) mois)", "(?:en |au |chaque |tous les |le )?débuts? (?:du|de|des|de chaque) mois",
               "(?:tous les |le |les |chaque )?(?:dernier jour|derniers jours) \(mois)", "(?:(?:tous )?les?|chaque) \(rank)s? \(jour) \(mois)",
               "(?:(?:tous )?les?|chaque) \(nombre)(?: jours?)? \(mois)", "(?:tous les|chaque) mois(?:,? les? \(nombre)(?![\\p{N}:]| ?h))?", "une fois par (?:mois|semaine|jour)(?:,? les? (?:\(jour)|\(nombre)(?![\\p{N}:]| ?h)))?", "(?:toutes les|chaque) semaines?(?:,? les? \(jour)(?: \(part))?)?",
               "(?:tous les|chaque) jours?\(week)?(?:,? (?:le |les )?\(part))?", "(?:(?:tous |toutes )?les|chaque) \(part)\(week)?", "tous les week-?ends?", "chaque week-?end", "les? week-?ends?", "quotidiennement",
               "(?:tous les|chaque) \(list)(?: \(part))?", "les? \(list)(?: \(part))?(?! (?:\\d|1er|premier|prochain|qui))", "en semaine", "du lundi au vendredi"].joined(separator: "|")
            + ")"
    }()
    private static let frenchHour = "(?:(?:à|a|vers|dès|pour) )?(?:midi(?: et demie?)?|minuit|(?:\\d{1,2}|\(nombre)|vingt[ -](?:et[ -]une|deux|trois)|une) ?(?:h|heures?)(?!\\p{L})(?: ?(?:\\d{2}\\b|et quart|et demie?|trente|quinze|quarante-cinq|vingt|dix|moins (?:le )?quart))?|\\d{1,2}:\\d{2})(?: (?:du matin|du soir|de l'après-midi|pile|précises?))?"

    private static func frenchMoment(_ request: String, now: Date, calendar: Calendar) -> (what: String, days: Days, hour: Int, minute: Int, isFirst: Bool)? {
        let text = W.cut("^\\W*(?:(?:à partir de maintenant|a partir de maintenant|désormais|desormais|dorénavant|à l'avenir|bon|alors|euh|ok|dis|nacre|s'il te plaît|stp)[ ,:]+)+", request, with: "")
        // "Je voudrais que chaque mercredi tu ouvres le site du ciné".
        let wish = W.ranges("^(?:je (?:veux|voudrais|souhaite|aimerais)|j'aimerais|il faudrait|il faut) que ", text).first?[0]
        if let wish, let hit = W.ranges("^\(frenchDays)", String(text[wish.upperBound...])).first?[0], !hit.isEmpty { return frenchMoment(String(text[wish.upperBound...]), now: now, calendar: calendar) }
        let whole = "(?<![\\p{L}\\p{N}'])(?:\(frenchHour),? )?\(frenchDays)(?:,? \(frenchHour))?(?![\\p{L}\\p{N}])"
        let hits = W.ranges(whole, text).compactMap { $0[0] }
        // At one end or the other: in the middle it is part of what is said.
        guard let hit = hits.first(where: { text[..<$0.lowerBound].allSatisfy { !$0.isLetter } }) ?? hits.last(where: { text[$0.upperBound...].range(of: "^\\W*(?:s'il te pla[iî]t|stp|merci|sans (?:me |rien me |même me )?demander.*)?\\W*$", options: [.regularExpression, .caseInsensitive]) != nil }) else { return nil }
        let isFirst = text[..<hit.lowerBound].allSatisfy { !$0.isLetter }
        let when = String(text[hit])
        guard let days = days(in: when, now: now, calendar: calendar) else { return nil }
        var what = W.tidy(isFirst ? String(text[hit.upperBound...]) : text[..<hit.lowerBound] + " " + text[hit.upperBound...])
        var time = W.first(frenchHour, W.cut("\(nombre)(?: jours?)? \(mois)|(?:tous les|chaque) mois,? les? \(nombre)", when)).flatMap { $0[0] }.flatMap { clock($0, in: when) }
        // "Tous les lundis, range mes fichiers à 9 h".
        if time == nil, let end = W.ranges(",? ?(?:à|vers|dès) \(frenchHour.replacingOccurrences(of: "(?:(?:à|a|vers|dès|pour) )?", with: ""))$", what).first?[0], !W.has("\\b(?:minuteur|jusqu|entre)\\b", what) {
            time = clock(String(what[end]), in: when)
            if time != nil { what = W.tidy(String(what[..<end.lowerBound])) }
        }
        what = W.cut("^(?:et |alors |,|:)+\\s*", what, with: "")
        let fallback = W.has("soir", when) ? 18 : W.has("après-midi|apres-midi", when) ? 14 : W.has("\\bmidis?\\b", when) ? 12 : 9
        return (what, days, time?.hour ?? fallback, time?.minute ?? 0, isFirst)
    }

    /// "À dix-huit heures trente", "9h", "midi et demi".
    private static func clock(_ said: String, in when: String) -> (hour: Int, minute: Int)? {
        if W.has("midi", said), !W.has("après", said) { return (12, W.has("demi", said) ? 30 : 0) }
        if W.has("minuit", said) { return (0, 0) }
        let plain = Plainly.hours(W.cut("vingt[ -]et[ -]une", W.cut("^(?:(?:à|a|vers|dès|pour) )?", said, with: "à "), with: "vingt-et-une").replacingOccurrences(of: "vingt (?=deux|trois)", with: "vingt-", options: .regularExpression))
        guard let hit = W.first("(\\d{1,2})(?::| ?h(?:eures?)? ?)(\\d{2})?", plain), var hour = hit[1].flatMap({ Int($0) }), hour < 24 else { return nil }
        let isLate = W.has("du soir|de l'après-midi", said) || W.has("\\bsoirs?\\b|après-midi", when)
        if isLate, hour < 12, hour > 0 { hour += 12 }
        return (hour, hit[2].flatMap { Int($0) } ?? 0)
    }

    private static func days(in when: String, now: Date, calendar: Calendar) -> Days? {
        let said = when.lowercased(), names = ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"]
        let list = W.ranges(jour, said).compactMap { $0[0] }.compactMap { hit in names.firstIndex { said[hit].hasPrefix($0) }.map { $0 + 1 } }
        if W.has("\\bfins? (?:du|de|des)", said) || W.has("derniers? jours?", said) { return .monthly(0) }
        if W.has("débuts?", said) { return .monthly(1) }
        if let hit = W.first("(\(rank))s? \(jour) \(mois)", said), let day = list.first {
            let ranks = ["dernier": 0, "1er": 1, "premier": 1, "deuxième": 2, "deuxieme": 2, "second": 2, "troisième": 3, "troisieme": 3, "quatrième": 4, "quatrieme": 4]
            return ranks[hit[1] ?? ""].map { .monthlyWeekday($0, day) }
        }
        if W.has("\\bmois\\b", said) {
            guard let hit = W.first("(\(nombre))(?: jours?)? \(mois)", said)?[1] ?? W.first("mois,? les? (\(nombre))(?! ?h)", said)?[1] else { return .monthly(calendar.component(.day, from: now)) }
            let day = hit.hasPrefix("premier") ? 1 : Int(hit.prefix { $0.isNumber }) ?? SpokenNumber.value(hit.split { $0 == " " || $0 == "-" }.map(String.init))
            return day.flatMap { (1...31).contains($0) ? .monthly($0) : nil }
        }
        if W.has("lundi au vendredi|en semaine|de la semaine|de semaine|ouvr", said) { return .workdays }
        if W.has("week-?end", said) { return .weekend }
        if !list.isEmpty { return .weekly(Array(Set(list)).sorted()) }
        if W.has("semaine", said) { return .weekly([calendar.component(.weekday, from: now)]) }
        return .daily
    }

    // MARK: The ones that are kept, in French

    private static func frenchKept(_ text: String, now: Date, calendar: Calendar) -> Change? {
        let said = W.cut("^\\W*(?:(?:bon|alors|euh|ok|dis|nacre|tu peux|peux-tu|est-ce que tu peux)[ ,:]+)+", text, with: "")
        if W.whole("(?:quelles sont|c'est quoi|montre(?:-moi)?|affiche|liste|donne(?:-moi)?|dis-moi|rappelle-moi) (?:toutes )?(?:mes|les) routines ?\\??|(?:j'ai|est-ce que j'ai) (?:quoi comme|quelles|des) routines ?\\??", said) != nil { return .list }
        let about = "(?:(?:toutes )?(?:mes|les|la|ma|cette) routines?)(?: ?(?:,|du|de la|de l'|des|de|d'|pour|sur|qui)? ?(.+?))?"
        if let hit = W.whole("(?:oublie|supprime|efface|enlève|retire|annule|arrête|stoppe|désactive) \(about)", said) {
            return .remove(hit[1] ?? (W.has("\\b(?:mes|les|toutes)\\b", said) ? "" : "?"))
        }
        if let hit = W.whole("(?:arrête|cesse) (?:de |d')(.+)", said)?[1], let old = frenchMoment(hit, now: now, calendar: calendar) { return .remove(old.what) }
        if let hit = W.whole("(?:lance|fais|démarre|exécute|joue|commence) (?:la|ma) routine(?: ?(?:du|de la|de l'|des|de|d'|pour)? ?(.+?))?(?: maintenant| tout de suite)?", said) { return .start(hit[1] ?? "?") }
        if let hit = W.whole("(?:mets|passe|décale|déplace|change|repousse|avance) (?:la|ma) routine(?: ?(?:du|de la|de l'|des|de|d'|pour)? ?(.+?))? (?:à|au|pour|vers) ((?:\(frenchHour)|les? .+|tous les .+|chaque .+|\(jour).*|\(nombre) \(mois).*))", said), let to = hit[2] {
            let full = W.has("^(?:\(jour)|\(nombre) \(mois))", to) ? "le " + to : to
            let days = W.first(frenchDays, full).flatMap { $0[0] }.flatMap { self.days(in: $0, now: now, calendar: calendar) }
            let time = W.first(frenchHour, W.cut("\(nombre) \(mois)", to)).flatMap { $0[0] }.flatMap { clock($0, in: to) }
            guard days != nil || time != nil else { return nil }
            return .move(hit[1] ?? "?", days: days, hour: time?.hour, minute: time?.minute ?? 0)
        }
        return nil
    }
}

/// Where the routines are kept between two launches.
public struct RoutineStore: @unchecked Sendable {
    public static let key = "survole.routines"
    private let defaults: UserDefaults
    public init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var all: [Routine] {
        get { defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Routine].self, from: $0) } ?? [] }
        nonmutating set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.key) }
    }

    public func update(_ id: String, _ change: (inout Routine) -> Void) {
        var routines = all
        guard let index = routines.firstIndex(where: { $0.id == id }) else { return }
        change(&routines[index])
        all = routines
    }

    /// The ones a few words are about: "des factures", "du lundi"; all of them
    /// for none, the only one for "la routine".
    public func about(_ words: String) -> [Routine] {
        let all = all
        if words.isEmpty { return all }
        if words == "?" { return all.count == 1 ? all : [] }
        let stems = French.plain(words).filter { $0.count > 3 || $0.contains(where: \.isNumber) }.map { $0.prefix(5) }
        guard !stems.isEmpty else { return [] }
        let scored = all.map { routine in
            let known = French.plain(routine.what + " " + routine.spokenWhen)
            return (routine, stems.count { stem in known.contains { $0.hasPrefix(stem) } })
        }
        let best = scored.map(\.1).max() ?? 0
        return best == 0 ? [] : scored.filter { $0.1 == best }.map(\.0)
    }

    /// Carries out a change when `keeps`, and says what is now true.
    public func apply(_ change: Routine.Change, place: URL? = nil, keeps: Bool = true, now: Date = Date()) -> String {
        func quoted(_ routine: Routine) -> String { Tongue.say("« \(routine.what) »", "“\(routine.what)”") }
        func listed(_ routines: [Routine]) -> String { routines.map { "• \($0.spokenWhen) : \(quoted($0))".replacingOccurrences(of: Tongue.current == .english ? " : " : "\u{0}", with: ": ") }.joined(separator: "\n") }
        func which(_ words: String) -> String {
            all.isEmpty ? Tongue.say("Tu n’as aucune routine.", "You have no routines.") : Tongue.say("Laquelle ?\n", "Which one?\n") + listed(all)
        }
        switch change {
        case .add(var routine):
            routine.place = place
            let known = all.first { French.fold($0.what) == French.fold(routine.what) }
            if keeps { all = all.filter { $0.id != known?.id } + [routine] }
            let ending = routine.asks ? Tongue.say("Je te demanderai avant de commencer.", "I\u{2019}ll ask before I start.") : Tongue.say("Je commencerai sans demander, quand tu n’utilises pas le Mac.", "I\u{2019}ll start without asking, when you\u{2019}re not using the Mac.")
            return Tongue.say("C’est noté, \(routine.spokenWhen) : \(quoted(routine)). \(ending)", "Got it, \(routine.spokenWhen): \(quoted(routine)). \(ending)")
        case .remove(let words):
            let gone = about(words)
            guard !gone.isEmpty, words.isEmpty || gone.count == 1 else { return which(words) }
            if keeps { all = all.filter { routine in !gone.contains { $0.id == routine.id } } }
            return Tongue.say(gone.count == 1 ? "Routine oubliée : \(quoted(gone[0]))." : "Tes \(gone.count) routines sont oubliées.", gone.count == 1 ? "Routine forgotten: \(quoted(gone[0]))." : "Your \(gone.count) routines are forgotten.")
        case .move(let words, let days, let hour, let minute):
            let found = about(words)
            guard found.count == 1, var routine = found.first else { return which(words) }
            if let days { routine.days = days }
            if let hour { (routine.hour, routine.minute) = (hour, minute) }
            routine.made = now
            if keeps { all = all.map { $0.id == routine.id ? routine : $0 } }
            return Tongue.say("C’est changé, \(routine.spokenWhen) : \(quoted(routine)).", "Changed, \(routine.spokenWhen): \(quoted(routine)).")
        case .start(let words):
            let found = about(words)
            return found.count == 1 ? Tongue.say("C’est parti : \(quoted(found[0])).", "Off we go: \(quoted(found[0])).") : which(words)
        case .list:
            return all.isEmpty ? Tongue.say("Tu n’as aucune routine. Dis par exemple « tous les lundis à 9 h, range mes téléchargements ».", "You have no routines. Say “every Monday at 9, tidy my downloads”, for example.") : Tongue.say("Tes routines :\n", "Your routines:\n") + listed(all)
        case .unsupported:
            return Tongue.say("Je sais répéter une demande chaque jour, certains jours de la semaine ou une fois par mois. Pas encore toutes les heures ni une semaine sur deux.", "I can repeat a request every day, on some days of the week or once a month. Not yet every hour or every other week.")
        }
    }

    /// "Ce dossier", "cette page": what was in front when it was said.
    public static func namesPlace(_ what: String) -> Bool {
        Wording.has("\\b(?:ce dossier|ces (?:fichiers|documents|factures|photos|images|devis|papiers)|cette (?:page|fenêtre|liste)|ce (?:site|tableau|document|fichier)|cet onglet|ici|this (?:folder|page|site|website|tab|window|document|file|list)|these (?:files|documents|bills|photos|pictures|invoices|quotes)|(?:in|from|on) here|here)\\b", what)
    }
}
