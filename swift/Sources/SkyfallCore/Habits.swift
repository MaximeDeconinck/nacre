import Foundation

// ---------------------------------------------------------------------------
// Habits: a yes that is remembered
//
// "Allez, je prends" makes Nacre ask "Voulais-tu dire « Ajouter au panier » ?".
// After a yes, the same words in the same app press it at once, and other words
// for the same thing are recognised by d1 instead of being asked about again.
// What cannot be taken back is never learnt: it is asked about every time.
// ---------------------------------------------------------------------------

public struct Habit: Codable, Hashable, Sendable {
    /// In the person's own words.
    public var said: String
    /// The bundle identifier, or the name of an app that has none.
    public var app: String
    public var appName: String
    /// As it was asked about: "Ajouter au panier", "Format › Checklist".
    public var control: String
    public var last: Date

    public init(said: String, app: String, appName: String, control: String, last: Date = Date()) {
        (self.said, self.app, self.appName, self.control, self.last) = (said, app, appName, control, last)
    }

    /// Nil when it is not to be learnt: the act is risky, the request held
    /// more than one, or it was only a question about the page.
    public init?(said: String, element: Element, front: FrontAppInfo?, now: Date = Date()) {
        let words = said.trimmingCharacters(in: .whitespacesAndNewlines), control = element.shownName
        guard let front, let app = front.bundleId ?? (front.name.isEmpty ? nil : front.name),
            !words.isEmpty, words.count <= 160, !control.isEmpty, control.count <= 120, !Self.plain(words).isEmpty,
            !keepsSecrets(name: front.name, bundleId: front.bundleId),
            // "Choisir le 13 h 12" was the first train of that day only.
            Self.numbers(control).allSatisfy(Self.numbers(words).contains),
            Self.isSafe(element, asked: words, app: front.name), Relay.orders(in: words) <= 1 || Relay.read(words) == nil
        else { return nil }
        self.init(said: words, app: app, appName: front.name, control: control, last: now)
    }

    static func isSafe(_ element: Element, asked: String, app: String?) -> Bool {
        element.enabled && !needsConfirmationAction(
            task: asked, action: .click(element: element, x: element.center.x, y: element.center.y), frontAppName: app
        ) && !French.isRisky(request: asked) && !Language.namesRiskyAct(asked)
    }

    /// The words that count: no "euh", no "s'il te plaît", no accents.
    static func plain(_ said: String) -> String {
        var text = French.plain(said).joined(separator: " ")
        let around = "(?:euh|heu|bon|ben|bah|alors|ah|oh|allez|hop|ok|okay|d accord|vas y|tiens|dis|nacre|survole|s il te plait|s il vous plait|stp|svp|merci|hein|du coup|en fait|um+|uh+|er+m?|please|thanks|thank you|right|well|so|hey|alright|go on|(?:est ce que )?tu peux|peux tu|tu pourrais|pourrais tu|(?:can|could|would) you)"
        text = text.split(separator: " ").filter { !["ugh", "euh", "heu", "aw", "la", "er", "um", "uh"].contains($0) || $0 == "la" && !said.contains("là") }.joined(separator: " ")
        for pattern in ["^(?:\(around) )+(?=\\S)", "(?<=\\S)(?: \(around))+$", "(?<=\\S )(?:euh|heu|um+|uh+|s il te plait|stp|please) (?=\\S)"] {
            text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        return text
    }

    /// "Un" is hardly ever a number: "un peu", "d'un coup", "this one".
    static func numbers(_ said: String) -> [String] {
        French.plain(SpokenNumber.digits(in: " " + French.plain(said).joined(separator: " ") + " ")).filter { $0.contains(where: \.isNumber) && $0 != "1" }.sorted()
    }

    /// A number, a "not" or a question on one side only: another request.
    static func mayBeSame(_ one: String, _ other: String) -> Bool {
        func marks(_ said: String) -> (numbers: [String], refuses: Bool, asks: Bool) {
            let set = Set(French.plain(said))
            return (numbers(said), !set.isDisjoint(with: ["pas", "non", "sans", "jamais", "plutot", "not", "no", "don", "without", "never", "instead", "autre", "other"]), ToolPick.onlyAsks(said))
        }
        let (a, b) = (marks(one), marks(other))
        return a == b
    }
}

public enum Habits {
    /// Pressing "Répondre" for "réponds-lui" was agreed to: the same words again.
    public static func known(_ request: String, in habits: [Habit], app: FrontAppInfo?) -> Habit? {
        let said = Habit.plain(request)
        guard !said.isEmpty else { return nil }
        return here(habits, app).first { Habit.plain($0.said) == said }
    }

