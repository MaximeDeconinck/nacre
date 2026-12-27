import Foundation
import Testing

@testable import SkyfallCore

/// Picks the option that contains `wanted`, and remembers what it was offered.
private final class Chooser: ChoosingModel, @unchecked Sendable {
    let name = "chooser"
    var wanted: String?
    var p: Double
    var offered: [String] = []
    /// What it takes a request for, by the first word: "Click", "Look".
    var kind: String?
    init(_ wanted: String?, p: Double = 0.9) { (self.wanted, self.p) = (wanted, p) }

    func choose(_ question: String, about state: String, options: [String], none: String) throws -> (index: Int?, p: Double) {
        offered = options
        return (wanted.flatMap { wanted in options.firstIndex { $0.contains(wanted) } }, p)
    }
    // The kind of action, and whether it is here or on the web.
    var place: Int?
    func ranks(_ questions: [(ask: String, options: [String], none: String)], about state: String) throws -> [(options: [Double], none: Double)] {
        questions.map { one in
            let found = one.ask.hasPrefix("Which kind of action") ? kind.flatMap { kind in one.options.firstIndex { $0.hasPrefix(kind) } } : place
            return (one.options.indices.map { $0 == found ? 0.9 : 0 }, found == nil ? 0.9 : 0)
        }
    }
    // Without `page` it cannot answer; `holds` is how sure it is of the answer.
    var asksToKnow = 0.0, summary = 0.0, holds = 1.0, canAnswer = false
    var page: String?
    func wantsToKnow(_ state: String) throws -> (something: Double, summary: Double) { (asksToKnow, summary) }
    func holdsAnswer(_ page: String, to question: String) throws -> Double { holds }
    func answer(_ question: String, from page: String, progress: ReplyProgress?) throws -> AnswerResult {
        self.page = page
        return AnswerResult(text: "Le 9 janvier.", firstTokenMs: 1, totalMs: 2)
    }
    var rewording = ""
    func reword(_ question: String) throws -> String { rewording }
    var loadMs: Double { 0 }
    func ensureReady() throws -> Double { 0 }
    func prepare(_ elements: [ModelElement]) throws -> Double { 0 }
    func decide(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision { ModelDecision(index: nil, p: 0) }
    func ground(image: URL, target: String) throws -> GroundPoint { throw SkyfallError("no picture") }
    var canSee = false, world = 0.0
    func isAboutTheWorld(_ state: String) throws -> Double { world }
    func look(_ question: String, at picture: Data, progress: ReplyProgress?) throws -> AnswerResult {
        AnswerResult(text: "Avril", firstTokenMs: 1, totalMs: 2)
    }
    var spots: [String: CGRect] = [:]
    func spot(_ thing: String, in picture: Data) throws -> CGRect? { spots[thing] }
}

private func element(_ label: String, role: String = "AXButton") -> Element {
    Element(id: "a", role: role, label: label, x: 600, y: 400, width: 80, height: 24, enabled: true)
}

private func step(
    _ task: String, _ model: Chooser, _ elements: [Element], app: String = "com.apple.Notes", see: (() throws -> Eyes.Seen)? = nil
) throws -> Decision {
    var timings = Timings()
    var args = ActArgs(
        task: task, treeFile: nil, image: nil, threshold: 0.9, noVision: true, shortlist: nil,
        model: URL(fileURLWithPath: "/usr/bin/true"), litertLib: nil, dispatchDir: nil
    )
    args.seeWindow = see
    args.maySee = { true }
    return try choiceStage(
        args, elements: elements, frontApp: FrontAppInfo(name: "App", bundleId: app), keymap: try? Keymap.load(), model: model,
        note: nil, timings: &timings, totalStarted: .now()
    )
}

@Suite struct ChoiceTests {
    @Test("What only shows is pointed at, and what is not there is said")
    func seenInPicture() throws {
        let model = Chooser(nil)
        (model.canSee, model.spots) = (true, ["le chat": CGRect(x: 0.5, y: 0.25, width: 0.1, height: 0.2)])
        let window = Eyes.Seen(picture: Data(), frame: CGRect(x: 100, y: 50, width: 1000, height: 400))
        let shown = try step("où est le chat ?", model, [], see: { window }).actions
        guard case .point(nil, let x, let y, "chat")? = shown.first else { Issue.record("the cat shows in the picture, not \(shown)"); return }
        #expect((x, y) == (650, 190))
        if case .ask? = try step("où est le chien ?", model, [], see: { window }).actions.first {} else { Issue.record("there is no dog") }
    }

