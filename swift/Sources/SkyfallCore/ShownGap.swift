import Foundation

// ---------------------------------------------------------------------------
// ShownGap: the one value that was not found in a document
//
// A document that lacks one field only is worth a question: "« soin-07.pdf » :
// « Praticien », c'est « Dr Inès Vidal » ?". d1 picks what it proposes among
// what the document holds; nothing is entered before the person says so, and an
// answer that is neither in the document nor in the list is no answer.
// ---------------------------------------------------------------------------

extension Shown {
    public struct Gap: Equatable, Sendable {
        /// The document's name, and all it says.
        public let paper: String, text: String
        public let field: String
        /// The steps with every other value filled in.
        public let steps: [Step]
        /// What the document holds of that kind, as it would be written.
        public let choices: [String]
        public let guess: String?
        /// The two it hesitates between, when none is clearly ahead.
        public var either: [String] = []
        /// What the table says, when the list of the form has no such entry.
        public var unlisted: String?

        public var question: String {
            if let unlisted {
                return Tongue.say("« \(paper) » : « \(unlisted) » n’est pas dans la liste « \(field) ». Je choisis quoi ? Ou « non » pour le laisser.", "“\(paper)”: “\(unlisted)” isn’t in the list “\(field)”. What shall I pick? Or say “no” to leave it.")
            }
            if guess == nil, either.count == 2 {
                return Tongue.say("« \(paper) » : « \(field) », c’est « \(either[0]) » ou « \(either[1]) » ?", "“\(paper)”: is “\(field)” “\(either[0])” or “\(either[1])”?")
            }
            guard let guess else {
                return Tongue.say("« \(paper) » : je n’ai pas trouvé « \(field) ». Dis-le-moi, ou « non » pour le laisser.", "“\(paper)”: I didn’t find “\(field)”. Tell me, or say “no” to leave it.")
            }
            return Tongue.say("« \(paper) » : « \(field) », c’est « \(guess) » ?", "“\(paper)”: is “\(field)” “\(guess)”?")
        }

        /// The steps with this value in the one place that was empty.
        public func with(_ value: String) -> [Step] {
            steps.map { step in
                var step = step
                switch step.act {
                case .write(_, field) where step.source == .paper || step.source == .cell: step.act = .write(value, field: field)
                case .choose(_, field, let among) where step.source == .judged || step.source == .cell: step.act = .choose(value, field: field, among: among)
                default: break
                }
                return step
            }
        }

        /// The value the person says; nil when it is none of this document.
        public func value(in said: String) -> String? {
            guard let step = steps.first(where: { $0.field == field && $0.source != .same }) else { return nil }
            let said = said.trimmingCharacters(in: CharacterSet(charactersIn: " .!,«»\"“”")).replacingOccurrences(of: "\u{2019}", with: "'")
                .replacingOccurrences(of: "(?i)^(?:(?:non|no|oui|yes)[ ,]+)?(?:(?:c'est|c'était|it's|it is|mets|écris|choisis|prends|put|write|pick|choose|plutôt) +)?(?:le |la |les |l'|the |on )?", with: "", options: .regularExpression)
            guard !said.isEmpty, said.split(separator: " ").count <= 10 else { return nil }
            func words(_ text: String) -> [String] { Habit.plain(text).split(separator: " ").map(String.init) }
            if either.count == 2, let place = [["premier", "premiere", "first", "first one"], ["deuxieme", "second", "seconde", "second one", "dernier", "derniere", "last one"]].firstIndex(where: { $0.contains(words(said).joined(separator: " ")) }) { return either[place] }
            switch step.act {
            case .choose:
                let heard = " " + words(said).joined(separator: " ") + " "
                // "Clique sur Médecin" is an order, not an answer.
                let named = choices.filter { heard.contains(" " + words($0).joined(separator: " ") + " ") && words(said).count <= words($0).count + 1 }
                return named.count == 1 ? named[0] : nil
            case .write(let typed, _) where !Shown.days(typed).isEmpty:
                // A whole date is the person's own to give; "le 22 mai" has to be one of the document's.
                if let whole = Shown.written(said, like: typed) { return whole }
                let heard = Shown.dayAndMonth(said)
                let same = choices.filter { heard != nil && Shown.days($0).first.map { [$0.day, $0.month] } == heard }
                return same.count == 1 ? same[0] : nil
            case .write(let typed, _) where Shown.amount(typed) != nil:
                let plain = said.replacingOccurrences(of: "(?i)(\\d+) ?(?:euros?|€) ?(?:et )?(\\d{2})$", with: "$1,$2", options: .regularExpression)
                    .replacingOccurrences(of: "(?i) ?(?:euros?|km|kilom[eè]tres?|kilometers?|miles?|kg|kilos?|litres?|heures?|hours?|h|%)$", with: "", options: .regularExpression)
                return Shown.written(plain, like: typed)
            case .write(let typed, _):
                if let literal = Shown.literal(said, in: text) { return Shown.written(literal, like: typed) }
                // "Docteur Inès Vidal" for "Dr Inès Vidal".
                let heard = words(said).filter { $0.count >= 3 }
                guard heard.contains(where: { $0.count >= 4 }) else { return nil }
                let close = choices.filter { choice in
                    let there = Set(words(choice)), shared = heard.filter(there.contains).count
                    return shared * 5 >= heard.count * 3 && shared * 2 >= there.count
                }
                return close.count == 1 ? close[0] : nil
            default: return nil
            }
        }
    }

