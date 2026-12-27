import Foundation

// ---------------------------------------------------------------------------
// D1Model: Liquid's d1 as the model
//
// d1 writes no text. It scores the options it is given in one pass, says how
// sure it is, and points at things in a picture. So it takes its own way
// through the cascade (`choiceStage`), and what needs words of its own (an
// answer about the page) is another model's work.
//
// Where LFM3 lies next to it, that one writes the answers (`Writer`).
// ---------------------------------------------------------------------------

/// A model that picks one of the options it is given.
public protocol ChoosingModel: Model {
    /// The best option and how sure the model is; nil when none fits.
    func choose(_ question: String, about state: String, options: [String], none: String) throws -> (index: Int?, p: Double)
    /// How likely each option is, and none of them.
    func rank(_ question: String, about state: String, options: [String], none: String) throws -> (options: [Double], none: Double)
    /// Several such questions about one thing, asked in one go.
    func ranks(_ questions: [(ask: String, options: [String], none: String)], about state: String) throws -> [(options: [Double], none: Double)]
    /// See OpenTabs.swift.
    func columns(for things: String?, _ first: String, _ second: String) throws -> [String]
    func details(_ columns: [String], of page: String) throws -> String?
    /// A few words from LFM3, as the examples show.
    func write(_ said: String, system: String, examples: [(String, String)], most: Int, schema: JSONValue?) throws -> String?
    /// Who made a bill or a quote, see Pile.swift.
    func issuer(of paper: String) throws -> String?
    /// True when `answer` works: something here can write.
    var canAnswer: Bool { get }
    /// How sure it is that the person wants to be told something, and that it
    /// is what the whole page is about.
    func wantsToKnow(_ state: String) throws -> (something: Double, summary: Double)
    /// How sure it is that the page holds the answer.
    func holdsAnswer(_ page: String, to question: String) throws -> Double
    /// How sure it is that the question is about the world and not about what
    /// is in front of the person.
    func isAboutTheWorld(_ state: String) throws -> Double
    /// How sure it is that the person only talks to the assistant, and that
    /// they ask what they did earlier.
    func isSmallTalk(_ said: String) throws -> (talk: Double, past: Double)
    /// Answers such words, without the page.
    func chat(_ said: String, progress: ReplyProgress?) throws -> AnswerResult
    /// Tells the person what the history says they did.
    func recall(_ question: String, facts: String) throws -> AnswerResult
    /// The text a message is to have, written from what the person said.
    func compose(_ task: FieldTask) throws -> String?
    /// What a request to take something means, in the words of the page.
    func extract(_ said: String, from page: String) throws -> String?
    /// The name of "ce restaurant", as the page writes it.
    func nameOf(_ thing: String, on page: String) throws -> String?
    /// How sure it is of each, asked in one go.
    func sure(_ questions: [String], about state: String) throws -> [Double]
    /// A few sentences about the page.
    func summarize(_ page: String) throws -> String?
    /// What there is to do or bring for a goal, a line each.
    func things(for goal: String) throws -> String?
    func searchWords(for goal: String) throws -> String?
    /// Words that are likely written in a paper, see FileFinder.swift.
    func wordsIn(paper: String) throws -> [String]
    func relay(_ request: String, freely: Bool, page: () -> String) throws -> Relay?
    func find(_ what: Relay.What, said: String, on page: String) throws -> String?
    /// The request as a command in LFM3's words, see `Reword`.
    func reword(_ question: String) throws -> String
    /// A sentence without its mistakes, see `Proofread`.
    func proofread(_ sentence: String) throws -> String?
    /// Answers a question from the text of the window.
    func answer(_ question: String, from page: String, progress: ReplyProgress?) throws -> AnswerResult
    /// `after`: the question these words go on from, with its answer.
    func answer(_ question: String, from page: String, after last: Exchange?, progress: ReplyProgress?) throws -> AnswerResult
    /// True when `look` works.
    var canSee: Bool { get }
    /// Answers a question from a picture of the window.
    func look(_ question: String, at picture: Data, progress: ReplyProgress?) throws -> AnswerResult
    /// Where a thing is in a picture, 0...1 from its left and top; nil when it
    /// is not there. No size: only its middle is known.
    func spot(_ thing: String, in picture: Data) throws -> CGRect?
    /// How sure it is that a picture is the one somebody asks for.
    func shows(_ said: String, in picture: Data) throws -> Double
    /// A file name for what a file holds; nil when it cannot tell.
    func name(for paper: Paper) throws -> String?
    /// See PageTable.swift.
    func table(_ request: String, from page: String) throws -> PictureText.Table?
    /// What a paper says for the fields of a form, see PaperForm.swift.
    func fill(_ labels: [String], from text: String) throws -> [(label: String, value: String)]
    /// The same, done as it was for one document. See Shown.swift.
    func fill(_ labels: [String], from text: String, like shown: (text: String, values: [(label: String, value: String)])) throws -> [(label: String, value: String)]
    /// See Pilot.swift.
    func pilot(_ state: String, options: [String], things: [String]) throws -> Pilot.Answer
    /// The words of the request that go into this field.
    func wording(_ goal: String, field: String) throws -> String?
}

