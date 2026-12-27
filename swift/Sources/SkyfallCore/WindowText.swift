import AppKit
import ApplicationServices

// ---------------------------------------------------------------------------
// WindowText: what an app's window says, for a coding agent that asked
//
// The walk of the screen lists controls. This reads the words between them
// and what is in the fields, and puts both in the order of the window, so that
// a price stands next to the thing it belongs to. Passwords are never read.
// ---------------------------------------------------------------------------

/// One line of a window as an agent reads it.
public enum WindowItem: Sendable {
    case text(String)
    /// `value` is what is in a field.
    case control(Element, value: String? = nil)
}

public struct WindowReading: Sendable {
    public var items: [WindowItem]
    /// The window has more than was read: it is very long, or its app slow.
    public var isPartial: Bool

    public init(items: [WindowItem], isPartial: Bool = false) {
        self.items = items
        self.isPartial = isPartial
    }
}

public let fieldRoles: Set<String> = ["AXTextArea", "AXTextField", "AXComboBox"]
/// Longer than this, what is in a field is a text of its own.
private let maxInlineValue = 200

/// The front window of `pid`, top to bottom: the controls of `elements` with
/// the text around them, up to `limit` characters of it. Stops after
/// `budgetMs` in a slow app; controls it did not come to are at the end.
public func readWindow(pid: pid_t, elements: [Element], limit: Int = 20_000, budgetMs: Double = 1200) -> WindowReading {
    var byHash: [CFHashCode: [Int]] = [:]
    for (index, element) in elements.enumerated() {
        if let ref = element.ref { byHash[CFHash(ref.element), default: []].append(index) }
    }
    var placed: Set<Int> = []
    var items: [WindowItem] = []
    var isPartial = elements.count >= maxElements

    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, axMessagingTimeout)
    let window = axCopyAttribute(app, "AXFocusedWindow").0.flatMap(axElement(of:))
        ?? axCopyAttribute(app, "AXMainWindow").0.flatMap(axElement(of:))
    let deadline = DispatchTime.now().uptimeNanoseconds + UInt64(budgetMs * 1_000_000)
    var length = 0, isWeb = false
    /// With each element, the name of the control it is in.
    var pending: [(element: AXUIElement, inside: String)] = window.map { [($0, "")] } ?? []
    while let (element, inside) = pending.popLast() {
        guard length < limit, DispatchTime.now().uptimeNanoseconds < deadline else {
            isPartial = true
            break
        }
        let attrs = axCopyAttributes(element, ["AXRole", "AXSubrole", "AXValue", "AXVisibleRows", "AXChildren"])
        let role = cfToString(attrs["AXRole"]) ?? ""
        let secure = isSecureField(role: role, subrole: cfToString(attrs["AXSubrole"]))
        let index = byHash[CFHash(element)]?.first { elements[$0].ref.map { CFEqual($0.element, element) } ?? false }
        let isField = fieldRoles.contains(role)
        var text = ""
        if !secure, isField || role == "AXStaticText" {
            text = (cfToString(attrs["AXValue"]) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var name = inside
        if let index, placed.insert(index).inserted {
            let control = elements[index]
            name = control.label
            // A field without a name is called by what is in it.
            let value = isField && !text.isEmpty && cleanLabel(text) != control.label ? text : nil
            // Named after how it begins: the name is not all there is.
            let isCutOff = isField && value == nil && text.count > control.label.count
            let isShort = !isCutOff && (value.map { $0.count <= maxInlineValue && !$0.contains(where: \.isNewline) } ?? true)
            items.append(.control(control, value: isShort ? value : nil))
            if isShort { text = "" }
        }
        // The walk of the screen leaves out what has no name, such as the page
        // of an empty note. An agent has to be able to write there.
        if index == nil, isField || secure, var field = unnamedField(element, role: secure ? SECURE_TEXT_ROLE : role) {
            field.id = "unnamed \(items.count)"
            items.append(.control(field))
        }
        // The words on a button are its name already.
        if !text.isEmpty, isField || !name.contains(cleanLabel(text)) {
            if text.count > limit - length { isPartial = true }
            items.append(.text(String(text.prefix(limit - length))))
            length += text.count + 1
        }
        if secure || isField || role == "AXStaticText" { continue }
        if role == "AXWebArea" { isWeb = true }
        // "Prix TTC | 45,17 €": apart, the amounts of a table lose what they are.
        if role == "AXRow", isWeb, let row = rowText(element) {
            items.append(.text(row))
            length += row.count + 1
            name = row
        }
        // Of a long list only what shows.
        let children = attrs["AXVisibleRows"].map(cfArrayElements).flatMap { $0.isEmpty ? nil : $0 }
            ?? attrs["AXChildren"].map(cfArrayElements) ?? []
        pending += children.compactMap(axElement(of:)).reversed().map { ($0, name) }
    }
    items += elements.indices.filter { !placed.contains($0) }.map { .control(elements[$0]) }
    return WindowReading(items: items, isPartial: isPartial)
}

/// The cells of a row of a web table on one line; nil when it is no such row.
private func rowText(_ row: AXUIElement) -> String? {
    let cells = (axCopyAttribute(row, "AXChildren").0.map(cfArrayElements) ?? []).compactMap(axElement(of:))
    guard (2...12).contains(cells.count) else { return nil }
    var reads = 0
    let texts = cells.map { cell -> String in
        var waiting = [cell], texts: [String] = []
        while let element = waiting.popLast(), reads < 120 {
            reads += 1
            let attrs = axCopyAttributes(element, ["AXRole", "AXValue", "AXChildren"])
            if cfToString(attrs["AXRole"]) == "AXStaticText" {
                if let text = cfToString(attrs["AXValue"])?.split(whereSeparator: \.isWhitespace).joined(separator: " "), !text.isEmpty { texts.append(text) }
            } else { waiting += (attrs["AXChildren"].map(cfArrayElements) ?? []).compactMap(axElement(of:)).reversed() }
        }
        return texts.joined(separator: " ")
    }
    let row = texts.filter { !$0.isEmpty }.joined(separator: " | ")
    // A page laid out in a table is no table.
    return texts.filter { !$0.isEmpty }.count >= 2 && row.count <= 400 && reads < 120 ? row : nil
}

/// The texts that show in the front window, each with its place. `readWindow`
/// gives their words only.
public func shownTexts(pid: pid_t, budgetMs: Double = 1200) -> [Element] {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, axMessagingTimeout)
    guard let window = axCopyAttribute(app, "AXFocusedWindow").0.flatMap(axElement(of:)) ?? axCopyAttribute(app, "AXMainWindow").0.flatMap(axElement(of:)),
        let frame = workingWindowFrame(pid: pid) else { return [] }
    let deadline = DispatchTime.now().uptimeNanoseconds + UInt64(budgetMs * 1_000_000)
    var pending = [window], found: [Element] = []
    while let element = pending.popLast(), found.count < 1_500, DispatchTime.now().uptimeNanoseconds < deadline {
        let attrs = axCopyAttributes(element, ["AXRole", "AXSubrole", "AXValue", "AXPosition", "AXSize", "AXVisibleRows", "AXChildren"])
        let role = cfToString(attrs["AXRole"]) ?? ""
        if isSecureField(role: role, subrole: cfToString(attrs["AXSubrole"])) { continue }
        if role == "AXStaticText" || role == "AXTextArea" {
            let text = (cfToString(attrs["AXValue"]) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty, let at = axPoint(attrs["AXPosition"]), let size = axSize(attrs["AXSize"]), size.0 > 2, size.1 > 2,
                frame.contains(CGPoint(x: at.0 + min(size.0, 20) / 2, y: at.1 + min(size.1, 20) / 2)) {
                found.append(Element(id: "text \(found.count)", role: role, label: text, x: at.0, y: at.1, width: size.0, height: size.1, enabled: true, ref: AXRef(element)))
            }
            continue
        }
        let children = attrs["AXVisibleRows"].map(cfArrayElements).flatMap { $0.isEmpty ? nil : $0 } ?? attrs["AXChildren"].map(cfArrayElements) ?? []
        pending += children.compactMap(axElement(of:)).reversed()
    }
    return found
}

/// The window `readWindow` reads. The first one in the window list can be a
/// tooltip.
public func workingWindowFrame(pid: pid_t) -> CGRect? {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, axMessagingTimeout)
    let window = axCopyAttribute(app, "AXFocusedWindow").0.flatMap(axElement(of:))
        ?? axCopyAttribute(app, "AXMainWindow").0.flatMap(axElement(of:))
    guard let attrs = window.map({ axCopyAttributes($0, ["AXPosition", "AXSize"]) }),
        let position = axPoint(attrs["AXPosition"]), let size = axSize(attrs["AXSize"])
    else { return frontWindowFrame(pid: pid) }
    return CGRect(x: position.0, y: position.1, width: size.0, height: size.1)
}

