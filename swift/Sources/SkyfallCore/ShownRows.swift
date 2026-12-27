import CryptoKit
import Foundation

// ---------------------------------------------------------------------------
// A task shown with one line of a table, and done for the others
//
// What was typed is found in the cells of one line: each field then has its
// column. The other lines need no model: a cell is copied as it stands, or
// written the way the first one was typed.
// ---------------------------------------------------------------------------

extension Shown {
    /// Where the values come from, for a task that goes line by line.
    public struct Rows: Codable, Equatable, Sendable {
        public enum Part: String, Codable, Sendable { case whole, first, rest }
        public struct Column: Codable, Equatable, Sendable {
            public var field: String, index: Int, part: Part
            /// What the head of the table calls it: columns may move.
            public var head: String?
            /// Typed as the cell writes it: "01000" stays 01000.
            public var isCopied: Bool
            /// The entry to pick for what the list calls something else, as the
            /// person said it: "Covoiturage" is "Collecte".
            public var known: [String: String]?
        }
        public var columns: [Column]
        public var hasHead: Bool
        /// The app a plain list stands in, when it is no table.
        public var list: String?
    }

    /// One line, with the mark that keeps it from being entered twice.
    public struct Line: Equatable, Sendable {
        public let name: String, cells: [String], mark: String
    }

    static let sheets: Set<String> = ["com.apple.iwork.numbers", "com.apple.numbers", "com.microsoft.excel"]
    public static func isSheet(_ app: String?) -> Bool { app.map { sheets.contains($0.lowercased()) } ?? false }