extension ChoosingModel {
    public var canAnswer: Bool { false }
    public var canSee: Bool { false }
    public func look(_ question: String, at picture: Data, progress: ReplyProgress?) throws -> AnswerResult {
        throw SkyfallError("\(name) cannot see")
    }
    public func spot(_ thing: String, in picture: Data) throws -> CGRect? { nil }
    public func shows(_ said: String, in picture: Data) throws -> Double { 0 }
    public func name(for paper: Paper) throws -> String? { nil }
    public func answer(_ question: String, from page: String, after last: Exchange?, progress: ReplyProgress?) throws -> AnswerResult { try answer(question, from: page, progress: progress) }
    public func table(_ request: String, from page: String) throws -> PictureText.Table? { nil }
    public func pilot(_ state: String, options: [String], things: [String]) throws -> Pilot.Answer { throw SkyfallError("\(name) cannot steer") }
    public func wording(_ goal: String, field: String) throws -> String? { nil }
    public func rank(_ question: String, about state: String, options: [String], none: String) throws -> (options: [Double], none: Double) {
        let picked = try choose(question, about: state, options: options, none: none)
        return (options.indices.map { $0 == picked.index ? picked.p : 0 }, picked.index == nil ? picked.p : 0)
    }
    public func ranks(_ questions: [(ask: String, options: [String], none: String)], about state: String) throws -> [(options: [Double], none: Double)] {
        try questions.map { try rank($0.ask, about: state, options: $0.options, none: $0.none) }
    }
    public func issuer(of paper: String) throws -> String? { nil }
    public func columns(for things: String?, _ first: String, _ second: String) throws -> [String] { [] }
    public func details(_ columns: [String], of page: String) throws -> String? { nil }
    public func write(_ said: String, system: String, examples: [(String, String)], most: Int, schema: JSONValue?) throws -> String? { nil }
    public func write(_ said: String, system: String, examples: [(String, String)], most: Int) throws -> String? { try write(said, system: system, examples: examples, most: most, schema: nil) }
    public func wantsToKnow(_ state: String) throws -> (something: Double, summary: Double) { (0, 0) }
    public func holdsAnswer(_ page: String, to question: String) throws -> Double { 1 }
    public func isAboutTheWorld(_ state: String) throws -> Double { 0 }
    public func isSmallTalk(_ said: String) throws -> (talk: Double, past: Double) { (0, 0) }
    public func chat(_ said: String, progress: ReplyProgress?) throws -> AnswerResult {
        throw SkyfallError("small talk is unsupported by \(name)")
    }
    public func reword(_ question: String) throws -> String { "" }
    public func proofread(_ sentence: String) throws -> String? { nil }
    public func compose(_ task: FieldTask) throws -> String? { nil }
    public func extract(_ said: String, from page: String) throws -> String? { nil }
    public func nameOf(_ thing: String, on page: String) throws -> String? { nil }
    public func sure(_ questions: [String], about state: String) throws -> [Double] { questions.map { _ in 0 } }
    public func summarize(_ page: String) throws -> String? { nil }
    public func things(for goal: String) throws -> String? { nil }
    public func searchWords(for goal: String) throws -> String? { nil }
    public func fill(_ labels: [String], from text: String) throws -> [(label: String, value: String)] { [] }
    public func fill(_ labels: [String], from text: String, like shown: (text: String, values: [(label: String, value: String)])) throws -> [(label: String, value: String)] { try fill(labels, from: text) }
    public func wordsIn(paper: String) throws -> [String] { [] }

    /// The steps of a goal the person leaves to Nacre; nil when the request
    /// is one precise thing.
    public func project(_ request: String) throws -> Project? {
        guard Project.mayBe(request) else { return nil }
        let gate = try sure(Project.gate, about: "The user said: \(request)")
        guard gate.reduce(0, +) / Double(gate.count) >= 0.45, gate.min() ?? 0 >= 0.32 else { return nil }
        let helps = try sure(Project.helps, about: "The user's goal: \(request)")
        let things = helps[2] >= 0.35 ? Project.things(try things(for: request) ?? "", for: request) : []
        let steps = Project.steps(request, video: helps[0], goes: helps[1], list: helps[2], things: things, search: try searchWords(for: request).flatMap { Project.kept($0, for: request) })
        return steps.count >= 2 ? Project(steps: steps) : nil
    }

    /// A relay the rules did not see: d1 says whether something on the screen
    /// is to be used elsewhere, and what it is. `freely`: no rule knows the
    /// request, so nothing in it has to name a place, and it may be a chain.
    public func relay(_ request: String, freely: Bool = false, page: () -> String) throws -> Relay? {
        guard freely ? Relay.mayBeAny(request) : Relay.mayTake(request) else { return nil }
        let kinds: [(Relay.What, String)] = [
            (.address, "a postal address or a place"), (.phone, "a phone number"), (.email, "an e-mail address"), (.date, "a date, a time or an appointment"),
            (.amount, "a price or an amount of money"), (.code, "a code, a reference or a tracking number"), (.link, "a web link"), (.name, "the name of a person, a company, a product or a place"),
            (.title, "a title"), (.selection, "the text the user has selected"), (.summary, "a summary of the page"),
        ]
        let said = "The user of a Mac said in \(Tongue.current.name) to a voice assistant: \"\(request)\""
        let shown = page()
        let refersQuestion = "Does the user refer to a piece of information written on the screen, to be used in another app, in a message or in a search?"
        let lacksQuestion = "To do this, must the assistant first read a piece of information (an address, a date, a number, a price, a code, a name, a link) that the user refers to without giving its exact value?"
        let without = try sure([lacksQuestion, "Does the request contain two or more commands for the assistant?"], about: said)
        // Three readings, with the screen and without: they err on different requests.
        if !shown.isEmpty {
            let with = try sure([refersQuestion, "Is the whole request a single command?"], about: said + "\n\nText on the screen:\n" + shown.prefix(3_000))
            // "Appelle l'atelier", with its number on the page.
            if Relay.callsAPlace(request), !Relay.candidates(.phone, in: shown).isEmpty { return Relay.taken(.phone, from: request, use: Tongue.say("appelle-le", "call it")) }
            let doubt = (with[0] + with[1] + without[0]) / 3
            let needed = Relay.needed(request, on: shown)
            if doubt >= (needed != nil ? 0.25 : Relay.leavesOut(request) || Relay.named(kindIn: request) != nil ? 0.38 : freely ? 0.6 : 0.5) || !freely && (with[0] + without[0]) / 2 >= 0.45 {
                let picked = try choose("Which kind of information must be taken from the screen?", about: said, options: kinds.map(\.1), none: "Something else")
                var what = picked.index.map { kinds[$0].0 } ?? .other
                // Nothing was said to be selected: it is a thing the page names.
                if what == .selection, Tongue.current == .english, !English.has(request, "select\\w*|highlight\\w*") { what = .name }
                // A mail goes to an e-mail address, not to a house.
                if what == .address, Relay.destination(request) == .mail, !Relay.candidates(.email, in: shown).isEmpty { what = .email }
                if let own = Relay.named(kindIn: request) { what = own } else if case .site? = Relay.destination(request), [.link, .other, .title].contains(what), Relay.anyThing(in: request) != nil { what = .name } else if let needed, needed != .email || !Relay.leavesOut(request) { what = needed }
                guard !Relay.givesIt(what, request) else { return nil }
                guard Relay.destination(request) == nil else { return Relay.taken(what, from: request) }
                let places: [(String, String?)] = [
                    ("Look the place up on a map", Tongue.say("cherche-la dans Plans", "look it up in Maps")), ("Put it in the calendar", Tongue.say("ajoute-la au calendrier", "add it to my calendar")), ("Make a reminder", Tongue.say("ajoute-la dans Rappels", "add it to Reminders")),
                    ("Write it in a note", Tongue.say("ajoute-la dans Notes", "add it to Notes")), ("Make a phone call", Tongue.say("appelle-le", "call it")), ("Search the web for it", Tongue.say("cherche-le sur Google", "search for it on Google")),
                    ("Send it to someone, or write to someone", nil), ("Copy it", Tongue.say("copie-le", "copy it")),
                ]
                let place = try choose("What should be done with it?", about: said, options: places.map(\.0), none: "Only tell the user what it is")
                guard let index = place.index else { return nil }
                return Relay.taken(what, from: request, use: places[index].1)
            }
        }
        guard freely, without[1] >= 0.5 else { return nil }
        let parts = try cut(request, about: said)
        return parts.count >= 2 ? Relay(parts: parts.map { .step($0) }) : nil
    }