    private static func here(_ habits: [Habit], _ app: FrontAppInfo?) -> [Habit] {
        guard let app else { return [] }
        return habits.filter { $0.app == app.bundleId ?? app.name }.sorted { $0.last > $1.last }
    }

    /// The control of that name, when it is the only one and can be pressed.
    static func control(_ habit: Habit, on screen: [Element], menus: () -> [Element]) -> Element? {
        let found = (habit.control.contains(" \u{203A} ") ? menus() : screen).filter { $0.enabled && $0.shownName == habit.control }
        return found.count == 1 ? found[0] : nil
    }

    /// What was agreed to for these very words, or nil.
    public static func decision(
        _ request: String, habits: [Habit], elements: [Element], frontApp: FrontAppInfo?, timings: Timings = Timings(),
        started: DispatchTime = .now(), menus: () -> [Element] = { [] }
    ) -> Decision? {
        guard let habit = known(request, in: habits, app: frontApp), let element = control(habit, on: elements, menus: menus) else { return nil }
        return press(element, habit, request, p: 1, timings, started, frontApp, note: "a habit: the same words")
    }

    /// How sure d1 has to be that two requests are one, to press at once and
    /// to propose. On the tuning screens other requests stay under 0.25.
    static let same = 0.5, close = 0.35

    /// A question about to be asked, when a yes given before answers it.
    public static func settled(
        _ decision: Decision, _ request: String, habits: [Habit], elements: [Element], frontApp: FrontAppInfo?, model: any ChoosingModel,
        started: DispatchTime = .now(), menus: () -> [Element] = { [] }
    ) throws -> Decision {
        guard case .ask(let question)? = decision.actions.first, decision.actions.count == 1 else { return decision }
        let proposed = question.hasPrefix("Did you mean ") ? decision.element?.shownName : nil
        // What is proposed now was agreed to before; or nothing was found.
        guard proposed != nil || question == unsureQuestion(decision.task) || question == unsureQuestion(request) else { return decision }
        let candidates = here(habits, frontApp).prefix(4)
        var best: (habit: Habit, element: Element, p: Double)?
        for habit in candidates {
            guard let element = control(habit, on: elements, menus: menus) else { continue }
            let p = try sameness(habit, request, app: frontApp?.name, model: model)
            if p > best?.p ?? 0 { best = (habit, element, p) }
        }
        guard let best else { return decision }
        var decision = decision
        noteAppend(&decision.note, "a habit: “\(best.habit.said)” p = \(rustDoubleString(best.p))")
        guard best.p >= (proposed == nil ? close : same) else { return decision }
        // Two signs, the proposal and the old yes: it is done. One alone: it is asked.
        if proposed == best.element.shownName {
            guard Habit.mayBeSame(best.habit.said, request) else { return decision }
            return press(best.element, best.habit, request, p: best.p, decision.timings, started, frontApp, note: decision.note ?? "")
        }
        decision.follow(best.element)
        decision.element = best.element
        decision.actions = [.ask(question: "Did you mean \(best.element.shownName)? Reply yes or no.")]
        return decision
    }

    static func sameness(_ habit: Habit, _ request: String, app: String?, model: any ChoosingModel) throws -> Double {
        let state = "App: \(app ?? "unknown")\nFirst request: \(habit.said)\nIt was done by pressing: \(habit.control)\nSecond request: \(request)"
        let p = try model.sure([
            "Do the first and the second request ask for the very same action, only in other words?",
            "Would pressing “\(habit.control)” satisfy the second request?",
            "Does the person want the same result with both requests?",
        ], about: state)
        return p.reduce(0, +) / Double(max(1, p.count))
    }

    private static func press(
        _ element: Element, _ habit: Habit, _ request: String, p: Double, _ timings: Timings, _ started: DispatchTime, _ app: FrontAppInfo?, note: String
    ) -> Decision {
        var decision = baseDecision(task: request, stage: .rule, element: element, click: Click(x: element.center.x, y: element.center.y), p: p, timings: timings, note: note)
        decision.actions = [.click(element: element, x: element.center.x, y: element.center.y)]
        decision.habit = habit
        return finish(decision, totalStarted: started, frontApp: app)
    }

