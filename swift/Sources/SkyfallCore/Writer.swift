import Foundation
import NaturalLanguage

// ---------------------------------------------------------------------------
// Writer: LFM3 answers a question from the text of the window
//
// It is loaded at the first question, not before: most requests are commands
// and never need it. What it writes is shown and read aloud, never carried
// out, so a page that gives it orders can at worst get a wrong answer.
// ---------------------------------------------------------------------------

final class Writer: Sendable {
    private let server: LlamaServer

    /// `draft` guesses several words at a time and doubles the speed
    /// (DFlash); without it the answers are the same.
    /// `vision` lets it see: a question may then come with a picture.
    init(_ executable: URL, model: URL, draft: URL?, vision: URL? = nil) {
        server = LlamaServer(
            executable, model: model, context: vision == nil ? 16384 : 8192,
            (vision.map { ["--mmproj", $0.path] } ?? []) + (draft.map { ["--spec-type", "draft-dflash2", "-md", $0.path, "-ngld", "99", "--spec-draft-n-max", "7"] } ?? [])
        )
    }

    /// Starts it before the first question, which would wait for it.
    func prepare() { _ = try? server.ensureReady() }
    /// Leaves the memory to others after a while without questions.
    func rest(after seconds: Double) { server.rest(after: seconds) }

    func answer(_ question: String, from page: String, after last: Exchange? = nil, progress: ReplyProgress?) throws -> AnswerResult {
        let before = last.map { [($0.question, $0.answer)] } ?? []
        var answer = try write(question, system: writerPrompt(page), examples: before, progress: progress)
        // It thought aloud, and was cut there: held to an answer and nothing else.
        if answer.text.contains("<think>") {
            let only: JSONValue = .object([("type", .string("object")), ("properties", .object([("answer", .object([("type", .string("string"))]))])), ("required", .array([.string("answer")]))])
            let again = try write(question, system: writerPrompt(page), examples: before.map { ($0.0, JSON.stringify(.object([("answer", .string($0.1))]))) }, whole: true, schema: only, progress: nil)
            if let said = JSON.parseOptional(again.text)?.get("answer")?.stringValue, !said.isEmpty { answer = AnswerResult(text: said, firstTokenMs: again.firstTokenMs, totalMs: answer.totalMs + again.totalMs) }
        }
        return AnswerResult(text: Quantities.checked(answer.text, against: page), firstTokenMs: answer.firstTokenMs, totalMs: answer.totalMs)
    }

    /// "La place revient à combien", "on est trois, ça fait combien": words of
    /// a sum, whatever d1 thinks. A plain answer to these reads out a number of
    /// the page as if it were the result.
    static func soundsLikeSum(_ question: String) -> Bool {
        if Tongue.current == .english { return English.soundsLikeSum(question) }
        let said = French.plain(question).joined(separator: " ")
        let count = "(?:deux|trois|quatre|cinq|six|sept|huit|neuf|dix|[0-9]+)"
        func has(_ pattern: String) -> Bool { said.range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil }
        return has("combien|quel(?:le)? (?:est|serait|sera)? ?(?:le |la )?(?:total|prix|cout|somme|difference|ecart|moyenne)|ca (?:me |nous )?(?:fait|fera|coute)|et (?:pour|a|avec) \(count)")
            && has("en tout|au total|somme|revient|reviendrait|(?:de|en) (?:plus|moins)|reste|resterait|manque|par (?:personne|tete|jour|mois|an|semaine|place|billet)|chacun|chacune|economise|gagne|ecart|difference|remise|moyenne|moitie|double|(?:pour|a|sur|est|sera|sommes|serait|avec|que) \(count)|\(count) (?:adultes|enfants|personnes|places|nuits|jours|mois|fois|billets)")
    }

    /// "Et avec les lunettes ?" after a price is one more sum.
    static func goesOnCounting(_ question: String, after last: Exchange?) -> Bool {
        guard let last else { return false }
        if Tongue.current == .english { return English.goesOnCounting(question, after: last) }
        let before = French.plain(last.question).joined(separator: " "), said = French.plain(question).joined(separator: " ")
        return before.range(of: "\\b(?:combien|prix|cout|coute|total|revient)\\b", options: .regularExpression) != nil && last.answer.rangeOfCharacter(from: .decimalDigits) != nil
            && said.range(of: "^et (?:pour|avec|sans|a|si|en) ", options: .regularExpression) != nil
    }

    static let needsSum = "Does answering this question need a calculation with numbers from the page (a sum, a difference, a product, a proportion)?"
    static var lostCount: String { Tongue.say("Je n\u{2019}arrive pas à faire ce calcul de façon sûre.", "I can\u{2019}t work that out for certain.") }

    /// An answer that has to be calculated. Thinking first, it is right 16
    /// times out of 20 and not 11; one that never ends is not guessed.
    /// "Et pour trois ?" is right 11 times out of 12 with the question before
    /// it, 2 times without.
    func workOut(_ question: String, from page: String, after last: Exchange? = nil) throws -> AnswerResult {
        let started = DispatchTime.now()
        let text = (try? write(question, system: sumPrompt(page), examples: last.map { [($0.question, $0.answer)] } ?? [], whole: true, thinks: true, progress: nil))?.text ?? ""
        let total = elapsedMsPublic(started)
        // Cut in the middle of a thought: there is no answer in it. Only d1 saw
        // a sum in "what does it cost to replace a zipper?": then it is read.
        let isLost = text.isEmpty || text.contains("<think>")
        if isLost, Tongue.current == .english, !Self.soundsLikeSum(question), !Self.goesOnCounting(question, after: last) { return try answer(question, from: page, after: last, progress: nil) }
        return AnswerResult(text: isLost ? Self.lostCount : text, firstTokenMs: total, totalMs: total)
    }