    @Test("A chart that could not be looked at is said, never searched on the web")
    func pictureNotSeen() throws {
        let model = Chooser(nil)
        (model.canAnswer, model.canSee, model.asksToKnow, model.holds, model.world) = (true, true, 0.9, 0.1, 0.9)
        func said(_ see: @escaping () throws -> Eyes.Seen) throws -> String? {
            guard case .answer(let text)? = try step("c'est quel mois le meilleur sur ce graphique ?", model, [], see: see).actions.first else { return nil }
            return text
        }
        #expect(try said { Eyes.Seen(picture: Data(), frame: .zero) } == "Avril")
        #expect(try said { throw SkyfallError("no window") } == Eyes.couldNotLook)
        // About the world, whatever the window shows.
        if case .openURL? = try step("quelle est la capitale de l'Australie ?", model, [], see: { throw SkyfallError("no window") }).actions.first {} else {
            Issue.record("a question about the world goes to the web")
        }
    }

    @Test func clicksWhatIsChosen() throws {
        let decision = try step("je veux répondre", Chooser("'Répondre'"), [element("Archiver"), element("Répondre")])
        guard case .click(let picked, _, _)? = decision.actions.first else { Issue.record("no click"); return }
        #expect(picked.label == "Répondre")
        #expect(!decision.needsConfirmation)
    }

    @Test func saysWhichAppIsNotThere() throws {
        let decision = try step("Ouvre Zorblax", Chooser("another app"), [element("Archiver")])
        guard case .answer(let text)? = decision.actions.first else {
            Issue.record("no answer"); return
        }
        #expect(text == "Je ne trouve pas Zorblax sur ce Mac.")
    }

    @Test func aRiskyChoiceWaitsForAYes() throws {
        for label in ["Supprimer", "Bloquer ma carte", "Partager ma position", "Accepter l\u{2019}invitation", "Partager mon écran", "Donner le contrôle"] {
            #expect(try step("fais-le", Chooser(label), [element(label)]).needsConfirmation, "\(label)")
        }
        #expect(try step("on peut quitter", Chooser("quit this app"), []).needsConfirmation)
    }

    @Test("Quitting is offered only to a request that speaks of it")
    func quitsOnlyWhenAsked() throws {
        for task in ["je m'en vais", "jette-le"] {
            guard case .ask? = try step(task, Chooser("quit this app"), []).actions.first else { Issue.record("\(task)"); return }
        }
    }

    @Test("A guess leaves the screen for a search only when d1 thinks of the web, or after a yes")
    func leavesTheScreen() throws {
        // LFM3 takes "des trains" for a search each time.
        func said(kind: String?, place: Int?) throws -> Decision {
            let model = Chooser(nil)
            (model.canAnswer, model.kind, model.place, model.rewording) = (true, kind, place, "CHERCHER trains Quimper | internet.")
            return try step("des trains pour Quimper", model, [element("Rechercher"), element("Aide")])
        }
        let web = try said(kind: nil, place: 1), unsure = try said(kind: nil, place: nil), here = try said(kind: "Click", place: 0)
        guard case .openURL? = web.actions.first, case .openURL? = unsure.actions.first else { Issue.record("no search"); return }
        #expect(!web.needsConfirmation && unsure.needsConfirmation)
        if case .openURL? = here.actions.first { Issue.record("left the page") }
    }

    @Test("A shortcut gives way to a button when the request is for one")
    func aButtonBeforeAShortcut() throws {
        let model = Chooser("hide this app"), buttons = [element("Supprimer"), element("Archiver")]
        guard case .press? = try step("débarrasse-m'en", model, buttons).actions.first else { Issue.record("no key"); return }
        model.kind = "Click"
        model.offered = []
        _ = try step("débarrasse-m'en", model, buttons)
        #expect(model.offered.allSatisfy { !$0.contains("shortcut") } && model.offered.contains { $0.contains("Supprimer") })
    }

    @Test func doubtAsksInsteadOfActing() throws {
        let doubt = try step("fais-le", Chooser("Répondre", p: 0.4), [element("Répondre")])
        guard case .ask(let question)? = doubt.actions.first else { Issue.record("acted in doubt"); return }
        #expect(question.contains("Répondre"))
        for model in [Chooser(nil), Chooser("Répondre", p: 0.1), Chooser("scroll down", p: 0.4), Chooser("undo", p: 0.4)] {
            guard case .ask? = try step("fais-le", model, [element("Répondre")]).actions.first else { Issue.record("acted"); return }
        }
    }

