import CryptoKit
import Foundation

// ---------------------------------------------------------------------------
// Shown: "regarde, je te montre", a task shown once by hand
//
// Nacre keeps what was done as steps on named controls, never the keys that
// were pressed. What was typed and stands in the document of that moment is a
// blank: for the next document LFM3 fills it in, with the one that was shown as
// its example. An entry picked from a list is left to d1 only when it would
// have picked the same one for the document that was shown.
// ---------------------------------------------------------------------------

public struct Shown: Codable, Equatable, Sendable, Identifiable {
    public struct Step: Codable, Equatable, Sendable {
        public enum Act: Codable, Equatable, Sendable {
            /// `rank`: which one from the top, when several are called so.
            case press(role: String, name: String, rank: Int?)
            case menu([String])
            case write(String, field: String)
            /// An entry of a pop-up menu, with all of them as they were listed.
            case choose(String, field: String, among: [String])
            /// As `KeyCombo.keys` writes it.
            case keys(String)
            case open
            /// A file given to the page with this button: the document itself
            /// (`source` is `paper`), or another one, which is not done again.
            /// `file`: its name; its whole path while it is done again.
            case attach(role: String, name: String, rank: Int?, file: String)
            /// Nothing to do: before it is sent, each of these fields holds what
            /// was meant for it. Only while it is done again, never kept.
            case holding(paper: String, fields: [String], values: [String])
            /// Nothing to do: the site took what these fields held. Only while
            /// it is done again, never kept.
            case taken(paper: String, fields: [String], values: [String])
        }
        public enum Source: String, Codable, Sendable { case same, paper, judged, cell }

        public var act: Act
        /// The bundle identifier, or the name of an app that has none.
        public var app: String
        public var appName: String
        /// The address, in a browser.
        public var page: String?
        public var source: Source = .same
        /// The words of the document it was typed from: "12 mars 2026" for 12/03/2026.
        public var literal: String?
        /// Whether a box or a choice is to be on after this click: one that is
        /// already so is left alone.
        public var turnsOn: Bool?
        /// The site proposed what was typed, and it was picked there.
        public var picks: Bool?
        /// "Document 3 sur 8", while it is done for several.
        public var turn: String?
        /// The mark of the document it is done for.
        public var mark: String?
        /// The page opens where the one before it was, not in a tab of its own.
        public var staysInTab: Bool?
        /// The first field that is filled in after this click: "Commencer" is gone
        /// the second time, and nobody needs it where the field is there already.
        public var until: String?
        /// One button a thing, "Ajouter au panier Saumon fumé": what they all say.
        /// See ShownEach.swift.
        public var each: Each?
        /// The thing of this line, while it is done again.
        public var wants: String?
        /// It answered a window that need not come a second time.
        public var mayBeAbsent: Bool?

        public init(_ act: Act, app: String, appName: String, page: String? = nil, source: Source = .same, literal: String? = nil) {
            (self.act, self.app, self.appName, self.page, self.source, self.literal) = (act, app, appName, page, source, literal)
        }
    }

    /// The controls that are on or off.
    public static let toggles: Set<String> = ["AXCheckBox", "AXRadioButton", "AXSwitch"]
    /// A page's own field for a date is one too, see DateField.swift; and the
    /// one a site is searched with, but not where addresses are typed.
    public static func isField(_ element: Element) -> Bool {
        FieldTask.isField(element) || element.role == "AXDateTimeArea" && element.enabled || isSearch(element)
    }
    static func isSearch(_ element: Element) -> Bool {
        element.enabled && element.menu == nil && ["AXTextField", "AXSearchField", "AXComboBox"].contains(element.role) && !element.label.isEmpty && !isAddressBar(element.label)
    }
    public static func dayMonthYear(_ text: String) -> (year: Int, month: Int, day: Int)? { days(text).first.map { ($0.year, $0.month, $0.day) } }

    public var id: String
    /// What the person calls it: "déclarer mes soins".
    public var name: String
    public var steps: [Step]
    /// The document it was shown with.
    public var paper: URL?
    public var made: Date
    /// The marks of the documents it was done for, so that none is entered twice.
    public var done: [String]?
    /// Whether the form was empty again, or gone, once it was sent.
    public var empties: Bool?
    /// The columns it was typed from, when it was shown with a line of a table.
    public var rows: Rows?

    public init(id: String = UUID().uuidString, name: String, steps: [Step], paper: URL? = nil, made: Date = Date()) {
        (self.id, self.name, self.steps, self.paper, self.made) = (id, name, steps, paper, made)
    }

