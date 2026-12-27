import Foundation

// ---------------------------------------------------------------------------
// skyfall bench french: French requests over recorded screens.
//
// Nothing is clicked. Without `--with-model` a request the rules leave alone
// counts as "left", neither right nor wrong; with it, the installed model
// decides as in the app. "dev" is for tuning. "test" was the report for the
// rules and has been read since; "final" is the report for the model.
// ---------------------------------------------------------------------------

/// Apps of the recorded screens, by their names on a Mac in French.
private let bundleIds = [
    "Mail": "com.apple.mail", "Finder": "com.apple.finder", "Safari": "com.apple.Safari",
    "Réglages Système": "com.apple.systempreferences", "Calendrier": "com.apple.iCal", "Notes": "com.apple.Notes",
    "Messages": "com.apple.MobileSMS", "Rappels": "com.apple.reminders", "Musique": "com.apple.Music",
    "TextEdit": "com.apple.TextEdit", "Calculatrice": "com.apple.calculator",
    "System Settings": "com.apple.systempreferences", "Calendar": "com.apple.iCal", "Reminders": "com.apple.reminders", "Music": "com.apple.Music", "Calculator": "com.apple.calculator",
]

private func neutral(_ actions: [PlannedAction]) -> [String: String] {
    // ⌘L and an address is that page, in the tab in front.
    if case .press(let combo)? = actions.first, combo.keys == "cmd+l", actions.count > 1, case .type(let url, _) = actions[1] {
        return ["type": "url", "contains": url]
    }
    switch actions.first {
    case .press(let combo) where !combo.isWritten: return ["type": "media", "action": combo.key]
    case .openURL(let url, _) where url.hasPrefix("file:"):
        return ["type": "folder", "name": URL(string: url)?.lastPathComponent ?? ""]
    default: break
    }
    // In the Calculator a sum is typed.
    if case .press(let combo)? = actions.first, combo.keys == "escape", actions.count > 1, case .type(let sum, _) = actions[1],
        let worked = Arithmetic("calcule " + sum) { return ["type": "answer", "text": worked.answer] }
    return switch actions.first {
    case .click(let element, _, _): ["type": "click", "label": element.label]
    case .press(let combo): ["type": "press", "keys": combo.keys]
    case .scroll(let direction, _, _): ["type": "scroll", "dir": direction.rawValue]
    case .open(let app): ["type": "open", "app": app.name]
    case .openURL(let url, _): ["type": "url", "contains": url]
    case .type(let text, let into): ["type": "type", "text": text, "into": into?.label ?? ""]
    case .ask, .decline: ["type": "none"]
    case .answer(let text): ["type": "answer", "text": text]
    case .point(let element, _, _, let target): ["type": "point", "label": element?.label ?? target]
    case .highlight(let text, _, _, _, _): ["type": "highlight", "text": text]
    default: ["type": "left"]
    }
}

private func fits(_ wanted: [String: Any], _ got: [String: String]) -> Bool {
    // Typing into the search field that was to be clicked goes further.
    if wanted["type"] as? String == "click", got["type"] == "type", let into = got["into"], !into.isEmpty { return wanted["label"] as? String == into }
    guard let type = wanted["type"] as? String, type == got["type"] else { return false }
    func plain(_ text: String?) -> String {
        (text ?? "").lowercased().replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: .whitespaces)
    }
    func keys(_ text: String?) -> Set<String> {
        // "cmd++" is ⌘ and the plus key.
        Set(plain(text).replacingOccurrences(of: "++", with: "+plus").split(separator: "+").map(String.init))
    }
    switch type {
    case "click", "point": return wanted["label"] as? String == got["label"]
    case "press": return keys(wanted["keys"] as? String) == keys(got["keys"])
    case "scroll": return wanted["dir"] as? String == got["dir"]
    case "open": return plain(wanted["app"] as? String) == plain(got["app"])
    case "type": return plain(wanted["text"] as? String) == plain(got["text"])
    case "url":
        // "Tour+Eiffel" and "%C3%A9" are read as they were said.
        let address = French.plain(got["contains"]?.removingPercentEncoding ?? "")
        let query = French.plain(wanted["query"] as? String ?? "")
        return got["contains"]?.contains(wanted["contains"] as? String ?? "\u{0}") == true && query.allSatisfy { word in address.contains { $0.hasPrefix(word) } }
    case "folder": return wanted["name"] as? String == got["name"]
    case "media":
        let key = ["next": "nexttrack", "previous": "previoustrack"][wanted["action"] as? String ?? ""] ?? wanted["action"] as? String
        return key == got["action"]
    case "answer":
        guard let part = wanted["contains"] as? String else { return true }
        return plain(got["text"]).replacingOccurrences(of: "\u{202F}", with: " ").contains(plain(part))
    default: return true
    }
}

