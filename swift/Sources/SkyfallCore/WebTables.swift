import ApplicationServices
import Foundation

// ---------------------------------------------------------------------------
// WebTables: the tables of the web page in front, cell by cell
//
// "Copie ce tableau" on a page needs no model: the browser knows its rows and
// cells, those that are scrolled away included. Nothing is read off a picture,
// nothing is left out.
// ---------------------------------------------------------------------------

public enum WebTables {
    public struct Found: Sendable {
        public var table: PictureText.Table
        /// How much of it is in view, in points squared.
        public var shown: Double
    }

    public static func read(pid: pid_t, mostRows: Int = 2_000, budgetMs: Double = 3_000) -> [Found] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let page = PageHeadings.page(of: app) else { return [] }
        let window = workingWindowFrame(pid: pid) ?? .zero, deadline = DispatchTime.now().uptimeNanoseconds + UInt64(budgetMs * 1_000_000)
        /// The one in view first, should time run out.
        let tables = PageHeadings.found("AXTableSearchKey", in: page, limit: 60).map { element -> (AXUIElement, Double) in
            let attributes = axCopyAttributes(element, ["AXPosition", "AXSize"])
            let seen = axFrame(attributes["AXPosition"], attributes["AXSize"])?.intersection(window) ?? .null
            return (element, seen.isNull ? 0 : seen.width * seen.height)
        }.sorted { $0.1 > $1.1 }
        var found: [Found] = []
        for (element, shown) in tables {
            guard DispatchTime.now().uptimeNanoseconds < deadline else { break }
            var rows: [[Cell]] = []
            for row in (axCopyAttribute(element, "AXRows").0.map(cfArrayElements) ?? []).compactMap(axElement(of:)).prefix(mostRows) {
                guard DispatchTime.now().uptimeNanoseconds < deadline else { rows = []; break }
                rows.append((axCopyAttribute(row, "AXChildren").0.map(cfArrayElements) ?? []).compactMap(axElement(of:)).map { cell in Cell(text: Self.cell(cell, in: page), element: cell) })
            }
            // "Population" over six years, "Paris" beside five lines: such rows
            // have fewer cells than the others, and the browser says where they go.
            let width = rows.map(\.count).max() ?? 0
            for (at, row) in rows.enumerated() where at < 3 || row.count < width { for index in row.indices { rows[at][index].place = place(row[index].element) } }
            // "Réduire" is the button that folds the table, in its title.
            for (at, row) in rows.enumerated() where at < 2 { for index in row.indices { rows[at][index].text = row[index].text.replacingOccurrences(of: "^\\[?(?:Réduire|Déplier|Enrouler|Dérouler|Replier|hide|show)\\]?(?=\\s*\\p{Lu})", with: "", options: .regularExpression) } }
            if let table = tidied(squared(rows)) { found.append(Found(table: table, shown: shown)) }
        }
        return found
    }

    struct Cell {
        var text: String, element: AXUIElement?
        /// First row and column, and how many it takes; nil when nobody asked.
        var place: (row: Int, column: Int, rows: Int, columns: Int)?
    }

    private static func place(_ cell: AXUIElement?) -> (row: Int, column: Int, rows: Int, columns: Int)? {
        func range(_ name: String) -> CFRange? {
            guard let cell, let value = axCopyAttribute(cell, name).0, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
            var found = CFRange()
            return AXValueGetValue(value as! AXValue, .cfRange, &found) ? found : nil
        }
        guard let row = range("AXRowIndexRange"), let column = range("AXColumnIndexRange"), row.location >= 0, column.location >= 0, row.length > 0, column.length > 0 else { return nil }
        return (row.location, column.location, row.length, column.length)
    }

    /// Every row with a cell for each column. A title over several columns is
    /// said for each of them, with the ones under it: "Population 2025".
    static func squared(_ rows: [[Cell]]) -> [[String]] {
        let width = max(rows.map(\.count).max() ?? 0, rows.flatMap { $0.compactMap { $0.place.map { $0.column + $0.columns } } }.max() ?? 0)
        guard width <= 60, rows.contains(where: { $0.contains { ($0.place?.rows ?? 1) > 1 || ($0.place?.columns ?? 1) > 1 } }) else { return rows.map { $0.map(\.text) } }
        var grid = Array(repeating: [String?](repeating: nil, count: width), count: rows.count), wide = Set<Int>()
        for (at, row) in rows.enumerated() {
            for cell in row {
                let column = cell.place?.column ?? grid[at].firstIndex { $0 == nil } ?? width
                for line in at..<min(rows.count, at + (cell.place?.rows ?? 1)) { for index in column..<min(width, column + (cell.place?.columns ?? 1)) where grid[line][index] == nil { grid[line][index] = cell.text } }
                if (cell.place?.columns ?? 1) > 1, (cell.place?.columns ?? 1) < width { wide.insert(at) }
            }
        }
        var full = grid.map { $0.map { $0 ?? "" } }
        // Two rows of titles are one, when the first groups columns of the second.
        if wide.contains(0), full.count > 2 {
            full[1] = zip(full[0], full[1]).map { over, under in over == under || under.isEmpty ? over : over.isEmpty ? under : over + " " + under }
            full.removeFirst()
        }
        return full
    }

    private static func cell(_ cell: AXUIElement, in page: AXUIElement) -> String { LongPage.words(of: cell, in: page) ?? "" }

    /// Notes and line breaks out, rows of one length; nil when it is no table.
    static func tidied(_ rows: [[String]]) -> PictureText.Table? {
        let rows = rows.map { $0.map { cell in
            cell.replacingOccurrences(of: "\\[(?:[a-z]{1,2}|\\d{1,3}|note \\d+)\\]", with: "", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: "(?:\\s*,)+\\s*$", with: "", options: .regularExpression)
                .replacingOccurrences(of: "\\[(?:Réduire|Déplier|Enrouler|Dérouler|Replier|Afficher|Masquer|hide|show|collapse|expand)\\]", with: "", options: [.regularExpression, .caseInsensitive])
                .split(whereSeparator: { $0.isNewline || $0 == "\t" }).joined(separator: " ").replacingOccurrences(of: " | ", with: " ").trimmingCharacters(in: .whitespaces)
        } }.filter { !$0.allSatisfy(\.isEmpty) }
        let widths = Dictionary(grouping: rows, by: \.count).mapValues(\.count)
        guard rows.count >= 2, let width = widths.max(by: { $0.value < $1.value || $0.value == $1.value && $0.key < $1.key })?.key, width >= 2 else { return nil }
        var padded = rows.map { Array(($0 + Array(repeating: "", count: max(0, width - $0.count))).prefix(width)) }
        // A title over the whole width.
        while padded.count > 2, padded[0].filter({ !$0.isEmpty }).count == 1 { padded.removeFirst() }
        // Pictures and flags leave empty columns.
        for column in (0..<width).reversed() where padded.allSatisfy({ $0[column].isEmpty }) && padded[0].count > 2 { for row in padded.indices { padded[row].remove(at: column) } }
        return PictureText.Table(rows: padded)
    }

    /// The columns asked for, of the table that has them all: "ces pays avec
    /// leur population". Nil when none has, and the page is read instead.
    public static func columns(_ asked: [String], of tables: [Found]) -> PictureText.Table? {
        let small: Set<String> = Tongue.current == .english ? ["the", "a", "an", "of", "in", "by", "their", "its", "name", "date"] : ["le", "la", "les", "l", "de", "du", "des", "d", "en", "par", "leur", "leurs", "nom", "date"]
        func matches(_ title: String, _ asked: String) -> Bool {
            let title = French.plain(title), wanted = French.plain(asked).filter { !small.contains($0) }
            return !wanted.isEmpty && wanted.allSatisfy { word in title.contains { LongPage.stem($0) == LongPage.stem(word) || $0 == word } }
        }
        for table in tables.sorted(by: { ($0.shown > 0 ? 1 : 0, $0.table.rows.count) > ($1.shown > 0 ? 1 : 0, $1.table.rows.count) }) where table.table.rows.count >= 3 {
            let head = table.table.rows[0]
            let hits = asked.dropFirst().map { name in head.indices.filter { matches(head[$0], name) } }
            guard !hits.isEmpty, hits.allSatisfy({ !$0.isEmpty }) else { continue }
            let others = Set(hits.flatMap { $0 })
            // The things themselves: their own column, else the first with words in it.
            guard let first = head.indices.first(where: { matches(head[$0], asked[0]) && !others.contains($0) })
                ?? head.indices.first(where: { column in !others.contains(column) && table.table.rows.dropFirst().filter { $0[column].filter(\.isLetter).count >= 3 }.count * 2 > table.table.rows.count }) else { continue }
            let kept = [first] + others.sorted()
            return PictureText.Table(rows: table.table.rows.map { row in kept.map { row[$0] } })
        }
        return nil
    }
}