    /// Of what a document holds, whatever it is called and wherever it lies.
    public static func mark(of paper: URL) -> String? {
        guard let data = try? Data(contentsOf: paper, options: .mappedIfSafe) else { return nil }
        return SHA256.hash(data: data).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    /// The fields that change from one document to the next.
    public var blanks: [Step] { steps.filter { $0.source != .same } }

    // MARK: Tidying what was seen

    static let viewers: Set<String> = ["com.apple.finder", "com.apple.preview", "com.apple.quicklookuiservice"]

    /// Only what counts for doing it again.
    public static func tidied(_ seen: [Step]) -> [Step] {
        var steps: [Step] = []
        for step in seen {
            if case .write(let text, let field) = step.act {
                // The same field again: the last words hold, until something was pressed.
                let since = steps.lastIndex { if case .write = $0.act { false } else { true } } ?? -1
                if let old = steps.lastIndex(where: { if case .write(_, field) = $0.act { $0.app == step.app } else { false } }), old > since { steps.remove(at: old) }
                guard !text.isEmpty else { continue }
            }
            if case .open = step.act, case .open? = steps.last?.act { steps.removeLast() }
            // Twice at once is one press of a hand that insists.
            if let last = steps.last, last == step, case .press = step.act, step.app == "com.apple.finder" { continue }
            steps.append(step)
        }
        // An app that was only gone through.
        return steps.enumerated().filter { index, step in
            guard case .open = step.act else { return true }
            let next = steps.dropFirst(index + 1).first
            return next != nil && next?.app == step.app
        }.map(\.element)
    }

    /// With the document they were typed from: where each value stands in it,
    /// and without the steps that only looked at it.
    public func read(from paper: URL, text: String) -> Shown {
        var copy = self
        copy.steps = steps.map { step in
            if case .attach(_, _, _, let file) = step.act, Self.isNamed(file, paper) {
                var step = step
                step.source = .paper
                return step
            }
            guard case .write(let typed, _) = step.act, let literal = Self.literal(typed, in: text) else { return step }
            var step = step
            (step.source, step.literal) = (.paper, literal)
            return step
        }
        guard copy.steps.contains(where: { $0.source == .paper }) else { return self }
        copy.steps.removeAll { Self.viewers.contains($0.app.lowercased()) }
        if let first = copy.steps.first, case .open = first.act {} else if let first = copy.steps.first {
            copy.steps.insert(Step(.open, app: first.app, appName: first.appName, page: first.page), at: 0)
        }
        copy.paper = paper
        return copy
    }

    /// A page may cut a long name in its middle, "facture-gar…2024.pdf", or say
    /// it after the name of its button, "Choisir un fichier : soin-01.pdf".
    public static func isNamed(_ shown: String, _ paper: URL) -> Bool {
        let name = plain(paper.lastPathComponent), parts = plain(shown).split(separator: "\u{2026}", omittingEmptySubsequences: false).map(String.init)
        if parts.count == 2, parts[0].count + parts[1].count >= 6 { return name.hasPrefix(parts[0]) && name.hasSuffix(parts[1]) }
        return plain(shown) == name || plain(shown).hasSuffix(": " + name)
    }

    /// Something was typed, and none of it stands in the document: the others
    /// would all get the same.
    public var isBlind: Bool {
        let typed = steps.filter { if case .write = $0.act { true } else { false } }
        return !typed.isEmpty && !typed.contains { $0.source == .paper }
    }
    /// A file that was attached and is not the document.
    public var otherFile: String? {
        steps.lazy.compactMap { if case .attach(_, _, _, let file) = $0.act, $0.source != .paper { file } else { nil } }.first
    }
    /// Whether a document has to be read before it is done for it.
    public var needsReading: Bool { steps.contains { if case .attach = $0.act { false } else { $0.source != .same } } }

    /// These steps for this very document: what is attached is this file.
    public static func placed(_ steps: [Step], for paper: URL, mark: String?) -> [Step] {
        steps.map { step in
            var step = step
            step.mark = mark
            if case .attach(let role, let name, let rank, _) = step.act, step.source == .paper { step.act = .attach(role: role, name: name, rank: rank, file: paper.path) }
            return step
        }
    }

    // MARK: Values

    static func plain(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).replacingOccurrences(of: "\u{2019}", with: "'")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Where these words stand in the document, as it writes them; nil when it
    /// does not say them.
    static func literal(_ typed: String, in text: String) -> String? {
        let wanted = plain(typed)
        guard !wanted.isEmpty else { return nil }
        if !days(typed).isEmpty {
            return dates(in: text).first { found in !Set(days(typed)).isDisjoint(with: days(found)) }
        }
        if let amount = amount(typed) { return amounts(in: text).first { self.amount($0) == amount } }
        guard wanted.count > 1 else { return nil }
        let pattern = "(?<![\\p{L}\\p{N}])" + wanted.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "\\s+") + "(?![\\p{L}\\p{N}])"
        let folded = text.folding(options: [.diacriticInsensitive], locale: nil).replacingOccurrences(of: "\u{2019}", with: "'")
        guard let hit = folded.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { return nil }
        guard folded.count == text.count else { return String(folded[hit]) }
        let start = folded.distance(from: folded.startIndex, to: hit.lowerBound), length = folded.distance(from: hit.lowerBound, to: hit.upperBound)
        let from = text.index(text.startIndex, offsetBy: start)
        return String(text[from..<text.index(from, offsetBy: length)])
    }

    /// The value for another document, written the way the first was typed; nil
    /// when it is not of the same kind.
    static func written(_ value: String, like typed: String) -> String? {
        let value = value.trimmingCharacters(in: CharacterSet(charactersIn: " \u{a0}\u{202f}.,;:\n"))
        guard !value.isEmpty else { return nil }
        if !days(typed).isEmpty {
            // "Le 2 avril 2026" is one date; "du 4 mai au 21 mai 2026" is not.
            let inside = dates(in: value)
            let isAlone = inside.count == 1 && !plain(value).replacingOccurrences(of: inside[0], with: "").contains(where: \.isNumber)
            guard let day = days(value).first ?? (isAlone ? days(inside[0]).first : nil), let style = styles.first(where: { style in days(typed).contains { format($0, style) == plainDate(typed) } }) else { return nil }
            return format(day, style)
        }
        if let shown = amount(typed) {
            guard let amount = amount(value) else { return nil }
            var text = String(format: typed.contains(where: { ",.".contains($0) }) || amount != amount.rounded() ? "%.2f" : "%.0f", amount)
            if typed.contains(",") || !typed.contains(".") && Tongue.current == .french { text = text.replacingOccurrences(of: ".", with: ",") }
            _ = shown
            if let sign = typed.first(where: { "€$£".contains($0) }) {
                text = typed.hasPrefix(String(sign)) ? "\(sign)\(text)" : text + (typed.contains(" \(sign)") || typed.contains("\u{a0}\(sign)") ? " " : "") + String(sign)
            }
            return text
        }
        // A reference typed alone: "Facture n° F-1180" is F-1180.
        if !typed.contains(" "), typed.contains(where: \.isNumber), value.contains(" ") {
            let codes = value.split(separator: " ").filter { $0.contains(where: \.isNumber) }
            if codes.count == 1 { return String(codes[0]) }
        }
        if typed == typed.uppercased(), typed != typed.lowercased() { return value.uppercased() }
        // "CABINET DU PARC" on the paper, "Cabinet du Parc" as the person writes.
        if value == value.uppercased(), value != value.lowercased(), typed != typed.uppercased(), value.count > 4 { return titled(value) }
        return value
    }

