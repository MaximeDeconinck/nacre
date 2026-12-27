import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Foundation
import SkyfallCore

// ---------------------------------------------------------------------------
// ShownWatch: looks on while a person shows a task, see Shown.swift
//
// A click is kept as the control it landed on, a text as what its field holds
// once it is typed. No key is ever kept, only that one was pressed; password
// fields and the apps that keep secrets are not looked at.
// ---------------------------------------------------------------------------

final class ShownWatch: @unchecked Sendable {
    /// How long it looks on without a word.
    static let longest = 600.0

    let name: String?
    let started = ProcessInfo.processInfo.systemUptime
    private let ownPid: pid_t
    private let work = DispatchQueue(label: "nacre.watch.hand", qos: .userInitiated)
    private var seen: [Shown.Step] = []
    private var front: (pid: pid_t, id: String, name: String)?
    private var screen: [Element] = []
    private var field: (element: AXUIElement, label: String, text: String)?
    /// A pop-up menu that was opened, with its label and its entries.
    private var list: (label: String, entries: [String])?
    /// What was clicked last on a page, named or not: it may open the panel for
    /// a file. `step`: where it was kept.
    private var opener: (role: String, name: String, rank: Int?, step: Int?)? { didSet { namesBefore = Set(screen.map(\.shownName)) } }
    /// What was on the page then: without the files that the panel lists.
    private var namesBefore: Set<String> = []
    /// While that panel is open nothing is looked at: it lists the person's files.
    private var panel: (opener: (role: String, name: String, rank: Int?, step: Int?), names: Set<String>)?
    private(set) var paper: URL?
    private(set) var folder: [URL] = []
    /// The tables of the spreadsheet that was in front, as they stood then.
    private(set) var tables: [[[String]]] = []
    /// The list that was in front, and the app it stands in.
    private(set) var things: (app: String, lines: [[String]])?
    private var sheet: pid_t?
    /// Said when something was done that cannot be done again.
    private(set) var unclear = 0
    private let noticed: @Sendable (Shown.Step) -> Void

    init(name: String?, ownPid: pid_t, noticed: @escaping @Sendable (Shown.Step) -> Void) {
        (self.name, self.ownPid, self.noticed) = (name, ownPid, noticed)
        work.async { [self] in look(); keepPaper() }
    }

    /// From the event tap: must not wait.
    func notice(_ event: TapEvent) {
        switch event.type {
        case .leftMouseDown: work.async { [self] in pressed(at: event.location) }
        case .leftMouseUp: work.asyncAfter(deadline: .now() + 0.35) { [self] in if !isChoosingFile() { look(); keepPaper() } }
        case .keyDown: work.async { [self] in key(event) }
        default: break
        }
    }

    /// The steps, once the person is through.
    func finish() async -> (steps: [Shown.Step], paper: URL?, folder: [URL], tables: [[[String]]], list: (app: String, lines: [[String]])?, unclear: Int) {
        await withCheckedContinuation { done in
            work.async { [self] in
                endField()
                _ = isChoosingFile()
                keepTables()
                done.resume(returning: (Shown.tidied(seen), paper, folder, tables, things, unclear))
            }
        }
    }

    private static func onMain<T: Sendable>(_ body: @MainActor @escaping () -> T) -> T {
        DispatchQueue.main.sync { MainActor.assumeIsolated(body) }
    }

    // MARK: What is in front

    private func look() {
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ownPid else { return }
        let id = app.bundleIdentifier ?? app.localizedName ?? ""
        if front?.pid != app.processIdentifier {
            endField()
            front = (app.processIdentifier, id, app.localizedName ?? id)
            if !isSecretive { add(.open) }
        }
        guard !isSecretive else { screen = []; return }
        screen = (try? liveTree(frontPid: app.processIdentifier))?.elements ?? screen
    }

    private var isSecretive: Bool { front.map { keepsSecrets(name: $0.name, bundleId: $0.id) } ?? true }

    private func add(_ act: Shown.Step.Act) {
        guard let front else { return }
        let step = Shown.Step(act, app: front.id, appName: front.name, page: isWebBrowser(front.id) ? Self.onMain { DeskControls.placeInFront(pid: front.pid) }?.absoluteString : nil)
        seen.append(step)
        noticed(step)
    }

