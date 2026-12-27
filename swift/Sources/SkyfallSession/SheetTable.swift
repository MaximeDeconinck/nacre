import AppKit
import ApplicationServices
import SkyfallCore

/// The tables of the spreadsheet that is open, cell by cell, those that are
/// scrolled away included. Numbers tells them as it tells VoiceOver: nothing is
/// opened, selected or copied, and no script needs a permission.
enum SheetTable {
    /// Of the window in front of the spreadsheet app, wherever that app is.
    static func read(for shown: Shown) -> [[String]]? {
        if let list = shown.rows?.list {
            return NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier?.lowercased() == list.lowercased() }.flatMap { self.list(pid: $0.processIdentifier) }
        }
        let apps = NSWorkspace.shared.runningApplications.filter { Shown.isSheet($0.bundleIdentifier) }
        guard let app = apps.first(where: \.isActive) ?? apps.first else { return nil }
        return shown.best(of: read(pid: app.processIdentifier))
    }

    /// The lines of the text in the front window of an app, as a table of one column.
    static func list(pid: pid_t) -> [[String]]? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let window = attribute(app, kAXMainWindowAttribute) ?? attribute(app, kAXFocusedWindowAttribute), CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        func texts(under element: AXUIElement, depth: Int = 0) -> [String] {
            if AXActions.role(element) == kAXTextAreaRole { return (attribute(element, kAXValueAttribute) as? String).map { [$0] } ?? [] }
            return depth > 10 ? [] : children(element).prefix(60).flatMap { texts(under: $0, depth: depth + 1) }
        }
        guard let text = texts(under: window as! AXUIElement).max(by: { $0.count < $1.count }) else { return nil }
        let items = Shown.items(of: text)
        return (2...300).contains(items.count) ? items.map { [$0] } : nil
    }

    /// The longest table of the spreadsheet that is open.
    static func inFront() -> [[String]]? {
        let apps = NSWorkspace.shared.runningApplications.filter { Shown.isSheet($0.bundleIdentifier) }
        guard let app = apps.first(where: \.isActive) ?? apps.first else { return nil }
        return read(pid: app.processIdentifier).max { $0.count < $1.count }
    }

    /// Numbers has cells to tell only once an assistive app says it is there, as
    /// VoiceOver does; it is told so for as long as this takes.
    static func read(pid: pid_t) -> [[[String]]] {
        let app = AXUIElementCreateApplication(pid), told = "AXEnhancedUserInterface" as CFString
        AXUIElementSetMessagingTimeout(app, 1)
        let already = now(app)
        if !already.isEmpty { return already }
        // It answers that it cannot, and does.
        AXUIElementSetAttributeValue(app, told, kCFBooleanTrue)
        defer { AXUIElementSetAttributeValue(app, told, kCFBooleanFalse) }
        for _ in 0..<16 {
            usleep(120_000)
            let tables = now(app)
            if !tables.isEmpty { return tables }
        }
        return []
    }

    private static func now(_ app: AXUIElement, mostRows: Int = 3_000, budgetMs: Double = 4_000) -> [[[String]]] {
        let deadline = LiveClock.nowMs() + budgetMs
        guard let window = attribute(app, kAXMainWindowAttribute) ?? attribute(app, kAXFocusedWindowAttribute), CFGetTypeID(window) == AXUIElementGetTypeID() else { return [] }
        return tables(under: window as! AXUIElement).compactMap { table in
            var rows: [[String]] = []
            let listed = children(table, kAXRowsAttribute), title = attribute(table, kAXTitleAttribute) as? String ?? ""
            for row in (listed.isEmpty ? children(table).filter { AXActions.role($0) == kAXRowRole } : listed).prefix(mostRows) {
                // Half a table would leave lines out without a word.
                guard LiveClock.nowMs() < deadline else { return nil }
                rows.append(children(row).filter { AXActions.role($0) == kAXCellRole }.enumerated().map { Shown.bare(text($1), title: title, row: rows.count + 1, column: $0 + 1) })
            }
            let width = rows.map(\.count).max() ?? 0
            rows = rows.map { $0 + Array(repeating: "", count: width - $0.count) }
            while rows.last?.allSatisfy(\.isEmpty) == true { rows.removeLast() }
            return rows.count >= 2 && width >= 1 ? rows : nil
        }
    }

    private static func tables(under element: AXUIElement, depth: Int = 0) -> [AXUIElement] {
        if AXActions.role(element) == kAXTableRole { return [element] }
        return depth > 12 ? [] : children(element).prefix(80).flatMap { tables(under: $0, depth: depth + 1) }
    }

    private static func text(_ cell: AXUIElement) -> String {
        for name in [kAXTitleAttribute, kAXValueAttribute] { if let text = attribute(cell, name) as? String, !text.isEmpty { return text.trimmingCharacters(in: .whitespacesAndNewlines) } }
        return children(cell).lazy.map(text).first { !$0.isEmpty } ?? ""
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
    private static func children(_ element: AXUIElement, _ name: String = kAXChildrenAttribute) -> [AXUIElement] { attribute(element, name) as? [AXUIElement] ?? [] }
}