    /// Orders the rules cut, when one of them is about what the screen says:
    /// "n'oublie pas de payer, mets un rappel à la date limite".
    public func relay(insteadOf cut: Relay, _ request: String, page: () -> String) throws -> Relay? {
        guard !cut.takesSomething, Relay.leavesOut(request), let other = try relay(request, freely: true, page: page), other.takesSomething else { return nil }
        return other
    }

    /// Where one command ends and the next begins, asked at every place it could.
    func cut(_ request: String, about said: String) throws -> [String] {
        let places = Relay.joints(request)
        guard !places.isEmpty, places.count <= 6 else { return [request] }
        var parts: [String] = [], start = request.startIndex
        for joint in places {
            let before = request[start..<joint.lowerBound], after = request[joint.upperBound...]
            guard Relay.mayBegin(String(after), after: parts.isEmpty ? String(before) : parts[0]) else { continue }
            let sure = try sure(
                ["Is part 1 a complete command for the assistant?", "Is part 2 a new command for the assistant, apart from part 1?"],
                about: said + "\nThe request cut in two:\nPart 1: \"\(before)\"\nPart 2: \"\(after)\""
            )
            guard (sure[0] + sure[1]) / 2 >= 0.5 else { continue }
            parts.append(String(before))
            start = joint.upperBound
        }
        return parts + [String(request[start...])]
    }

    public func find(_ what: Relay.What, said: String, on page: String) throws -> String? {
        if what == .summary { return try summarize(page) }
        if what == .name, let thing = Relay.anyThing(in: said) {
            return try nameOf(thing, on: page).flatMap { Relay.onScreen($0, in: page) }.flatMap { $0.count <= 80 && !$0.contains("\n") && !Relay.isSaid($0, in: said) ? $0 : nil }
        }
        let found = Relay.candidates(what, in: page)
        if found.count == 1 { return found[0].value }
        if found.count > 1 {
            // LFM3 reads the page as a text: what it says counts when it is one of them.
            var votes = [Double](repeating: 0, count: found.count)
            if let told = try extract(said, from: page) {
                let plain = French.plain(told).joined()
                let hits = found.indices.filter { let one = French.plain(found[$0].value).joined(); return !one.isEmpty && (plain.contains(one) || plain.count >= 3 && one.contains(plain)) }
                if hits.count == 1 { votes[hits[0]] += 1 }
            }
            // With the line before it: "Rendez-vous" stands over its date.
            let lines = page.split(separator: "\n").map(String.init)
            let picked = try choose(
                "Which one does the user mean?", about: "The user of a Mac said in \(Tongue.current.name): \"\(said)\"\nText on the screen:\n\(page.prefix(3_000))",
                options: found.prefix(20).map { one in
                    let before = lines.firstIndex { $0.contains(one.line) }.flatMap { $0 > 0 ? lines[$0 - 1] : nil } ?? ""
                    return "\(one.value) (in: \"\(before.prefix(60)) / \(one.line.prefix(140))\")"
                }, none: "None of these"
            )
            if let index = picked.index { votes[index] += 0.4 + picked.p * 0.5 }
            // And each one asked about by itself, all at once.
            let fits = try sure(
                found.prefix(12).map { "Is \"\($0.value)\" (\"\($0.line.prefix(100))\") exactly the information this request needs?" },
                about: "The user of a Mac said in \(Tongue.current.name): \"\(said)\"\nText on the screen:\n\(page.prefix(3_000))"
            )
            for (index, fit) in fits.enumerated() { votes[index] += fit }
            return votes.indices.max { votes[$0] < votes[$1] }.map { found[$0].value }
        }
        return try extract(said, from: page).flatMap { $0.count <= 200 ? Relay.onScreen($0, in: page) : nil }.flatMap { Relay.looksLike(what, $0) ? $0 : nil }
    }
    public func recall(_ question: String, facts: String) throws -> AnswerResult { throw SkyfallError("the history is unsupported by \(name)") }
    public func answer(_ question: String, from page: String, progress: ReplyProgress?) throws -> AnswerResult {
        throw SkyfallError("answers are unsupported by \(name)")
    }
}

