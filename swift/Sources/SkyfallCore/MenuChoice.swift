import Foundation

// ---------------------------------------------------------------------------
// Menu commands picked by meaning
//
// Every Mac app says what it can do in its menus, in the language of the
// person, even one whose window tells accessibility nothing. `menuCommand`
// takes a command said by its name; here the model takes "remets l'image
// droite" for "Outils › Rotation à droite".
// ---------------------------------------------------------------------------

enum MenuChoice {
    /// From here on the command is chosen, and from `asks` on it is offered.
    /// Set on half of the native apps, checked on the other half.
    static let threshold = 0.76
    static let asks = 0.62
    /// As many as the model tells apart in one list.
    static let chunk = 70

    /// Submenus every app has, which nobody asks for by voice.
    private static let noise: Set<String> = [
        "services", "substitutions", "transformations", "orthographe et grammaire", "remplir", "parole", "compte",
        "ouvrir l element recent", "ouvrir les elements recents", "historique", "signets",
    ]
    private static let noisy: Set<String> = ["emoji et symboles", "demarrer dictee", "tout ramener au premier plan", "organiser au premier plan"]

    private static let own = ["masquer les autres", "tout afficher", "a propos de", "a propos du", "a propos d ", "quitter ", "masquer "]
    private static let needsHelp: Set<String> = ["aide", "manuel", "guide", "emploi", "assistance", "tutoriel", "tuto", "nouveautes", "support", "astuces"]

    /// The commands worth offering, each name once.
    static func offered(_ commands: [Element], for task: String = "") -> [Element] {
        let wantsSettings = French.plain(task).contains { $0.hasPrefix("reglage") || $0.hasPrefix("preference") || $0.hasPrefix("option") || $0.hasPrefix("config") || $0.hasPrefix("parametr") } || englishWantsSettings(French.plain(task))
        let speaksOfFiles = !Set(["fichier", "fichiers", "document", "documents", "selection", "image", "pdf"]).union(Tongue.current == .english ? englishFiles : []).isDisjoint(with: French.plain(task))
        let writesNew = plain(task).range(of: "\\b(?:un|une|des) (?:nouveau |petit )?(?:mails?|messages?|mots?|e mails?|sms|courriels?|reponse)\\b", options: .regularExpression) != nil || Tongue.current == .english && englishWritesNew(plain(task))
        let wantsHelp = !needsHelp.union(englishHelp).isDisjoint(with: French.plain(task))
        var seen = Set<String>()
        return commands.filter { command in
            guard command.enabled, let path = command.menu, !path.contains(where: { noise.contains(plain($0)) || englishNoise.contains(plain($0)) }), !noisy.contains(plain(command.label)), !englishNoisy.contains(plain(command.label)),
                command.label.count <= 90, command.label.contains(where: \.isLetter) else { return false }
            // "Aide" drew every "comment" and every "à quoi sert".
            if ["aide", "help"].contains(path.first.map(plain) ?? ""), !wantsHelp { return false }
            if path.count == 1, ["reglages", "reglages du compte", "settings", "preferences"].contains(plain(command.label)), !wantsSettings { return false }
            // "Ouvre le truc" is not File › Open, "ouvre un fichier" is.
            if ["ouvrir", "open"].contains(plain(command.label)), !speaksOfFiles { return false }
            // "Envoie-lui un message" is to write one, not to send this one.
            if plain(command.label).hasPrefix("envoyer") || plain(command.label) == "send" || plain(command.label).hasPrefix("send "), writesNew { return false }
            // The menu named after the app: hiding, quitting and "about" have rules.
            if path.count == 1, (own + englishOwn).contains(where: { plain(command.label).hasPrefix($0) }) { return false }
            return seen.insert(command.shownName).inserted
        }
    }

    private static func plain(_ text: String) -> String { French.plain(text).joined(separator: " ") }

    static func questions(_ command: Element) -> [String] {
        ["Is \"\(command.label)\" what the user wants to happen now?",
         "Is the request about something else than the menu command \"\(command.shownName)\"?"]
    }

    static func option(_ command: Element) -> String { "Menu command: " + command.shownName }
}