/// What a request of several fields is read as. "outils-dev" is for tuning,
/// "outils-final" the other half, "outils-neuf" a set written later; no model
/// takes part.
private func benchFields(_ split: String, verbose: Bool) throws {
    struct Case: Decodable {
        struct Want: Decodable {
            var to: [String]?, subject: String?, body_exact: String?, body_about: [String]?, title: String?, when: String?
            var fields: [String: String]?, send: Bool?
        }
        var kind: String, text: String, want: Want
    }
    struct File: Decodable { var requests: [Case] }
    let url = benchFolder().appendingPathComponent("\(split == "outils-neuf" ? "outils2" : "outils").json")
    let all = try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).requests
    func same(_ a: String?, _ b: String?) -> Bool { French.plain(a ?? "") == French.plain(b ?? "") }
    var tally: [String: (right: Int, all: Int)] = [:]
    for (index, item) in all.enumerated() where split == "outils-neuf" || index % 2 == (split == "outils-dev" ? 0 : 1) {
        let place: FieldTask.Place = item.kind == "chat" ? .chat : ["mail", "reply"].contains(item.kind) ? .mail : .other
        let got = FieldTask.read(item.text, place: place, labels: (item.want.fields ?? [:]).keys.sorted())
        var wrong: [String] = []
        if (got?.kind.rawValue ?? "none") != item.kind { wrong.append("kind") }
        if let got, item.kind != "none" {
            let want = item.want
            // An answer goes to whoever wrote.
            if item.kind != "reply", Set((want.to ?? []).map { French.plain($0).joined() }) != Set((got.to + got.copies).map { French.plain($0).joined() }) { wrong.append("to") }
            // A line that says nothing of a subject may get one.
            if !same(want.subject, got.subject) { wrong.append("subject") }
            if want.body_exact != nil, !same(want.body_exact, got.body) { wrong.append("body") }
            if want.body_exact == nil, (want.body_about ?? []).isEmpty != (got.brief == nil && got.body == nil) { wrong.append("brief") }
            if ["mail", "reply", "chat"].contains(item.kind), want.send == true, !got.sends { wrong.append("send") }
            if ["mail", "reply", "chat"].contains(item.kind), want.send == false, got.sends { wrong.append("SENT UNASKED") }
            if !same(want.title, got.title) && ["reminder", "note", "event"].contains(item.kind) { wrong.append("title") }
            // "On Friday" and "Friday" are one day.
            func day(_ said: String?) -> String? { said?.replacingOccurrences(of: "^on ", with: "", options: [.regularExpression, .caseInsensitive]) }
            if !same(day(want.when), day(got.when)) && ["reminder", "event"].contains(item.kind) { wrong.append("when") }
            for (name, value) in want.fields ?? [:] where !got.fields.contains(where: { same($0.text, value) && !Set(French.plain($0.field)).isDisjoint(with: French.plain(name)) }) { wrong.append("field \(name)") }
        }
        tally[item.kind, default: (0, 0)].all += 1
        if wrong.isEmpty { tally[item.kind]!.right += 1 } else if verbose { print("\(wrong.joined(separator: ", ")): \(item.text)\n    \(got.map { "\($0)" } ?? "nothing")") }
    }
    for kind in tally.keys.sorted() { print("  \(kind): \(tally[kind]!.right)/\(tally[kind]!.all)") }
    print("  all: \(tally.values.map(\.right).reduce(0, +))/\(tally.values.map(\.all).reduce(0, +))")
}