/// How sure d1 has to be that a thing is in the picture: of 24 that were not
/// there it takes one for seen, of 32 that were it misses none.
let SEEN_THRESHOLD = 0.25
/// And that a question needs a sum: 6 of 8 on whole pages, and 5 of 72 plain
/// ones, which only take longer.
let SUM_THRESHOLD = 0.35

public final class D1Model: ChoosingModel, @unchecked Sendable {
    public struct Files: Sendable {
        var server: URL
        var model: URL
        /// Lets it see pictures; without it, it only reads the element list.
        var vision: URL?
        /// LFM3 answers questions about the screen; without it nothing does.
        var writer: URL?
        /// Makes LFM3 faster.
        var draft: URL?
        /// Sees and writes: a small model for questions about pictures.
        var eyes: URL?
        var eyesVision: URL?
    }

    public let name = "d1"
    private let files: Files
    private let lock = NSLock()
    private let server: LlamaServer
    /// Writes what d1 cannot; nil when its file is missing.
    private let writer: Writer?
    /// Loaded at the first question about a picture.
    private let eyes: Writer?
    private var calls = 0
    /// How sure d1 is that the last question it read needs a sum.
    private var sum: (question: String, p: Double)?

    public init(_ files: Files) {
        self.files = files
        server = LlamaServer(
            files.server, model: files.model, context: 16384,
            ["-b", "8192", "-ub", "8192"] + (files.vision.map { ["--mmproj", $0.path] } ?? [])
        )
        writer = files.writer.map { Writer(files.server, model: $0, draft: files.draft) }
        eyes = files.eyesVision.flatMap { vision in files.eyes.map { Writer(files.server, model: $0, draft: nil, vision: vision) } }
    }

    /// d1 and its server in the folder of the usual model, when that one is
    /// not there: `d1-*.gguf`, `mmproj-d1-*.gguf`, `LFM3-*.gguf`,
    /// `draft-LFM3-*.gguf` and `llama/llama-server`.
    public static func files(besides model: URL) -> Files? {
        let manager = FileManager.default
        guard !manager.fileExists(atPath: model.path) else { return nil }
        let folder = model.deletingLastPathComponent()
        let names = ((try? manager.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".gguf") }.sorted()
        // The shared app carries the server; a working copy has it with the models.
        let own = Bundle.main.resourceURL?.appendingPathComponent("llama/llama-server")
        let server = own.flatMap { manager.isExecutableFile(atPath: $0.path) ? $0 : nil } ?? folder.appendingPathComponent("llama/llama-server")
        guard let weights = names.first(where: { $0.hasPrefix("d1-") }), manager.isExecutableFile(atPath: server.path) else { return nil }
        return Files(
            server: server, model: folder.appendingPathComponent(weights),
            vision: names.first { $0.hasPrefix("mmproj-d1-") }.map { folder.appendingPathComponent($0) },
            writer: names.first { $0.hasPrefix("LFM3-") }.map { folder.appendingPathComponent($0) },
            draft: names.first { $0.hasPrefix("draft-LFM3-") }.map { folder.appendingPathComponent($0) },
            eyes: names.first { $0.hasPrefix("vue-") }.map { folder.appendingPathComponent($0) },
            eyesVision: names.first { $0.hasPrefix("mmproj-vue-") }.map { folder.appendingPathComponent($0) }
        )
    }

    public var loadMs: Double { server.loadMs }
    public func ensureReady() throws -> Double { try server.ensureReady() }
    /// LFM3, loaded while nobody waits: it takes seconds the first time.
    public func prepareWriter() { writer?.prepare() }

    private func ask(_ state: String?, _ question: [(String, JSONValue)], image: Data? = nil) throws -> JSONValue {
        guard let answer = try askAll(state, [("q", question)], image: image).get("q") else { throw SkyfallError("d1 gave no answer") }
        return answer
    }

    /// Several questions about the same state cost little more than one.
    private func askAll(_ state: String?, _ questions: [(String, [(String, JSONValue)])], image: Data? = nil) throws -> JSONValue {
        var body: [(String, JSONValue)] = [("state", state.map { .string($0) } ?? .null)]
        if let image {
            let type = image.first == 0x89 ? "png" : "jpeg"
            body.append(("images", .array([.string("data:image/\(type);base64,\(image.base64EncodedString())")])))
        }
        body.append(("questions", .object(questions.map { ($0.0, .object($0.1)) })))
        let data = try server.post("v1/systemone", .object(body))
        lock.withLock { calls += 1 }
        guard let answers = JSON.parseOptional(String(decoding: data, as: UTF8.self))?.get("answers") else {
            throw SkyfallError("d1 gave no answer")
        }
        return answers
    }

    // MARK: Questions

    public func choose(
        _ question: String, about state: String, options: [String], none: String
    ) throws -> (index: Int?, p: Double) {
        var criteria = options.enumerated().map { ("e\($0.offset)", JSONValue.string($0.element)) }
        criteria.append(("none", .string(none)))
        let answer = try ask(state, [
            ("type", .string("choice")), ("instructions", .string(question)), ("criteria", .object(criteria)),
        ])
        let index = (answer.get("choice")?.stringValue ?? nil).flatMap { $0.hasPrefix("e") ? Int($0.dropFirst()) : nil }
        return (index.flatMap { options.indices.contains($0) ? $0 : nil }, answer.get("confidence")?.doubleValue ?? 0)
    }

    public func rank(_ question: String, about state: String, options: [String], none: String) throws -> (options: [Double], none: Double) {
        var criteria = options.enumerated().map { ("e\($0.offset)", JSONValue.string($0.element)) }
        criteria.append(("none", .string(none)))
        let all = try ask(state, [
            ("type", .string("choice")), ("instructions", .string(question)), ("criteria", .object(criteria)),
        ]).get("probabilities")
        return (options.indices.map { all?.get("e\($0)")?.doubleValue ?? 0 }, all?.get("none")?.doubleValue ?? 0)
    }