extension ChoosingModel {
    /// The commands that may do what is asked, the likeliest first, each with
    /// how sure the model is of it, in the list and alone.
    func menuCandidates(_ task: String, app: String, commands: [Element]) throws -> [(command: Element, score: Double)] {
        var left = MenuChoice.offered(commands, for: task)
        guard !left.isEmpty else { return [] }
        let state = "The user of a Mac, in the app \(app), said: \"\(task)\""
        func best(_ list: [Element], _ count: Int) throws -> [(Element, Double)] {
            let ranked = try rank(
                "Which menu command does exactly what the user asks?", about: state, options: list.map(MenuChoice.option),
                none: "None of these commands does it"
            )
            return Array(zip(list, ranked.options).sorted { $0.1 > $1.1 }.prefix(count))
        }
        // The best of each part meet in a last round.
        if left.count > MenuChoice.chunk {
            left = try stride(from: 0, to: left.count, by: MenuChoice.chunk).flatMap { start in
                try best(Array(left[start..<min(start + MenuChoice.chunk, left.count)]), 4).filter { $0.1 >= 0.02 }.map(\.0)
            }
            guard !left.isEmpty else { return [] }
        }
        let top = try best(left, 4)
        let answers = try sure(top.flatMap { command, _ in MenuChoice.questions(command) }, about: state)
        // The list says which one, the questions whether it is one at all.
        return top.enumerated().map { at, item in
            let inList: Double = item.1.squareRoot(), alone: Double = answers[at * 2] + 1 - answers[at * 2 + 1]
            return (command: item.0, score: (inList + alone) / 3)
        }
    }

    /// The command of the menus that does what is asked; nil when none does.
    func menuPick(_ task: String, app: String, commands: [Element]) throws -> (command: Element, p: Double)? {
        try menuCandidates(task, app: app, commands: commands).map { ($0.command, $0.score) }.max { $0.1 < $1.1 }
    }
}

/// In a browser most requests are about the page, and to rank the two hundred
/// commands of Safari takes longer than all the rest: they come after it.
public func menusComeLater(_ elements: [Element], frontApp: FrontAppInfo?) -> Bool {
    isWebBrowser(frontApp?.bundleId) && elements.count >= 3
}

/// Rules that send the words elsewhere or give up when they find nothing
/// better: a command of the app in front goes before them.
public func isLastResort(_ decision: Decision) -> Bool {
    switch decision.actions.first {
    case .decline?: return true
    case .openURL?: return decision.note == "question for the web"
    default: return false
    }
}

/// The step for a request that means a menu command, by its name or not.
/// `maybe`: the command to ask about when nothing else knows the request.
public func menuByMeaning(
    _ task: String, screen: [Element], frontApp: FrontAppInfo?, model: any ChoosingModel, menus: () -> [Element],
    timings: inout Timings, totalStarted: DispatchTime
) throws -> (decision: Decision?, maybe: (command: Element, p: Double)?) {
    guard French.placeWanted(task) == nil, French.typed(task) == nil, SmallTalk.reply(task) == nil else { return (nil, nil) }
    // "Avant que j'oublie, écris …": the rules know what is inside.
    for reading in French.readings(task) where French.typed(reading) != nil || French.parse(reading) != nil { return (nil, nil) }
    // The windows listed in the menu are no commands: "mets la vie en rose"
    // is not Fenêtre › Musique.
    let app = French.plain(frontApp?.name ?? "").joined(separator: " "), title = French.plain(frontApp?.title ?? "").joined(separator: " ")
    let commands = menus().filter { command in
        guard let menu = command.menu?.first, menu == "Fenêtre" || menu == "Window" else { return true }
        let label = French.plain(command.label.components(separatedBy: " › ").last ?? "").joined(separator: " ")
        return label != app && (label.isEmpty || title.isEmpty || !title.hasPrefix(label.prefix(12)))
    }
    if let named = menuDecision(task, screen: screen, frontApp: frontApp, timings: timings, totalStarted: totalStarted, menus: { commands }) { return (named, nil) }
    let started = DispatchTime.now()
    guard let found = try model.menuPick(task, app: frontApp?.name ?? "in front", commands: commands), found.p >= MenuChoice.asks else { return (nil, nil) }
    timings.decideMs = elapsedMsPublic(started)
    guard found.p >= MenuChoice.threshold else { return (nil, found) }
    // "La partie Vie privée", which is on the screen, before a menu that is only near.
    let said = " " + French.plain(task).joined(separator: " ") + " "
    let isNamedOnScreen = screen.contains { element in
        let label = French.plain(element.label).joined(separator: " ")
        return element.menu == nil && label.count >= 5 && said.contains(" " + label + " ")
    }
    if isNamedOnScreen, found.p < 0.85 { return (nil, found) }
    return (menuStep(task, found.command, p: found.p, frontApp: frontApp, timings: timings, totalStarted: totalStarted), nil)
}

private func menuStep(_ task: String, _ command: Element, p: Double, frontApp: FrontAppInfo?, timings: Timings, totalStarted: DispatchTime) -> Decision {
    let (x, y) = command.center
    var decision = baseDecision(
        task: task, stage: .model, element: command, click: Click(x: x, y: y), p: p, timings: timings, note: "menu: \(command.shownName) p = \(rustDoubleString(p))"
    )
    decision.actions = [.click(element: command, x: x, y: y)]
    // Nobody said its name, so what cannot be undone is asked about.
    decision.needsConfirmation = isHighRisk(command)
    return finish(decision, totalStarted: totalStarted, frontApp: frontApp)
}
