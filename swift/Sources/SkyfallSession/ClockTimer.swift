import AppKit
import ApplicationServices
import SkyfallCore

/// Timers in the Horloge app, where people look for them: they ring with its
/// sound, show in the menu bar and go on when Nacre is closed.
@MainActor
enum ClockTimer {
    /// The timer Nacre started last; others may be the person's own.
    private static var mine: String?

    /// True once Horloge shows it running; else the caller keeps the time itself.
    static func start(_ seconds: Int) async -> Bool {
        let before = NSWorkspace.shared.frontmostApplication
        guard let root = await open(inFront: true) else { return false }
        defer { if let before, before.bundleIdentifier != bundleId { before.activate() } }
        let known = Set(rows(root).map(\.id))
        if panel(root) == nil {
            guard let add = first(root, where: { role($0) == "AXMenuButton" }) else { return false }
            AXUIElementPerformAction(add, kAXPressAction as CFString)
            guard let custom = await wait(for: { first(add, where: { text($0, kAXIdentifierAttribute) == "showAddView" }) }) else { return false }
            // "10 minutes" is one of the usual ones, nothing to type then.
            if let usual = first(add, where: { text($0, kAXIdentifierAttribute) == "startPresetTimer:" && text($0, kAXTitleAttribute) == MacControl.duration(seconds) }) {
                AXUIElementPerformAction(usual, kAXPressAction as CFString)
                return await hasStarted(root, known)
            }
            AXUIElementPerformAction(custom, kAXPressAction as CFString)
        }
        guard let panel = await wait(for: { panel(root) }) else { return false }
        let wheels = all(panel, where: { role($0) == "AXSlider" }), values = [seconds / 3600, seconds / 60 % 60, seconds % 60]
        for (wheel, value) in zip(wheels, values) where number(wheel) != value {
            // The first digit is lost while the sheet slides in: "12" then reads 2.
            for turn in 0..<4 where number(wheel) != value {
                try? await Task.sleep(for: .milliseconds(turn == 0 ? 150 : 350))
                guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleId else { break }
                AXUIElementPerformAction(wheel, kAXPressAction as CFString)
                try? await Task.sleep(for: .milliseconds(150))
                type(value < 10 ? "0\(value)" : "\(value)", to: pid(of: root))
                _ = await wait(for: { number(wheel) == value ? wheel : nil }, turns: 8)
            }
        }
        // The sheet has "Annuler" and "Lecture" on top; its "Démarrer" below does nothing.
        let isSheet = role(panel) == "AXSheet", buttons = all(panel, where: { role($0) == "AXButton" })
        let go = isSheet ? buttons.dropFirst().first : buttons.first { text($0, kAXIdentifierAttribute) == "PauseResumeButton" }
        guard wheels.map(number) == values, let go else {
            // Another duration than the one asked for is worse than none.
            if isSheet, let cancel = buttons.first { AXUIElementPerformAction(cancel, kAXPressAction as CFString) }
            return false
        }
        // A press while the sheet still slides in is lost, so it is pressed until it goes.
        for _ in 0..<6 {
            AXUIElementPerformAction(go, kAXPressAction as CFString)
            guard isSheet else { break }
            if await wait(for: { first(root, where: { role($0) == "AXSheet" }) == nil ? root : nil }, turns: 8) != nil { break }
        }
        return await hasStarted(root, known)
    }

    /// Nil when stopped, else why not.
    static func stop() async -> String? {
        guard let root = await open(inFront: false) else { return Tongue.say("Je n’arrive pas à ouvrir Horloge.", "I can’t open Clock.") }
        let rows = Self.rows(root)
        if rows.isEmpty { return Tongue.say("Aucun minuteur n’est en route.", "No timer is running.") }
        guard let row = rows.first(where: { $0.id == mine }) ?? (rows.count == 1 ? rows[0] : nil) else {
            return Tongue.say("Il y a \(rows.count) minuteurs dans Horloge. Arrête celui que tu veux là-bas.", "There are \(rows.count) timers in Clock. Stop the one you want there.")
        }
        guard let bin = actions(row.element).first(where: { $0.hasPrefix("Name:") }) else { return Tongue.say("Horloge ne me laisse pas arrêter ce minuteur.", "Clock won’t let me stop that timer.") }
        AXUIElementPerformAction(row.element, bin as CFString)
        let gone = await wait(for: { Self.rows(root).contains { $0.id == row.id } ? nil : root }) != nil
        if gone { mine = nil }
        return gone ? nil : Tongue.say("Horloge ne me laisse pas arrêter ce minuteur.", "Clock won’t let me stop that timer.")
    }