    public func ranks(_ questions: [(ask: String, options: [String], none: String)], about state: String) throws -> [(options: [Double], none: Double)] {
        let answers = try askAll(state, questions.enumerated().map { index, question in
            let criteria = question.options.enumerated().map { ("e\($0.offset)", JSONValue.string($0.element)) } + [("none", .string(question.none))]
            return ("q\(index)", [("type", .string("choice")), ("instructions", .string(question.ask)), ("criteria", .object(criteria))])
        })
        return questions.enumerated().map { index, question in
            let all = answers.get("q\(index)")?.get("probabilities")
            return (question.options.indices.map { all?.get("e\($0)")?.doubleValue ?? 0 }, all?.get("none")?.doubleValue ?? 0)
        }
    }

    public func columns(for things: String?, _ first: String, _ second: String) throws -> [String] {
        try (writer?.write(OpenTabs.askingColumns(things, first, second), system: OpenTabs.columnSystem, examples: OpenTabs.columnExamples, whole: true, most: 60, progress: nil).text).map(PageTable.titles) ?? []
    }
    public func write(_ said: String, system: String, examples: [(String, String)], most: Int, schema: JSONValue?) throws -> String? {
        try writer?.write(said, system: system, examples: examples, whole: true, most: most, schema: schema, progress: nil).text
    }
    public func details(_ columns: [String], of page: String) throws -> String? {
        try writer?.write(OpenTabs.asking(columns, page), system: OpenTabs.system, examples: OpenTabs.examples, whole: true, most: 400, schema: PaperForm.schema(columns), progress: nil).text
    }
    public func issuer(of paper: String) throws -> String? {
        let isEnglish = English.isPaper(paper)
        return try (writer?.write(String(paper.prefix(700)), system: isEnglish ? English.issuerSystem : Pile.issuerSystem, examples: isEnglish ? English.issuerExamples : Pile.issuerExamples, whole: true, most: 40, progress: nil).text).flatMap { Pile.issuer($0, in: paper) }
    }

    public var canAnswer: Bool { writer != nil }

    public func wantsToKnow(_ state: String) throws -> (something: Double, summary: Double) {
        let answers = try askAll(state, [
            ("something", [("type", .string("noul")), ("instructions", .string(
                "Does the user want to be told something (an answer, an explanation or a summary), "
                    + "rather than have something done on the Mac?"
            ))]),
            ("summary", [("type", .string("noul")), ("instructions", .string(
                "Does the user want a summary of the whole page or to know what it is about, rather than one detail?"
            ))]),
        ])
        func p(_ name: String) -> Double { answers.get(name)?.get("noul")?.doubleValue ?? 0 }
        return (p("something"), p("summary"))
    }

    public func holdsAnswer(_ page: String, to question: String) throws -> Double {
        // Both in one go: the page is what takes time to read.
        let found = try sure(
            ["Does the text on the screen contain the answer to this question?", Writer.needsSum],
            about: "Text on the screen:\n\(page)\n\nQuestion of the user: \"\(question)\""
        )
        lock.withLock { sum = (question, found[1]) }
        return found[0]
    }

    public func isSmallTalk(_ said: String) throws -> (talk: Double, past: Double) {
        let answers = try askAll("The user of a Mac said in \(Tongue.current.name) to a voice assistant: \"\(said)\"", [
            ("talk", [("type", .string("noul")), ("instructions", .string(
                "Is the user only making conversation with the assistant itself (greeting, thanks, feelings, a joke, who the assistant is), "
                    + "without asking about the screen, the world or an action on the Mac?"
            ))]),
            ("past", [("type", .string("noul")), ("instructions", .string(
                "Is the user asking to be told what they themselves did or asked earlier on this Mac (a recap of their own past activity)?"
            ))]),
        ])
        func p(_ name: String) -> Double { answers.get(name)?.get("noul")?.doubleValue ?? 0 }
        return (p("talk"), p("past"))
    }

    public func chat(_ said: String, progress: ReplyProgress?) throws -> AnswerResult {
        guard let writer else { throw SkyfallError("answers need LFM3 next to d1") }
        var shown: ReplyProgress?
        if let progress { shown = { (text: String) in progress(SmallTalk.tidied(text)) } }
        let reply = try writer.write(said, system: Tongue.current == .french ? SmallTalk.prompt : SmallTalk.englishPrompt, progress: shown)
        return AnswerResult(text: SmallTalk.tidied(reply.text), firstTokenMs: reply.firstTokenMs, totalMs: reply.totalMs)
    }

    public func recall(_ question: String, facts: String) throws -> AnswerResult {
        guard let writer else { throw SkyfallError("answers need LFM3 next to d1") }
        let reply = try writer.write(question, system: Recall.prompt(facts), progress: nil)
        return AnswerResult(text: SmallTalk.tidied(reply.text), firstTokenMs: reply.firstTokenMs, totalMs: reply.totalMs)
    }

    public func reword(_ question: String) throws -> String {
        if Tongue.current == .english { 
            let line = try writer?.write(question, system: Reword.englishPrompt, examples: Reword.englishExamples, most: 60, schema: Reword.schema, progress: nil).text ?? ""
            return Reword.line(from: line)
        }
        return try writer?.write(question, system: Reword.prompt, progress: nil).text ?? ""
    }

