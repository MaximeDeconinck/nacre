import AppKit
import ApplicationServices
import SkyfallCore

// ---------------------------------------------------------------------------
// FilePanel: the panel of macOS that asks for a file, as Safari opens it for
// "Choisir le fichier"
//
// Only its frame is looked at, never the files it lists. A file is given by its
// whole path, in the line that ⌘⇧G opens.
// ---------------------------------------------------------------------------

enum FilePanel {
    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
    private static func text(_ element: AXUIElement, _ name: String) -> String { value(element, name) as? String ?? "" }
    private static func related(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        value(element, name).flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil }
    }
    private static func children(_ element: AXUIElement) -> [AXUIElement] { value(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] }

    /// The panel, also while a sheet of its own lies over it.
    static func open(pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        func isPanel(_ element: AXUIElement) -> Bool { text(element, kAXIdentifierAttribute) == "open-panel" }
        var here = related(app, kAXFocusedWindowAttribute)
        for _ in 0..<4 {
            guard let window = here else { break }
            if isPanel(window) { return window }
            if let sheet = children(window).first(where: { text($0, kAXRoleAttribute) == "AXSheet" && isPanel($0) }) { return sheet }
            here = related(window, kAXParentAttribute)
        }
        return (value(app, kAXWindowsAttribute) as? [AXUIElement] ?? []).prefix(6).lazy.flatMap(children).first(where: isPanel)
    }

    /// Whatever is not a list of files.
    private static func find(_ root: AXUIElement, _ fits: (AXUIElement) -> Bool, _ depth: Int = 0) -> AXUIElement? {
        for child in children(root) {
            if fits(child) { return child }
            guard depth < 10, !["AXOutline", "AXTable", "AXList", "AXBrowser", "AXGrid", "AXPopUpButton"].contains(text(child, kAXRoleAttribute)) else { continue }
            if let found = find(child, fits, depth + 1) { return found }
        }
        return nil
    }

    private static func wait<T>(_ seconds: Double, while goesOn: () -> Bool, for found: () -> T?) async -> T? {
        let until = Date().addingTimeInterval(seconds)
        repeat {
            if let value = found() { return value }
            try? await Task.sleep(for: .milliseconds(40))
        } while Date() < until && goesOn()
        return nil
    }

    /// Gives the panel that is opening this file; what went wrong, or nil.
    static func give(_ url: URL, pid: pid_t, input: LiveInputController, while goesOn: @escaping () -> Bool) async -> String? {
        let name = url.lastPathComponent
        guard await wait(3, while: goesOn, for: { open(pid: pid).flatMap { find($0) { text($0, kAXIdentifierAttribute) == "OKButton" } } }) != nil else {
            return Tongue.say("La fenêtre pour choisir un fichier ne s’est pas ouverte.", "The window to choose a file did not open.")
        }
        func close(_ why: String) async -> String {
            // The line first, then the panel.
            for _ in 0..<3 where open(pid: pid) != nil {
                input.press(KeyCombo(modifiers: [], key: "escape"))
                try? await Task.sleep(for: .milliseconds(250))
            }
            return why
        }
        let failed = Tongue.say("Je n’ai pas réussi à joindre « \(name) ».", "I couldn\u{2019}t attach “\(name)”.")
        func line() -> AXUIElement? {
            related(AXUIElementCreateApplication(pid), kAXFocusedUIElementAttribute).flatMap { text($0, kAXIdentifierAttribute) == "PathTextField" ? $0 : nil }
        }
        // While it slides in, the panel lets keys go by.
        var found: AXUIElement?
        for _ in 0..<6 where found == nil && goesOn() {
            input.press(KeyCombo(modifiers: ["command", "shift"], key: "g"))
            found = await wait(0.5, while: goesOn, for: line)
        }
        guard let field = found else { return await close(failed) }
        AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, url.path as CFString)
        if text(field, kAXValueAttribute) != url.path {
            input.press(KeyCombo(modifiers: ["command"], key: "a"))
            input.postText(url.path)
            guard await wait(1.5, while: goesOn, for: { text(field, kAXValueAttribute) == url.path ? true : nil }) != nil else { return await close(failed) }
        }
        input.press(KeyCombo(modifiers: [], key: "return"))
        guard await wait(2, while: goesOn, for: { line() == nil ? true : nil }) != nil,
            let button = await wait(2, while: goesOn, for: { open(pid: pid).flatMap { find($0) { text($0, kAXIdentifierAttribute) == "OKButton" && value($0, kAXEnabledAttribute) as? Bool == true } } }) else { return await close(failed) }
        AXUIElementPerformAction(button, kAXPressAction as CFString)
        guard await wait(3, while: goesOn, for: { open(pid: pid) == nil ? true : nil }) != nil else { return await close(failed) }
        // The button of a page says what it holds; one that still says "no file" got none.
        let holds = await wait(1.5, while: goesOn) { () -> Bool? in
            let names = ((try? liveTree(frontPid: pid))?.elements ?? []).map(\.shownName)
            if names.contains(where: { Shown.isNamed($0, url) }) { return true }
            return names.contains { $0.range(of: "(?i)aucun fichier|no file", options: .regularExpression) != nil } ? nil : true
        }
        return holds == true ? nil : failed
    }
}
