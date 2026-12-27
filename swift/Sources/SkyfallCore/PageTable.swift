import Foundation

// ---------------------------------------------------------------------------
// PageTable: "fais un tableau de ces lampes avec leur prix"
//
// The writer lays the page out in rows; the code keeps only cells that stand
// on the page letter for letter. A price it made up would look like any other.
// ---------------------------------------------------------------------------

public enum PageTable {
    /// The app to open it in, by its spoken name; nil when this is no such request.
    public static func read(_ request: String) -> String? {
        if Tongue.current == .english { return English.tableApp(request) }
        let said = French.plain(withoutPoliteEnding(withoutPoliteOpening(request))).joined(separator: " ")
        func has(_ pattern: String) -> Bool { said.range(of: "^(?:\(pattern))", options: .regularExpression) != nil }
        let app = said.range(of: "\\bexcel\\b", options: .regularExpression) != nil ? "Excel" : "Numbers"
        let make = "(?:fais|faire|cree|creer|prepare|preparer|dresse|dresser|construis|genere|sors)(?: moi)? (?:un |le )(?:petit )?tableau(?: (?:numbers|excel|comparatif|recapitulatif))*"
        if has("\(make) (?:de|des|du|avec|d|qui (?:compare|resume|liste))\\b(?! (?:bord|\\d+ (?:lignes|colonnes)))") { return app }
        if has("(?:mets|mettre|liste|lister|range|ranger|classe|classer|compare|comparer|resume|resumer|rassemble|regroupe|note)(?: moi)? (?!ce tableau|le tableau).+ (?:dans|en|sous forme de) (?:un |une )?(?:petit )?(?:tableau|tableur|feuille numbers|feuille excel)\\b") { return app }
        return nil
    }