/// A field the walk of the screen did not list.
private func unnamedField(_ ref: AXUIElement, role: String) -> Element? {
    let attrs = axCopyAttributes(ref, ["AXPosition", "AXSize", "AXEnabled"])
    guard let position = axPoint(attrs["AXPosition"]), let size = axSize(attrs["AXSize"]), size.0 >= 4, size.1 >= 4
    else { return nil }
    var field = Element(
        id: "", role: role, label: "unnamed", x: position.0, y: position.1, width: size.0, height: size.1,
        enabled: (attrs["AXEnabled"] as? Bool) ?? true, ref: AXRef(ref)
    )
    field.isPointed = true
    // What shows of it is what its scrolled area shows.
    var parent = axCopyAttribute(ref, "AXParent").0.flatMap(axElement(of:))
    for _ in 0..<6 {
        guard let around = parent else { break }
        if cfToString(axCopyAttribute(around, "AXRole").0) == "AXScrollArea" {
            let frame = axCopyAttributes(around, ["AXPosition", "AXSize"])
            if let position = axPoint(frame["AXPosition"]), let size = axSize(frame["AXSize"]) {
                field.area = ScrollArea(
                    x: position.0, y: position.1, width: size.0, height: size.1, above: false, below: false
                )
            }
            break
        }
        parent = axCopyAttribute(around, "AXParent").0.flatMap(axElement(of:))
    }
    return field
}