    /// 22 and 5 for "22 mai"; nil for what is no day of a month.
    static func dayAndMonth(_ said: String) -> [Int]? {
        days(said + " 2000").first.map { [$0.day, $0.month] }
    }

    /// The question worth asking about a document that lacks one value; nil when
    /// it lacks more, or when nothing else of it was found.
    public func gap(in paper: String, text: String, shown example: String, done: (steps: [Step], missing: [String]), model: any ChoosingModel) throws -> Gap? {
        guard done.missing.count == 1, let field = done.missing.first, blanks.count > 1, let step = done.steps.first(where: { $0.field == field && $0.source != .same }) else { return nil }
        let choices = Self.choices(for: step, in: text)
        if case .write(let typed, _) = step.act, let counted = Self.counted(text, like: typed, for: field, shown: example) {
            return Gap(paper: paper, text: text, field: field, steps: done.steps, choices: choices, guess: counted)
        }
        guard choices.count > 1 else { return Gap(paper: paper, text: text, field: field, steps: done.steps, choices: choices, guess: choices.first) }
        let ranked = try model.rank("Which of these is the “\(field)” of this document?", about: "A document:\n\(text.prefix(1200))", options: choices, none: "None of them")
        let order = ranked.options.indices.sorted { ranked.options[$0] > ranked.options[$1] }, (first, second) = (ranked.options[order[0]], ranked.options[order[1]])
        // "Oui" has to mean something: it takes a clear lead, as for a list.
        let isSure = first > max(ranked.none, 0.2) && first - second >= 0.25
        return Gap(paper: paper, text: text, field: field, steps: done.steps, choices: choices, guess: isSure ? choices[order[0]] : nil, either: isSure ? [] : order.prefix(2).map { choices[$0] })
    }

    /// What a document holds of the kind that was typed.
    static func choices(for step: Step, in text: String) -> [String] {
        var all: [String] = []
        switch step.act {
        case .choose(_, _, let among): return among.filter { !isPrompt($0) }
        case .write(let typed, _):
            if !days(typed).isEmpty {
                all = dates(in: text).compactMap { written($0, like: typed) }
            } else if amount(typed) != nil {
                all = amounts(in: text).filter { $0.contains(",") || $0.contains("€") || !typed.contains(",") }.compactMap { written($0, like: typed) }
            } else if !typed.contains(" "), typed.contains(where: \.isNumber) {
                all = text.split(whereSeparator: \.isWhitespace).map(String.init).filter { $0.contains(where: \.isNumber) && days($0).isEmpty && amount($0) == nil }
            } else {
                all = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { line in !line.contains(where: \.isNumber) && line.contains(where: \.isLetter) && !line.hasSuffix(":") && (1...6).contains(line.split(separator: " ").count) }
                    .compactMap { written($0, like: typed) }
            }
        default: return []
        }
        var seen: Set<String> = []
        return Array(all.filter { seen.insert($0).inserted }.prefix(8))
    }
}

extension Shown {
    /// "Je continue avec les 11 autres documents ?", "c'est « Dr Inès Vidal » ?":
    /// yes and no answer these. "A ou B ?" wants a name.
    static func takesYesOrNo(_ question: String) -> Bool {
        let last = question.split(separator: "\n").last.map(String.init) ?? ""
        let one = Tongue.say("^« [^»]+ » : « [^»]+ », c’est « [^»]+ » \\?$", "^“[^”]+”: is “[^”]+” “[^”]+”\\?$")
        let others = Tongue.say("^Je continue avec (?:les \\d+ autres (?:documents|lignes)|l’autre (?:document|ligne)) \\?$", "^Shall I go on with the (?:\\d+ )?other (?:document|line)s?\\?$")
        return last.range(of: one, options: .regularExpression) != nil || last.range(of: others, options: .regularExpression) != nil
    }
}

extension Shown.Step {
    /// The field it writes in, or the list it picks from.
    var field: String? {
        switch act {
        case .write(_, let field), .choose(_, let field, _): field
        default: nil
        }
    }
}