    public func proofread(_ sentence: String) throws -> String? {
        if Proofread.isEnglish(sentence) {
            return try writer?.write("Correct: “\(sentence.trimmingCharacters(in: .whitespacesAndNewlines))”", system: Proofread.englishPrompt, examples: Proofread.englishExamples, whole: true, progress: nil)
                .text.trimmingCharacters(in: CharacterSet(charactersIn: " “”\"\n"))
        }
        return try writer?.write("Corrige : « \(sentence.trimmingCharacters(in: .whitespacesAndNewlines)) »", system: Proofread.prompt, examples: Proofread.examples, whole: true, progress: nil)
            .text.trimmingCharacters(in: CharacterSet(charactersIn: " «»\n"))
    }

    public func compose(_ task: FieldTask) throws -> String? {
        guard let writer, let brief = task.brief else { return nil }
        let asked = FieldTask.writingRequest(brief, kind: task.kind)
        var best: (text: String, p: Double)?
        // d1 reads what LFM3 wrote; a text that misses the point is written once more.
        for again in ["", Tongue.say(" (reprends tous les faits)", " (keep every fact)")] {
            let reply = try writer.write(asked + again + task.orders.reminder, system: task.writingPrompt, examples: task.writingExamples, whole: true, progress: nil)
            guard let text = FieldTask.text(from: reply.text) else { continue }
            var p = try yes(
                "Does the text faithfully say what the user wants it to say, with nothing missing, changed or made up?",
                about: "The user asked in \(Tongue.current.name): \"\(asked)\"\nText written for them:\n\(text)"
            )
            if !task.orders.isKept(in: text) { p /= 4 }
            if p > best?.p ?? -1 { best = (text, p) }
            if p >= 0.7 { break }
        }
        return best.map { task.orders.signed($0.text, kind: task.kind) }
    }

    public func extract(_ said: String, from page: String) throws -> String? {
        if Tongue.current == .english { return try writer?.write(English.asking(page, said), system: English.taking, examples: English.takingExamples, whole: true, progress: nil).text }
        func ask(_ text: String, _ said: String) -> String { "Texte :\n\(text)\n\nDemande : « \(said) »\nQue faut-il prendre dans le texte ?" }
        return try writer?.write(
            ask(String(page.prefix(6_000)), said),
            system: "Tu recopies mot pour mot, dans un texte, l'information dont une demande a besoin. Tu réponds par cette information seule, courte, sans phrase.",
            examples: [
                (ask("Marché de Noël\nOuvert du 5 au 24 décembre\nParking : 4 € la journée, 2 € après 18 h", "note combien coûte le parking le soir"), "2 € après 18 h"),
                (ask("Nadia : tu as lu quoi cet été ?\nLéo : Les Heures claires, de Paul Vasseur, je te le conseille", "cherche le livre que Léo conseille"), "Les Heures claires"),
                (ask("Contacts\nAccueil : 01 99 00 71 20\nUrgences : 01 99 00 71 99\naccueil@clinique.exemple.fr", "envoie le numéro des urgences à Sam"), "01 99 00 71 99"),
                (ask("Loyer 640 €\nCharges 55 €\nTotal à régler avant le 5 : 695 €", "mets ce que je dois dans le tableau"), "695 €"),
            ], whole: true, progress: nil
        ).text
    }

    public func nameOf(_ thing: String, on page: String) throws -> String? {
        if Tongue.current == .english { return try writer?.write(English.askingName(page, thing), system: English.naming, examples: English.namingExamples, whole: true, progress: nil).text }
        func ask(_ text: String, _ thing: String) -> String { "Texte :\n\(text)\n\nComment s'appelle \(thing) ?" }
        return try writer?.write(
            ask(String(page.prefix(6_000)), thing),
            system: "Tu donnes le nom propre d'une chose dont parle un texte, tel qu'il est écrit. Tu réponds par ce nom seul : ni adresse, ni phrase.",
            examples: [
                (ask("Samedi on déjeune au café Chez Lucienne, 3 place du Marché, 35000 Rennes. Réservation au 01 99 00 45 10.", "ce café"), "Chez Lucienne"),
                (ask("Critique : « La Nuit des sureaux », deuxième roman d'Ivan Morel\nPublié le 4 mai", "ce livre"), "La Nuit des sureaux"),
                (ask("Séjours à la mer\nVilla Bellerive ***\n12 allée des Pins, 40130 Capbreton\n120 € la nuit", "cet hôtel"), "Villa Bellerive"),
            ], whole: true, progress: nil
        ).text
    }

    public func wordsIn(paper: String) throws -> [String] {
        try (writer?.write(paper, system: FileFinder.nearSystem, examples: FileFinder.nearExamples, whole: true, progress: nil).text).map(FileFinder.near) ?? []
    }

    public func searchWords(for goal: String) throws -> String? {
        if Tongue.current == .english { return try writer?.write(goal, system: Project.englishSearchPrompt, examples: Project.englishSearches, whole: true, progress: nil).text }
        return try writer?.write(
            goal, system: "Écris la recherche web la plus utile pour ce projet, en 2 à 6 mots, avec les mots de la personne. Rien d'autre.",
            examples: [
                ("prépare mon pique-nique de dimanche à Lyon, je compte sur toi", "idées pique-nique Lyon"), ("je veux me mettre à la guitare", "cours de guitare débutant"),
                ("mon permis est perdu, fais le nécessaire", "permis perdu démarches"), ("on part à Rome en mai, occupe-toi de tout", "que faire à Rome en mai"),
            ], whole: true, progress: nil
        ).text
    }

    public func things(for goal: String) throws -> String? {
        if Tongue.current == .english { return try writer?.write(goal, system: Project.englishThingsPrompt, examples: Project.englishThings, whole: true, progress: nil).text }
        return try writer?.write(
            goal, system: "Écris la liste de 4 à 6 choses à faire ou à prévoir pour ce projet. Une par ligne, 2 à 6 mots, sans numéro. N'invente ni nom, ni date, ni prix.",
            examples: [
                ("prépare mon pique-nique de dimanche à Lyon", "Choisir le parc\nVérifier la météo\nAcheter pain, fromage et fruits\nPrendre une nappe\nPrévoir de l'eau"),
                ("je veux me mettre à la guitare", "Trouver une guitare\nChoisir une méthode débutant\nApprendre trois accords\nJouer quinze minutes par jour"),
            ], whole: true, progress: nil
        ).text
    }