    @Test func pressesAndScrolls() throws {
        guard case .press(let combo)? = try step("mets ça en gras", Chooser("bold"), []).actions.first else { Issue.record("no key"); return }
        #expect(combo == KeyCombo(machine: "cmd+b"))
        guard case .scroll(.down, _, _)? = try step("la suite", Chooser("scroll down"), []).actions.first else { Issue.record("no scroll"); return }
    }

    @Test func offersWhatTheAppHas() throws {
        let inNotes = Chooser(nil), inSafari = Chooser(nil), forMenu = Chooser(nil)
        let elements = [element("Édition", role: "AXMenuBarItem"), element("Répondre")]
        _ = try step("fais-le", inNotes, elements)
        _ = try step("fais-le", inSafari, elements, app: "com.apple.Safari")
        _ = try step("ouvre le menu Édition", forMenu, elements)
        #expect(inNotes.offered.contains { $0.contains("bold") } && !inNotes.offered.contains { $0.contains("new tab") })
        #expect(inSafari.offered.contains { $0.contains("new tab") } && !inSafari.offered.contains { $0.contains("bold") })
        #expect(!inNotes.offered.contains { $0.contains("Édition") } && forMenu.offered.contains { $0.contains("Édition") })
        for choice in choices("", elements: [], frontApp: FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari"), keymap: try? Keymap.load()) {
            if case .press(let keys) = choice.choice { #expect(KeyCombo(machine: keys)?.isPressable == true, "\(keys)") }
        }
    }

    @Test func typesWithoutAskingTheModel() throws {
        let model = Chooser("New note")
        let decision = try step(
            "écris rappeler le plombier", model, [element("Rechercher", role: "AXSearchField"), element("Corps", role: "AXTextArea")]
        )
        guard case .type(let text, let field)? = decision.actions.first else { Issue.record("no typing"); return }
        #expect(text == "rappeler le plombier" && field?.label == "Corps")
        #expect(model.offered.isEmpty)
        #expect(French.typed("ajoute à la suite : à demain") == "à demain")
        #expect(French.typed("ajoute un rappel : pain") == nil)
    }

    @Test func answersAQuestionFromThePage() throws {
        func ask(_ model: Chooser) throws -> PlannedAction? {
            try step("c'est quand la date limite ?", model, [element("Répondre au plus tard le 9 janvier", role: "AXStaticText")]).actions.first
        }
        func asker(_ wanted: String? = nil, p: Double = 0.9) -> Chooser {
            let model = Chooser(wanted, p: p)
            (model.canAnswer, model.asksToKnow) = (true, 0.9)
            return model
        }
        let model = asker()
        guard case .answer(let text)? = try ask(model) else { Issue.record("no answer"); return }
        #expect(text == "Le 9 janvier." && model.page?.contains("9 janvier") == true && model.offered.isEmpty)

        // Not on the page: said, and LFM3 is not given the chance to invent.
        let missing = asker()
        missing.holds = 0.1
        guard case .answer(let unseen)? = try ask(missing) else { Issue.record("no answer"); return }
        #expect(unseen == "Je ne le vois pas à l\u{2019}écran." && missing.page == nil)

        // Not on the page, but a control leads there.
        let elsewhere = asker("Répondre")
        elsewhere.holds = 0.1
        guard case .click? = try ask(elsewhere) else { Issue.record("no click"); return }

        // A command is never answered.
        let command = asker("Répondre")
        command.asksToKnow = 0.1
        guard case .click? = try ask(command) else { Issue.record("answered a command"); return }
        #expect(command.page == nil)
    }

    @Test func readsAPageAsLinesAndRows() {
        func text(_ label: String, x: Double, y: Double) -> WindowItem {
            .control(Element(id: "a", role: "AXStaticText", label: label, x: x, y: y, width: 80, height: 20, enabled: true))
        }
        let items = [
            text("Lundi", x: 10, y: 100), text("9 h", x: 100, y: 100), text("Mardi", x: 10, y: 130), text("14 h", x: 100, y: 130),
            .control(element("Tarifs", role: "AXHeading")), .control(element("Fichier", role: "AXMenuBarItem")),
            .control(element("Réserver")), .text("Une longue phrase"), .text("Une longue phrase, en entier"),
        ]
        #expect(pageText(items) == "Lundi | 9 h\nMardi | 14 h\n# Tarifs\n- Réserver\nUne longue phrase, en entier")
    }

    @Test func readsAStreamedReply() {
        #expect(streamedText(#"data: {"choices":[{"delta":{"content":"Bon"}}]}"#) == "Bon")
        for line in ["", "data: [DONE]", #"data: {"choices":[{"delta":{"content":null}}]}"#] { #expect(streamedText(line) == nil) }
        #expect(withoutMarkdown("**9 janvier**") == "9 janvier")
        #expect(notOnScreen("What does it cost per month?").contains("this screen"))
    }

    @Test func whereSomethingIsGetsShownNotClicked() throws {
        let shown = try step("où est la poubelle ?", Chooser("Corbeille"), [element("Archiver"), element("Corbeille")])
        guard case .point(let found, _, _, _)? = shown.actions.first else { Issue.record("not shown"); return }
        #expect(found?.label == "Corbeille")
        for model in [Chooser(nil), Chooser("Corbeille", p: 0.4)] {
            guard case .ask? = try step("où est le panier ?", model, [element("Corbeille")]).actions.first else {
                Issue.record("shown in doubt"); return
            }
        }
    }

    @Test func theSearchBoxIsKnownByWhatPeopleCallIt() {
        let page = [
            element("Adresse et recherche", role: "AXTextField"), element("Rechercher", role: "AXComboBox"), element("Rechercher"),
        ]
        guard case .point(let found, _, _, _)? = guidancePlan(target: "barre de recherche", elements: page, highlight: false)?.steps.first
        else { Issue.record("not found"); return }
        #expect(found?.role == "AXComboBox")
        #expect(asksWhere("Où est la barre de recherche ?") && !asksWhere("clique sur la barre de recherche"))
        #expect(asksWhere("Montre-moi où c'est le menu Apple"))
    }

    @Test func aFrenchSearchBoxIsOne() {
        #expect(FocusedField(role: "AXComboBox", label: "Rechercher avec DuckDuckGo", inPage: true).isSearchOrAddress)
        #expect(!FocusedField(role: "AXTextArea", label: "Votre message", inPage: true).isSearchOrAddress)
    }

    @Test func questionsAreKnownWithoutTheirMark() {
        for text in ["Qui s'occupe des tables", "combien de temps ça se garde", "est-ce que c'est fini"] { #expect(French.asks(text), "\(text)") }
        for text in ["Qui s'occupe des tables ?", "Ouvre Notes", "Quitte Safari maintenant"] { #expect(!French.asks(text), "\(text)") }
        #expect(withoutMarkdown("Donc samedi.</think>Samedi 6 juin.") == "Samedi 6 juin.")
    }

    @Test func aSummaryLeavesOutTheButtons() {
        let items: [WindowItem] = [.control(element("Réduire")), .text("Compte rendu"), .control(element("6 juin", role: "AXStaticText"))]
        #expect(pageText(items, controls: false) == "Compte rendu\n6 juin")
        // The name of the field is how its text begins.
        #expect(pageText([.control(element("Compte rendu", role: "AXTextArea")), .text("Compte rendu\nLa fête")]) == "Compte rendu\nLa fête")
    }

    @Test func labelsThatOnlySoundRisky() {
        for label in ["Exporter au format PDF…", "Comment supprimer mon compte ?"] {
            #expect(!needsConfirmationAction(task: "", action: .click(element: element(label), x: 0, y: 0), frontAppName: "Notes"), "\(label)")
        }
        #expect(reachesOthers(element("Terminer"), app: "FaceTime") && !reachesOthers(element("Terminer"), app: "Notes"))
        #expect(reachesOthers(element("Accepter"), app: "Calendrier") && !reachesOthers(element("Accepter"), app: "Safari"))
    }

    /// d1 stands in only where the usual model is missing.
    @Test func findsD1OnlyWithoutTheUsualModel() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("llama"), withIntermediateDirectories: true)
        let usual = folder.appendingPathComponent(LITERT_MODEL_FILENAME)
        let files = FileManager.default
        files.createFile(atPath: folder.appendingPathComponent("d1-x.gguf").path, contents: Data())
        #expect(D1Model.files(besides: usual) == nil)
        files.createFile(
            atPath: folder.appendingPathComponent("llama/llama-server").path, contents: Data(), attributes: [.posixPermissions: 0o755]
        )
        #expect(D1Model.files(besides: usual)?.model.lastPathComponent == "d1-x.gguf")
        files.createFile(atPath: usual.path, contents: Data())
        #expect(D1Model.files(besides: usual) == nil)
    }
}