    /// The document it is done with: open in Aperçu, or chosen in the Finder.
    private func keepPaper() {
        guard let front else { return }
        switch front.id.lowercased() {
        case "com.apple.finder":
            guard let here = Self.onMain({ DeskControls.pickedInFront() }) else { return }
            folder = here.files
            if let one = here.picked { paper = one }
        case let id where Shown.isSheet(id):
            sheet = front.pid
            keepTables()
        case let id where Shown.isList(id):
            if let lines = SheetTable.list(pid: front.pid) { things = (front.id, lines) }
        case "com.apple.preview":
            guard let url = Self.onMain({ DeskControls.placeInFront(pid: front.pid) }), url.isFileURL else { return }
            paper = url
            let beside = (try? FileManager.default.contentsOfDirectory(at: url.deletingLastPathComponent(), includingPropertiesForKeys: [.isRegularFileKey], options: .skipsHiddenFiles)) ?? []
            folder = beside.filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }
        default: break
        }
    }

    private func keepTables() {
        guard let sheet else { return }
        let now = SheetTable.read(pid: sheet)
        if !now.isEmpty { tables = now }
    }

    // MARK: A file

    /// Whether the panel for a file is open. Once it is closed, what the page
    /// says it holds is what was attached.
    private func isChoosingFile() -> Bool {
        guard let front, !isSecretive else { return false }
        if FilePanel.open(pid: front.pid) != nil {
            if panel == nil, let opener {
                endField()
                panel = (opener, namesBefore)
            }
            return true
        }
        guard let was = panel else { return false }
        // Its own line closes first, and for a moment nothing seems to be open.
        usleep(150_000)
        if FilePanel.open(pid: front.pid) != nil { return true }
        panel = nil
        // The page shows the name a moment after the panel is gone.
        for _ in 0..<12 {
            screen = (try? liveTree(frontPid: front.pid))?.elements ?? screen
            let new = screen.filter { !was.names.contains($0.shownName) && ($0.shownName as NSString).pathExtension.range(of: "^[A-Za-z0-9]{2,5}$", options: .regularExpression) != nil && !$0.shownName.contains("/") && $0.shownName.count < 120 }
            // The document it is done with, when it is among them.
            if let shown = new.first(where: { element in paper.map { Shown.isNamed(element.shownName, $0) } ?? false }) ?? new.first {
                let act = Shown.Step.Act.attach(role: was.opener.role, name: was.opener.name, rank: was.opener.rank, file: shown.shownName)
                if let place = was.opener.step, seen.indices.contains(place) { seen[place].act = act; noticed(seen[place]) } else { add(act) }
                return false
            }
            usleep(100_000)
        }
        // Closed without a file: that click did nothing.
        if let place = was.opener.step, place == seen.count - 1 { seen.removeLast() }
        return false
    }

    // MARK: The hand

    private func pressed(at point: CGPoint) {
        if isChoosingFile() { return }
        // Read before the click does its work.
        guard let hit = AXActions.hit(at: point), hit.pid != ownPid else { return }
        // The calendar that opens under a date: the day picked shows in the field.
        if let field, AXActions.role(field.element) == DateField.role, hit.isCalendar { return }
        if let entry = hit.entry, hit.isOption {
            if let list {
                endField()
                add(.choose(entry, field: list.label, among: hit.siblings))
                self.list = nil
            } else if let field {
                // Proposed for what was typed, or a list that opens under its field.
                let isTyped = !(AXActions.text(field.element) ?? field.text).isEmpty && field.text != before
                self.field = nil
                add(isTyped ? .write(entry, field: field.label) : .choose(entry, field: field.label, among: hit.siblings))
                if isTyped, !seen.isEmpty { seen[seen.count - 1].picks = true }
            } else if let front, let focused = AXActions.focused(pid: front.pid), AXActions.role(focused) == kAXComboBoxRole, !label(of: focused).isEmpty {
                // The field itself is a sliver in the box that was clicked.
                add(.choose(entry, field: label(of: focused), among: hit.siblings))
            } else { unclear += 1 }
            return
        }
        // A list opens as it is pressed: what is under the pointer by now may be
        // its first entry.
        func listed(_ screen: [Element]) -> Element? {
            screen.first { $0.role == "AXPopUpButton" && $0.enabled && CGRect(x: $0.x, y: $0.y, width: $0.width, height: $0.height).contains(point) }
        }
        if list == nil, hit.entry != nil, let button = listed(screen) {
            endField()
            list = (button.label, hit.siblings)
            return
        }
        // The menu of a pop-up button on a page.
        if let entry = hit.entry {
            endField()
            if let list { add(.choose(entry, field: list.label, among: list.entries.isEmpty ? hit.siblings : list.entries)) } else { add(.menu(hit.path)) }
            list = nil
            return
        }
        list = nil
        let app = NSWorkspace.shared.frontmostApplication
        if app?.processIdentifier != front?.pid { look() }
        guard !isSecretive, let front, hit.pid == front.pid || hit.isPage else {
            // The click that brings another app to the front.
            return
        }
        if let now = (try? liveTree(frontPid: front.pid))?.elements, !now.isEmpty { screen = now }
        guard let control = Self.control(at: point, in: screen) else {
            // Beside everything: it does nothing, but for a map or a drawing,
            // and for the words that stand for a file button.
            endField()
            opener = screen.filter { ["AXStaticText", "AXGroup"].contains($0.role) && !$0.shownName.isEmpty && CGRect(x: $0.x, y: $0.y, width: $0.width, height: $0.height).contains(point) }
                .min { $0.width * $0.height < $1.width * $1.height }.map { ($0.role, $0.shownName, Shown.rank(of: $0, in: screen), nil) }
            // The words beside a box turn it on as well.
            if let words = opener?.name, let box = screen.first(where: { Shown.toggles.contains($0.role) && $0.enabled && $0.shownName == words }) { press(box) }
            return
        }
        opener = nil
        // One of the three numbers of a date stands for the whole of it.
        if let date = control.ref.flatMap({ DateField.area(of: $0.element) }) {
            if field.map({ !CFEqual($0.element, date) }) ?? true { endField(); begin(date, label(of: date)) }
            return
        }
        if Shown.isField(control) {
            if let element = control.ref?.element, field.map({ !CFEqual($0.element, element) }) ?? true { endField(); begin(element, control.label) }
            return
        }
        endField()
        guard !control.shownName.isEmpty else { if !Shown.isSheet(front.id) { unclear += 1 }; return }
        if control.role == "AXPopUpButton" {
            if SiteList.isButton(control) {
                // Pressed again without a choice: it closes.
                list = (SiteList.named([control])[0].label, [])
                return
            }
            list = (control.label, AXActions.entries(of: control))
            return
        }
        press(control)
        let rank = Shown.rank(of: control, in: screen)
        opener = (control.role, control.shownName, rank, seen.count - 1)
    }

    private func press(_ control: Element) {
        let wasOn = Shown.toggles.contains(control.role) ? control.ref.flatMap { AXActions.text($0.element) } : nil
        add(.press(role: control.role, name: control.shownName, rank: Shown.rank(of: control, in: screen)))
        if wasOn == nil, !seen.isEmpty { seen[seen.count - 1].each = Shown.Each.of(control, in: screen) }
        if let wasOn, !seen.isEmpty { seen[seen.count - 1].turnsOn = control.role == "AXRadioButton" || wasOn != "1" }
    }

    private func label(of element: AXUIElement) -> String { screen.first { $0.ref.map { CFEqual($0.element, element) } ?? false }?.label ?? "" }

    /// The smallest control under the pointer.
    static func control(at point: CGPoint, in screen: [Element]) -> Element? {
        screen.filter { element in
            element.enabled && element.menu == nil && !["AXWindow", "AXWebArea", "AXGroup", "AXScrollArea", "AXHeading", "AXStaticText", "AXImage", "AXMenuItem", "AXList"].contains(element.role)
                && CGRect(x: element.x, y: element.y, width: element.width, height: element.height).contains(point)
        }.min { $0.width * $0.height < $1.width * $1.height }
    }

    private static let keys: [Int64: String] = [36: "return", 76: "return", 53: "escape", 48: "tab"]

    private func key(_ event: TapEvent) {
        guard !event.isRepeat || field != nil, NSWorkspace.shared.frontmostApplication?.processIdentifier != ownPid else { return }
        if NSWorkspace.shared.frontmostApplication?.processIdentifier != front?.pid { look() }
        guard !isSecretive, let front else { return }
        // The key that closes the panel is the panel's too, however fast it goes.
        let wasChoosing = panel != nil
        if isChoosingFile() || wasChoosing {
            work.asyncAfter(deadline: .now() + 0.5) { [self] in _ = isChoosingFile() }
            return
        }
        let code = event.keyCode ?? 0, holdsCommand = event.flags.contains(.maskCommand)
        if holdsCommand {
            // Copying and pasting show in what the field holds.
            if let combo = KeyCodes.combo(code: code, flags: event.flags), !["a", "c", "v", "x", "z", "tab", "space"].contains(combo.key) { endField(); add(.keys(combo.keys)) }
        } else if let name = Self.keys[code] {
            switch name {
            case "tab": endField()
            case "return":
                let isLine = field.map { AXActions.role($0.element) == "AXTextArea" } ?? false
                if !isLine { endField(); add(.keys("return")) }
            default: endField(); add(.keys(name))
            }
            return
        }
        // What the field holds a moment later; the key itself is not looked at.
        work.asyncAfter(deadline: .now() + 0.04) { [self] in
            guard !AXActions.isSecure(pid: front.pid), let within = AXActions.focused(pid: front.pid) else { return }
            let focused = DateField.area(of: within) ?? within
            if field.map({ !CFEqual($0.element, focused) }) ?? true {
                endField()
                let label = label(of: focused)
                guard !label.isEmpty else { return }
                begin(focused, label)
            }
            if let text = AXActions.text(focused) { field?.text = text }
        }
    }

    private func begin(_ element: AXUIElement, _ label: String) {
        guard !AXActions.isSecure(element), !PaperForm.isSecret(label) else { return }
        field = (element, label, "")
        before = AXActions.text(element) ?? ""
        field?.text = before
    }
    private var before = ""

    private func endField() {
        guard let done = field else { return }
        // A page that was sent off empties its fields: what was seen last holds.
        let now = AXActions.text(done.element) ?? ""
        let text = now.isEmpty ? done.text : now
        field = nil
        guard text != before, !text.isEmpty else { return }
        add(.write(text, field: done.label))
    }
}