    private static func titled(_ text: String) -> String {
        let small: Set = ["de", "du", "des", "la", "le", "les", "et", "en", "au", "aux", "of", "the", "and"]
        return text.lowercased().split(separator: " ").enumerated().map { index, word in
            index > 0 && small.contains(String(word)) ? String(word) : word.split(separator: "-").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: "-")
        }.joined(separator: " ")
    }

    // MARK: Dates and amounts

    struct Day: Hashable { var year: Int, month: Int, day: Int }
    private static let styles = ["dd/MM/yyyy", "d/M/yyyy", "dd/MM/yy", "dd-MM-yyyy", "dd.MM.yyyy", "yyyy-MM-dd", "MM/dd/yyyy", "M/d/yyyy", "d MMMM yyyy", "dd MMMM yyyy", "MMMM d, yyyy", "MMM d, yyyy", "d MMM yyyy"]
    private static let months = [
        ["janvier", "january", "janv", "jan"], ["fevrier", "february", "fevr", "fev", "feb"], ["mars", "march", "mar"], ["avril", "april", "avr", "apr"], ["mai", "may"], ["juin", "june", "jun"],
        ["juillet", "july", "juil", "jul"], ["aout", "august", "aug"], ["septembre", "september", "sept", "sep"], ["octobre", "october", "oct"], ["novembre", "november", "nov"], ["decembre", "december", "dec"],
    ]
    private static let dateForms = {
        let month = "(?:" + months.joined().sorted { $0.count > $1.count }.joined(separator: "|") + ")\\.?"
        return ["\\d{4}-\\d{2}-\\d{2}", "\\d{1,2}[/.-]\\d{1,2}[/.-](?:\\d{4}|\\d{2})(?!\\d)", "\\d{1,2}(?:er|st|nd|rd|th)? \(month) \\d{4}", "\(month) \\d{1,2}(?:st|nd|rd|th)?,? \\d{4}"]
    }()

    private static func plainDate(_ text: String) -> String { plain(text) }

    private static func format(_ day: Day, _ style: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: Tongue.current == .english ? "en_US" : "fr_FR")
        (formatter.calendar, formatter.dateFormat) = (Calendar(identifier: .gregorian), style)
        return formatter.calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day)).map { plain(formatter.string(from: $0)) } ?? ""
    }

    /// The day a text is, and nothing else; two for 03/04/2026, which is not
    /// the same day everywhere.
    static func days(_ text: String) -> [Day] {
        let said = plain(text)
        guard dateForms.contains(where: { said.range(of: "^\($0)$", options: .regularExpression) != nil }) else { return [] }
        let numbers = said.split { !$0.isNumber }.compactMap { Int($0) }
        func day(_ y: Int, _ m: Int, _ d: Int) -> Day? { (1...12).contains(m) && (1...31).contains(d) ? Day(year: y < 100 ? 2000 + y : y, month: m, day: d) : nil }
        if let month = months.firstIndex(where: { $0.contains { name in said.range(of: "(?<![a-z])\(name)(?![a-z])", options: .regularExpression) != nil } }) {
            guard numbers.count == 2 else { return [] }
            return [numbers[0] > 31 ? day(numbers[0], month + 1, numbers[1]) : day(numbers[1], month + 1, numbers[0])].compactMap { $0 }
        }
        guard numbers.count == 3 else { return [] }
        if numbers[0] > 31 { return [day(numbers[0], numbers[1], numbers[2])].compactMap { $0 } }
        let both = [day(numbers[2], numbers[1], numbers[0]), day(numbers[2], numbers[0], numbers[1])].compactMap { $0 }
        return Tongue.current == .english ? both.reversed() : both
    }

    static func dates(in text: String) -> [String] { hits(dateForms.map { "(?<![\\d/.-])\($0)" }.joined(separator: "|"), plain(text)) }

    /// "48,90 €" as 48.9; nil for a text that is no amount.
    static func amount(_ text: String) -> Double? {
        let bare = text.filter { !$0.isWhitespace && !"€$£".contains($0) }.replacingOccurrences(of: "EUR", with: "")
        guard bare.range(of: "^\\d{1,3}(?:[.,]?\\d{3})*(?:[.,]\\d{1,2})?$|^\\d+(?:[.,]\\d{1,2})?$", options: .regularExpression) != nil else { return nil }
        var digits = bare
        if let mark = bare.lastIndex(where: { ",.".contains($0) }) {
            let cents = bare[bare.index(after: mark)...]
            digits = bare[..<mark].filter(\.isNumber) + (cents.count == 3 ? "" : ".") + cents
        }
        return Double(digits)
    }

    static func amounts(in text: String) -> [String] { hits("(?<![\\d,./-])\\d{1,3}(?:[ .]\\d{3})*(?:[.,]\\d{1,2})?(?![\\d/-])(?: ?€)?|(?<![\\d,./-])\\d+(?:[.,]\\d{1,2})?(?![\\d/-])(?: ?€)?", plain(text)) }

    private static func hits(_ pattern: String, _ text: String) -> [String] {
        guard let search = try? NSRegularExpression(pattern: pattern) else { return [] }
        return search.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
    }

    // MARK: For another document

    /// The steps with the values of another document. `missing`: the fields it
    /// says nothing sure about; then it is left to the person.
    public func filled(from text: String, shown example: String, model: any ChoosingModel) throws -> (steps: [Step], missing: [String]) {
        var labels: [String] = [], taught: [(label: String, value: String)] = []
        for step in steps where step.source == .paper {
            guard case .write(_, let field) = step.act, !labels.contains(field), let literal = step.literal else { continue }
            labels.append(field)
            taught.append((field, literal))
        }
        let found = labels.isEmpty ? [] : try model.fill(labels, from: text, like: (example, taught))
        var missing: [String] = []
        let steps = try steps.map { step -> Step in
            var step = step
            switch (step.act, step.source) {
            case (.write(let typed, let field), .paper):
                guard let value = found.first(where: { $0.label == field })?.value, let written = Self.written(value, like: typed) else { missing.append(field); return step }
                // The price of the thing, when what was typed is what was paid in all: asked, not written.
                if let counted = Self.counted(text, like: typed, for: field, shown: example), counted != written { missing.append(field); return step }
                step.act = .write(written, field: field)
            case (.choose(let old, let field, let among), .judged):
                guard let pick = try Self.judged(text, field: field, among: among, model: model) else { missing.append(field); return step }
                _ = old
                step.act = .choose(pick, field: field, among: among)
            default: break
            }
            return step
        }
        return (steps, missing)
    }

    /// What the code reads as the total of a document, or as its date, when that
    /// is what the person typed for the one they showed; nil when it is not.
    static func counted(_ text: String, like typed: String, for field: String, shown example: String) -> String? {
        if let day = days(typed).first {
            // Another date than the one it was made on.
            guard Habit.plain(field).range(of: "\\b(?:echeance|limite|avant|fin|livraison|livre|expir\\w*|paiement|prelevement|naissance|depart|arrivee|retour|debut|due|end|start|delivery|birth|until)\\b", options: .regularExpression) == nil else { return nil }
            func made(_ text: String) -> Day? { Pile.day(in: text).map { Day(year: $0.year, month: $0.month, day: $0.day) } }
            guard made(example) == day, let other = made(text) else { return nil }
            return written(String(format: "%02d/%02d/%04d", Tongue.current == .english ? other.month : other.day, Tongue.current == .english ? other.day : other.month, other.year), like: typed)
        }
        // The only price there is, is the total.
        let prices = Set(example.split(separator: "\n").flatMap { Pile.amounts(String($0)).map(\.cents) })
        guard let amount = amount(typed), Pile.amount(in: example) ?? (prices.count == 1 ? prices.first : nil) == Int((amount * 100).rounded()), let cents = Pile.amount(in: text) else { return nil }
        return written(String(format: "%d.%02d", cents / 100, cents % 100), like: typed)
    }

    /// "Choisir", "Select…", "--": what a list says before anything is picked.
    static func isPrompt(_ entry: String) -> Bool {
        let plain = Habit.plain(entry)
        // "-- Poste --", "[Poste]".
        if entry.range(of: "^\\s*(?:[-–—]{2,}|\\[|<).*(?:[-–—]{2,}|\\]|>)\\s*$", options: .regularExpression) != nil { return true }
        return plain.isEmpty || plain.range(of: "^(?:choisi(?:r|ssez|s)|selectionne[rz]?|veuillez|faites|aucune?|please|choose|select|pick|none)\\b", options: .regularExpression) != nil
    }

    /// The entry of a list this document is a case of: asked as one choice, and
    /// entry by entry, for one choice among many spreads its certainty. Nil
    /// when that is not sure.
    static func judged(_ text: String, field: String, among all: [String], model: any ChoosingModel) throws -> String? {
        let among = all.filter { !isPrompt($0) }
        guard (2...24).contains(among.count) else { return nil }
        let about = "A document:\n\(text.prefix(1200))"
        let ranked = try model.rank("Which entry of the list “\(field)” is right for this document?", about: about, options: among, none: "None of them")
        let each = try model.sure(among.map { "Does this document belong under “\($0)”?" }, about: about)
        guard each.count == among.count else { return nil }
        let sums = zip(ranked.options, each).map { ($0 + $1) / 2 }, order = sums.indices.sorted { sums[$0] > sums[$1] }
        guard sums[order[0]] >= 0.5, sums[order[0]] - sums[order[1]] >= 0.25 else { return nil }
        return among[order[0]]
    }

    /// Lists are left to d1, but for one where it is sure of another entry than
    /// the person took: that list does not say what the document is, and the
    /// same entry is taken each time.
    public func judging(_ text: String, model: any ChoosingModel) throws -> Shown {
        var copy = self
        copy.steps = try steps.map { step in
            guard case .choose(let picked, let field, let among) = step.act, among.filter({ !Self.isPrompt($0) }).count >= 2, try Self.judged(text, field: field, among: among, model: model) ?? picked == picked else { return step }
            var step = step
            step.source = .judged
            return step
        }
        return copy
    }

    /// The same steps with other words in the one place that was typed in; nil
    /// when there is none, or more than one.
    public func with(_ words: String) -> [Step]? {
        let places = steps.indices.filter { if case .write = steps[$0].act { true } else { false } }
        guard places.count == 1, case .write(_, let field) = steps[places[0]].act else { return nil }
        var copy = steps
        copy[places[0]].act = .write(words, field: field)
        return copy
    }
}