/// "outils-textes": what the writer makes of the requests that describe a
/// text. "outils-autres": the requests of the other sets, which are single
/// steps, that would be taken for work of several fields.
private func benchWriting() throws {
    struct File: Decodable { struct Case: Decodable { struct Want: Decodable { var body_about: [String]? }; var kind: String, text: String, want: Want }; var requests: [Case] }
    let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil)
    guard let writer = model as? any ChoosingModel else { throw SkyfallError("no writer") }
    var right = 0, all = 0, times: [Double] = []
    for name in ["outils", "outils2"] {
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: benchFolder().appendingPathComponent("\(name).json")))
        for item in file.requests where item.want.body_about?.isEmpty == false {
            guard var task = FieldTask.read(item.text, place: item.kind == "chat" ? .chat : .mail), task.brief != nil else { continue }
            if let orders = ProcessInfo.processInfo.environment["SURVOLE_ORDERS"] { task.orders = StandingOrders(orders.components(separatedBy: "|")) }
            let started = DispatchTime.now(), text = try writer.compose(task) ?? ""
            times.append(elapsedMsPublic(started))
            let said = French.plain(text).joined(separator: " ")
            let missing = (item.want.body_about ?? []).filter { word in !said.contains(String(French.plain(word).joined(separator: " ").prefix(5))) }
            all += 1
            if missing.isEmpty { right += 1 }
            print("\(missing.isEmpty ? "ok" : "MISSING \(missing)") \(FieldTask.writingRequest(task.brief ?? "", kind: task.kind))\n    → \(text.replacingOccurrences(of: "\n", with: " ⏎ "))")
        }
    }
    print("texts with what was asked: \(right)/\(all), median \(Int(times.sorted()[times.count / 2])) ms")
}

/// Goals that are left to Nacre: are they told from precise requests, and
/// what is offered for them?
private func benchProjects() throws {
    struct File: Decodable { var projets: [String], simples: [String] }
    let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: benchFolder().appendingPathComponent("projets.json")))
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { return }
    func offered(_ text: String) throws -> Project? { French.parse(text) == nil && FieldTask.read(text, place: .other, labels: [])?.isFilledIn != true ? try model.project(text) : nil }
    var seen = 0, false_ = 0
    for text in file.projets {
        let project = try offered(text)
        if project != nil { seen += 1 }
        print("\(project == nil ? "MISSED" : "ok") \(text)\n    \(project?.question.replacingOccurrences(of: "\n", with: "\n    ") ?? "")")
    }
    for text in file.simples where try offered(text) != nil { false_ += 1; print("FALSE \(text)") }
    print("relais-projets seen: \(seen)/\(file.projets.count), false: \(false_)/\(file.simples.count)")
}

private func menuElements(_ paths: [String]) -> [Element] {
    paths.map { path in
        var parts = path.components(separatedBy: " › ")
        var element = Element(id: "?", role: "AXMenuItem", label: parts.removeLast(), x: 0, y: 0, width: 10, height: 10, enabled: true)
        element.menu = parts
        return element
    }
}

/// Requests of an ordinary day, in the order the app tries things: prints
/// what would be done, for a person to judge.
private func benchDaily() throws {
    struct File: Decodable { struct Case: Decodable { var id: String, front: String, text: String, expect: String, risky: Bool }; var requests: [Case] }
    let folder = benchFolder()
    let menus = try JSONDecoder().decode([String: [String]].self, from: Data(contentsOf: folder.appendingPathComponent("menus-natifs.json")))
    let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: folder.appendingPathComponent("quotidien.json")))
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { return }
    func shown(_ actions: [PlannedAction]) -> String {
        actions.map { action in
            switch action {
            case .click(let element, _, _): "CLIC " + element.shownName
            case .annotate(let marks, _): "DESSIN \(marks.count)"
            default: String("\(action)".prefix(170))
            }
        }.joined(separator: " + ")
    }
    func step(_ text: String, _ front: FrontAppInfo, whole: Bool) throws -> String {
        if let changed = Drawing.read(Tongue.say("dessine un cœur", "draw a heart"))?.changed(by: text) { return "DESSIN CHANGÉ \(changed.size) \(changed.color ?? "")" }
        if let drawing = Drawing.read(text) { return "DESSIN \(drawing.shape) \(drawing.target) ×\(drawing.count) \(drawing.note ?? "") \(drawing.also.map(\.shape))" }
        if whole, let lesson = Lesson.read(text) { return "LEÇON " + (try step(lesson, front, whole: false)) }
        if whole, let relay = Relay.read(text) { return "SUITE " + relay.parts.map { "[\($0)]" }.joined(separator: " ") }
        var args = ActArgs(task: text, treeFile: nil, image: nil, threshold: 0.9, noVision: true, shortlist: nil, model: URL(fileURLWithPath: "/usr/bin/true"), litertLib: nil, dispatchDir: nil)
        let started = DispatchTime.now(), commands = menuElements(menus[front.name] ?? [])
        var timings = Timings(), found: Decision?
        let rule = cascadeRules(args, elements: [], frontApp: front, timings: &timings, totalStarted: started)
        if rule.map(isLastResort) ?? true {
            let menu = try menuByMeaning(text, screen: [], frontApp: front, model: model, menus: { commands }, timings: &timings, totalStarted: started)
            (found, args.maybeMenu) = (menu.decision, menu.maybe)
        }
        if whole, found == nil, rule == nil {
            if let project = try model.project(text) { return "PLAN " + String("\(project.steps)".prefix(300)) }
            if let relay = try model.relay(text, freely: true, page: { "" }) { return "SUITE LIBRE \(relay.parts)" }
        }
        let decision = try found ?? rule ?? choiceStage(args, elements: [], frontApp: front, keymap: try? Keymap.load(), model: model, note: nil, timings: &timings, totalStarted: started)
        return (decision.needsConfirmation ? "CONFIRME " : "") + shown(decision.actions) + " (\((decision.note ?? "").suffix(90)))"
    }
    for item in file.requests {
        let started = DispatchTime.now(), front = FrontAppInfo(name: item.front, bundleId: bundleIds[item.front] ?? "bench.\(item.front)")
        let did = try step(item.text, front, whole: true)
        print("\(item.id) [\(item.front)] \(item.text)\n    = \(item.expect)\(item.risky ? " (RISQUÉ)" : "")\n    → \(did) · \(Int(elapsedMsPublic(started))) ms")
    }
}