// MARK: - What the hand is on

extension AXActions {
    struct Hit {
        var pid: pid_t
        /// Drawn by the helper process of a browser.
        var isPage: Bool
        /// The menu entry it is, with the way to it and what is beside it.
        var entry: String?
        var path: [String]
        var siblings: [String]
        /// An entry of a list that the page draws itself.
        var isOption = false
        /// Of a calendar that hangs over the page, not of the page.
        var isCalendar = false
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
    private static func related(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        attribute(element, name).flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil }
    }
    private static func titles(under menu: AXUIElement) -> [String] {
        (attribute(menu, kAXChildrenAttribute) as? [AXUIElement] ?? []).compactMap { attribute($0, kAXTitleAttribute) as? String }.filter { !$0.isEmpty }
    }
    static func role(_ element: AXUIElement) -> String { attribute(element, kAXRoleAttribute) as? String ?? "" }

    static func hit(at point: CGPoint) -> Hit? {
        let everything = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(everything, 0.3)
        var found: AXUIElement?, pid: pid_t = 0
        guard AXIsProcessTrusted(), AXUIElementCopyElementAtPosition(everything, Float(point.x), Float(point.y), &found) == .success, let found,
            AXUIElementGetPid(found, &pid) == .success else { return nil }
        AXUIElementSetMessagingTimeout(found, 0.3)
        let helper = NSRunningApplication(processIdentifier: pid).map { $0.activationPolicy == .prohibited || $0.bundleIdentifier?.lowercased().contains("webcontent") == true } ?? true
        if role(found) != kAXMenuItemRole, let option = SiteList.option(found) { return Hit(pid: pid, isPage: helper, entry: option.name, path: [option.name], siblings: option.siblings, isOption: true) }
        guard role(found) == kAXMenuItemRole else { return Hit(pid: pid, isPage: helper, entry: nil, path: [], siblings: [], isCalendar: isCalendar(found)) }
        var path: [String] = [], here: AXUIElement? = found
        for _ in 0..<8 {
            guard let element = here else { break }
            if [kAXMenuItemRole, kAXMenuBarItemRole].contains(role(element)), let title = attribute(element, kAXTitleAttribute) as? String, !title.isEmpty { path.insert(title, at: 0) }
            here = related(element, kAXParentAttribute)
        }
        return Hit(pid: pid, isPage: helper, entry: path.last, path: path, siblings: related(found, kAXParentAttribute).map(titles) ?? [])
    }

