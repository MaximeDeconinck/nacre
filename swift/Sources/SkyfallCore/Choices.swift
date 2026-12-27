import CoreGraphics
import Foundation
import NaturalLanguage

// ---------------------------------------------------------------------------
// The choice stage: one question for a model that picks among options
//
// The controls on screen, the usual shortcuts, scrolling, another app and
// typing are one list, so that "je veux voir plus gros" and "clique sur
// Envoyer" need no routing first. Measured with `skyfall bench french`.
// ---------------------------------------------------------------------------

/// From here on the choice is acted on.
let CHOICE_THRESHOLD = 0.5
/// From here on it is worth asking about.
let CHOICE_ASK_THRESHOLD = 0.3
/// From here on the person asks to be told something. Between the two only
/// when no control fits.
let QUESTION_THRESHOLD = 0.6
let MAYBE_QUESTION_THRESHOLD = 0.35
/// From here on it is about the page as a whole.
let SUMMARY_THRESHOLD = 0.6
/// Below it the page does not hold the answer. LFM3 left alone made one up
/// for 7 of 24 such questions, with d1's check for none.
let ON_SCREEN_THRESHOLD = 0.45
/// From here on a question the page does not answer goes to the web: 0.33 to
/// 0.88 for eleven about news and weather, up to 0.25 for twelve about a page.
let WORLD_THRESHOLD = 0.3
/// Characters of a page both models can take.
let maxPageText = 16_000

enum Choice {
    case click(Element)
    case press(String)
    case scroll(Direction)
    case otherApp
    case type
}

private let everywhere: [(keys: String, does: String)] = [
    ("cmd+z", "undo the last change"), ("cmd+shift+z", "redo what was undone"), ("cmd+c", "copy the selection"),
    ("cmd+v", "paste what was copied"), ("cmd+x", "cut the selection"), ("cmd+a", "select everything"),
    ("cmd+s", "save the document"), ("cmd+p", "print"), ("cmd+f", "find a word in this page or document"),
    ("cmd+n", "new window or new document"), ("cmd+w", "close this window"), ("cmd+m", "minimize the window to the Dock"),
    ("cmd+h", "hide this app"), ("cmd+ctrl+f", "make the window full screen"), ("cmd+q", "quit this app"),
    ("escape", "press Escape"), ("cmd+shift+3", "take a screenshot"), ("cmd+,", "open this app's settings"),
    ("cmd+=", "make the text or page bigger"), ("cmd+-", "make the text or page smaller"), ("cmd+0", "back to normal size"),
]
private let quits: Set<String> = [
    "quitte", "quitter", "quittes", "ferme", "fermer", "coupe", "arrete", "arreter", "eteins", "eteindre", "sors", "sortir", "app", "appli", "application",
    "quit", "close", "exit", "kill", "shut",
]
private let inTabs: [(keys: String, does: String)] = [("cmd+t", "open a new tab")]
private let inBrowsers: [(keys: String, does: String)] = inTabs + [
    ("cmd+shift+t", "reopen the tab that was just closed"), ("cmd+shift+]", "go to the next tab"),
    ("cmd+shift+[", "go to the previous tab"), ("cmd+[", "go back to the previous page"),
    ("cmd+]", "go forward to the next page"), ("cmd+r", "reload this page"),
]
private let inText: [(keys: String, does: String)] = [
    ("cmd+b", "make the selected text bold"), ("cmd+i", "make the selected text italic"), ("cmd+u", "underline the selected text"),
]
private let textApps: Set<String> = [
    "com.apple.Notes", "com.apple.mail", "com.apple.TextEdit", "com.apple.iWork.Pages", "com.microsoft.Word",
]

/// Everything one request may mean here, with the words the model reads.
func choices(_ task: String, elements: [Element], frontApp: FrontAppInfo?, keymap: Keymap?) -> [(choice: Choice, text: String)] {
    // The titles of the menu bar name the app and whole groups of commands:
    // "Notes" drew every request about a note.
    let wantsMenu = Set(words(task)).contains("menu")
    var list: [(Choice, String)] = elements.filter { $0.enabled && (wantsMenu || $0.role != "AXMenuBarItem") }
        .map { (.click($0), optionText(role: $0.role, label: $0.label)) }
    let id = frontApp?.bundleId ?? ""
    var shortcuts = everywhere
    if keymap?.browsers.contains(id) == true { shortcuts += inBrowsers }
    if ["com.apple.finder", "com.apple.Terminal"].contains(id) { shortcuts += inTabs }
    if textApps.contains(id) { shortcuts += inText }
    // "Jette-le" and "je m'en vais" on a call are not for the whole app.
    if Set(French.plain(task)).isDisjoint(with: quits) { shortcuts.removeAll { $0.keys == "cmd+q" } }
    list += shortcuts.map { (.press($0.keys), "Keyboard shortcut: \($0.does)") }
    list += [
        (.scroll(.down), "scroll down"), (.scroll(.up), "scroll up"),
        (.otherApp, "Open another app or a website that is not on this screen"),
        (.type, "Type on the keyboard some text given in the request"),
    ]
    return list
}