    public func summarize(_ page: String) throws -> String? {
        try writer?.write(
            Tongue.say("Résume ce texte en deux ou trois phrases courtes, avec les chiffres et les dates importants.", "Sum this text up in two or three short sentences, with the figures and dates that matter."),
            system: Tongue.say("Tu résumes en français, sans rien ajouter ni commenter.\n\nTexte :\n", "You sum texts up in English. You add nothing and make no comment.\n\nText:\n") + "\(page.prefix(12_000))", whole: true, progress: nil
        ).text
    }

    public func isAboutTheWorld(_ state: String) throws -> Double {
        try yes(
            "Is this a question about the world (news, sports, weather, prices, opening hours, events), "
                + "whose answer is the same whatever is on the user's screen?", about: state
        )
    }

    public func answer(_ question: String, from page: String, progress: ReplyProgress?) throws -> AnswerResult { try answer(question, from: page, after: nil, progress: progress) }
    public func answer(_ question: String, from page: String, after last: Exchange?, progress: ReplyProgress?) throws -> AnswerResult {
        guard let writer else { throw SkyfallError("answers need LFM3 next to d1") }
        // Small as it is, it gets sums wrong off the top of its head; thinking takes seconds.
        guard Writer.soundsLikeSum(question) || Writer.goesOnCounting(question, after: last) || lock.withLock({ sum.map { $0.question.hasSuffix(question) && $0.p >= SUM_THRESHOLD } ?? false }) else {
            return try writer.answer(question, from: page, after: last, progress: progress)
        }
        progress?(Tongue.say("Je calcule…", "Working it out…"))
        return try writer.workOut(question, from: page, after: last)
    }

    public var canSee: Bool { eyes != nil }
    public func look(_ question: String, at picture: Data, progress: ReplyProgress?) throws -> AnswerResult {
        guard let eyes else { throw SkyfallError("no model that sees next to d1") }
        // 2.7 GB for something asked now and then; it is back in 1.5 s.
        defer { eyes.rest(after: 300) }
        return try eyes.write(question, system: Eyes.prompt, whole: true, picture: picture, progress: progress)
    }

    public func shows(_ said: String, in picture: Data) throws -> Double {
        guard files.vision != nil else { return 0 }
        let answer = try ask("The user says in \(Tongue.current.name): \"\(said)\"", [("type", .string("noul")), ("instructions", .string("Is this picture the one the user is looking for?"))], image: picture)
        return min(max(answer.get("noul")?.doubleValue ?? 0, 0), 1)
    }

    public func name(for paper: Paper) throws -> String? {
        if let picture = paper.picture, let eyes {
            defer { eyes.rest(after: 300) }
            return PaperNames.ofPhoto(try eyes.write(PaperNames.looking.ask + PaperNames.hint(picture), system: PaperNames.looking.system, whole: true, picture: picture, progress: nil).text)
        }
        guard !paper.text.isEmpty else { return nil }
        return try (writer?.write(String(paper.text.prefix(420)), system: PaperNames.system, examples: PaperNames.examples, whole: true, progress: nil).text).flatMap { PaperNames.whole($0, text: paper.text) }
    }

    public func fill(_ labels: [String], from text: String) throws -> [(label: String, value: String)] {
        guard let writer else { return [] }
        let said = try writer.write(PaperForm.asking(labels, text), system: PaperForm.system, examples: PaperForm.examples, whole: true, most: 900, schema: PaperForm.schema(labels), progress: nil).text
        return PaperForm.values(said, labels: labels, text: text)
    }

    public func fill(_ labels: [String], from text: String, like shown: (text: String, values: [(label: String, value: String)])) throws -> [(label: String, value: String)] {
        guard let writer else { return [] }
        let example = (PaperForm.asking(labels, String(shown.text.prefix(2_500))), JSON.stringify(.object(shown.values.map { ($0.label, .string($0.value)) })))
        let said = try writer.write(PaperForm.asking(labels, String(text.prefix(4_000))), system: PaperForm.shownSystem, examples: [example], whole: true, most: 900, schema: PaperForm.schema(labels), progress: nil).text
        return PaperForm.copied(said, labels: labels, text: text)
    }

    public func table(_ request: String, from page: String) throws -> PictureText.Table? {
        try PageTable.made(page, chosen: PageTable.columns(request) == nil) { try rawTable(request, from: $0) }
    }
    func rawTable(_ request: String, from page: String) throws -> String? {
        guard let writer else { return nil }
        let columns = try PageTable.columns(request) ?? PageTable.titles(writer.write(PageTable.askingColumns(request, page), system: PageTable.columnSystem, examples: PageTable.columnExamples, whole: true, most: 60, progress: nil).text)
        guard columns.count >= 2 else { return nil }
        let written = try writer.write(PageTable.asking(request, page, columns), system: PageTable.system, examples: PageTable.examples, whole: true, most: 2_000, schema: PageTable.schema(columns), progress: nil).text
        return PageTable.laidOut(written, columns: columns)
    }

    public func wording(_ goal: String, field: String) throws -> String? {
        guard let said = try writer?.write(Pilot.asking(goal, field: field), system: Pilot.wordingSystem, examples: Pilot.wordingExamples, progress: nil).text else { return nil }
        return Pilot.wording(said, in: goal)
    }