/// The same field as it is now; nil when it is gone.
public func currentUnnamedField(_ field: Element) -> Element? {
    guard let ref = field.ref?.element else { return nil }
    let attrs = axCopyAttributes(ref, ["AXRole", "AXSubrole"])
    guard let role = cfToString(attrs["AXRole"]) else { return nil }
    let secure = isSecureField(role: role, subrole: cfToString(attrs["AXSubrole"]))
    guard (secure ? SECURE_TEXT_ROLE : role) == field.role else { return nil }
    return unnamedField(ref, role: field.role)
}

/// Apps a coding agent must not work through Skyfall: a terminal or a script
/// editor would let it run what its own sandbox forbids, and System Settings
/// could give it permissions. In a code editor it asks for each step instead:
/// see `runsCode`.
public func isOffLimitsForAgents(name: String?, bundleId: String?) -> Bool {
    if isTerminalApp(name, bundleId: bundleId) || keepsSecrets(name: name, bundleId: bundleId)
        || SystemPrompts.owns(bundleId: bundleId, name: name) { return true }
    let id = bundleId?.lowercased() ?? "", name = name?.lowercased() ?? ""
    return [
        "com.apple.systempreferences", "com.apple.scripteditor2", "com.apple.automator", "com.apple.shortcuts",
    ].contains(id)
        || ["script editor", "automator", "shortcuts", "system settings"]
            .contains(name)
}

/// Password managers: nothing in them is read for an agent.
public func keepsSecrets(name: String?, bundleId: String?) -> Bool {
    let id = bundleId?.lowercased() ?? "", name = name?.lowercased() ?? ""
    return [
        "com.apple.passwords", "com.apple.keychainaccess",
        "com.1password.1password", "com.agilebits.onepassword7", "com.bitwarden.desktop",
        "org.keepassxc.keepassxc", "me.proton.pass.electron",
        "com.markmcguill.strongbox",
    ].contains(id)
        || id.hasPrefix("com.markmcguill.strongbox.")
        || ["1password", "bitwarden", "keychain", "passwords", "lastpass", "dashlane", "keepass", "enpass",
            "proton pass", "strongbox"]
            .contains { name.contains($0) }
}