    private static func isCalendar(_ element: AXUIElement) -> Bool {
        var here: AXUIElement? = element
        for _ in 0..<8 {
            guard let one = here else { return false }
            switch role(one) {
            case DateField.role: return DateField.area(of: one) == nil
            case "AXPopover": return true
            case kAXWindowRole: return attribute(one, kAXSubroleAttribute) as? String != kAXStandardWindowSubrole
            default: here = related(one, kAXParentAttribute)
            }
        }
        return false
    }

    /// The entries of a pop-up button, when it tells them.
    static func entries(of control: Element) -> [String] {
        guard let element = control.ref?.element, let menu = (attribute(element, kAXChildrenAttribute) as? [AXUIElement])?.first(where: { role($0) == kAXMenuRole }) else { return [] }
        return titles(under: menu)
    }

    static func focused(pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        return related(app, kAXFocusedUIElementAttribute)
    }
    static func text(_ element: AXUIElement) -> String? {
        let kind = role(element)
        if kind == DateField.role { return DateField.text(element) }
        if Shown.toggles.contains(kind) { return (attribute(element, kAXValueAttribute) as? NSNumber).map { "\($0.intValue)" } }
        return attribute(element, kAXValueAttribute) as? String
    }
    static func isSecure(_ element: AXUIElement) -> Bool { attribute(element, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole || role(element) == "AXSecureTextField" }
    /// macOS itself says when a password is being typed.
    static func isSecure(pid: pid_t) -> Bool { IsSecureEventInputEnabled() || focused(pid: pid).map { isSecure($0) } ?? false }
}
