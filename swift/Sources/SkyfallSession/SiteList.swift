import ApplicationServices
import Foundation
import SkyfallCore

// ---------------------------------------------------------------------------
// SiteList: the lists a page draws itself (role="listbox")
//
// macOS knows them, but calls the button by the entry it shows ("Choisir",
// then "Dentiste") and the entries plain texts. Here the button is called by
// what it is for, and an entry is one by the list it is in.
// ---------------------------------------------------------------------------

enum SiteList {
    struct Option { var name: String, siblings: [String] }

    // MARK: Its button

    /// The screen with these buttons called by what they are for.
    static func named(_ screen: [Element]) -> [Element] {
        screen.map { element in
            guard isButton(element), let button = element.ref?.element else { return element }
            var element = element
            element.label = name(of: button) ?? element.label
            return element
        }
    }

    static func isButton(_ element: Element) -> Bool {
        guard element.role == "AXPopUpButton", element.menu == nil, let button = element.ref?.element else { return false }
        // A list of the browser's own tells its entry as a value.
        return text(button, kAXValueAttribute).isEmpty && value(button, "AXPopupValue") as? String == "listbox"
    }

    /// What it shows now, for a screen from `named`.
    static func shows(_ element: Element) -> String? {
        if element.role == "AXComboBox", element.menu == nil, let field = element.ref?.element {
            let own = (AXActions.text(field) ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "\u{200B}\u{FEFF} \n"))
            return own.isEmpty ? textBeside(field, not: element.label) ?? "" : own
        }
        guard isButton(element), let button = element.ref?.element else { return nil }
        return Shown.entry(shownBy: said(button), of: element.label)
    }

    private static func name(of button: AXUIElement) -> String? {
        Shown.listName(said(button), textBefore: textBefore(button))
    }
    private static func said(_ button: AXUIElement) -> (title: String, description: String) { (text(button, kAXTitleAttribute), text(button, kAXDescriptionAttribute)) }

    /// Some pages show what was chosen next to the field, which stays empty: the
    /// text just before it, on its line.
    private static func textBeside(_ field: AXUIElement, not label: String) -> String? {
        func texts(_ element: AXUIElement, _ depth: Int) -> [AXUIElement] {
            if AXActions.role(element) == kAXStaticTextRole { return [element] }
            return depth > 2 || AXActions.role(element) != kAXGroupRole ? [] : (value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []).flatMap { texts($0, depth + 1) }
        }
        var here = field
        for _ in 0..<3 {
            guard let around = parent(of: here) else { return nil }
            let beside = value(around, kAXChildrenAttribute) as? [AXUIElement] ?? []
            guard let place = beside.firstIndex(where: { CFEqual($0, here) }) else { return nil }
            if place > 0 {
                guard let words = texts(beside[place - 1], 0).last, let line = middle(words), let own = middle(field), abs(line - own) < 24 else { return nil }
                let said = text(words, kAXValueAttribute)
                return said.isEmpty || Shown.isSame(said, label) ? nil : said
            }
            // Alone in a box of the page.
            guard AXActions.role(around) == kAXGroupRole else { return nil }
            here = around
        }
        return nil
    }
    private static func middle(_ element: AXUIElement) -> CGFloat? {
        var frame = CGRect.zero
        guard let value = value(element, "AXFrame"), CFGetTypeID(value) == AXValueGetTypeID(), AXValueGetValue(value as! AXValue, .cgRect, &frame) else { return nil }
        return frame.midY
    }

    /// The words that stand before it on the page.
    private static func textBefore(_ element: AXUIElement) -> String? {
        var here = element
        for _ in 0..<2 {
            guard let parent = parent(of: here) else { return nil }
            let children = value(parent, kAXChildrenAttribute) as? [AXUIElement] ?? []
            if let place = children.firstIndex(where: { CFEqual($0, here) }), let words = children[..<place].last, AXActions.role(words) == kAXStaticTextRole {
                let said = text(words, kAXValueAttribute).trimmingCharacters(in: CharacterSet(charactersIn: " :*\u{A0}\n"))
                return said.isEmpty || said.count > 80 ? nil : said
            }
            here = parent
        }
        return nil
    }

    // MARK: Its entries

    /// The entry an element is, or is inside of.
    static func option(_ element: AXUIElement) -> Option? {
        var here = element
        for _ in 0..<4 {
            guard let list = parent(of: here) else { return nil }
            if AXActions.role(list) == kAXListRole {
                // A list of the text of the page has nothing to choose.
                guard !["AXContentList", "AXDefinitionList", "AXDescriptionList"].contains(text(list, kAXSubroleAttribute)) else { return nil }
                let name = entry(here)
                return name.isEmpty ? nil : Option(name: name, siblings: (value(list, kAXChildrenAttribute) as? [AXUIElement] ?? []).map(entry).filter { !$0.isEmpty })
            }
            if [kAXWindowRole, "AXWebArea"].contains(AXActions.role(list)) { return nil }
            here = list
        }
        return nil
    }
    private static func entry(_ option: AXUIElement) -> String {
        [kAXTitleAttribute, kAXValueAttribute, kAXDescriptionAttribute].lazy.map { text(option, $0) }.first { !$0.isEmpty } ?? ""
    }

    /// The entry of this name in a list that is open now.
    private static func open(_ name: String, pid: pid_t) -> AXUIElement? {
        let texts = (try? liveTree(frontPid: pid))?.elements.filter { $0.menu == nil && ["AXStaticText", "AXGroup", "AXCell", "AXRow"].contains($0.role) && Shown.isSame($0.label, name) } ?? []
        return texts.lazy.compactMap(\.ref?.element).first { option($0) != nil }
    }

    // MARK: Choosing

    /// nil once the button, or the field, shows the entry; else why not.
    static func pick(_ name: String, in field: String, pid: pid_t) async -> String? {
        func control() -> Element? {
            named((try? liveTree(frontPid: pid))?.elements ?? []).first { ($0.role == "AXComboBox" || isButton($0)) && $0.enabled && $0.label == field }
        }
        func isThere(_ control: Element?) -> Bool {
            guard let control, let shown = shows(control) else { return false }
            return Shown.isSame(shown, name)
        }
        guard let button = control(), let element = button.ref?.element else { return Tongue.say("Je ne retrouve pas la liste « \(field) ».", "I can’t find the list “\(field)”.") }
        if isThere(button) { return nil }
        // Pressed while it is open, it would close.
        if open(name, pid: pid) == nil { AXUIElementPerformAction(element, kAXPressAction as CFString) }
        for _ in 0..<30 {
            try? await Task.sleep(for: .milliseconds(50))
            guard let item = open(name, pid: pid) else { continue }
            AXUIElementPerformAction(item, kAXPressAction as CFString)
            // Chosen once the list says so: what comes next may send it off.
            for _ in 0..<40 {
                try? await Task.sleep(for: .milliseconds(40))
                if isThere(control()) { return nil }
            }
            return Tongue.say("La liste « \(field) » n’a pas pris « \(name) ».", "The list “\(field)” did not take “\(name)”.")
        }
        // Open with nothing to choose: closed again.
        AXUIElementPerformAction(element, kAXPressAction as CFString)
        return Tongue.say("« \(name) » n’est pas dans la liste « \(field) ».", "“\(name)” isn’t in the list “\(field)”.")
    }

    /// The site proposes entries while a field is filled in: the one of this very
    /// name is taken. Without it nothing is chosen, and the look at the fields
    /// before they are sent tells the person.
    static func take(_ name: String, in field: String, pid: pid_t) async {
        for _ in 0..<40 {
            try? await Task.sleep(for: .milliseconds(50))
            guard let item = open(name, pid: pid) else { continue }
            AXUIElementPerformAction(item, kAXPressAction as CFString)
            for _ in 0..<20 {
                try? await Task.sleep(for: .milliseconds(40))
                if open(name, pid: pid) == nil { return }
            }
            return
        }
    }

    private static func parent(of element: AXUIElement) -> AXUIElement? {
        value(element, kAXParentAttribute).flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil }
    }
    private static func text(_ element: AXUIElement, _ name: String) -> String { (value(element, name) as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
}