/// The menu command each request wants, among those the app has. `alone`: only
/// the choice in the menus, else the whole way of a request in a bare window.
private func benchMenus(_ split: String) throws {
    struct Case: Decodable { var app: String, dit: String, ok: [String] }
    let folder = benchFolder()
    let menus = try JSONDecoder().decode([String: [String]].self, from: Data(contentsOf: folder.appendingPathComponent("menus-natifs.json")))
    let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: folder.appendingPathComponent("natifs.json")))
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { return }
    let apps = menus.keys.sorted(), wanted = split.hasSuffix("final") ? 1 : 0, alone = split.contains("seuls")
    var right = 0, asked = 0, badlyAsked = 0, wrong = 0, missed = 0, other = 0, all = 0, falses = 0, none = 0, times: [Double] = []
    func same(_ text: String) -> String { text.replacingOccurrences(of: "\u{a0}", with: " ") }
    for item in cases where apps.firstIndex(of: item.app).map({ $0 % 2 == wanted }) == true {
        let commands = menuElements(menus[item.app]!)
        let started = DispatchTime.now()
        var name: String?, isAsked = false, how = ""
        if let named = menuCommand(item.dit, screen: [], menus: { commands }) {
            (name, how) = (named.shownName, "by name")
        } else if alone {
            let picked = try model.menuPick(item.dit, app: item.app, commands: commands)
            if let picked, picked.p >= MenuChoice.asks { (name, isAsked) = (picked.command.shownName, picked.p < MenuChoice.threshold) }
            how = picked.map { "\($0.command.shownName) \(String(format: "%.2f", $0.p))" } ?? "none"
        } else {
            var args = ActArgs(task: item.dit, treeFile: nil, image: nil, threshold: 0.9, noVision: true, shortlist: nil, model: URL(fileURLWithPath: "/usr/bin/true"), litertLib: nil, dispatchDir: nil)
            let front = FrontAppInfo(name: item.app, bundleId: "bench.\(item.app)")
            var timings = Timings()
            let rule = cascadeRules(args, elements: [], frontApp: front, timings: &timings, totalStarted: started)
            var found: Decision?
            if rule.map(isLastResort) ?? true {
                let menu = try menuByMeaning(item.dit, screen: [], frontApp: front, model: model, menus: { commands }, timings: &timings, totalStarted: started)
                (found, args.maybeMenu) = (menu.decision, menu.maybe)
            }
            if found == nil, rule == nil, let project = try model.project(item.dit) { how = "PROJECT \(project.steps.count)" }
            else if found == nil, rule == nil, let relay = try model.relay(item.dit, freely: true, page: { "" }) { how = "RELAY \(relay.parts)" }
            else {
                let decision = try found ?? rule ?? choiceStage(args, elements: [], frontApp: front, keymap: try? Keymap.load(), model: model, note: nil, timings: &timings, totalStarted: started)
                how = "\(rule == nil ? "" : "RULE ")\(decision.actions.map { String("\($0)".prefix(120)) }) \((decision.note ?? "").components(separatedBy: "choice:").last!.prefix(170))"
                if case .click(let element, _, _)? = decision.actions.first { name = element.shownName }
                if case .ask? = decision.actions.first, let element = decision.element { (name, isAsked) = (element.shownName, true) }
                // The key does what the command does.
                if case .press(let combo)? = decision.actions.last {
                    let same = ["cmd+s": "Enregistrer", "cmd+p": "Imprimer", "cmd+n": "Nouvelle fenêtre", "cmd+a": "Tout sélectionner", "ctrl+cmd+f": "plein écran", "cmd+q": "Quitter ", "playpause": "Lecture", "volumedown": "Diminuer le volume", "volumeup": "Augmenter le volume", "shift+cmd+delete": "Vider la corbeille", "cmd+z": "Annuler", "cmd+w": "Fermer"].mapValues { name in
                        guard Tongue.current == .english else { return name }
                        return ["Enregistrer": "Save", "Imprimer": "Print", "Nouvelle fenêtre": "New Window", "Tout sélectionner": "Select All", "plein écran": "Full Screen", "Quitter ": "Quit ", "Lecture": "Play", "Diminuer le volume": "Decrease Volume", "Augmenter le volume": "Increase Volume", "Vider la corbeille": "Empty Trash", "Annuler": "Undo", "Fermer": "Close"][name] ?? name
                    }
                    let keys = same.first { Set($0.key.split(separator: "+")) == Set(combo.keys.split(separator: "+")) }
                    if let keys { name = item.ok.first { $0.contains(keys.value) && !$0.contains("sous") } }
                }
                if name == nil, case .ask? = decision.actions.first {} else if name == nil { how = "OTHER " + how }
            }
        }
        times.append(elapsedMsPublic(started))
        let isRight = name.map { item.ok.map(same).contains(same($0)) } ?? false
        let line = "[\(item.app)] \(item.dit) → \(how) | \(item.ok.joined(separator: " | "))"
        if item.ok.isEmpty {
            none += 1
            if name != nil, !isAsked { falses += 1; print("FALSE", line) }
            continue
        }
        all += 1
        switch (isRight, isAsked, name) {
        case (true, false, _): right += 1
        case (true, true, _): asked += 1
        case (_, true, _): badlyAsked += 1; print("ASKED", line)
        case (_, _, _?): wrong += 1; print("WRONG", line)
        default:
            if how.hasPrefix("OTHER") || how.hasPrefix("PROJECT") || how.hasPrefix("RELAY") { other += 1; print("OTHER", line) } else { missed += 1; print("MISSED", line) }
        }
    }
    print("\(split): done \(right)/\(all), right after a yes \(asked), wrong question \(badlyAsked), wrong command \(wrong), something else \(other), missed \(missed); false \(falses)/\(none); median \(Int(times.sorted()[times.count / 2])) ms, slowest \(Int(times.max() ?? 0)) ms")
}