    /// "Il reste combien ?"; nil when none runs there.
    static func timeLeft() async -> String? {
        guard let root = await open(inFront: false) else { return nil }
        let rows = Self.rows(root)
        guard let row = rows.first(where: { $0.id == mine }) ?? rows.first else { return nil }
        let left = row.said.components(separatedBy: ", ")[0].split(separator: ":").compactMap { Int($0) }
        guard !left.isEmpty else { return nil }
        return Tongue.say("Il reste \(MacControl.duration(left.reduce(0) { $0 * 60 + $1 })) au minuteur.", "\(MacControl.duration(left.reduce(0) { $0 * 60 + $1 })) left on the timer.")
    }

    // MARK: The window of Horloge

    private static let bundleId = "com.apple.clock"

    private static func open(inFront: Bool) async -> AXUIElement? {
        guard let url = URL(string: "clock-timer:") else { return nil }
        let how = NSWorkspace.OpenConfiguration()
        how.activates = inFront
        guard (try? await NSWorkspace.shared.open(url, configuration: how)) != nil else { return nil }
        // The list is there a moment after the window.
        let root = await wait(for: { () -> AXUIElement? in
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first, !inFront || app.isActive else { return nil }
            let root = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(root, 1)
            return first(root, where: { text($0, kAXIdentifierAttribute) == "PauseResumeButton" }) == nil ? nil : root
        }, turns: 60)
        return root
    }

    /// Where a new timer is set: a sheet, or the window itself when there is none yet.
    private static func panel(_ root: AXUIElement) -> AXUIElement? {
        let place = first(root, where: { role($0) == "AXSheet" }) ?? root
        return all(place, where: { role($0) == "AXSlider" }).count == 3 ? place : nil
    }

    private struct Row { var id: String, said: String, element: AXUIElement }

    private static func rows(_ root: AXUIElement) -> [Row] {
        all(root, where: { role($0) == "AXStaticText" && UUID(uuidString: text($0, kAXIdentifierAttribute)) != nil }).map {
            Row(id: text($0, kAXIdentifierAttribute), said: text($0, kAXDescriptionAttribute), element: $0)
        }
    }

    private static func hasStarted(_ root: AXUIElement, _ known: Set<String>) async -> Bool {
        guard let new = await wait(for: { rows(root).first { !known.contains($0.id) } }, turns: 40) else { return false }
        mine = new.id
        return true
    }

    // MARK: Accessibility

    private static func wait<T>(for found: () -> T?, turns: Int = 30) async -> T? {
        for _ in 0..<turns {
            if let value = found() { return value }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return nil
    }

    private static func value(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, name as CFString, &value)
        return value
    }
    private static func text(_ element: AXUIElement, _ name: String) -> String { value(element, name) as? String ?? "" }
    private static func role(_ element: AXUIElement) -> String { text(element, kAXRoleAttribute) }
    /// "15 minutes" is 15.
    private static func number(_ wheel: AXUIElement) -> Int? { Int(text(wheel, kAXValueAttribute).prefix(while: \.isNumber)) }
    private static func actions(_ element: AXUIElement) -> [String] {
        var names: CFArray?
        AXUIElementCopyActionNames(element, &names)
        return names as? [String] ?? []
    }

    private static func all(_ root: AXUIElement, where fits: (AXUIElement) -> Bool) -> [AXUIElement] {
        var found: [AXUIElement] = []
        func walk(_ here: AXUIElement, _ depth: Int) {
            guard depth < 24 else { return }
            if fits(here) { found.append(here) }
            for child in value(here, kAXChildrenAttribute) as? [AXUIElement] ?? [] where role(child) != "AXMenuBar" { walk(child, depth + 1) }
        }
        walk(root, 0)
        return found
    }
    private static func first(_ root: AXUIElement, where fits: (AXUIElement) -> Bool) -> AXUIElement? { all(root, where: fits).first }

    private static func pid(of element: AXUIElement) -> pid_t {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        return pid
    }

    /// Its wheels take digits only, not a value.
    private static func type(_ digits: String, to pid: pid_t) {
        for digit in digits.utf16 {
            var unit = [digit]
            for down in [true, false] {
                guard let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down) else { return }
                event.keyboardSetUnicodeString(stringLength: 1, unicodeString: &unit)
                event.postToPid(pid)
            }
        }
    }
}