    /// What a cell holds: to an assistive app Numbers says where it is as well,
    /// "Rennes, Tableau 1, Rang : 2, Colonne : 2", and only that for an empty one.
    /// `title`: "Tableau 1, 26 rangs, 5 colonnes", "Trips, 1,000 rows, 5 columns".
    public static func bare(_ cell: String, title: String, row: Int, column: Int) -> String {
        let apart = "[\\u202F\\u00A0 ,.\u{2019}']", many = "\\d{1,3}(?:\(apart)?\\d{3})*"
        // Past a thousand the figures come in groups, here and in the place of a cell.
        func grouped(_ number: Int) -> String {
            let figures = Array(String(number))
            return figures.enumerated().map { ($0.offset > 0 && (figures.count - $0.offset) % 3 == 0 ? "\(apart)?" : "") + String($0.element) }.joined()
        }
        let name = title.replacingOccurrences(of: ", \(many) [^,\\d]+, \(many) [^,\\d]+$", with: "", options: .regularExpression)
        let table = name.isEmpty ? "[^,]+" : NSRegularExpression.escapedPattern(for: name)
        return cell.replacingOccurrences(of: "(?:^|, )\(table), [^,\\d]*\(grouped(row)), [^,\\d]*\(grouped(column))$", with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// "Camille Aubert": a form may ask for "Camille" and for "Aubert". Nil for
    /// "Jean Pierre Martin", which could be cut in two places.
    private static func piece(_ cell: String, _ part: Rows.Part) -> String? {
        let cell = cell.trimmingCharacters(in: .whitespacesAndNewlines)
        guard part != .whole else { return cell }
        let words = cell.split(separator: " ").map(String.init), small: Set = ["le", "la", "les", "de", "du", "des", "van", "von", "der", "el", "al", "ben", "da", "di", "dos"]
        guard words.count == 2 || words.count > 2 && words[1..<(words.count - 1)].allSatisfy({ small.contains(plain($0)) }) else { return nil }
        return part == .first ? words[0] : words.dropFirst().joined(separator: " ")
    }

    /// Whether this was typed from that cell; `isCopied`: letter for letter.
    private static func match(_ typed: String, _ cell: String) -> (isCopied: Bool, Void)? {
        guard !cell.isEmpty else { return nil }
        if cell == typed.trimmingCharacters(in: .whitespacesAndNewlines) { return (true, ()) }
        // "Medecin" for "Médecin", "12/03/2026" for "12 mars 2026", "26,50" for "26,50 €".
        return plain(cell) == plain(typed) || written(cell, like: typed).map { plain($0) == plain(typed) } ?? false ? (false, ()) : nil
    }

    /// Whether the first line only says what the columns are: words over dates
    /// and figures. Where all is words, a table is taken to have one.
    static func hasHead(_ table: [[String]]) -> Bool {
        guard let first = table.first, table.count > 1 else { return false }
        func isValue(_ cell: String) -> Bool { cell.contains(where: \.isNumber) || cell.contains("@") }
        var isHead = 0, isLine = 0
        for (index, cell) in first.enumerated() {
            let under = table.dropFirst().compactMap { $0.indices.contains(index) && !$0[index].isEmpty ? $0[index] : nil }
            guard !under.isEmpty, under.filter(isValue).count * 2 > under.count else { continue }
            if isValue(cell) { isLine += 1 } else { isHead += 1 }
        }
        return isHead > 0 || isLine == 0
    }

    /// With the table it was typed from; nil when no line of it holds what was
    /// typed.
    /// `list`: the app that holds it, for a list and not a table.
    public func read(from table: [[String]], list: String? = nil) -> Shown? {
        if let list {
            var copy = self
            copy.steps.removeAll { $0.app.lowercased() == list.lowercased() }
            guard var read = copy.read(from: table) ?? copy.read(from: [["\u{0}"]] + table) else { return nil }
            read.rows?.list = list
            read.rows?.hasHead = false
            read.done = read.lines(of: table).first { line in read.steps.contains { if case .write(let text, _) = $0.act { $0.source == .cell && Self.match(text, line.cells[0]) != nil } else { false } } }.map { [$0.mark] }
            return read
        }
        struct Value { let place: Int, field: String, text: String, isEntry: Bool }
        let values = steps.enumerated().compactMap { place, step -> Value? in
            switch step.act {
            case .write(let text, let field): Value(place: place, field: field, text: text, isEntry: false)
            case .choose(let entry, let field, _): Value(place: place, field: field, text: entry, isEntry: true)
            default: nil
            }
        }
        let hasHead = Self.hasHead(table), heads = hasHead ? table[0] : []
        guard table.count >= 2, values.contains(where: { !$0.isEntry }) else { return nil }
        func columns(_ row: [String]) -> [Int: Rows.Column] {
            var used: Set<String> = [], found: [Int: Rows.Column] = [:]
            for value in values {
                let fits = row.enumerated().compactMap { index, cell -> Rows.Column? in
                    for part in [Rows.Part.whole, .first, .rest] where part == .whole || !value.isEntry {
                        guard let words = Self.piece(cell, part), let match = Self.match(value.text, words) else { continue }
                        return Rows.Column(field: value.field, index: index, part: part, head: heads.indices.contains(index) && !heads[index].isEmpty ? heads[index] : nil, isCopied: match.isCopied)
                    }
                    return nil
                }
                // "2" in two columns: the one that is called like the field, else the first that is free.
                let words = Set(Self.plain(value.field).split(separator: " ").filter { $0.count > 2 })
                let named = fits.first { fit in fit.head.map { !words.isDisjoint(with: Self.plain($0).split(separator: " ")) } ?? false }
                guard let fit = named ?? fits.first(where: { !used.contains("\($0.index)\($0.part)") }) ?? fits.first else { continue }
                used.insert("\(fit.index)\(fit.part)")
                found[value.place] = fit
            }
            return found
        }
        let typed = Set(values.filter { !$0.isEntry }.map(\.place)), all = table.map(columns), places = table.indices.dropFirst(hasHead ? 1 : 0)
        // The line that holds the most of it.
        guard let row = places.max(by: { (all[$0].count, -$0) < (all[$1].count, -$1) }), all[row].keys.contains(where: typed.contains) else { return nil }
        // One short word may stand in any line by chance.
        guard all[row].count >= 2 || values.count == 1 else { return nil }
        var copy = self
        for (place, _) in all[row] { copy.steps[place].source = .cell }
        copy.steps.removeAll { Self.isSheet($0.app) || Self.viewers.contains($0.app.lowercased()) }
        if let first = copy.steps.first { if case .open = first.act {} else { copy.steps.insert(Step(.open, app: first.app, appName: first.appName, page: first.page), at: 0) } }
        // A button for one thing is found again by the thing of each line, which
        // was looked for just before; what is pressed after it may not come back.
        for place in copy.steps.indices {
            guard copy.steps[place].each != nil else {
                if case .press = copy.steps[place].act, copy.steps[..<place].contains(where: { $0.each != nil }) { copy.steps[place].mayBeAbsent = true }
                continue
            }
            if !copy.steps[..<place].contains(where: { if case .write = $0.act { $0.source == .cell } else { false } }) { copy.steps[place].each = nil }
        }
        copy.rows = Rows(columns: values.compactMap { all[row][$0.place] }, hasHead: hasHead)
        // Done by hand is done.
        copy.done = copy.lines(of: table).first { $0.cells == table[row] }.map { [$0.mark] }
        return copy
    }

    /// The one with the columns it was shown with; without heads to go by, the
    /// longest that is wide enough.
    public func best(of tables: [[[String]]]) -> [[String]]? {
        guard let rows else { return nil }
        let heads = Set(rows.columns.compactMap { $0.head.map(Self.plain) }), width = (rows.columns.map(\.index).max() ?? 0) + 1
        if !heads.isEmpty { return tables.first { heads.isSubset(of: Set(($0.first ?? []).map(Self.plain))) } }
        return tables.filter { ($0.first?.count ?? 0) >= width }.max { $0.count < $1.count }
    }

    /// The lines of this table it can be done for: not its head, nor one that is
    /// empty or adds the others up.
    public func lines(of table: [[String]]) -> [Line] {
        guard let rows else { return [] }
        let sums = "^(?:sous[ -])?tota(?:l|ux)\\b|^(?:sub[ -]?)?totals?\\b|^(?:somme|sum)\\b"
        let lines = table.dropFirst(rows.hasHead && Self.hasHead(table) ? 1 : 0).enumerated().filter { _, row in
            let filled = row.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            return filled.count >= min(2, rows.columns.count) && filled.first { $0.contains(where: \.isLetter) }.map { Self.plain($0).range(of: sums, options: .regularExpression) == nil } ?? true
        }
        // Called by what tells them apart: a name rather than a date, never a figure.
        func tells(_ column: Int, _ isOf: (String) -> Bool) -> Bool {
            let cells = lines.map { $0.element.indices.contains(column) ? $0.element[column] : "" }
            return cells.allSatisfy(isOf) && Set(cells.map(Self.plain)).count == cells.count
        }
        let columns = 0..<(table.map(\.count).max() ?? 0)
        let naming = columns.first { tells($0) { $0.contains(where: \.isLetter) && Self.days($0).isEmpty } } ?? columns.first { tells($0) { !Self.days($0).isEmpty } }
        var times: [String: Int] = [:]
        return lines.map { place, row in
            let name = naming.map { row[$0].trimmingCharacters(in: .whitespacesAndNewlines) } ?? Tongue.say("ligne \(place + 1)", "line \(place + 1)")
            // The same line twice is two lines.
            let said = row.map(Self.plain).joined(separator: "|"), time = times[said, default: 0]
            times[said] = time + 1
            let mark = SHA256.hash(data: Data((time == 0 ? said : "\(said)#\(time)").utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
            return Line(name: String(name.prefix(60)), cells: row, mark: mark)
        }
    }

    /// The steps for a line of this table; `missing`: the fields it says
    /// nothing for.
    public func filled(_ line: Line, in table: [[String]]) -> (steps: [Step], missing: [String]) {
        guard let rows else { return (steps, []) }
        var missing: [String] = [], looked: String?
        let steps = steps.map { step -> Step in
            if step.each != nil { var step = step; step.wants = looked; return step }
            guard step.source == .cell, let field = step.field, let column = rows.columns.first(where: { $0.field == field }) else { return step }
            var step = step
            step.mark = line.mark
            let index = place(of: field, in: table) ?? column.index
            let cell = line.cells.indices.contains(index) ? Self.piece(line.cells[index], column.part) ?? "" : ""
            switch step.act {
            case .write(let typed, _):
                guard !cell.isEmpty, let value = column.isCopied ? cell : Self.written(cell, like: typed) else { missing.append(field); return step }
                step.act = .write(value, field: field)
                looked = value
            case .choose(_, _, let among):
                guard !cell.isEmpty, let entry = among.first(where: { Self.plain($0) == Self.plain(cell) }) ?? column.known?[Self.plain(cell)].flatMap({ among.contains($0) ? $0 : nil }) else { missing.append(field); return step }
                step.act = .choose(entry, field: field, among: among)
            default: break
            }
            return step
        }
        return (steps.map { var step = $0; step.mark = line.mark; return step }, missing)
    }

    /// The question about a line that lacks one value; nil when it lacks more.
    public func gap(in line: Line, of table: [[String]], done: (steps: [Step], missing: [String])) -> Gap? {
        guard done.missing.count == 1, let field = done.missing.first, blanks.count > 1, let step = done.steps.first(where: { $0.field == field }) else { return nil }
        let choices: [String] = if case .choose(_, _, let among) = step.act { among } else { [] }
        var gap = Gap(paper: line.name, text: line.cells.joined(separator: "\n"), field: field, steps: done.steps, choices: choices, guess: nil)
        if !choices.isEmpty, let index = place(of: field, in: table) { gap.unlisted = line.cells.indices.contains(index) && !line.cells[index].isEmpty ? line.cells[index] : nil }
        return gap
    }

    private func place(of field: String, in table: [[String]]) -> Int? {
        guard let rows, let column = rows.columns.first(where: { $0.field == field }) else { return nil }
        return (rows.hasHead ? column.head : nil).flatMap { head in table.first?.firstIndex { Self.plain($0) == Self.plain(head) } } ?? column.index
    }

    /// "Covoiturage" is this entry of the list, from now on.
    public mutating func learn(_ gap: Gap, is entry: String) {
        guard let unlisted = gap.unlisted, var rows, let place = rows.columns.firstIndex(where: { $0.field == gap.field }) else { return }
        rows.columns[place].known = (rows.columns[place].known ?? [:]).merging([Self.plain(unlisted): entry]) { $1 }
        self.rows = rows
    }

    /// "3 lignes", "1 document".
    public func counted(_ count: Int) -> String {
        rows == nil ? Tongue.say("\(count) document\(count > 1 ? "s" : "")", "\(count) document\(count == 1 ? "" : "s")") : Tongue.say("\(count) ligne\(count > 1 ? "s" : "")", "\(count) line\(count == 1 ? "" : "s")")
    }
    /// "Je continue avec les 3 autres lignes ?"
    public func goOn(_ count: Int) -> String {
        let (one, many) = rows == nil ? (Tongue.say("l’autre document", "other document"), Tongue.say("autres documents", "other documents")) : (Tongue.say("l’autre ligne", "other line"), Tongue.say("autres lignes", "other lines"))
        return count > 1 ? Tongue.say("Je continue avec les \(count) \(many) ?", "Shall I go on with the \(count) \(many)?") : Tongue.say("Je continue avec \(one) ?", "Shall I go on with the \(one)?")
    }
    /// "Document 2 sur 8", "Ligne 2 sur 24".
    public func turn(_ place: Int, of count: Int) -> String {
        rows == nil ? Tongue.say("Document \(place) sur \(count)", "Document \(place) of \(count)") : Tongue.say("Ligne \(place) sur \(count)", "Line \(place) of \(count)")
    }
}