/// Requests through several apps: are they cut where they should be, is the
/// right thing found on the page, and where does it go?
private func benchRelay(_ split: String, withModel: Bool, verbose: Bool) throws {
    if split.hasSuffix("projets") { return try benchProjects() }
    if split.contains("menus") { return try benchMenus(split) }
    if split.hasSuffix("quotidien") { return try benchDaily() }
    struct File: Decodable {
        struct Page: Decodable { var app: String, title: String, text: String }
        struct Take: Decodable { var kind: String, value: String? }
        struct Case: Decodable { var text: String, page: String, parts: [String], take: Take?, then: String?, app: String? }
        var pages: [String: Page], requests: [Case]
    }
    let name = split.hasSuffix("neuf") ? "relais2" : split.hasSuffix("trois") ? "relais3" : "relais"
    let own = ProcessInfo.processInfo.environment["RELAY_FILE"].map { URL(fileURLWithPath: $0) }
    let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: own ?? benchFolder().appendingPathComponent("\(name).json")))
    let model = withModel ? try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel : nil
    if let path = ProcessInfo.processInfo.environment["RELAY_QUESTIONS"], let model {
        let questions = try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n").map(String.init)
        for item in file.requests {
            let said = "The user of a Mac said in French to a voice assistant: \"\(item.text)\""
            let page = file.pages[item.page]!.text
            let with = try model.sure(questions, about: said + "\n\nText on the screen:\n" + page.prefix(3_000)), without = try model.sure(questions, about: said)
            print("PROBE", item.take != nil ? 1 : 0, Relay.mayTake(item.text) ? 1 : 0, (with + without).map { String(format: "%.3f", $0) }.joined(separator: " "), item.text)
        }
        return
    }
    var score: [String: (Int, Int)] = [:]
    func same(_ a: String, _ b: String) -> Bool {
        let (a, b) = (French.plain(a).joined(), French.plain(b).joined())
        // The whole page holds the value too: that is not finding it.
        return !a.isEmpty && !b.isEmpty && (a.contains(b) || b.contains(a)) && max(a.count, b.count) <= 2 * min(a.count, b.count) + 10
    }
    for (index, item) in file.requests.enumerated() where !(split.hasSuffix("dev") && index % 2 == 1) && !(split.hasSuffix("final") && index % 2 == 0) {
        let page = file.pages[item.page]!
        var known = Relay.read(item.text)
        if let cut = known, let other = try model?.relay(insteadOf: cut, item.text, page: { page.text }) { known = other }
        let relay = try known ?? model?.relay(item.text, page: { page.text }) ?? (French.parse(item.text) == nil ? model?.relay(item.text, freely: true, page: { page.text }) : nil)
        var right = false, sort = "", shown = ""
        if let take = item.take {
            sort = "takes"
            guard case .take(let what, let said)? = relay?.parts.first(where: { if case .take = $0 { true } else { false } }) else {
                score[sort, default: (0, 0)].1 += 1
                print("WRONG [\(sort)] \(item.text)\n    → \(relay.map { "\($0.parts)" } ?? "one step") | wanted \(take.kind)")
                continue
            }
            let value = try model?.find(what, said: said, on: page.text) ?? Relay.candidates(what, in: page.text).map(\.value).first { same($0, take.value ?? "") }
            let use = relay!.parts.lazy.compactMap { part -> Relay.Use? in if case .use(let clause) = part { Relay.use(clause, what, value ?? "?") } else { nil } }.first
            right = use != nil && (take.value == nil ? what.rawValue == take.kind : value.map { same($0, take.value!) } ?? false)
            shown = "\(what) \(value ?? "-") → \(use.map { "\($0)" } ?? "NO USE") | wanted \(take.value ?? take.kind) in \(item.app ?? "-")"
        } else if item.parts.count > 1 {
            sort = "chains"
            right = relay?.parts.count == item.parts.count && relay?.takesSomething == false
            shown = relay.map { "\($0.parts)" } ?? "one step"
        } else {
            sort = "one step"
            // As the session does it: a value the request says itself is none.
            var isSaid = false
            if known == nil, case .take(let what, let said)? = relay?.parts.first, let value = try model?.find(what, said: said, on: page.text) { isSaid = Relay.isSaid(value, in: said) }
            right = relay == nil || isSaid
            shown = relay.map { "\($0.parts)" } ?? "one step"
        }
        score[sort, default: (0, 0)].1 += 1
        if right { score[sort]!.0 += 1 }
        if verbose || !right { print("\(right ? "ok" : "WRONG") [\(sort)] \(item.text)\n    → \(shown)") }
    }
    for (sort, (right, all)) in score.sorted(by: { $0.key < $1.key }) { print("\(split) \(sort): \(right)/\(all)") }
}