// MARK: - In words

extension Shown.Step {
    /// Leads on to the next page, or sends it off.
    var sends: Bool {
        switch act {
        case .press(let role, _, _): !Shown.toggles.contains(role)
        case .keys(let keys): keys == "return"
        default: false
        }
    }

    public var title: String {
        switch act {
        case .press where each != nil:
            wants.map { Tongue.say("« \(each!.label) » : \($0)", "“\(each!.label)”: \($0)") } ?? Tongue.say("Cliquer sur « \(each!.label) » au bon résultat", "Click “\(each!.label)” at the right result")
        case .press(_, let name, _): Tongue.say("Cliquer sur « \(name) »", "Click “\(name)”")
        case .attach(_, _, _, let file):
            source == .paper && !file.contains("/") ? Tongue.say("Joindre le document", "Attach the document") : Tongue.say("Joindre « \((file as NSString).lastPathComponent) »", "Attach “\((file as NSString).lastPathComponent)”")
        case .taken(let paper, _, _), .holding(let paper, _, _): Tongue.say("Vérifier « \(paper) »", "Check “\(paper)”")
        case .menu(let path): Tongue.say("Choisir « \(path.joined(separator: " › ")) »", "Choose “\(path.joined(separator: " › "))”")
        case .write(_, let field) where source == .cell: Tongue.say("Recopier « \(field) » du tableau", "Copy “\(field)” from the table")
        case .choose(_, let field, _) where source == .cell: Tongue.say("Choisir dans « \(field) » ce que dit le tableau", "Pick what the table says from “\(field)”")
        case .write(let text, let field):
            source == .paper ? Tongue.say("Écrire dans « \(field) » ce que dit le document", "Write what the document says in “\(field)”")
                : Tongue.say("Écrire « \(text.prefix(40)) » dans « \(field) »", "Write “\(text.prefix(40))” in “\(field)”")
        case .choose(let entry, let field, _):
            source == .judged ? Tongue.say("Choisir dans « \(field) » selon le document", "Pick from “\(field)” to suit the document") : Tongue.say("Choisir « \(entry) » dans « \(field) »", "Pick “\(entry)” from “\(field)”")
        case .keys(let keys): Tongue.say("Appuyer sur \(KeyCombo(machine: keys)?.display ?? keys)", "Press \(KeyCombo(machine: keys)?.display ?? keys)")
        case .open: Tongue.say("Ouvrir \(appName)", "Open \(appName)")
        }
    }
}

extension Shown {
    /// What Nacre understood, once the person is through.
    public var told: String {
        let list = lines.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        return Tongue.say("J’ai retenu « \(name) » :\n", "I’ll remember “\(name)”:\n") + list
    }