    static var system: String { Tongue.say(frenchSystem, English.tableSystem) }
    static var examples: [(String, String)] { Tongue.current == .english ? English.tableExamples : frenchExamples }
    static var columnSystem: String { Tongue.say(frenchColumnSystem, English.titleSystem) }
    static var columnExamples: [(String, String)] { Tongue.current == .english ? English.titleExamples : frenchColumnExamples }
    private static let frenchSystem = "Tu relèves dans un texte les choses dont parle une demande. Une ligne par chose, dans l'ordre du texte, toutes sans exception. "
        + "Tu recopies les noms et les nombres sans rien changer. Tu mets un tiret quand le texte ne le dit pas."
    static func asking(_ request: String, _ page: String, _ columns: [String]) -> String { Tongue.current == .english ? English.tableAsking(request, page, columns) : frenchAsking(request, page, columns) }
    private static func frenchAsking(_ request: String, _ page: String, _ columns: [String]) -> String {
        "Texte :\n\(page.prefix(9_000))\n\nDemande : \(request)\nColonnes : \(columns.joined(separator: ", "))"
    }
    private static let frenchExamples = [
        (frenchAsking("fais un tableau de ces théières avec leur contenance et leur prix", "Théières\nThéière Kobe\n0,8 L, fonte\n4,5 étoiles\n59,00 €\nAjouter\nThéière Marguerite\n1,2 L, faïence\n4,2 étoiles\n34,50 €\nAjouter\nVoir le panier", ["Théière", "Contenance", "Prix"]),
         #"{"lignes":[{"Théière":"Théière Kobe","Contenance":"0,8 L","Prix":"59,00 €"},{"Théière":"Théière Marguerite","Contenance":"1,2 L","Prix":"34,50 €"}]}"#),
        (frenchAsking("mets les inscrits dans un tableau", "Coucou, pour la sortie on a déjà Paul (deux adultes), Nour (un adulte, un enfant) et la famille Weber, qui vient à cinq.\nBises", ["Nom", "Inscrits"]),
         #"{"lignes":[{"Nom":"Paul","Inscrits":"deux adultes"},{"Nom":"Nour","Inscrits":"un adulte, un enfant"},{"Nom":"famille Weber","Inscrits":"cinq"}]}"#),
        (frenchAsking("liste ces salles dans un tableau avec le début, la fin et le tarif", "Réservations\n08:10 – 09:40\nSalle Verte, étage 2\ngratuit\n10:25 – 12:00\nSalle Bleue, étage 1\ndès 12 €", ["Salle", "Début", "Fin", "Tarif"]),
         #"{"lignes":[{"Salle":"Salle Verte","Début":"08:10","Fin":"09:40","Tarif":"gratuit"},{"Salle":"Salle Bleue","Début":"10:25","Fin":"12:00","Tarif":"12 €"}]}"#),
    ]

    /// For a request that does not name its columns.
    private static let frenchColumnSystem = "On veut ranger dans un tableau ce que dit un texte. Tu donnes seulement les titres des colonnes, deux à quatre, séparés par « | », en commençant par le nom des choses."
    static func askingColumns(_ request: String, _ page: String) -> String { Tongue.current == .english ? English.titleAsking(request, page) : frenchAskingColumns(request, page) }
    private static func frenchAskingColumns(_ request: String, _ page: String) -> String { "Texte :\n\(page.prefix(4_000))\n\nDemande : \(request)\nColonnes :" }
    private static let frenchColumnExamples = [
        (frenchAskingColumns("fais un tableau de ces théières", "Théière Kobe\n0,8 L, fonte\n59,00 €\nAjouter\nThéière Marguerite\n1,2 L, faïence\n34,50 €\nAjouter"), "Théière | Contenance | Matière | Prix"),
        (frenchAskingColumns("mets les inscrits dans un tableau", "Coucou, pour la sortie on a déjà Paul (deux adultes), Nour (un adulte, un enfant) et la famille Weber, qui vient à cinq."), "Nom | Inscrits"),
        (frenchAskingColumns("fais-moi un tableau des cotisations", "Pour le club : licence 42 €, assurance 11 €, et le maillot 25 €."), "Cotisation | Montant"),
    ]
    static func titles(_ said: String) -> [String] {
        var titles: [String] = []
        for title in (said.split(whereSeparator: \.isNewline).first ?? "").split(separator: "|").map({ $0.trimmingCharacters(in: .whitespaces) }) where !title.isEmpty && title.count <= 40 && !titles.contains(title) { titles.append(title) }
        return Array(titles.prefix(5))
    }

    /// Every row has every column: the server lets the writer do nothing else.
    private static var rows: String { Tongue.say("lignes", "rows") }
    static func schema(_ columns: [String]) -> JSONValue {
        .object([
            ("type", .string("object")), ("required", .array([.string(rows)])), ("additionalProperties", .bool(false)),
            ("properties", .object([(rows, .object([
                ("type", .string("array")), ("minItems", .int(1)), ("maxItems", .int(60)),
                ("items", .object([
                    ("type", .string("object")), ("required", .array(columns.map { .string($0) })), ("additionalProperties", .bool(false)),
                    ("properties", .object(columns.map { ($0, .object([("type", .string("string")), ("maxLength", .int(80))])) })),
                ])),
            ]))])),
        ])
    }
    static func laidOut(_ json: String, columns: [String]) -> String? {
        guard let rows = JSON.parseOptional(json)?.get(Self.rows)?.arrayValue else { return nil }
        return ([columns] + rows.map { row in columns.map { (row.get($0)?.stringValue ?? "").replacingOccurrences(of: "|", with: "/") } }).map { $0.map { $0.isEmpty ? "-" : $0 }.joined(separator: " | ") }.joined(separator: "\n")
    }

    /// "Ces trains avec l'heure de départ et le prix": Train, Heure de départ,
    /// Prix. Nil when the request does not say what it wants in it.
    public static func columns(_ request: String) -> [String]? {
        if Tongue.current == .english { return English.columns(request) }
        guard let hit = request.range(of: "(?:\\b(?:de |d['’])?(?:ces|cette|ce|cet|des|les|mes)\\s+)([\\p{L}-]+)[^,]*?\\s+avec\\s+(.+)$", options: [.regularExpression, .caseInsensitive]) else { return nil }
        let said = String(request[hit])
        guard let cut = said.range(of: "\\s+avec\\s+", options: [.regularExpression, .caseInsensitive]) else { return nil }
        let thing = said[..<cut.lowerBound].split(separator: " ").drop { French.plain(String($0)).allSatisfy { ["de", "d", "ces", "cette", "ce", "cet", "des", "les", "mes"].contains($0) } }.first.map(String.init) ?? ""
        let asked = said[cut.upperBound...].replacingOccurrences(of: "\\s+(?:dans|sur|en)\\s+(?:un |une )?(?:tableau|numbers|excel|tableur).*$", with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "\\s*,\\s*(?:et\\s+)?|\\s+et\\s+", with: "|", options: .regularExpression).split(separator: "|").map {
                $0.trimmingCharacters(in: CharacterSet(charactersIn: " .?!")).replacingOccurrences(of: "^(?:l['’]|le |la |les |leurs? |son |sa |ses |du |des )", with: "", options: [.regularExpression, .caseInsensitive])
            }.filter { !$0.isEmpty }
        guard !thing.isEmpty, !asked.isEmpty, asked.count <= 8, asked.allSatisfy({ $0.count <= 40 }) else { return nil }
        let always = ["cours", "repas", "avis", "colis", "tapis", "mois", "corps", "pays", "discours", "parcours", "concours", "devis", "temps", "bras", "permis", "relais", "palais", "matelas", "secours", "succès", "accès", "procès"]
        let one = thing.count > 3 && thing.hasSuffix("s") && !always.contains(thing.lowercased()) ? String(thing.dropLast()) : thing
        return ([one] + asked).map { $0.prefix(1).uppercased() + $0.dropFirst() }
    }
    /// What the writer laid out, less what the page does not say.
    static func table(_ written: String, page: String) -> PictureText.Table? {
        func plain(_ text: String) -> String { flat(text) }
        let page = flat(page)
        var rows = written.split(whereSeparator: \.isNewline).filter { $0.contains("|") && $0.range(of: "^[\\s|:-]+$", options: .regularExpression) == nil }.map { line in
            line.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        }
        guard rows.count >= 2 else { return nil }
        /// The cell, less a remark or a number the writer put behind it; a
        /// name may leave out small words, an amount nothing.
        func onPage(_ cell: String) -> String? {
            if stands(plain(cell), in: page) { return cell }
            let bare = cell.replacingOccurrences(of: "\\s*\\([^)]*\\)\\s*$|(?<=\\p{L})\\s+\\d+$", with: "", options: .regularExpression)
            if bare != cell, !bare.isEmpty, stands(plain(bare), in: page) { return bare }
            let words = plain(bare).split(separator: " ").map(String.init)
            return bare.rangeOfCharacter(from: .decimalDigits) == nil && words.count >= 2 && words.allSatisfy { stands($0, in: page) } ? bare : nil
        }
        let head = rows.removeFirst()
        var unread = 0, kept: [[String]] = []
        for row in rows {
            var cells: [String] = []
            for index in head.indices {
                var cell = row.indices.contains(index) ? row[index] : ""
                // "péage 23,40 €" beside "23,40 €".
                if let twice = row.enumerated().first(where: { $0.offset != index && !$0.element.isEmpty && $0.element != "-" && cell.count > $0.element.count && cell.hasSuffix(" " + $0.element) })?.element { cell = cell.dropLast(twice.count).trimmingCharacters(in: CharacterSet(charactersIn: " :,–-")) }
                if cell.isEmpty || ["-", "–", "—"].contains(cell) { cells.append(""); continue }
                if let kept = onPage(cell) { cells.append(kept) } else { cells.append(""); unread += 1 }
            }
            // A row nobody can name is no row.
            if !(cells.first ?? "").isEmpty || cells.filter({ !$0.isEmpty }).count >= 2, !kept.contains(cells) { kept.append(cells) }
        }
        return kept.isEmpty ? nil : PictureText.Table(rows: [head] + measured(kept.map { $0.map { signed($0, on: page) } }), unread: unread)
    }

    /// "23.40" where the page has "$23.40".
    static func signed(_ cell: String, on page: String) -> String {
        guard cell.range(of: "^\\d[\\d,]*(?:\\.\\d+)?$", options: .regularExpression) != nil, let hit = page.range(of: "[£$] ?\(NSRegularExpression.escapedPattern(for: cell))(?![\\d,.]*\\d)", options: .regularExpression) else { return cell }
        return String(page[hit])
    }

    /// The rows whose values do not stand in their own part of the page, from
    /// one name to the next, or from the one before where values come first.
    /// Nil when the page is not laid out thing by thing: nothing to go by.
    static func strays(_ table: PictureText.Table, page: String) -> [(row: Int, column: Int)]? {
        let page = flat(page), rows = Array(table.rows.dropFirst())
        guard rows.count >= 2 else { return nil }
        // Names in the order of the page; one that comes back is taken in turn.
        var from = page.startIndex, places: [Range<String.Index>] = []
        for row in rows {
            guard let name = row.first, !name.isEmpty, let hit = page.range(of: flat(name), range: from..<page.endIndex) else { return nil }
            places.append(hit)
            from = hit.upperBound
        }
        let columns = (1..<max(2, table.rows[0].count)).filter { column in
            // The same for all may be said once, above them.
            Set(rows.map { $0.indices.contains(column) ? $0[column] : "" }).count > 1
        }
        func outside(after: Bool) -> [(row: Int, column: Int)] {
            rows.indices.flatMap { index -> [(row: Int, column: Int)] in
                let part = after ? places[index].lowerBound..<(index + 1 < places.count ? places[index + 1].lowerBound : page.endIndex)
                    : (index > 0 ? places[index - 1].upperBound : page.startIndex)..<places[index].upperBound
                // Values on both sides of a name: its own line counts as well.
                let text = String(page[part])
                return columns.filter { rows[index].indices.contains($0) && !rows[index][$0].isEmpty && !stands(flat(rows[index][$0]), in: text) }.map { (index, $0) }
            }
        }
        let told = rows.reduce(0) { count, row in count + columns.filter { row.indices.contains($0) && !row[$0].isEmpty }.count }
        let (after, before) = (outside(after: true), outside(after: false))
        // One value before the name and one after it, as in a timetable.
        let either = after.filter { one in before.contains { $0 == one } }
        let mixed = Set(after.map(\.column)).isDisjoint(with: Set(before.map(\.column)))
        let best = mixed ? either : after.count <= before.count ? after : before
        return best.count * 2 > told ? nil : best
    }

    /// "Poetry, 19 results" above nineteen books in pounds: a figure that is no
    /// amount among amounts belongs to no thing, nor does its row when it is
    /// the first and says nothing else.
    static func withoutHeading(_ table: inout PictureText.Table) {
        let money = "[€$£¥]"
        for column in table.rows[0].indices.dropFirst() {
            let told = table.rows.indices.dropFirst().filter { table.rows[$0].indices.contains(column) && !table.rows[$0][column].isEmpty }
            let odd = told.filter { table.rows[$0][column].range(of: money, options: .regularExpression) == nil }
            guard told.count >= 4, odd.count == 1, let row = odd.first, table.rows[row][column].range(of: "^\\d+$", options: .regularExpression) != nil else { continue }
            table.rows[row][column] = ""
            if row == 1, table.rows[1].dropFirst().allSatisfy(\.isEmpty) { table.rows.remove(at: 1) } else { table.unread += 1 }
        }
    }

    static func flat(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "[\\s\\u{A0}\\u{202F}]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    /// `write` lays the page out. A heading taken for a thing shifts the rows
    /// below it by one: they are laid out again without it, and what still
    /// stands elsewhere is left out rather than given to the wrong thing.
    static func made(_ page: String, chosen: Bool, write: (String) throws -> String?) rethrows -> PictureText.Table? {
        guard var table = try write(page).flatMap({ self.table($0, page: page) }) else { return nil }
        if let stray = strays(table, page: page), let first = stray.first, let name = table.rows[first.row + 1].first {
            let lines = page.components(separatedBy: "\n")
            // A thing of the list has figures of its own before the next one:
            // it is no heading, and must not vanish.
            let next = table.rows.indices.contains(first.row + 2) ? flat(table.rows[first.row + 2][0]) : ""
            if let line = lines.firstIndex(where: { flat($0).contains(flat(name)) }), !next.isEmpty, let end = lines[(line + 1)...].firstIndex(where: { flat($0).contains(next) }),
                lines[(line + 1)..<end].allSatisfy({ $0.rangeOfCharacter(from: .decimalDigits) == nil }) {
                let less = lines.enumerated().filter { $0.offset != line }.map(\.element).joined(separator: "\n")
                if let again = try write(less).flatMap({ self.table($0, page: less) }), strays(again, page: less)?.isEmpty == true, again.rows.count >= table.rows.count - 1 { table = again }
            }
        }
        // "Rex Cinema, tonight" at the top taken for the first film: everything
        // is one row off, and nothing stands where it should.
        if Tongue.current == .english, table.rows.count > 2 {
            let lines = page.components(separatedBy: "\n")
            if let first = lines.firstIndex(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }), case let name = flat(table.rows[1][0]), !name.isEmpty, flat(lines[first]).contains(name), flat(lines[first]) != name || strays(table, page: page) == nil {
                let less = lines[(first + 1)...].joined(separator: "\n")
                if let again = try write(less).flatMap({ self.table($0, page: less) }), strays(again, page: less)?.isEmpty == true, again.rows.count >= table.rows.count { table = again }
            }
        }
        for place in strays(table, page: page) ?? [] {
            table.rows[place.row + 1][place.column] = ""
            table.unread += 1
        }
        withoutHeading(&table)
        // A column nobody asked for, and that says next to nothing.
        if chosen {
            for column in table.rows[0].indices.dropFirst().reversed() where table.rows[0].count > 2 && table.rows.dropFirst().filter({ !$0[column].isEmpty }).count * 2 < table.rows.count - 1 {
                for index in table.rows.indices { table.rows[index].remove(at: column) }
            }
            table.unread = min(table.unread, table.rows.dropFirst().flatMap { $0 }.filter(\.isEmpty).count)
        }
        return table
    }

    /// "690 € par mois charges comprises" counts as 690 € once the whole
    /// column is made of amounts: only then can it be added up.
    static func measured(_ rows: [[String]]) -> [[String]] {
        var rows = rows
        for column in rows.first?.indices.dropFirst() ?? 0..<0 {
            let cells = rows.compactMap { $0.indices.contains(column) && !$0[column].isEmpty ? $0[column] : nil }
            func amount(_ cell: String) -> Range<String.Index>? {
                cell.range(of: "^\\d[\\d \\u{A0}\\u{202F}]*(?:[.,]\\d+)?[ \\u{A0}\\u{202F}]?(?:€|\\$|%|°C?|m²|km|cm|kg|g|Go|Mo|L|cl)(?=$|[\\s/·,(])", options: .regularExpression)
                    ?? cell.range(of: "^[£$€] ?\\d+(?:,\\d{3})*(?:\\.\\d+)?(?=$|[\\s/·,(])|^\\d+(?:,\\d{3})*(?:\\.\\d+)? ?(?:°F|lbs?|oz|miles|mi|ft|mph|GB|MB)(?=$|[\\s/·,(])", options: .regularExpression)
            }
            guard cells.count >= 2, cells.allSatisfy({ amount($0) != nil }) else { continue }
            for index in rows.indices where rows[index].indices.contains(column) {
                if let range = amount(rows[index][column]) { rows[index][column] = String(rows[index][column][range]) }
            }
        }
        return rows
    }

    /// As words of their own: "9 €" is not in "19 €".
    static func stands(_ cell: String, in page: String) -> Bool {
        var from = page.startIndex
        while let hit = page.range(of: cell, range: from..<page.endIndex) {
            let before = hit.lowerBound > page.startIndex ? page[page.index(before: hit.lowerBound)] : " ", after = hit.upperBound < page.endIndex ? page[hit.upperBound] : " "
            let decimals = ",.".contains(after) && page[hit.upperBound...].dropFirst().first?.isNumber == true
            let cutsNumber = (cell.first!.isNumber && (before.isNumber || before == "," || before == ".")) || (cell.last!.isNumber && (after.isNumber || decimals))
            if !cutsNumber, !(cell.first!.isLetter && before.isLetter), !(cell.last!.isLetter && after.isLetter) { return true }
            from = page.index(after: hit.lowerBound)
        }
        return false
    }
}

/// The pages of bench/french/pages_tableaux.json.
public func benchPageTables(file: URL, split: String?, verbose: Bool) throws {
    struct Item: Decodable { var id: String, split: String, ask: String, page: String, rows: [[String]] }
    let items = try JSONDecoder().decode([Item].self, from: Data(contentsOf: file)).filter { split == nil || $0.split == split }
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { throw SkyfallError("no model") }
    _ = try model.ensureReady()
    func plain(_ text: String) -> String { text.lowercased().filter { !$0.isWhitespace } }
    var cells = 0, right = 0, whole = 0, extra = 0
    for item in items {
        let started = DispatchTime.now()
        let table = PageTable.read(item.ask) == nil ? nil : try model.table(item.ask, from: item.page)
        let rows = table.map { Array($0.rows.dropFirst()) } ?? []
        var hits = 0
        for wanted in item.rows {
            // The row that says the most of it, each cell counting once and in
            // the order asked: a time in the wrong column is wrong.
            let best = rows.map { row -> Int in
                var from = 0, count = 0
                for cell in wanted {
                    if let place = row.indices.dropFirst(from).first(where: { plain(row[$0]).contains(plain(cell)) }) { (from, count) = (place + 1, count + 1) }
                }
                return count
            }.max() ?? 0
            hits += best
        }
        let count = item.rows.flatMap { $0 }.count
        (cells, right, extra) = (cells + count, right + hits, extra + max(0, rows.count - item.rows.count))
        if hits == count, rows.count == item.rows.count { whole += 1 }
        print("\(hits == count && rows.count == item.rows.count ? "ok" : "NO") \(item.split) \(item.id): \(hits) of \(count), \(rows.count) rows for \(item.rows.count), \(table?.unread ?? 0) not on the page, \(Int(elapsedMsPublic(started))) ms")
        if verbose { print(table?.tabbed ?? "nothing") }
        if verbose, hits < count { print("--- raw\n" + ((try? (model as? D1Model)?.rawTable(item.ask, from: item.page)) ?? "")) }
    }
    print("tables: \(whole) of \(items.count); cells: \(right) of \(cells); rows too many: \(extra)")
}