/// Worded as a question, or as an order to be told something.
private func looksAsked(_ task: String) -> Bool {
    if task.last == "?" || French.asks(task) { return true }
    let words = French.plain(withoutPoliteOpening(task))
    if Tongue.current == .english { return !Set(words).isDisjoint(with: English.questionWords) || ["tell", "say", "read", "explain", "summarise", "summarize", "sum", "remind", "list", "count", "compare", "is", "are", "does", "do", "did", "has", "have"].contains(words.first ?? "") }
    return !Set(words).isDisjoint(with: ["quel", "quelle", "quels", "quelles", "combien", "quand", "comment", "pourquoi", "ou", "qui", "quoi", "est", "que"]) || words.contains("dis") || words.contains("donne")
        || ["lis", "resume", "explique", "raconte", "rappelle", "liste", "compte", "compare", "y"].contains(words.first ?? "")
}

/// To another place to look at, and nothing else.
private func leadsSomewhere(_ choice: Choice) -> Bool {
    switch choice {
    case .click(let element): ToolPick.mayPress(element)
    case .scroll, .otherApp: true
    case .press, .type: false
    }
}

/// "Où est le panier ?": such a request is shown, never clicked.
public func asksWhere(_ task: String) -> Bool { French.placeWanted(task) != nil }

/// The text and the facts of a question about the history that is long enough
/// for a model to tell; nil for the rest.
func recallFacts(_ args: ActArgs) -> (text: String, facts: String)? {
    guard let question = Recall.question(args.task), question.kind == .overview, let read = args.readHistory else { return nil }
    let reply = Recall.reply(to: question, from: read())
    return reply.facts.map { (reply.text, $0) }
}