/// What only holds other controls: its name says little, and it does nothing.
private let containerRoles: Set<String> = [
    "AXMenuBarItem", "AXMenuBar", "AXWindow", "AXWebArea", "AXList", "AXToolbar", "AXTable", "AXOutline",
    "AXScrollArea", "AXSplitGroup", "AXTabGroup", "AXOpaqueProviderGroup",
]
/// How much an agent gets in one answer.
private let maxListing = 12_000

/// What an agent calls a control: `[e12] `, or nothing without an id.
private func tag(_ id: String?) -> String { id.map { "[\($0)] " } ?? "" }

/// The window as lines: controls start with a dash, the rest is text.
func listingLines(_ items: [WindowItem], frame: CGRect? = nil, id: (Element) -> String? = { _ in nil }) -> [String] {
    var lines: [String] = []
    // A name is often there twice: as the control, its heading and its text.
    var last = ""
    /// The line of a heading a control of the same name would repeat.
    var heading: Int?
    for item in items {
        switch item {
        case .text(let text):
            if text != last { lines.append(text) }
            last = text
            heading = nil
        case .control(let element, _) where containerRoles.contains(element.role):
            continue
        case .control(let element, _) where element.role == "AXHeading":
            if element.label != last {
                lines.append("# " + element.label)
                heading = lines.count - 1
            }
            last = element.label
        case .control(let element, _) where element.role == "AXCell" && element.label == last:
            continue
        case .control(let element, let value):
            if let line = heading, element.label == last { lines.remove(at: line) }
            heading = nil
            var line = "- \(tag(id(element)))\(roleWords(element.role)) \u{201C}\(element.label)\u{201D}"
            if let value { line += ": \u{201C}\(value)\u{201D}" }
            if let on = element.on { line += on ? " (on)" : " (off)" }
            if !element.enabled { line += " (unavailable)" }
            // Large enough to draw in: for that its shape matters.
            if let frame, let shown = visibleFrame(of: element, window: frame), shown.width >= 200, shown.height >= 150 {
                line += " (\(Int(shown.width)) \u{D7} \(Int(shown.height)) points)"
            }
            lines.append(line)
            last = element.label
        }
    }
    return lines
}

/// The window as someone reads it, for a question about it: its text as it is,
/// and the names of what can be clicked behind a dash. `controls: false`
/// leaves those out: they are no part of what a document says.
func pageText(_ items: [WindowItem], controls: Bool = true) -> String {
    var lines: [String] = []
    /// The words on the last line that came from the screen, for tables: every
    /// cell is a text of its own, and only its row says what it is about.
    var cell: Element?
    for item in items {
        let line: String
        switch item {
        case .text(let text): line = text
        case .control(let element, _) where containerRoles.contains(element.role) || element.label.isEmpty: continue
        case .control(let element, _) where element.role == "AXStaticText":
            defer { cell = element }
            if let before = cell, let row = lines.last, element.x > before.x, abs(element.center.y - before.center.y) < 4,
                element.label != before.label {
                lines[lines.count - 1] = row + " | " + element.label
                continue
            }
            line = element.label
        case .control(let element, _) where element.role == "AXHeading": line = "# " + element.label
        case .control where !controls: continue
        case .control(let element, let value):
            line = "- " + element.label + (value.map { ": " + $0 } ?? "") + (element.on == true ? " (\u{2713})" : "")
        }
        if case .control(let element, _) = item, element.role == "AXStaticText" {} else { cell = nil }
        // The same words come twice: as a shortened name, then in full.
        if let last = lines.last, startsLike(line, last) { lines.removeLast() }
        lines.append(line)
    }
    return lines.joined(separator: "\n")
}

/// The window's text for a relay; empty for apps that keep secrets.
public func relayText(pid: pid_t, elements: [Element]) -> String { pageText(readWindow(pid: pid, elements: elements).items, controls: false) }

/// What is selected in the front window of `pid`.
public func selectedText(pid: pid_t) -> String? {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, axMessagingTimeout)
    guard let focused = axCopyAttribute(app, "AXFocusedUIElement").0.flatMap(axElement(of:)),
        cfToString(axCopyAttribute(focused, "AXSubrole").0) != "AXSecureTextField" else { return nil }
    let text = cfToString(axCopyAttribute(focused, "AXSelectedText").0)?.trimmingCharacters(in: .whitespacesAndNewlines)
    return text?.isEmpty == false ? text : nil
}

