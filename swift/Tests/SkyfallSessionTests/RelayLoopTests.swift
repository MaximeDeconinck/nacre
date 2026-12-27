import Foundation
import Testing
@testable import SkyfallCore
@testable import SkyfallSession

@Suite struct RelayLoopTests {
    private final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var all: [String] = []
        func add(_ text: String) { lock.withLock { all.append(text) } }
        var values: [String] { lock.withLock { all } }
    }

    private func harness(_ seen: Seen, page: String) throws -> LiveHarness {
        let elements = [
            Element(id: "1", role: "AXTextArea", label: "Corps", x: 100, y: 180, width: 80, height: 200, enabled: true),
            Element(id: "2", role: "AXButton", label: "Archiver", x: 100, y: 400, width: 80, height: 20, enabled: true),
            Element(id: "3", role: "AXButton", label: "Actualiser", x: 100, y: 440, width: 80, height: 20, enabled: true),
        ]
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("skyfall-relay-\(UUID().uuidString).txt")
        try elements.map { "\($0.role)|\($0.label)|\($0.x)|\($0.y)|\($0.width)|\($0.height)" }
            .joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        let harness = LiveHarness(tree: url, elements: elements, appName: "Mail", model: FakeModel())
        harness.driver.frontAppOverride = FrontAppInfo(name: "Mail", bundleId: "com.apple.mail", title: "Votre table")
        harness.driver.pageTextOverride = page
        harness.driver.confirmationTimeoutMs = 400
        harness.driver.fieldWaitMs = 1_000
        harness.driver.liveURLOpener = { url, _ in seen.add(url.absoluteString); return true }
        harness.driver.clipboardOverride = { seen.add("copied " + $0) }
        harness.enableLive()
        return harness
    }

    @Test("What a mail says is opened in another app")
    func address() async throws {
        let seen = Seen(), harness = try harness(seen, page: "Rendez-vous au 18 rue des Tanneurs, 44000 Nantes\nTél. 02 61 91 14 27")
        harness.driver.submitRequest("prends l'adresse dans ce mail et ouvre-la dans Plans")
        try await harness.collector.waitUntil(timeout: 15) { $0.lastResponse() != nil }
        #expect(seen.values == ["maps://?q=18%20rue%20des%20Tanneurs%2C%2044000%20Nantes"])
    }

    @Test("What was copied stays copied, and the next part goes on")
    func copyThenGoOn() async throws {
        let seen = Seen(), harness = try harness(seen, page: "Tél. 02 61 91 14 27")
        harness.driver.submitRequest("copie le numéro de téléphone puis clique sur Archiver")
        try await harness.collector.waitUntil(timeout: 15) { $0.lastResponse() != nil }
        #expect(seen.values == ["copied 02 61 91 14 27"])
        #expect(harness.poster.events.contains("mouseDown 140,410"))
    }

    @Test("A call waits for a yes")
    func call() async throws {
        let seen = Seen(), harness = try harness(seen, page: "Tél. 02 61 91 14 27")
        harness.driver.submitRequest("prends le numéro de téléphone dans ce mail et appelle-le")
        try await harness.collector.waitUntil(timeout: 15) { $0.contains { if case .confirmRequest = $0 { true } else { false } } }
        #expect(seen.values.isEmpty)
    }

    @Test("What is not on the page is said, and nothing is done")
    func missing() async throws {
        let seen = Seen(), harness = try harness(seen, page: "Bonjour, à demain")
        harness.driver.submitRequest("prends l'adresse dans ce mail et ouvre-la dans Plans")
        try await harness.collector.waitUntil(timeout: 15) { $0.lastResponse() != nil }
        #expect(seen.values.isEmpty)
        #expect(harness.poster.events.isEmpty)
    }

    @Test("Two orders are carried out one after the other")
    func chain() async throws {
        let seen = Seen(), harness = try harness(seen, page: "")
        harness.driver.submitRequest("clique sur Archiver puis clique sur Actualiser")
        try await harness.collector.waitUntil(timeout: 15) { $0.lastResponse() != nil }
        #expect(harness.poster.events.filter { $0.hasPrefix("mouseDown") } == ["mouseDown 140,410", "mouseDown 140,450"])
    }

    @Test("A standing order is kept once it was asked for, and nothing is clicked")
    func standingOrder() async throws {
        let name = "survole-loop-tests", defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let harness = try harness(Seen(), page: "")
        harness.driver.standingOrders = StandingOrderStore(defaults)
        harness.driver.submitRequest("signe toujours Max")
        try await harness.collector.waitUntil(timeout: 15) { $0.lastResponse() != nil }
        #expect(StandingOrderStore(defaults).orders.all == ["Signe toujours Max"])
        #expect(harness.poster.events.isEmpty)
    }

    @Test("A lesson shows each step, waits for the person, and does nothing itself")
    func lesson() async throws {
        let harness = try harness(Seen(), page: "")
        harness.driver.submitRequest("apprends-moi à cliquer sur Archiver puis cliquer sur Actualiser")
        func shown(_ words: String) -> @Sendable ([SessionEvent]) -> Bool {
            { $0.contains { if case .statusText(let text) = $0 { text.contains(words) } else { false } } }
        }
        try await harness.collector.waitUntil(timeout: 10, shown("Clique sur « Archiver »"))
        // Somewhere else first: that is not the step.
        harness.tap.fire(TapEvent(type: .leftMouseUp, location: CGPoint(x: 600, y: 600)))
        try await Task.sleep(for: .milliseconds(200))
        #expect(harness.collector.all.lastResponse() == nil)
        harness.tap.fire(TapEvent(type: .leftMouseDown, location: CGPoint(x: 140, y: 410)))
        harness.tap.fire(TapEvent(type: .leftMouseUp, location: CGPoint(x: 140, y: 410)))
        try await harness.collector.waitUntil(timeout: 10, shown("Clique sur « Actualiser »"))
        harness.tap.fire(TapEvent(type: .leftMouseUp, location: CGPoint(x: 140, y: 450)))
        try await harness.collector.waitUntil(timeout: 10) { $0.lastResponse() != nil }
        #expect(harness.poster.events.isEmpty)
    }

    @Test("An app opens while the person still speaks, once")
    func early() async throws {
        let seen = Seen(), harness = try harness(seen, page: "")
        harness.driver.liveAppOpener = { seen.add($0.name); return LiveOpenedApp(ok: true, pid: 1) }
        harness.driver.handleDecodedPartial("ouvre Safari", decodeMs: 1, started: 0)
        harness.driver.handleDecodedPartial("ouvre Safari et Mail", decodeMs: 1, started: 1)
        try await Task.sleep(for: .milliseconds(100))
        #expect(seen.values.isEmpty)
        for (at, words) in ["ouvre Safari et va", "ouvre Safari et va sur le site", "ouvre Safari et va sur le site du Monde"].enumerated() {
            harness.driver.handleDecodedPartial(words, decodeMs: 1, started: Double(at + 2))
        }
        try await Task.sleep(for: .milliseconds(200))
        #expect(seen.values == ["Safari"])
    }

    @Test("A search opens while the person still speaks, and only once")
    func earlySearch() async throws {
        let seen = Seen(), harness = try harness(seen, page: "")
        for (at, words) in ["cherche des recettes sur Google", "cherche des recettes sur Google puis clique", "cherche des recettes sur Google puis clique sur"].enumerated() {
            harness.driver.handleDecodedPartial(words, decodeMs: 1, started: Double(at))
        }
        #expect(seen.values == ["https://www.google.com/search?q=des%20recettes"] || seen.values == ["https://www.google.com/search?q=recettes"])
        harness.driver.routeFinal("cherche des recettes sur Google puis clique sur Archiver")
        try await harness.collector.waitUntil(timeout: 15) { $0.lastResponse() != nil }
        #expect(seen.values.count == 1)
        #expect(harness.poster.events.filter { $0.hasPrefix("mouseDown") } == ["mouseDown 140,410"])
    }

    @Test("A click is made while the person still speaks, and not again")
    func earlyClick() async throws {
        let harness = try harness(Seen(), page: "")
        for (at, words) in ["clique sur Archiver puis clique", "clique sur Archiver puis clique sur"].enumerated() {
            harness.driver.handleDecodedPartial(words, decodeMs: 1, started: Double(at))
        }
        try await harness.collector.waitUntil(timeout: 10) { $0.lastResponse() != nil }
        #expect(harness.poster.events.filter { $0.hasPrefix("mouseDown") } == ["mouseDown 140,410"])
        harness.driver.routeFinal("clique sur Archiver puis clique sur Actualiser")
        try await Task.sleep(for: .milliseconds(1_500))
        #expect(harness.poster.events.filter { $0.hasPrefix("mouseDown") } == ["mouseDown 140,410", "mouseDown 140,450"])
    }

    @Test("Something risky or unfinished does not start early")
    func notEarly() async throws {
        let seen = Seen(), harness = try harness(seen, page: "")
        for words in ["supprime le message puis clique sur", "clique sur Archiver"] {
            harness.driver.handleDecodedPartial(words, decodeMs: 1, started: 0)
            harness.driver.handleDecodedPartial(words, decodeMs: 1, started: 1)
        }
        try await Task.sleep(for: .milliseconds(300))
        #expect(harness.poster.events.isEmpty && seen.values.isEmpty)
    }

    @Test("A drawing changes nothing in the app")
    func drawing() async throws {
        let harness = try harness(Seen(), page: "")
        harness.driver.submitRequest("entoure Archiver")
        try await harness.collector.waitUntil(timeout: 15) { $0.lastResponse() != nil }
        let marks = harness.collector.all.compactMap { if case .proposedAction(let action) = $0, action.kind == .annotate { action.marks } else { nil } }.last
        #expect(marks == [ScreenMark(.circle, x: 100, y: 400, width: 80, height: 20)])
        #expect(harness.poster.events.isEmpty)
    }

    @Test("The search engine the person wants is used, unless they name another")
    func ownEngine() async throws {
        let name = "survole-loop-engine", defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        _ = StandingOrderStore(defaults).apply(.add("Utilise Ecosia pour les recherches"))
        for (request, start) in [("cherche des recettes de gratin sur internet", "https://www.ecosia.org/search?q="), ("cherche des recettes de gratin sur Google", "https://www.google.com/search?q=")] {
            let seen = Seen(), harness = try harness(seen, page: "")
            harness.driver.standingOrders = StandingOrderStore(defaults)
            harness.driver.submitRequest(request)
            try await harness.collector.waitUntil(timeout: 15) { $0.lastResponse() != nil }
            #expect(seen.values.first?.hasPrefix(start) == true, "\(seen.values)")
        }
    }

    @Test("An app that runs under a translated name is still the one that was opened")
    func translatedName() async throws {
        let harness = try harness(Seen(), page: "")
        harness.driver.liveAppOpener = { [front = harness.front] _ in
            front.set(pid: 77, name: "Calculatrice")
            return LiveOpenedApp(ok: true, pid: 77)
        }
        harness.driver.submitRequest("ouvre la calculette puis appuie sur Entrée")
        try await harness.collector.waitUntil(timeout: 15) { $0.lastResponse() != nil }
        #expect(harness.collector.all.lastResponse() == .completed)
        #expect(!harness.poster.events.isEmpty)
    }

    /// Sees a trip in every request, and nothing else.
    private final class Planner: ChoosingModel, @unchecked Sendable {
        var name: String { "planner" }
        var loadMs: Double { 1 }
        func ensureReady() throws -> Double { 0 }
        func prepare(_ elements: [ModelElement]) throws -> Double { 0 }
        func decide(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision { ModelDecision(index: nil, p: 0) }
        func ground(image: URL, target: String) throws -> GroundPoint { throw SkyfallError("no picture") }
        func choose(_ question: String, about state: String, options: [String], none: String) throws -> (index: Int?, p: Double) { (nil, 0) }
        func sure(_ questions: [String], about state: String) throws -> [Double] {
            questions == Project.gate ? questions.map { _ in 0.9 } : questions == Project.helps ? [0, 0.9, 0] : questions.map { _ in 0 }
        }
        func answer(_ question: String, from page: String, progress: ReplyProgress?) throws -> AnswerResult { throw SkyfallError("no") }
    }

    @Test("A plan does nothing until the person agrees, and nothing at all after a no", arguments: [true, false])
    func plan(agreed: Bool) async throws {
        let seen = Seen(), harness = try harness(seen, page: "")
        harness.driver.modelOverride = Planner()
        harness.driver.submitRequest("organise mon week-end à Lille")
        try await harness.collector.waitUntil(timeout: 15) { $0.lastResponse() != nil }
        #expect(seen.values.isEmpty && harness.poster.events.isEmpty)
        #expect(harness.driver.answerQuestion(yes: agreed))
        for _ in 0..<80 where seen.values.count < 2 { try await Task.sleep(for: .milliseconds(agreed ? 100 : 40)) }
        #expect(seen.values.count == (agreed ? 2 : 0), "\(seen.values)")
        #expect(seen.values.contains("maps://?q=Lille") == agreed)
    }

    /// Finds the command that holds `wanted`, `sureness` sure.
    private final class MenuReader: ChoosingModel, @unchecked Sendable {
        let wanted: String, sureness: Double
        init(_ wanted: String, _ sureness: Double) { (self.wanted, self.sureness) = (wanted, sureness) }
        var name: String { "menus" }
        var loadMs: Double { 1 }
        func ensureReady() throws -> Double { 0 }
        func prepare(_ elements: [ModelElement]) throws -> Double { 0 }
        func decide(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision { ModelDecision(index: nil, p: 0) }
        func ground(image: URL, target: String) throws -> GroundPoint { throw SkyfallError("no picture") }
        func choose(_ question: String, about state: String, options: [String], none: String) throws -> (index: Int?, p: Double) {
            (options.firstIndex { $0.hasPrefix("Menu command") && $0.contains(wanted) }, sureness)
        }
        func sure(_ questions: [String], about state: String) throws -> [Double] {
            questions.map { $0.contains("something else") ? 1 - sureness : $0.contains(wanted) ? sureness : 0 }
        }
        func answer(_ question: String, from page: String, progress: ReplyProgress?) throws -> AnswerResult { throw SkyfallError("no") }
    }

    private func menuHarness(_ wanted: String, _ sureness: Double) throws -> LiveHarness {
        let harness = try harness(Seen(), page: "")
        harness.driver.modelOverride = MenuReader(wanted, sureness)
        harness.driver.menuCommandsProvider = { _ in
            [["Présentation", "Carte des vents"], ["Présentation", "Celsius"], ["Fichier", "Supprimer le lieu"]].map { path in
                var element = Element(id: "?", role: "AXMenuItem", label: path[1], x: 300, y: 0, width: 60, height: 20, enabled: true)
                element.menu = [path[0]]
                return element
            }
        }
        return harness
    }

    @Test("A menu command is found by what it does")
    func menuByMeaning() async throws {
        let harness = try menuHarness("Carte des vents", 0.95)
        harness.driver.submitRequest("fais voir d'où souffle le mistral")
        try await harness.collector.waitUntil(timeout: 15) { $0.contains { if case .proposedAction(let action) = $0 { action.kind == .click } else { false } } }
        let found = harness.collector.all.compactMap { if case .proposedAction(let action) = $0 { action } else { nil } }.last
        #expect(found?.label?.contains("Carte des vents") == true && found?.needsConfirmation == false, "\(String(describing: found))")
    }

    @Test("One that deletes waits for a yes when nobody said its name")
    func riskyMenu() async throws {
        let harness = try menuHarness("Supprimer le lieu", 0.95)
        harness.driver.submitRequest("cette ville ne m'intéresse plus du tout")
        try await harness.collector.waitUntil(timeout: 15) { $0.contains { if case .confirmRequest = $0 { true } else { false } } }
    }

    @Test("In doubt the command is asked about, and a yes chooses it")
    func doubtfulMenu() async throws {
        let harness = try menuHarness("Carte des vents", 0.68)
        harness.driver.submitRequest("fais voir d'où souffle le mistral")
        try await harness.collector.waitUntil(timeout: 15) { $0.lastResponse() != nil }
        func last() -> ProposedAction? { harness.collector.all.compactMap { if case .proposedAction(let action) = $0 { action } else { nil } }.last }
        #expect(last()?.question?.contains("Présentation › Carte des vents") == true, "\(String(describing: last()))")
        #expect(harness.driver.answerQuestion(yes: true))
        for _ in 0..<50 where last()?.kind != .click { try await Task.sleep(for: .milliseconds(100)) }
        #expect(last()?.label?.contains("Carte des vents") == true, "\(String(describing: last()))")
    }
}