    /// The steps in words: what comes from the document is one line, not one a field.
    public var lines: [String] {
        var lines: [String] = [], blanks: [String] = []
        func close() {
            guard !blanks.isEmpty else { return }
            let and = Tongue.say(" et ", " and "), list = blanks.count > 1 ? blanks.dropLast().joined(separator: ", ") + and + blanks.last! : blanks[0]
            lines.append(rows?.list != nil ? Tongue.say("Écrire dans \(list) ce que dit la liste", "Write what the list says in \(list)") : rows == nil ? Tongue.say("Remplir \(list) d’après le document", "Fill in \(list) from the document") : Tongue.say("Remplir \(list) d’après le tableau", "Fill in \(list) from the table"))
            blanks = []
        }
        for step in steps {
            switch (step.act, step.source) {
            case (.write(_, let field), .paper), (.choose(_, let field, _), .judged), (.write(_, let field), .cell), (.choose(_, let field, _), .cell): blanks.append(Tongue.say("« \(field) »", "“\(field)”"))
            case (.choose(let entry, let field, _), .same):
                close()
                lines.append(paper == nil && rows == nil ? step.title : Tongue.say("Choisir toujours « \(entry) » dans « \(field) »", "Always pick “\(entry)” from “\(field)”"))
            // Said before it is done again: a value the document does not hold is typed for each of them.
            case (.write(let typed, let field), .same) where paper != nil || rows != nil:
                close()
                lines.append(Tongue.say("Écrire toujours « \(typed) » dans « \(field) »", "Always write “\(typed)” in “\(field)”"))
            default: close(); lines.append(step.title)
            }
        }
        close()
        return lines
    }

    public enum Ask: Equatable, Sendable {
        /// "Regarde, je te montre comment déclarer mes soins".
        case watch(name: String?)
        /// "C'est fini".
        case done
        /// "Fais pareil pour les autres".
        case others
        /// "Fais pareil avec Zoé et Paul".
        case with([String])
        /// "Refais ce que je t'ai montré".
        case again
        case list
        case forget(String?)
    }

    private typealias W = Wording

    public static func read(_ request: String, watching: Bool = false) -> Ask? {
        let said = W.cut("^\\W*(?:(?:bon|alors|ok|okay|nacre|dis|voilà|tiens|hey|so|well|now|maintenant|et|and|then)[ ,:]+)+(?=\\S)", request.replacingOccurrences(of: "\u{2019}", with: "'"), with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: " .!?…\n"))
        if watching, W.whole("(?:c'est|j'ai|voilà,? c'est|ça y est,? (?:c'est|j'ai)|et c'est) ?(?:fini|terminé|bon|tout|fait)|voilà|ça y est|fini|terminé|stop|arrête(?: de regarder)?|(?:that's (?:it|all)|(?:i'm |all )?done|finished|stop(?: watching)?|there you go)", said) != nil { return .done }
        if let hit = W.whole("(?:regarde(?:-moi)?|observe|apprends|watch(?: me| closely)?|look|learn)(?: bien)?(?:[ ,:]+(?:et )?(?:(?:je vais |je )?(?:te |vais te )?montre[r]?|ce que je fais|(?:i'll|i will|let me|i'm going to) show you|what i do|how i do (?:it|this)))?(?:[ ,:]+(?:une fois[ ,:]*)?(?:comment|how)(?: (?:je |on |faire pour |i |to |you |we ))? ?(.+?))?(?:,? une (?:seule )?fois|,? once)?", said) {
            // "Regarde" alone, or "regarde mes mails", is another request.
            let name = hit[1].map(Self.named)
            guard name != nil || W.has("montre|je fais|show you|i do\\b", said) else { return nil }
            return .watch(name: name)
        }
        if let hit = W.whole("(?:je (?:vais )?te montre(?:r)?|laisse-moi te montrer|(?:let me|i'll|i will) show you)(?:[ ,:]+(?:comment|how)(?: (?:je |on |faire pour |i |to |you |we ))? ?(.+?))?(?:,? une (?:seule )?fois|,? once)?", said) { return .watch(name: hit[1].map(Self.named)) }
        let same = "(?:fais|refais|continue)(?: la)? (?:pareil|même chose|de même|ça|comme ça|idem)|(?:refais|fais)-le|continue|même chose|pareil|do (?:the same(?: thing)?|it|that|likewise)(?: again)?|same(?: thing)?"
        if W.whole("(?:\(same)) (?:pour|avec|sur|for|with|to) (?:(?:tou(?:s|tes) )?les (?:\\d+ )?(?:autres|suivant(?:e)?s)|le reste|tout le reste|(?:all )?the (?:others?|rest|other ones|remaining ones))(?: \\p{L}+){0,3}|fais (?:les autres|le reste|la suite)|occupe-toi (?:des autres|du reste)|(?:do|finish) the (?:others|rest)", said) != nil { return .others }
        if let hit = W.whole("(?:\(same)) (?:pour|avec|for|with) (.{2,120})", said)?[1] {
            let words = hit.replacingOccurrences(of: ",? (?:et|puis|and|then) ", with: ", ", options: [.regularExpression, .caseInsensitive]).components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return words.isEmpty ? nil : .with(words)
        }
        if W.whole("(?:refais|fais|recommence|répète) (?:ce que je (?:t'ai|viens de te) (?:montré|montrer)|comme je (?:t'ai|viens de te) (?:montré|montrer))|(?:do|repeat) what i (?:showed|just showed) you", said) != nil { return .again }
        if W.whole("(?:qu'est-ce que je t'ai (?:montré|appris)|(?:liste|montre)(?:-moi)? ce que je t'ai (?:montré|appris)|what (?:have i shown|did i (?:show|teach)) you)", said) != nil { return .list }
        if let hit = W.whole("(?:oublie|forget) (?:(ce que je t'ai (?:montré|appris)|what i (?:showed|taught) you)|(?:comment|how to) (.+))", said) { return .forget(hit[2].map(Self.named)) }
        return nil
    }

    /// Kept as it was said: "déclare mes soins", "déclarer mes soins".
    static func named(_ said: String) -> String { said.trimmingCharacters(in: .whitespaces) }

    private static let insisting = "(?i)[ ,]*(?:quand m[eê]me|[aà] nouveau|encore une fois|une nouvelle fois|m[eê]me ceux d[eé]j[aà] faits|anyway|once more|again)[ .!]*$"
    /// "Déclare mes soins quand même": those that are done, too.
    public static func insists(_ request: String) -> Bool { request.range(of: insisting, options: .regularExpression) != nil }

    /// "Déclare mes soins", once "déclarer mes soins" was shown.
    public static func named(_ request: String, in all: [Shown]) -> Shown? {
        // "Déclare ce soin" is the same task as "déclarer mes soins", for one of them.
        let small: Set = ["de", "du", "des", "le", "la", "les", "l", "d", "un", "une", "mon", "ma", "mes", "ce", "cet", "cette", "ces", "the", "a", "an", "my", "this", "that", "these", "those"]
        func bare(_ said: String) -> [String] {
            Habit.plain(said).split(separator: " ").map(String.init).filter { !small.contains($0) }.enumerated().map { $0.offset > 0 && $0.element.count > 3 && $0.element.hasSuffix("s") ? String($0.element.dropLast()) : $0.element }
        }
        // "Déclare" and "déclarer", "remplis" and "remplir": one verb.
        let endings: Set = ["", "e", "es", "er", "ez", "ons", "s", "t", "r", "re", "is", "it", "ir", "ing"]
        func isSameVerb(_ one: String, _ other: String) -> Bool {
            if one == other { return true }
            if Tongue.current == .french, let verb = Relay.infinitive(one), verb == Relay.infinitive(other) { return true }
            let stem = one.commonPrefix(with: other).count
            return stem >= 4 && endings.contains(String(one.dropFirst(stem))) && endings.contains(String(other.dropFirst(stem)))
        }
        let wanted = bare(request.replacingOccurrences(of: insisting, with: "", options: .regularExpression))
        guard let verb = wanted.first else { return nil }
        return all.sorted { $0.made > $1.made }.first { shown in
            let name = bare(shown.name)
            return name.first.map { isSameVerb($0, verb) } ?? false && name.dropFirst() == wanted.dropFirst()
        }
    }

    public static func listed(_ all: [Shown]) -> String {
        if all.isEmpty { return Tongue.say("Rien pour l’instant. Dis « regarde, je te montre », fais-le une fois, puis « c’est fini ».", "Nothing yet. Say “watch, I’ll show you”, do it once, then “done”.") }
        return Tongue.say("Ce que tu m’as montré :\n", "What you showed me:\n") + all.sorted { $0.made > $1.made }.map { Tongue.say("• \($0.name) (\($0.steps.count) étapes)", "• \($0.name) (\($0.steps.count) steps)") }.joined(separator: "\n")
    }
}