    public func pilot(_ state: String, options: [String], things: [String]) throws -> Pilot.Answer {
        func pick(_ question: String, _ options: [String], none: String) -> [(String, JSONValue)] {
            [("type", .string("choice")), ("instructions", .string(question)),
             ("criteria", .object(options.enumerated().map { ("e\($0.offset)", JSONValue.string($0.element)) } + [("none", .string(none))]))]
        }
        var questions = [
            ("done", [("type", JSONValue.string("noul")), ("instructions", .string(Pilot.isDone))]),
            ("next", pick(Pilot.whatNext, options, none: "Nothing on this screen helps")),
        ]
        if !things.isEmpty { questions.append(("thing", pick(Pilot.whichThing, things, none: Pilot.noThing))) }
        let answers = try askAll(state, questions)
        func shares(_ name: String, _ count: Int) -> [Double] {
            let all = answers.get(name)?.get("probabilities")
            return (0..<count).map { all?.get("e\($0)")?.doubleValue ?? 0 } + [all?.get("none")?.doubleValue ?? 0]
        }
        let next = shares("next", options.count)
        return Pilot.Answer(done: answers.get("done")?.get("noul")?.doubleValue ?? 0, next: Array(next.dropLast()), none: next.last!, things: things.isEmpty ? [] : Array(shares("thing", things.count).dropLast()))
    }

    public func sure(_ questions: [String], about state: String) throws -> [Double] {
        let answers = try askAll(state, questions.enumerated().map { ("q\($0.offset)", [("type", .string("noul")), ("instructions", .string($0.element))]) })
        return questions.indices.map { min(max(answers.get("q\($0)")?.get("noul")?.doubleValue ?? 0, 0), 1) }
    }

    private func yes(_ question: String, about state: String) throws -> Double {
        let answer = try ask(state, [("type", .string("noul")), ("instructions", .string(question))])
        guard let p = answer.get("noul")?.doubleValue, p.isFinite else { throw SkyfallError("d1 gave no answer") }
        return min(max(p, 0), 1)
    }

    private func pick(_ elements: [ModelElement], task: String) throws -> ModelDecision {
        let started = DispatchTime.now()
        let picked = try choose(
            "Which on-screen element should be clicked to do what the user asks?", about: "The user of a Mac said: \"\(task)\"",
            options: elements.map { optionText(role: $0.role, label: $0.label) },
            none: "Nothing on this screen does what the user asks"
        )
        return ModelDecision(index: picked.index, p: picked.p, decideMs: elapsedMsPublic(started))
    }

    public func prepare(_ elements: [ModelElement]) throws -> Double { 0 }
    public func prepareShuffled(_ elements: [ModelElement]) throws -> Double { 0 }
    public func prepareRouter(appName: String?, summary: String) throws -> Double { 0 }

    public func decide(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision {
        let kept = selection(elements, task: task, shortlist: shortlist).indices
        var decision = try pick(kept.map { elements[$0] }, task: task)
        decision.index = decision.index.map { kept[$0] }
        return decision
    }

    public func decideShuffled(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision {
        let order = shufflePermutation(elements)
        var decision = try decide(order.map { elements[$0] }, task: task, shortlist: shortlist)
        decision.index = decision.index.map { order[$0] }
        return decision
    }

    public func verify(label: String, role: String, task: String) throws -> VerifyResult {
        let started = DispatchTime.now()
        let p = try yes(
            "Does clicking \(optionText(role: role, label: label)) do what the user asks?",
            about: "The user of a Mac said: \"\(task)\""
        )
        let ms = elapsedMsPublic(started)
        return VerifyResult(text: p >= 0.5 ? "yes" : "no", pYes: p, firstTokenMs: ms, totalMs: ms)
    }

    /// Only yes and no: that is what the second opinion asks.
    public func judge(instructions: String, question: String, answers: [String]) throws -> [Double] {
        guard answers == ["yes", "no"], let cut = question.lastIndex(of: "\n") else {
            throw SkyfallError("judge is unsupported by \(name)")
        }
        let p = try yes(String(question[question.index(after: cut)...]), about: String(question[..<cut]))
        return [p, 1 - p]
    }

    /// d1 knows whether the thing is there, and LFM3-VL where: on 62 controls
    /// of real apps it points right 53 times, d1 43, but it points at
    /// something even when there is nothing to point at.
    public func spot(_ thing: String, in picture: Data) throws -> CGRect? {
        guard files.vision != nil else { throw SkyfallError("d1 has no vision file") }
        let answer = try ask(nil, [("type", .string("box")), ("instructions", .string("Where is \(thing)?"))], image: picture)
        guard answer.get("found")?.doubleValue ?? 0 >= SEEN_THRESHOLD else { return nil }
        func side(_ name: String) -> Double? { answer.get("box")?.get(name)?.doubleValue }
        var box: CGRect?
        if let left = side("left"), let right = side("right"), let top = side("top"), let bottom = side("bottom") {
            box = CGRect(x: left, y: top, width: right - left, height: bottom - top)
        }
        guard let eyes else { return box }
        defer { eyes.rest(after: 300) }
        guard let point = Eyes.point(in: try eyes.write(Eyes.pointing(at: thing), system: nil, whole: true, picture: picture, progress: nil).text) else { return box }
        // d1's frame is only worth keeping around the same thing.
        return box.flatMap { $0.insetBy(dx: -0.01, dy: -0.01).contains(point) ? $0 : nil } ?? CGRect(origin: point, size: .zero)
    }

    public func ground(image: URL, target: String) throws -> GroundPoint {
        guard let spot = try spot(target, in: Data(contentsOf: image)) else { throw SkyfallError("\(target) is not in the picture") }
        return GroundPoint(y: Int64((spot.midY * 1000).rounded()), x: Int64((spot.midX * 1000).rounded()), raw: "seen")
    }

    /// It writes nothing, so the text to type has to be found by the rules.
    public var writesText: Bool { false }
    public var opinionThreshold: Double { 0 }
    public var recordedCallCount: Int { lock.withLock { calls } }
    public func resetRecordedCallCount() { lock.withLock { calls = 0 } }
}

/// "Button 'Envoyer'", as d1 reads an element.
func optionText(role: String, label: String) -> String {
    "\(role.hasPrefix("AX") ? String(role.dropFirst(2)) : role) '\(label)'"
}