/// What a question about the front window is answered from.
public func frontWindowText() -> String {
    guard let app = NSWorkspace.shared.frontmostApplication, !keepsSecrets(name: app.localizedName, bundleId: app.bundleIdentifier)
    else { return "" }
    return pageText(readWindow(pid: app.processIdentifier, elements: []).items)
}

private func startsLike(_ line: String, _ last: String) -> Bool {
    let name = last.hasPrefix("- ") ? String(last.dropFirst(2)) : last
    return cleanLabel(line).hasPrefix(cleanLabel(name.trimmingCharacters(in: ["\u{2026}"])))
}

/// The lines with every word of `phrase`, each with the two before and after.
func lines(_ lines: [String], about phrase: String) -> [String] {
    let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
    let wanted = phrase.split(whereSeparator: \.isWhitespace)
    let hits = lines.indices.filter { index in
        !wanted.isEmpty && wanted.allSatisfy { lines[index].range(of: $0, options: options) != nil }
    }
    var out: [String] = []
    var next = 0
    for hit in hits {
        let from = max(next, hit - 2), to = min(lines.count, hit + 3)
        guard from < to else { continue }
        if !out.isEmpty, from > next { out.append("\u{2026}") }
        out += lines[from..<to]
        next = to
    }
    return out
}

/// A window as an agent reads it; with `find`, only the parts about that and
/// the commands of closed menus that say it. `notes` come first.
public func agentListing(
    app: String, window: String?, reading: WindowReading, find: String? = nil, isLoading: Bool = false,
    notes: [String] = [], menuCommands: [Element] = [], frame: CGRect? = nil, id: (Element) -> String? = { _ in nil }
) -> String {
    var out = notes + ["App: \(app)"]
    if let window { out.append("Window: \(window)") }
    if isLoading { out.append("The page is still loading: this may be the old page or a part of the new one.") }
    let all = listingLines(reading.items, frame: frame, id: id)
    let partial = "The window has more than Skyfall read. Scroll or open a part of it to see the rest."
    if let find = find?.trimmingCharacters(in: .whitespacesAndNewlines), !find.isEmpty {
        let found = lines(all, about: find)
        out.append(found.isEmpty
            ? "Nothing in this window says \u{201C}\(find.prefix(100))\u{201D}."
            : "Around \u{201C}\(find.prefix(100))\u{201D}:")
        append(found, hint: "Look for something more exact to see them.")
        let commands = menuCommands.filter { !lines([$0.shownName], about: find).isEmpty }
        if !commands.isEmpty {
            out.append("In the menus:")
            append(
                commands.map { "- \(tag(id($0)))menu command \u{201C}\($0.shownName)\u{201D}" },
                hint: "Look for something more exact to see them."
            )
        }
        if reading.isPartial { out.append(partial) }
        return out.joined(separator: "\n")
    }
    let menus = reading.items.compactMap { item -> String? in
        if case .control(let element, _) = item, element.role == "AXMenuBarItem" { tag(id(element)) + element.label } else { nil }
    }
    if !menus.isEmpty { out.append("Menus: " + menus.joined(separator: ", ")) }
    out.append(all.isEmpty ? "The window shows no controls and no text." : "Content (controls start with a dash):")
    append(all, hint: "Call look with `find` to search all of them.")
    if reading.isPartial { out.append(partial) }
    return out.joined(separator: "\n")

    func append(_ lines: [String], hint: String) {
        var length = 0
        for (index, line) in lines.enumerated() {
            guard length + line.count <= maxListing else {
                // One endless line, such as a document, is cut and not left out.
                if index == 0 { out.append(String(line.prefix(maxListing))) }
                let left = lines.count - max(index, 1)
                out.append(left > 0 ? "[\(left) more lines. \(hint)]" : "[The rest is left out.]")
                return
            }
            out.append(line)
            length += line.count + 1
        }
    }
}

/// "AXPopUpButton" as "pop up button".
func roleWords(_ role: String) -> String {
    var words = ""
    for character in role.hasPrefix("AX") ? role.dropFirst(2) : role[...] {
        if character.isUppercase, !words.isEmpty { words.append(" ") }
        words.append(character.lowercased())
    }
    return words
}