// MARK: - Doing it again

extension Shown {
    public enum Move: Sendable {
        case act([PlannedAction], Element?)
        /// Already so.
        case nothing
        /// Not there, or not yet.
        case missing(String)
    }

    /// The control this step was made on, on the screen of now.
    static func control(_ name: String, role: String, rank: Int?, in screen: [Element]) -> Element? {
        let live = screen.filter { $0.enabled && $0.menu == nil }
        var same = live.filter { $0.shownName == name && $0.role == role }
        if same.isEmpty { same = live.filter { $0.shownName == name && !["AXStaticText", "AXHeading"].contains($0.role) } }
        if same.isEmpty { same = live.filter { $0.role == role && plain($0.shownName) == plain(name) } }
        if same.count > 1, let rank, rank < same.count { return same.sorted { ($0.y, $0.x) < ($1.y, $1.x) }[rank] }
        return same.count == 1 ? same[0] : nil
    }

    public static func rank(of element: Element, in screen: [Element]) -> Int? {
        let same = screen.filter { $0.enabled && $0.menu == nil && $0.shownName == element.shownName && $0.role == element.role }.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        return same.count > 1 ? same.firstIndex { $0.x == element.x && $0.y == element.y } : nil
    }

    static func place(_ page: String?) -> String? {
        page.flatMap { URLComponents(string: $0) }.map { ($0.host ?? "") + $0.path }
    }