    /// "Qu'est-ce que tu as retenu ?", "oublie mes habitudes".
    public static func read(_ request: String) -> Keeping? {
        let said = Habit.plain(request)
        func whole(_ pattern: String) -> Bool { said.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }
        if whole("(?:quelles sont|c est quoi|montre(?: moi)?|liste|donne(?: moi)?) (?:toutes )?mes habitudes|qu est ce que tu as (?:retenu|appris)(?: de moi| de mes habitudes)?|tu as (?:retenu|appris) quoi|(?:show(?: me)?|list|what are) (?:all )?my habits|what have you (?:learnt|learned|remembered)(?: about me| from me)?") { return .listHabits }
        if whole("(?:oublie|efface|supprime) (?:toutes )?mes habitudes|(?:oublie|efface|supprime) (?:tout )?ce que tu as (?:retenu|appris)(?: de moi)?|(?:forget|delete|clear|erase) (?:all )?(?:of )?my habits|(?:forget|clear|erase) (?:everything|what) you(?: ve| have)? (?:learnt|learned|remembered)(?: about me| from me)?") { return .forgetHabits }
        return nil
    }

    public static func told(_ habits: [Habit]) -> String {
        if habits.isEmpty { return Tongue.say("Rien pour l’instant. Quand tu réponds oui à « Voulais-tu dire… ? », je le retiens pour la fois suivante.", "Nothing yet. When you say yes to “Did you mean…?”, I remember it for the next time.") }
        let lines = habits.sorted { $0.last > $1.last }.prefix(12).map { Tongue.say("• « \($0.said) » : \($0.control) (\($0.appName))", "• “\($0.said)”: \($0.control) (\($0.appName))") }
        return Tongue.say("Ce que j’ai retenu de tes oui :\n", "What I learnt from your yeses:\n") + lines.joined(separator: "\n")
            + (habits.count > 12 ? Tongue.say("\n… et \(habits.count - 12) de plus dans les réglages.", "\n… and \(habits.count - 12) more in the settings.") : "")
    }

    /// "Non, pas ça" right after: that yes was a mistake.
    public static func refuses(_ said: String) -> Bool {
        let words = French.plain(said).joined(separator: " ")
        return words.range(of: "^(?:(?:ah |oh |mais |ben |euh )*(?:non|nan)(?: non)*|(?:non |nan |ah non |mais non )?(?:pas ca|c est pas ca|ce n est pas ca|c etait pas ca|pas celui la|pas celle la|c est pas ce que (?:je voulais|j ai demande|je veux)|tu t es trompee?|mauvais bouton|annule|annule ca|reviens en arriere)|(?:oh |er |um )*no(?: no)*|(?:no |oh no )?(?:not that(?: one)?|that s not (?:it|what i (?:meant|wanted|asked(?: for)?))|that s wrong|wrong (?:one|button)|undo(?: that| it)?))$", options: .regularExpression) != nil
    }
}

/// What a request changes in what Nacre keeps, once it is what was asked.
public enum Keeping: Equatable, Sendable {
    case listHabits, forgetHabits
    case routine(Routine.Change)
}

/// Where the yeses are kept between two launches.
public struct HabitStore: @unchecked Sendable {
    public static let key = "survole.habits", switchKey = "survole.learnsYes"
    static let most = 200
    private let defaults: UserDefaults
    public init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var isOn: Bool { defaults.object(forKey: Self.switchKey) as? Bool ?? true }
    public var all: [Habit] {
        get { defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Habit].self, from: $0) } ?? [] }
        nonmutating set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.key) }
    }
    /// The newest yes for these words in this app holds.
    public func learn(_ habit: Habit) {
        guard isOn else { return }
        all = [habit] + all.filter { !($0.app == habit.app && Habit.plain($0.said) == Habit.plain(habit.said)) }.prefix(Self.most - 1)
    }
    public func forget(_ habit: Habit) {
        all = all.filter { !($0.app == habit.app && $0.control == habit.control && Habit.plain($0.said) == Habit.plain(habit.said)) }
    }
    public func clear() { all = [] }
}