/// The step for a request the rules left alone; an ask when nothing fits.
func choiceStage(
    _ given: ActArgs, elements: [Element], frontApp: FrontAppInfo?, keymap: Keymap?, model: any ChoosingModel, note: String?,
    timings: inout Timings, totalStarted: DispatchTime
) throws -> Decision {
    var args = given
    var note = note, p: Double?
    func acts(_ decision: Decision) -> Bool {
        switch decision.actions.first {
        case .ask?, .decline?, nil: false
        default: true
        }
    }
    /// A new page, or ⌘L and the address of one.
    func opensPage(_ decision: Decision) -> Bool {
        switch decision.actions.first {
        case .openURL?: true
        case .press(let combo)?: combo.keys == "cmd+l" && decision.actions.count > 1
        default: false
        }
    }
    // The rules know the words to type; which field takes them is their work too.
    func typing() throws -> Decision {
        // Plain text belongs in the document, not in a search field.
        let fields = French.typed(args.task) != nil && !isFieldMention(args.task)
            ? elements.filter { $0.role != "AXSearchField" && !isAddressBar($0.label) } : elements
        return try routeTurn(
            .type, model, args: args, elements: fields,
            modelElements: fields.map { ModelElement(role: $0.role, label: $0.label) }, phrase: requestPhrase(args.task),
            summary: "", note: note, timings: &timings, frontApp: frontApp, totalStarted: totalStarted
        )
    }
    if model.canAnswer, let question = Recall.question(given.task) { return recalled(question) }
    if French.typed(args.task) != nil { return try typing() }
    // The command inside what is said around it.
    // "Laisse tomber, je renonce à cette carte": the politeness is not the request.
    for reading in French.placeWanted(args.task) == nil ? French.readings(args.task) : [] where SmallTalk.reply(reading) == nil {
        var again = args
        again.task = reading
        if French.typed(reading) != nil {
            args = again
            return try typing()
        }
        if var decision = cascadeRules(again, elements: elements, frontApp: frontApp, timings: &timings, totalStarted: totalStarted), acts(decision) {
            decision.note = [decision.note, "read as: \(reading)"].compactMap { $0 }.joined(separator: "; ")
            return decision
        }
    }
    // Speech recognition leaves out many a question mark, and both models
    // look for it.
    if French.asks(args.task) { args.task += Tongue.current == .french ? " ?" : "?" }
    let state = "The user of a Mac, in the app \(frontApp?.name ?? "in front"), said: \"\(args.task)\""
    func decide(_ actions: [PlannedAction], element: Element? = nil) -> Decision {
        var decision = baseDecision(
            task: args.task, stage: .model, element: element, click: element.map { Click(x: $0.center.x, y: $0.center.y) },
            p: p, timings: timings, note: note
        )
        decision.actions = actions
        return finish(decision, totalStarted: totalStarted, frontApp: frontApp)
    }
    func ask(_ question: String) -> Decision { decide([.ask(question: question)]) }
    /// A command of the menus the page left to be looked for, or nil.
    func menuNow() -> Decision? {
        guard let look = args.menusLater else { return nil }
        args.menusLater = nil
        let found = look()
        args.maybeMenu = found.maybe
        noteAppend(&note, "menus after the page")
        return found.decision
    }
    func askMenu() -> Decision? {
        guard let maybe = args.maybeMenu else { return nil }
        p = maybe.p
        return decide([.ask(question: "Did you mean \(maybe.command.shownName)? Reply yes or no.")], element: maybe.command)
    }
    /// LFM3's words when they hold to the history, else those of the code.
    func recalled(_ question: Recall.Question) -> Decision {
        let reply = Recall.reply(to: question, from: args.readHistory?() ?? [], saves: args.readHistory != nil)
        guard let facts = reply.facts else { return decide([.answer(text: reply.text)]) }
        let before = elapsedMsPublic(totalStarted)
        let told = try? model.recall(given.task, facts: facts)
        timings.answerMs = told?.totalMs
        timings.firstTextMs = told.map { before + $0.totalMs }
        let kept = told.flatMap { Recall.kept($0.text, facts: facts) }
        noteAppend(&note, kept == nil ? "history" : "history, told by the writer")
        return decide([.answer(text: kept.map { reply.lead + $0 + reply.end } ?? reply.text)])
    }

    /// What the window shows, when its text is not enough; nil when it may not be looked at.
    /// `isLast`: nothing else can answer, so a missing permission is said.
    func seen(isLast: Bool = false) -> Decision? {
        guard model.canSee, let see = args.seeWindow, !Eyes.wouldReckon(args.task) else { return nil }
        // "Et pour huit personnes ?" says too little for a picture: it made up a sentence.
        if !isLast, args.task.range(of: "^et (?:pour|avec|sans|en) ", options: [.regularExpression, .caseInsensitive]) != nil { return nil }
        guard args.maySee() else {
            noteAppend(&note, "may not look at the screen")
            guard isLast else { return nil }
            Eyes.askPermission()
            return decide([.answer(text: Eyes.needsPermission)])
        }
        let before = elapsedMsPublic(totalStarted)
        do {
            let picture = try see().picture
            timings.captureMs = elapsedMsPublic(totalStarted) - before
            let answer = try model.look(args.task, at: picture, progress: args.answerProgress)
            timings.answerMs = answer.totalMs
            timings.firstTextMs = before + (timings.captureMs ?? 0) + answer.firstTokenMs
            noteAppend(&note, "answered from a picture of the window")
            return decide([.answer(text: answer.text)])
        } catch {
            noteAppend(&note, "could not look: \(error)")
            return nil
        }
    }
    /// What the page says to a question; nil when it does not say it.
    func answer(aboutAll: Bool, anyway: Bool = false) throws -> Decision? {
        var page: String
        // On a web page, and nowhere else: a letter one writes may well say so.
        var planted = 0
        if let whole = args.readWhole?().map({ said -> String in let kept = Planted.without(said); planted = kept.left; return kept.text }), whole.count > LongPage.long {
            page = aboutAll ? String(whole.prefix(maxPageText)) : LongPage.passages(whole, for: (args.earlier.map { $0.question + " " } ?? "") + args.task)
        } else {
            let items = args.readPage?() ?? (elements + args.overflow).map { .control($0) }
            let text = aboutAll ? pageText(items, controls: false) : ""
            // Too little to sum up: then the controls say what the page is.
            page = String((text.count >= 120 ? text : pageText(items)).prefix(maxPageText))
            if args.readWhole != nil { let kept = Planted.without(page); (page, planted) = (kept.text, kept.left) }
        }
        guard !page.isEmpty else { return nil }
        if !aboutAll {
            let p = try model.holdsAnswer(page, to: (args.earlier.map { $0.question + " " } ?? "") + args.task)
            noteAppend(&note, "answer on the screen: p = \(rustDoubleString(p))")
            // More of a price just told: it is on the page all the same, and
            // a look at the picture would make one up.
            if p < ON_SCREEN_THRESHOLD, !anyway, !Writer.goesOnCounting(args.task, after: args.earlier) { return nil }
        }
        let before = elapsedMsPublic(totalStarted)
        if let told = try Counting.extreme(args.task, page: page, table: { try model.table($0, from: $1) }) {
            noteAppend(&note, "compared")
            timings.answerMs = elapsedMsPublic(totalStarted) - before
            return decide([.answer(text: told)])
        }
        let answer = try model.answer(args.task, from: page, after: args.earlier, progress: args.answerProgress)
        timings.answerMs = answer.totalMs
        timings.firstTextMs = before + answer.firstTokenMs
        // The names of the months were there, but not which bar is whose.
        if Eyes.missedIt(answer.text) {
            if let better = seen(isLast: true) { return better }
            // "What did other people think of it?": behind "Read 214 reviews".
            if !anyway, let led = try leads() { return led }
            if Eyes.excusesItself(answer.text) { return decide([.answer(text: notOnScreen(args.task))]) }
        }
        return decide([.answer(text: aboutAll && planted > 0 ? answer.text + "\n" + Planted.warning : answer.text)])
    }
    /// What d1 takes the request for, asked once, only before a guess that
    /// would leave the screen for a search page.
    var kindAsked: ActKind.Found?
    func kind() throws -> ActKind.Found {
        if let known = kindAsked { return known }
        let before = elapsedMsPublic(totalStarted)
        let found = try ActKind.of(args.task, app: frontApp?.name ?? "", elements: elements, model: model)
        kindAsked = found
        let place = found.place.map { "\($0)" } ?? "neither"
        noteAppend(&note, "kind: \(found.kind.map { "\($0)" } ?? "none") p = \(rustDoubleString(found.p)), \(place), in \(Int(elapsedMsPublic(totalStarted) - before)) ms")
        return found
    }
    var isChat = Reword.isForSomeoneElse(given.task)
    if model.canAnswer, SmallTalk.mayBe(given.task) {
        let (talk, past) = try model.isSmallTalk(given.task)
        noteAppend(&note, "history: p = \(rustDoubleString(past))")
        if past >= HISTORY_THRESHOLD, SmallTalk.isAboutThePast(given.task), French.placeWanted(given.task) == nil { return recalled(Recall.overview(given.task)) }
        noteAppend(&note, "small talk: p = \(rustDoubleString(talk))")
        isChat = isChat || talk >= 0.5
        // "Bof, j'aime pas, passe" is about the song, not said to be heard.
        if talk >= SMALL_TALK_THRESHOLD, try !kind().isGesture {
            let before = elapsedMsPublic(totalStarted)
            let reply = try model.chat(given.task, progress: args.answerProgress)
            timings.answerMs = reply.totalMs
            timings.firstTextMs = before + reply.firstTokenMs
            return decide([.answer(text: reply.text)])
        }
    }
    let started = DispatchTime.now()
    // "Où est le panier ?" is shown, never clicked.
    if let wanted = French.placeWanted(args.task) {
        let shown = elements.filter(\.enabled)
        let picked = try model.choose(
            "Which one is the user looking for?", about: state, options: shown.map { optionText(role: $0.role, label: $0.label) },
            none: "None of these"
        )
        p = picked.p
        timings.decideMs = elapsedMsPublic(started)
        if let index = picked.index, picked.p >= CHOICE_THRESHOLD {
            let (x, y) = shown[index].center
            return decide([.point(element: shown[index], x: x, y: y, target: shown[index].label)], element: shown[index])
        }
        if model.canAnswer, let answered = try answer(aboutAll: false) { return answered }
        // Without a name in the list, it may still show.
        if model.canSee, args.maySee(), let window = try? args.seeWindow?(), let place = try? Eyes.find(Eyes.named(wanted, in: args.task), in: window, model: model) {
            noteAppend(&note, "seen in a picture of the window")
            return decide([.point(element: nil, x: place.midX, y: place.midY, target: wanted)])
        }
        return ask(Tongue.say("Je ne vois pas « \(wanted) » sur cet écran.", "I can't see \u{201C}\(wanted)\u{201D} on this screen."))
    }
    let wish = model.canAnswer ? try model.wantsToKnow(state) : (something: 0, summary: 0)
    let isQuestion = wish.something >= QUESTION_THRESHOLD
    if model.canAnswer { noteAppend(&note, "question: p = \(rustDoubleString(wish.something))") }
    if isQuestion, Eyes.isAboutAPicture(args.task) || Eyes.isPicture(window: frontApp?.title), let answered = seen() { return answered }
    if isQuestion, let counted = Counting.answer(
        given.task, elements: isWebBrowser(frontApp?.bundleId) ? Pilot.onPage(elements + args.overflow, goal: args.task) : elements + args.overflow, page: { args.readWhole?() }
    ) {
        noteAppend(&note, "counted")
        return decide([.answer(text: counted)])
    }
    if let told = Recipe.ready(args.task, page: { args.readWhole?() }) {
        noteAppend(&note, "recipe")
        return decide([.answer(text: told)])
    }
    if let told = try Recipe.answer(args.task, page: { args.readWhole?() }, table: { try model.table($0, from: $1) }) {
        noteAppend(&note, "recipe")
        return decide([.answer(text: told)])
    }
    if let told = try Counting.within(args.task, page: { args.readWhole?() }, table: { try model.table($0, from: $1) }) ?? Counting.instalments(args.task, page: { args.readWhole?() }) ?? Counting.basket(args.task, page: { args.readWhole?() }) {
        noteAppend(&note, "computed")
        return decide([.answer(text: told)])
    }
    // "All the lights have gone out on our street" asks nothing: "Report a power cut" does.
    if isQuestion, wish.summary < SUMMARY_THRESHOLD, !looksAsked(args.task), try kind().kind == .click, try kind().p >= ActKind.sure, let led = try guided() { return led }
    if isQuestion, let answered = try answer(aboutAll: wish.summary >= SUMMARY_THRESHOLD) { return answered }

    // "Il rouvre quand, ce pont ?": worded as a question, so the page goes first.
    if !isQuestion, wish.something >= MAYBE_QUESTION_THRESHOLD, French.asks(args.task), let answered = try answer(aboutAll: false) {
        return answered
    }

    /// "Fais suivre à Marco" was looked up on Google. A guess that leaves the
    /// screen for a search page goes ahead when d1 thinks of the web too, is
    /// dropped when the request is about what is here, and is asked otherwise.
    func leaving(_ decision: Decision) throws -> Decision? {
        guard isWebSearch(decision), !Reword.saysSearch(args.task) else { return decision }
        let found = try kind()
        if found.isHere { return nil }
        var decision = decision
        // "Give me the flu shot yourself, save me the drive".
        if !found.isSearch, let cannot = try needsHands() { return cannot }
        decision.needsConfirmation = decision.needsConfirmation || !found.isSearch
        return decision
    }
    /// Said instead of a guess when only a body could do it.
    func needsHands() throws -> Decision? {
        let hands = try model.sure(["Does this ask for something physical in the real world (cooking, cleaning, fetching, going somewhere), that needs hands or a body and that no computer can do?"], about: state)[0]
        noteAppend(&note, "needs hands: p = \(rustDoubleString(hands))")
        return hands < 0.8 ? nil : decide([.decline(reason: Tongue.say("Là, il faudrait des mains : je n’agis que sur ce Mac.", "That one needs hands: I can only act on this Mac."))])
    }
    /// The page does not say it: the link or the button behind which it is.
    func leads() throws -> Decision? {
        let shown = elements.filter { $0.enabled && !$0.label.isEmpty && ["AXLink", "AXButton", "AXTab", "AXRow", "AXRadioButton", "AXPopUpButton"].contains($0.role) && !isHighRisk($0) }
        guard shown.count > 1 else { return nil }
        let picked = try model.choose("Behind which control would the user find the answer?", about: state, options: shown.map { optionText(role: $0.role, label: $0.label) }, none: "Behind none of these")
        noteAppend(&note, "leads to it: \(picked.index.map { shown[$0].label } ?? "none") p = \(rustDoubleString(picked.p))")
        guard let index = picked.index, picked.p >= CHOICE_ASK_THRESHOLD else { return nil }
        p = picked.p
        return decide([.ask(question: "Did you mean \(shown[index].label)? Reply yes or no.")], element: shown[index])
    }
    /// With the kind known, the choice is among fewer things.
    func guided() throws -> Decision? {
        let found = try kind()
        // A button is only proposed, so less is enough for it.
        guard found.p >= (found.kind == .click ? 0.35 : ActKind.sure) else { return nil }
        switch found.kind {
        case .scroll?:
            let way = try model.choose("Which way should the page move?", about: state, options: ["Down, to what comes next", "Up, back to what came before"], none: "Neither")
            guard let index = way.index, way.p >= 0.45 else { return nil }
            return decide([.scroll(direction: index == 0 ? .down : .up, amount: 1, at: nil)])
        case .click?:
            let shown = elements.filter { $0.enabled && !$0.label.isEmpty && !["AXStaticText", "AXTextField", "AXTextArea", "AXSearchField", "AXHeading", "AXImage"].contains($0.role) }
            guard shown.count > 1 else { return nil }
            let picked = try model.choose("Which control does what the user asks?", about: state, options: shown.map { optionText(role: $0.role, label: $0.label) }, none: "None of these")
            guard let index = picked.index, picked.p >= CHOICE_ASK_THRESHOLD else { return nil }
            p = picked.p
            noteAppend(&note, "among the controls: \(shown[index].label) p = \(rustDoubleString(picked.p))")
            // The long list did not settle it: the person says yes.
            return decide([.ask(question: "Did you mean \(shown[index].label)? Reply yes or no.")], element: shown[index])
        case .open?: return try appChoice(state, model: model).map { decide([.open(app: $0)]) }
        default: return nil
        }
    }

    /// A question the page does not answer goes to the web when it is about
    /// the world; the rest is said not to be here.
    var mayLookUp = Reword.mayLookUp(args.task)
    if wish.something >= MAYBE_QUESTION_THRESHOLD, isQuestion || French.asks(args.task) {
        if Eyes.pointsAtTheScreen(given.task) || Eyes.isPicture(window: frontApp?.title), let answered = seen(isLast: true) { return answered }
        // The web knows nothing of this chart.
        if model.canSee, args.seeWindow != nil, Eyes.isAboutAPicture(given.task) || Eyes.isPicture(window: frontApp?.title) {
            return decide([.answer(text: Eyes.couldNotLook)])
        }
        // "Combien il coûte ?": only this page can say what "il" is.
        if French.pointsBack(given.task), let told = try answer(aboutAll: false, anyway: true) { return told }
        if let url = Everyday.worldQuestion(given.task) { return decide([.openURL(url: url, browser: nil)]) }
        let world = try model.isAboutTheWorld(state)
        noteAppend(&note, "about the world: p = \(rustDoubleString(world))")
        mayLookUp = try mayLookUp && (world >= WORLD_THRESHOLD || kind().isSearch)
        // Half about the world, half about this week in the calendar.
        if world >= WORLD_THRESHOLD, try world >= 0.6 || !kind().isHere, let query = French.subject(given.task), let url = KnownSite.google.address(of: query) {
            return decide([.openURL(url: url, browser: nil)])
        }
    }

    /// What d1 takes the request for, done as the rules do those words.
    var maybe: Decision?, missingApp: String?
    if let meant = try intent(args.task, elements: elements, frontApp: frontApp, model: model) {
        noteAppend(&note, "intent: \(meant.task) p = \(rustDoubleString(meant.p))")
        var again = args
        again.task = meant.task
        if meant.p < 0.7, let menu = menuNow() { return menu }
        // A guess against a guess: the person says which.
        if meant.p < 0.7, meant.p + 0.1 < (args.maybeMenu?.p ?? 0), let menu = askMenu() { return menu }
        if meant.p >= 0.8, meant.task.hasPrefix("ouvre "), !Everyday.isFolder(String(meant.task.dropFirst(6))) {
            let name = String(meant.task.dropFirst(6))
            if French.split(name).count <= 2, AppIndex.shared.resolveHeard(French.appName(name)) == .none { missingApp = name }
        }
        if var decision = cascadeRules(again, elements: elements, frontApp: frontApp, timings: &timings, totalStarted: totalStarted),
            acts(decision) {
            decision.stage = .model
            decision.p = meant.p
            decision.note = note
            decision.needsConfirmation = decision.needsConfirmation || meant.needsYes
            let stays = isWebSearch(decision) && !(Reword.mayLookUp(args.task) && mayLookUp)
            if meant.p >= INTENT_THRESHOLD, !stays, let decision = try leaving(decision) { return decision }
            // In doubt it may open a page, which changes nothing here.
            if opensPage(decision), !isWebSearch(decision) || mayLookUp { maybe = try leaving(decision) }
        }
    }

    /// LFM3 says it again as a command the rules know.
    func reworded() throws -> Decision? {
        guard model.canAnswer, Reword.mayGuess(args.task), !isChat else { return nil }
        let reply = try model.reword(args.task + " ->")
        noteAppend(&note, "reworded: \(reply)")
        guard let command = Reword.parse(reply, for: args.task) else { return nil }
        var again = args
        again.task = command.said
        if case .search(_, nil) = command {
            guard mayLookUp else { return nil }
        }
        if case .search(let query, nil) = command { again.task = webSearch(query, front: .inFront(frontApp, elements: elements)) }
        guard var decision = cascadeRules(again, elements: elements, frontApp: frontApp, timings: &timings, totalStarted: totalStarted),
            acts(decision) else { return nil }
        decision.stage = .model
        guard let left = try leaving(decision) else { return nil }
        decision = left
        decision.note = note
        switch (command, decision.actions.first) {
        case (.open, .open?), (.open, .openURL?), (.site, .openURL?), (.search, .openURL?), (.sum, .answer?): return decision
        case (.search, _) where opensPage(decision): return decision
        case (.search, .type?): return decision
        case (.type, .type?): return decision.needsConfirmation ? nil : decision
        case (.click, .click(let element, let x, let y)?):
            if isHighRisk(element) { decision.needsConfirmation = true }
            decision.click = Click(x: x, y: y)
            return decision
        default: return nil
        }
    }

    // "Ajoute les sandales au panier" on the page of the teapot.
    if isWebBrowser(frontApp?.bundleId) {
        let here = Pilot.onPage(elements + args.overflow, goal: args.task)
        if let button = here.first(where: { $0.role == "AXButton" && requestNamesElement(task: args.task, element: $0) }),
            let name = Pilot.missing(args.task, for: button, among: here, page: { args.readWhole?() }) {
            noteAppend(&note, "not on this page: \(name)")
            // The page the last request opened: this one is on the page before.
            let isOpened = args.followUp?.targetLabel != nil && args.followUp?.targetApp == frontApp?.name
            return decide([.answer(text: Tongue.say(
                "Je ne vois pas « \(name) » sur cette page, alors je n'ai rien fait." + (isOpened ? " Dis « reviens en arrière » pour revoir la page d'avant." : ""),
                "I can't see \u{201C}\(name)\u{201D} on this page, so I haven't done anything." + (isOpened ? " Say \u{201C}go back\u{201D} to see the page before." : "")
            ))])
        }
    }

    // "Ajoute ce livre au panier" is not for the tab whose name has "panier".
    let list = choices(args.task, elements: isWebBrowser(frontApp?.bundleId) ? Pilot.onPage(elements, goal: args.task) : elements, frontApp: frontApp, keymap: keymap)
    let picked = try model.choose(
        "What should be done first to do what the user asks?", about: state, options: list.map(\.text),
        none: "Nothing here does what the user asks"
    )
    p = picked.p
    timings.decideMs = elapsedMsPublic(started)
    let name = picked.index.map { list[$0].text } ?? "none"
    noteAppend(&note, "choice: \(name) p = \(rustDoubleString(picked.p))")
    // "Elle bosse où, cette dame ?" pressed "Répondre": a question may follow a
    // link, it presses no button, writes nothing and changes nothing.
    if ToolPick.onlyAsks(args.task), let index = picked.index, !leadsSomewhere(list[index].choice) {
        noteAppend(&note, "a question presses nothing")
        // "What are the words to this one?": the button "Lyrics", if the person says so.
        if case .click(let element) = list[index].choice, element.role == "AXButton", picked.p >= 0.8, !isHighRisk(element), Set(French.plain(element.label)).isDisjoint(with: ["reply", "repondre", "forward", "transferer"]) {
            return decide([.ask(question: "Did you mean \(element.label)? Reply yes or no.")], element: element)
        }
        if let told = try answer(aboutAll: false, anyway: true) { return told }
        if let led = try guided() { return led }
        return decide([.answer(text: notOnScreen(args.task))])
    }
    if picked.index == nil || picked.p < CHOICE_THRESHOLD, let menu = menuNow() ?? askMenu() { return menu }
    if picked.index == nil || picked.p < CHOICE_THRESHOLD {
        // Nothing here answers it, neither a control nor the text.
        // What the page does not say may be a fact to look up.
        if let maybe { return maybe }
        if Reword.isForSomeoneElse(given.task) { return ask(unsureQuestion(args.task)) }
        if isQuestion {
            if let again = try reworded() { return again }
            if let answered = seen(isLast: true) { return answered }
            // What it asks for may be behind a button: the person says yes.
            if let led = try guided() ?? leads() { return led }
            return decide([.answer(text: notOnScreen(args.task))])
        }
        // "J'ai déjà tout envoyé, je veux savoir où ça en est" got a line of
        // the page for an answer: a button for it comes first.
        if wish.something >= MAYBE_QUESTION_THRESHOLD {
            if !French.asks(args.task), try kind().kind == .click, let led = try guided() { return led }
            if let answered = try answer(aboutAll: false) { return answered }
        }
    }

    guard let index = picked.index, picked.p >= CHOICE_ASK_THRESHOLD else {
        // A large screen does not fit in one list: the rest of it comes next.
        if !args.overflow.isEmpty, let found = try overflowPick(model, args: args, note: &note, timings: &timings) {
            let (x, y) = found.element.center
            return decide([.click(element: found.element, x: x, y: y)], element: found.element)
        }
        // Something without a name in the list may still be seen. The person
        // confirms it: a point on a picture has no measure of certainty.
        if namesVisibleTarget(args.task), !args.noVision, args.image != nil || CGPreflightScreenCaptureAccess(),
            let seen = try seenTarget(args, model: model, timings: &timings) {
            var decision = decide([.clickPoint(x: seen.x, y: seen.y, target: seen.target)])
            decision.needsConfirmation = true
            return decision
        }
        if let maybe { return maybe }
        if let again = try reworded() { return again }
        if let led = try guided() { return led }
        if let missing = missingApp { return decide([.answer(text: Tongue.say("Je ne trouve pas \(missing) sur ce Mac.", "I can't find \(missing) on this Mac."))]) }
        // "Go and stir the pot".
        if let cannot = try needsHands() { return cannot }
        var missed = ask(unsureQuestion(args.task))
        missed.visionSkipped = args.noVision && namesVisibleTarget(args.task)
        return missed
    }
    let isSure = picked.p >= CHOICE_THRESHOLD
    switch list[index].choice {
    case .click(let element):
        // "Ouvre le mail de la banque": an empty search field is not that mail.
        if ["AXSearchField", "AXTextField", "AXComboBox"].contains(element.role), !isFieldMention(args.task), !French.searches(args.task),
            Set(words(element.label)).isDisjoint(with: words(args.task)), picked.p < 0.8 {
            if let again = try reworded() { return again }
            return ask(unsureQuestion(args.task))
        }
        if !isSure, let again = try reworded() { return again }
        guard isSure else { return decide([.ask(question: "Did you mean \(element.label)? Reply yes or no.")], element: element) }
        return decide([.click(element: element, x: element.center.x, y: element.center.y)], element: element)
    case .press(let keys):
        if !isSure, let again = try reworded() { return again }
        // "Get rid of it" hid the whole app: a button was meant.
        if try kind().kind == .click, let led = try guided() { return led }
        guard isSure, let combo = KeyCombo(machine: keys) else { return ask(unsureQuestion(args.task)) }
        return decide([.press(combo)])
    case .scroll(let direction):
        return isSure ? decide([.scroll(direction: direction, amount: 1, at: nil)]) : ask("Scroll up or down?")
    case .otherApp:
        guard isSure, let app = try appChoice(state, model: model) else {
            if let again = try reworded() { return again }
            if missingApp == nil, isSure, let name = French.subject(args.task), French.split(name).count <= 2, !Everyday.isFolder(name),
                AppIndex.shared.resolveHeard(French.appName(name)) == .none { missingApp = name }
            if let missing = missingApp { return decide([.answer(text: Tongue.say("Je ne trouve pas \(missing) sur ce Mac.", "I can't find \(missing) on this Mac."))]) }
            return ask("Which app did you mean?")
        }
        return decide([.open(app: app)])
    case .type:
        return isSure ? try typing() : ask(unsureQuestion(args.task))
    }
}