    /// `holds`: what a field has in it now. `said`: what the page answered, when
    /// it did not take a document.
    public static func move(_ step: Step, screen: [Element], app: FrontAppInfo?, page: String?, said: String? = nil, holds: (Element) -> String?) -> Move {
        let isThere = app.map { ($0.bundleId ?? $0.name).lowercased() == step.app.lowercased() } ?? false
        if case .open = step.act {
            if isThere, step.page == nil || place(step.page) == place(page) { return .nothing }
            // The search field is on every page of a shop: no need to go back to the first.
            if isThere, step.staysInTab == true, let field = step.until, let host = URLComponents(string: step.page ?? "")?.host, host == page.flatMap({ URLComponents(string: $0)?.host }),
                screen.contains(where: { isField($0) && plain($0.label) == plain(field) }) { return .nothing }
            if let address = step.page {
                // Only over a page of the same site.
                if step.staysInTab == true, isThere, let host = URLComponents(string: address)?.host, host == page.flatMap({ URLComponents(string: $0)?.host }) {
                    return .act([.press(KeyCombo(modifiers: ["command"], key: "l")), .type(text: address, into: nil), .press(KeyCombo(modifiers: [], key: "return"))], nil)
                }
                return .act([.openURL(url: address, browser: nil)], nil)
            }
            return .act([.open(app: AppRef(bundleId: step.app, name: step.appName))], nil)
        }
        guard isThere else { return .missing(Tongue.say("Je ne vois pas \(step.appName) devant.", "I can\u{2019}t see \(step.appName) in front.")) }
        func lost(_ name: String) -> Move { .missing(Tongue.say("Je ne retrouve pas « \(name) » ici.", "I can\u{2019}t find “\(name)” here.")) }
        switch step.act {
        case .open: return .nothing
        case .holding(let paper, let fields, let values):
            guard let wrong = wrong(fields, values, screen: screen, holds: holds) else { return .nothing }
            return .missing(Tongue.say("Pour « \(paper) », la case « \(wrong.field) » n’a pas pris « \(wrong.value) » : je n’ai rien envoyé.", "For “\(paper)”, the field “\(wrong.field)” did not take “\(wrong.value)”, so I sent nothing."))
        case .taken(let paper, let fields, let values):
            guard Self.isStillThere(fields, values, screen: screen, holds: holds) else { return .nothing }
            let why = said.map { Tongue.say(" Il dit : « \($0) »", " It says: “\($0)”") } ?? Tongue.say(" Les cases sont encore remplies.", " The fields are still filled in.")
            return .missing(Tongue.say("Le site n’a pas pris « \(paper) ».", "The site did not take “\(paper)”.") + why)
        case .press(let role, let name, let rank):
            guard let control = control(name, role: role, rank: rank, in: screen) else {
                if let field = step.until, screen.contains(where: { isField($0) && plain($0.label) == plain(field) }) { return .nothing }
                return lost(name)
            }
            if let on = step.turnsOn, let now = holds(control), (now == "1") == on { return .nothing }
            return .act([.click(element: control, x: control.center.x, y: control.center.y)], control)
        case .menu(let path): return .act([.openURL(url: MacControl.menu([path.joined(separator: " › ")]).address, browser: nil)], nil)
        case .keys(let keys): return KeyCombo(machine: keys).map { .act([.press($0)], nil) } ?? .nothing
        case .choose(let entry, let field, _): return .act([.openURL(url: MacControl.pick(entry, field).address, browser: nil)], nil)
        case .attach(let role, let name, let rank, let file):
            // A file goes to the site it was shown with, and to no other.
            if let there = step.page, URLComponents(string: there)?.host != page.flatMap({ URLComponents(string: $0)?.host }) {
                return .missing(Tongue.say("Cette page n’est pas celle où tu as joint le document : je ne joins rien.", "This isn\u{2019}t the page you attached the document to, so I won\u{2019}t attach anything."))
            }
            // Its name is what it holds: a file from before may still be in it.
            let live = screen.filter { $0.enabled && $0.menu == nil && $0.role == role }
            guard let button = control(name, role: role, rank: rank, in: screen) ?? live.first(where: { $0.shownName.range(of: "[^/\\s]\\.[A-Za-z0-9]{2,5}$", options: .regularExpression) != nil }) else { return lost(name) }
            return .act([.click(element: button, x: button.center.x, y: button.center.y), .openURL(url: MacControl.give((file as NSString).lastPathComponent).address, browser: nil)], button)
        case .write(let text, let field):
            let fields = screen.filter { isField($0) && $0.enabled }
            guard let place = fields.first(where: { $0.label == field }) ?? fields.first(where: { plain($0.label) == plain(field) }) else { return lost(field) }
            let old = holds(place) ?? ""
            if plain(old) == plain(text) { return .nothing }
            let then: [PlannedAction] = step.picks == true ? [.openURL(url: MacControl.suggest(text, field).address, browser: nil)] : []
            // What is still in it goes.
            if !old.isEmpty, place.role != "AXDateTimeArea" { return .act([.click(element: place, x: place.center.x, y: place.center.y), .press(KeyCombo(modifiers: ["command"], key: "a")), .type(text: text, into: nil)] + then, place) }
            return .act([.type(text: text, into: place)] + then, place)
        }
    }

    /// All that was typed is still in its fields.
    public static func isStillThere(_ fields: [String], _ values: [String], screen: [Element], holds: (Element) -> String?) -> Bool {
        let live = screen.filter(isField)
        return !fields.isEmpty && zip(fields, values).allSatisfy { field, value in
            live.first { plain($0.label) == plain(field) }.flatMap(holds).map { plain($0) == plain(value) } ?? false
        }
    }

    /// The first of these fields that holds something else than what was meant
    /// for it; one that is on a page before this one is no longer there to tell.
    /// A field may write a value its own way: only letters and figures count.
    public static func wrong(_ fields: [String], _ values: [String], screen: [Element], holds: (Element) -> String?) -> (field: String, value: String)? {
        func bare(_ text: String) -> String { plain(text).filter { $0.isLetter || $0.isNumber } }
        let live = screen.filter { isField($0) || $0.role == "AXPopUpButton" }
        return zip(fields, values).first { field, value in
            guard let place = live.first(where: { plain($0.label) == plain(field) }), let text = holds(place) else { return false }
            return bare(text) != bare(value)
        }.map { ($0.0, $0.1) }
    }

    /// Whether the page is still the one that was to be sent: some of these are
    /// typed fields on it, and they hold what was typed.
    public static func hasNotMoved(_ fields: [String], _ values: [String], screen: [Element], holds: (Element) -> String?) -> Bool {
        let typed = zip(fields, values).filter { field, _ in screen.contains { isField($0) && plain($0.label) == plain(field) } }
        return isStillThere(typed.map(\.0), typed.map(\.1), screen: screen, holds: holds)
    }

    /// See `RelayRun.Send`.
    public static func send(_ button: Element, step: Step, screen: [Element], parts: some Sequence<Relay.Part>) -> RelayRun.Send? {
        guard isSentInRun(button, step: step, screen: screen) else { return nil }
        let marks = Set(parts.compactMap { if case .redo(let next) = $0 { next.mark } else { nil } })
        return RelayRun.Send(key: [button.role, plain(button.shownName), place(step.page) ?? ""].joined(separator: "|"), others: marks.subtracting([step.mark ?? ""]).count)
    }

    /// Whether one yes to this button is enough for all the documents of a run:
    /// it sends off a form on a page. Not where money or a message leaves, where
    /// something is signed or thrown away: each of these has its own question.
    public static func isSentInRun(_ button: Element, step: Step, screen: [Element]) -> Bool {
        guard step.page != nil, step.mark != nil, step.sends, case .press(_, let name, _) = step.act, plain(name) == plain(button.shownName) else { return false }
        func words(_ text: String) -> [String] { plain(text).split { !$0.isLetter && !$0.isNumber }.map(String.init) }
        let said = words(button.shownName)
        guard let verb = said.first, ["envoyer", "soumettre", "transmettre", "valider", "deposer", "declarer", "send", "submit"].contains(verb) else { return false }
        let each: Set = ["argent", "iban", "bic", "rib", "virement", "virements", "beneficiaire", "beneficiaires", "carte", "cvv", "cvc", "cryptogramme", "paiement", "payer", "paye", "acheter", "achat", "commande", "commander", "panier", "don", "signer", "signature", "supprimer", "resilier", "resiliation", "destinataire", "destinataires", "objet", "cc", "cci",
            "money", "transfer", "beneficiary", "payee", "card", "payment", "pay", "buy", "purchase", "order", "checkout", "basket", "cart", "donate", "sign", "delete", "cancel", "recipient", "recipients", "subject", "bcc"]
        // What the form asks for and what it is called, not the menus around it.
        let here = screen.filter { $0.menu == nil && (isField($0) || ["AXHeading", "AXPopUpButton", "AXButton"].contains($0.role) || toggles.contains($0.role)) }
        return each.isDisjoint(with: said) && each.isDisjoint(with: here.flatMap { words($0.shownName) })
    }