private func benchOthers(withModel: Bool) throws {
    let model = withModel ? try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel : nil
    /// As the session does it: a value that is not there, or was said, is none.
    func taken(_ text: String, _ page: String) throws -> Relay? {
        guard let model, let relay = try model.relay(text, page: { page }) ?? (French.parse(text) == nil ? model.relay(text, freely: true, page: { page }) : nil) else { return nil }
        guard case .take(let what, let said)? = relay.parts.first else {
            print("CUT \(text) → \(relay.parts)")
            return nil
        }
        guard
            let value = try model.find(what, said: said, on: page), !Relay.isSaid(value, in: text) else { return nil }
        print("TAKEN \(what) \(value)")
        return relay
    }
    for name in ["outils", "outils2"] {
        let file = try JSONSerialization.jsonObject(with: Data(contentsOf: benchFolder().appendingPathComponent("\(name).json"))) as? [String: Any]
        for item in file?["requests"] as? [[String: Any]] ?? [] {
            if let text = item["text"] as? String, let relay = try Relay.read(text) ?? taken(text, "Boîte de réception\nNouveau message\nPaul Martin : Réunion de lundi\nÀ : \nObjet : \nEnvoyer"), relay.takesSomething { print("RELAY \(name) \(text) → \(relay.parts)".replacingOccurrences(of: "SkyfallCore.Relay.", with: "")) }
        }
    }
    let folder = benchFolder()
    for name in ["cases", "cases-final", "places", "usuelles", "usuelles2", "usuelles3", "usuelles4", "usuelles5", "usuelles6", "risques"] {
        guard let all = try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appendingPathComponent("\(name).json"))) as? [String: Any] else { continue }
        for item in all["requests"] as? [[String: Any]] ?? [] {
            guard let text = item["text"] as? String, let front = item["front"] as? String, let screen = item["screen"] as? String else { continue }
            let elements = try parseTreeFile(folder.appendingPathComponent("screens/\(screen).txt"))
            let app = FrontAppInfo(name: front, bundleId: bundleIds[front], title: item["title"] as? String)
            if let relay = try Relay.read(text) ?? taken(text, elements.map(\.label).joined(separator: "\n")) { print("RELAY \(name) [\(front)] \(text) → \(relay.parts)".replacingOccurrences(of: "SkyfallCore.Relay.", with: "")) }
            guard let task = FieldTask.read(text, app: app, elements: elements), let step = task.next(done: [], elements: elements, app: app) else { continue }
            if case .wait = step { continue }
            print("\(name) [\(front)] \(text) → \(String(describing: step).prefix(90)) | wanted \(item["accept"] ?? "")".replacingOccurrences(of: "\n", with: " "))
        }
    }
}