/// It only sends words to a search engine.
private func isWebSearch(_ decision: Decision) -> Bool {
    if case .openURL(let url, _)? = decision.actions.first { return url.contains("google.") && url.contains("/search?") }
    return false
}

/// The installed app a request needs, when the model is sure of one.
private func appChoice(_ state: String, model: any ChoosingModel) throws -> AppRef? {
    let apps = Array(AppIndex.shared.apps.filter { $0.url != nil }.prefix(120))
    let picked = try model.choose(
        "Which app is needed first to do this?", about: state, options: apps.map { "The \($0.name) app" },
        none: "A website, or an app that is not in this list"
    )
    guard let index = picked.index, picked.p >= CHOICE_THRESHOLD else { return nil }
    return apps[index]
}

private func seenTarget(_ args: ActArgs, model: any Model, timings: inout Timings) throws -> (x: Double, y: Double, target: String)? {
    let source = try visionSource(args: args, timings: &timings)
    defer { if let dir = source.captureDir { try? FileManager.default.removeItem(at: dir) } }
    let target = normalizePhrase(args.task)
    let started = DispatchTime.now()
    let written = (try? writtenTarget(target, source: source, timings: &timings, model: model, task: args.task, threshold: args.threshold)) ?? nil
    // The window alone shows its small buttons larger than the whole screen does.
    if written == nil, args.image == nil, let choosing = model as? any ChoosingModel, choosing.canSee, let window = try? args.seeWindow?() {
        guard let place = try? Eyes.find(Eyes.named(target, in: args.task), in: window, model: choosing) else { return nil }
        timings.groundMs = elapsedMsPublic(started)
        return (place.midX, place.midY, target)
    }
    guard let point = written ?? (try? model.ground(image: source.path, target: target)) else { return nil }
    timings.groundMs = elapsedMsPublic(started)
    let local = gridToPoints(y: point.y, x: point.x, width: source.display.0, height: source.display.1)
    return (source.origin.0 + local.x, source.origin.1 + local.y, target)
}