    /// What a page answers when it refuses: a line that came once this document
    /// was sent, else one that sounds like a refusal and was not there at first.
    public static func refusal(in lines: [String], before: Set<String>, first: Set<String>) -> String? {
        func isSentence(_ line: String) -> Bool { (8...160).contains(line.count) && line.contains(" ") }
        let words = "(?i)erreur|invalide|incorrecte?|mal remplie?|obligatoire|requise?|refus|impossible|manqu|doit |doivent|devez|dépass|au-delà|expir|déjà|\\binvalid|required|must |error|cannot|can't|not allowed|too (?:long|large|old)|missing|already"
        func refuses(_ line: String) -> Bool { line.range(of: words, options: .regularExpression) != nil }
        let new = lines.filter { isSentence($0) && !before.contains($0) }
        return new.first(where: refuses) ?? new.first ?? lines.first { isSentence($0) && !first.contains($0) && refuses($0) }
    }

    /// What a page says when it empties the form and still did not take it: only
    /// a line that came with this document, in words that leave little doubt.
    /// The line that lists what was sent is none.
    public static func refusalAnyway(in lines: [String], before: Set<String>, values: [String]) -> String? {
        let words = "(?i)\\berreur|invalide\\b|\\bincorrect|\\brefusée?s?\\b|\\bimpossible\\b|n['’]a pas (?:pu|été)|n['’]est pas (?:accept|valide|recevable)|\\bdépasse|\\bau-delà d|\\bexpirée?\\b|\\bdéjà (?:été |fait l['’]objet|enregistr|déclar|saisi|remboursé|envoy|transmis)|\\berror\\b|\\binvalid\\b|\\bfailed\\b|\\brejected\\b|could(?:n['’]t| not)|can(?:['’]t|not) be|\\bnot (?:been )?(?:saved|accepted|recorded|valid)|\\balready (?:been |submitted|registered|entered|exists)"
        return lines.first { line in
            (8...200).contains(line.count) && line.contains(" ") && !before.contains(line) && line.range(of: words, options: .regularExpression) != nil
                && !values.contains { $0.count > 3 && plain(line).contains(plain($0)) }
        }
    }

    /// Whether the page says that it took this document: a new line with one of
    /// its values, as in the list of what was sent, or a word of thanks.
    public static func isListed(_ values: [String], in lines: [String], before: Set<String>) -> Bool {
        let thanks = "(?i)\\bmerci\\b|\\b(?:enregistr|ajout|envoy|transmis)(?:ée?)?s?\\b|\\bbien reçue?\\b|\\b(?:saved|added|sent|submitted|received)\\b|\\bthank"
        return lines.contains { line in
            !before.contains(line) && (values.contains { $0.count > 3 && plain(line).contains(plain($0)) } || line.range(of: thanks, options: .regularExpression) != nil)
        }
    }

    /// The steps for one document, with a look at the fields before they are sent,
    /// page after page, and at whether the site took it: that one only where the
    /// form was seen to empty when the person sent it.
    public func sending(_ steps: [Step], paper: String) -> [Step] {
        var all: [Step] = [], sent: (place: Int, look: Step)?
        var meant: [(field: String, value: String)] = [], typed: [(field: String, value: String)] = []
        for step in steps {
            switch step.act {
            case .write(let text, let field) where !text.isEmpty:
                // Written twice: the last words hold.
                meant.removeAll { $0.field == field }
                meant.append((field, text)); typed.append((field, text))
            case .choose(let entry, let field, _):
                meant.removeAll { $0.field == field }
                meant.append((field, entry))
            default: break
            }
            guard step.sends, !meant.isEmpty else { all.append(step); continue }
            var before = step, after = step
            before.act = .holding(paper: paper, fields: meant.map(\.field), values: meant.map(\.value))
            after.act = .taken(paper: paper, fields: typed.map(\.field), values: typed.map(\.value))
            all += [before, step]
            sent = typed.isEmpty ? nil : (all.count, after)
            (meant, typed) = ([], [])
        }
        if empties == true, let sent { all.insert(sent.look, at: sent.place) }
        return all
    }

    /// One time after the other: the app is opened once, a page as often as the
    /// site has led away from it.
    public static func run(_ times: [[Step]]) -> [Relay.Part] {
        times.enumerated().flatMap { index, steps in
            let first = steps.firstIndex { if case .write = $0.act { true } else { false } }
            return steps.enumerated().filter { place, step in
                if index > 0, place == 0, step.page == nil, case .open = step.act { return false }
                return true
            }.map { place, step in
                var step = step
                let picks = steps.contains { $0.each != nil }
                // A basket belongs to its tab in a private window: the first line stays there too.
                if index > 0 || picks, place == 0 { step.staysInTab = true }
                if let first, place < first, case .press = step.act { step.until = steps[first].field }
                if let first, place == 0, picks, case .open = step.act { step.until = steps[first].field }
                return Relay.Part.redo(step)
            }
        }
    }
}

/// Where they are kept between two launches.
public struct ShownStore: @unchecked Sendable {
    public static let key = "survole.shown"
    static let most = 40
    private let defaults: UserDefaults
    public init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var all: [Shown] {
        get { defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Shown].self, from: $0) } ?? [] }
        nonmutating set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.key) }
    }
    /// The last one of a name holds; what was done under that name stays done.
    public func keep(_ shown: Shown) {
        var shown = shown
        shown.done = all.filter { $0.id == shown.id || $0.name.lowercased() == shown.name.lowercased() }.flatMap { $0.done ?? [] } + (shown.done ?? [])
        all = [shown] + all.filter { $0.id != shown.id && $0.name.lowercased() != shown.name.lowercased() }.prefix(Self.most - 1)
    }
    /// It was done for this document.
    public func did(_ mark: String, _ id: String) { all = all.map { var one = $0; if one.id == id { one.done = ((one.done ?? []).filter { $0 != mark } + [mark]).suffix(2000) }; return one } }
    /// The site said no after all.
    public func undid(_ mark: String, _ id: String) { all = all.map { var one = $0; if one.id == id { one.done?.removeAll { $0 == mark } }; return one } }
    public func forget(_ id: String) { all = all.filter { $0.id != id } }
    public func clear() { all = [] }
}