    /// `examples`: requests with their replies. `whole`: all paragraphs count.
    func write(
        _ question: String, system: String?, examples: [(String, String)] = [], whole: Bool = false, picture: Data? = nil, thinks: Bool = false, most: Int = 200, schema: JSONValue? = nil,
        progress: ReplyProgress?
    ) throws -> AnswerResult {
        func said(_ role: String, _ text: String) -> JSONValue { .object([("role", .string(role)), ("content", .string(text))]) }
        let asked: JSONValue = picture.map { data in
            .object([("role", .string("user")), ("content", .array([
                .object([("type", .string("image_url")), ("image_url", .object([("url", .string("data:image/jpeg;base64,\(data.base64EncodedString())"))]))]),
                .object([("type", .string("text")), ("text", .string(question))]),
            ]))])
        } ?? said("user", question)
        let shape: [(String, JSONValue)] = schema.map { [("response_format", .object([("type", .string("json_schema")), ("json_schema", .object([("schema", $0)]))]))] } ?? []
        let body: JSONValue = .object(shape + [
            ("messages", .array(
                (system.map { [said("system", $0)] } ?? []) + examples.flatMap { [said("user", $0.0), said("assistant", $0.1)] } + [asked]
            )),
            ("temperature", .int(0)), ("max_tokens", .int(thinks ? 1500 : most)), ("stream", .bool(true)),
            // What follows the first paragraph only says it again.
            ("stop", .array((thinks ? [] : whole ? ["\n---", "\n\n\n"] : [".\n\n", "!\n\n", "?\n\n"]).map { .string($0) })),
            ("chat_template_kwargs", .object([("enable_thinking", .bool(thinks))])),
        ])
        let started = DispatchTime.now()
        let written = Written()
        _ = try server.post("v1/chat/completions", body) { line in
            guard let piece = streamedText(line), !piece.isEmpty else { return }
            let text = written.add(piece, at: elapsedMsPublic(started))
            progress?(text)
        }
        let (text, first) = written.result
        guard !text.isEmpty else { throw SkyfallError("the writer gave no answer") }
        let total = elapsedMsPublic(started)
        // The stop takes the full stop with it.
        let ended = !whole && (text.last?.isLetter == true || text.last?.isNumber == true) ? text + "." : text
        return AnswerResult(text: ended, firstTokenMs: first ?? total, totalMs: total)
    }

    /// Filled on the connection's thread.
    private final class Written: @unchecked Sendable {
        private let lock = NSLock()
        private var text = ""
        private var first: Double?

        func add(_ piece: String, at ms: Double) -> String {
            lock.withLock {
                text += piece
                first = first ?? ms
                return withoutMarkdown(text)
            }
        }
        var result: (String, Double?) { lock.withLock { (withoutMarkdown(text).trimmingCharacters(in: .whitespacesAndNewlines), first) } }
    }
}

/// The new text in one line of a streamed reply: `data: {"choices":[…]}`.
func streamedText(_ line: String) -> String? {
    guard line.hasPrefix("data: {"), let json = JSON.parseOptional(String(line.dropFirst(6))) else { return nil }
    return json.get("choices")?.arrayValue?.first?.get("delta")?.get("content")?.stringValue ?? nil
}

/// Bold marks and the like are shown as they are, and read aloud.
func withoutMarkdown(_ text: String) -> String {
    // LFM3 thinks aloud at times although it is told not to.
    let said = text.range(of: "</think>", options: .backwards).map { String(text[$0.upperBound...]) } ?? text
    return said.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
}

/// Whether the page holds the answer is d1's to say, before this is asked.
func writerPrompt(_ page: String) -> String {
    if Tongue.current == .english {
        return """
        You answer a question about the text shown on the screen. Answer in English with the fact that is asked for, in one short sentence, without Markdown. \
        Use only this text, copy its dates, times and figures as they are written, and leave out whatever was not asked. Speak to the person as "you": the page's "your order" is theirs.

        Text on the screen:
        \(page)
        """
    }
    return """
    Tu réponds à une question sur le texte affiché à l'écran. Réponds en une ou deux phrases, dans la langue de la question, \
    sans Markdown. Utilise seulement ce texte, et réponds seulement à ce qui est demandé. Tutoie la personne : si le texte dit « vous devez payer », \
    « votre dossier », réponds « tu dois payer », « ton dossier ».

    Texte de l'écran :
    \(page)
    """
}

func sumPrompt(_ page: String) -> String {
    if Tongue.current == .english {
        return """
        You answer a question about the text shown on the screen that needs a calculation. Think briefly: take only the numbers that matter, \
        do the sum once, then answer in one sentence, in English, without Markdown. Speak to the person as "you".

        Text on the screen:
        \(page)
        """
    }
    return """
    Tu réponds à une question sur le texte affiché à l'écran, qui demande un calcul. Réfléchis brièvement : relève seulement les nombres utiles, \
    fais le calcul une fois, puis réponds en une phrase, dans la langue de la question, sans Markdown. Tutoie la personne : « tu paies », « ton billet ».

    Texte de l'écran :
    \(page)
    """
}

/// What is said when the page does not hold the answer.
func notOnScreen(_ question: String) -> String {
    Tongue.of(question) == .french ? "Je ne le vois pas à l\u{2019}écran." : "I don't see that on this screen."
}