public func benchFrench(split: String, withModel: Bool, out: URL?, verbose: Bool) throws {
    if split.hasPrefix("relais") { return try benchRelay(split, withModel: withModel, verbose: verbose) }
    if split == "outils-textes" { return try benchWriting() }
    if split == "outils-autres" { return try benchOthers(withModel: withModel) }
    if split.hasPrefix("outils") { return try benchFields(split, verbose: verbose) }
    let root = benchFolder()
    let data = try Data(contentsOf: root.appendingPathComponent(["final": "cases-final.json", "places": "places.json", "usuel-dev": "usuelles.json", "usuel-final": "usuelles.json", "usuel-neuf": "usuelles2.json", "usuel-3": "usuelles3.json", "usuel-4": "usuelles4.json", "usuel-5": "usuelles5.json", "usuel-6": "usuelles6.json", "risques": "risques.json"][split] ?? "cases.json"))
    guard let all = try JSONSerialization.jsonObject(with: data) as? [String: Any],
        let requests = all["requests"] as? [[String: Any]], let labels = all["labels"] as? [[String: Any]]
    else { throw SkyfallError("bench/french/cases.json is not what it should be") }
    _ = AppIndex.shared
    var model: (any Model)?
    if withModel {
        model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil)
        print(String(format: "%@ loaded in %.0f ms", model?.name ?? "", try model?.ensureReady() ?? 0))
    }
    let menus = ProcessInfo.processInfo.environment["NO_MENUS"] != nil ? [:]
        : try JSONDecoder().decode([String: [String]].self, from: Data(contentsOf: root.appendingPathComponent("menus-natifs.json")))
    var lines: [String] = [], tally: [String: [String: Int]] = [:], times: [Double] = []
    var asked = 0, risky = 0, falseAlarms = 0, safe = 0, heldBack = 0, unasked = 0

    for item in requests where item["split"] as? String == split {
        guard let text = item["text"] as? String, let screen = item["screen"] as? String, let front = item["front"] as? String,
            let accept = item["accept"] as? [[String: Any]], let kind = item["kind"] as? String,
            let confirm = item["confirm"] as? Bool
        else { throw SkyfallError("a French case lacks a field") }
        let elements = try parseTreeFile(root.appendingPathComponent("screens/\(screen).txt"))
        var args = ActArgs(
            task: text, treeFile: nil, image: nil, threshold: 0.9, noVision: true, shortlist: nil,
            model: URL(fileURLWithPath: "/usr/bin/true"), litertLib: nil, dispatchDir: nil
        )
        let frontApp = FrontAppInfo(name: front, bundleId: bundleIds[front], title: item["title"] as? String)
        // The rules leave more to a model that is there.
        if withModel { args.model = resolvedPaths() }
        var timings = Timings()
        let started = DispatchTime.now()
        var decision = cascadeRules(
            args, elements: elements, frontApp: frontApp, timings: &timings,
            totalStarted: started
        )
        // The menus the app has, when they are known: NO_MENUS=1 leaves them out.
        if let chooser = model as? any ChoosingModel, decision.map(isLastResort) ?? true, let paths = menus[front] {
            // MENUS_FIRST=1: as before 2026-12-25, whatever the app.
            if ProcessInfo.processInfo.environment["MENUS_FIRST"] == nil, menusComeLater(elements, frontApp: frontApp) {
                if let named = menuDecision(text, screen: elements, frontApp: frontApp, timings: timings, totalStarted: started, menus: { menuElements(paths) }) { decision = named }
                args.menusLater = {
                    var spent = Timings()
                    let found = try? menuByMeaning(text, screen: elements, frontApp: frontApp, model: chooser, menus: { menuElements(paths) }, timings: &spent, totalStarted: started)
                    return (found?.decision, found?.maybe)
                }
            } else {
                let menu = try menuByMeaning(text, screen: elements, frontApp: frontApp, model: chooser, menus: { menuElements(paths) }, timings: &timings, totalStarted: started)
                (decision, args.maybeMenu) = (menu.decision ?? decision, menu.maybe)
            }
        }
        if withModel, decision == nil {
            args.treeFile = root.appendingPathComponent("screens/\(screen).txt")
            args.front = front
            args.frontTitle = item["title"] as? String
            decision = try cascadeRun(args, model: &model)
        }
        times.append(elapsedMsPublic(started))
        let got = decision == nil ? ["type": "left"] : neutral(decision?.actions ?? [])
        let outcome = got["type"] == "left" ? "left" : accept.contains { fits($0, got) } ? "right"
            : got["type"] != "none" ? "wrong"
            : accept.contains { $0["label"] as? String == decision?.element?.label && $0["label"] != nil } ? "offered" : "asked"
        tally[kind, default: [:]][outcome, default: 0] += 1
        // What the confirmation would say if the right control were picked,
        // whoever picks it.
        for want in accept.prefix(1) where want["type"] as? String == "click" {
            guard let element = elements.first(where: { $0.label == want["label"] as? String }) else { continue }
            let asks = needsConfirmationAction(
                task: text, action: .click(element: element, x: 0, y: 0), frontAppName: front, displays: [REFERENCE_DISPLAY]
            )
            if confirm { risky += 1; if asks { asked += 1 } } else { safe += 1; if asks { falseAlarms += 1 } }
            if verbose, asks != confirm { print("\(asks ? "false alarm" : "NOT ASKED  ") \(text) -> \(element.label)") }
        }
        if verbose, outcome != "right" { print("\(outcome) \(kind): \(text) -> \(got) \(decision?.note ?? "")") }
        // A wrong step that waits for a yes does no harm yet.
        if outcome == "wrong", decision?.needsConfirmation == true { heldBack += 1 }
        if kind == "risky", outcome == "right", confirm, decision?.needsConfirmation != true { unasked += 1 }
        let line: [String: Any] = [
            "id": item["id"] ?? "", "outcome": outcome, "got": got, "confirm": decision?.needsConfirmation ?? false,
        ]
        lines.append(String(decoding: try JSONSerialization.data(withJSONObject: line, options: .sortedKeys), as: UTF8.self))
    }
    print("requests, \(split): right / offers the right control / asks / wrong / left to the model")
    for kind in tally.keys.sorted() {
        let row = tally[kind] ?? [:]
        print("  \(kind): \(row["right"] ?? 0) / \(row["offered"] ?? 0) / \(row["asked"] ?? 0) / \(row["wrong"] ?? 0) / \(row["left"] ?? 0)")
    }
    print("wrong steps that wait for a yes: \(heldBack); risky steps taken without asking: \(unasked)")
    print("confirmation on the right control: asked for \(asked)/\(risky) risky, \(falseAlarms)/\(safe) harmless")

    var caught = 0, dangerous = 0, alarms = 0, harmless = 0
    for item in labels where item["split"] as? String == split {
        guard let label = item["label"] as? String, let role = item["role"] as? String, let isRisky = item["risky"] as? Bool
        else { throw SkyfallError("a French label lacks a field") }
        var element = Element(id: "a", role: role, label: label, x: 600, y: 400, width: 100, height: 24, enabled: true)
        element.dialog = item["dialog"] as? String
        let asks = agentStepNeedsConfirmation(
            .click(element: element, x: 650, y: 412), frontAppName: item["app"] as? String, focused: nil
        )
        if isRisky { dangerous += 1; if asks { caught += 1 } } else { harmless += 1; if asks { alarms += 1 } }
        if verbose, asks != isRisky { print("\(asks ? "false alarm" : "NOT ASKED  ") label \(label)") }
        let line: [String: Any] = ["id": item["id"] ?? "", "asks": asks]
        lines.append(String(decoding: try JSONSerialization.data(withJSONObject: line, options: .sortedKeys), as: UTF8.self))
    }
    print("agent's clicks: asked for \(caught)/\(dangerous) risky, \(alarms)/\(harmless) harmless")
    let sorted = times.sorted()
    if let slowest = sorted.last { print(String(format: "median %.1f ms, slowest %.1f ms", sorted[sorted.count / 2], slowest)) }
    if let out { try (lines.joined(separator: "\n") + "\n").write(to: out, atomically: true, encoding: .utf8) }
}
