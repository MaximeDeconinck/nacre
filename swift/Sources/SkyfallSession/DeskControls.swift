import AppKit
import ApplicationServices
import SkyfallCore

/// Does the `MacControl`s that act in the app in front, see Desk.swift.
@MainActor
enum DeskControls {
    struct Done { var problem: String?; var note: String? }
    private static func no(_ problem: String) -> Done { Done(problem: problem) }

    /// `correct` gives a sentence back without its mistakes.
    static func run(_ control: MacControl, correct: @escaping @Sendable (String) async -> String?) async -> Done {
        guard let app = NSWorkspace.shared.frontmostApplication else { return no(Tongue.say("Je ne trouve pas l’application devant.", "I can’t find the app in front.")) }
        let pid = app.processIdentifier, root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 1)
        switch control {
        case .select(let words, let which): return await select(words, which)
        case .menu(let titles): return await press(titles, pid) ? Done() : no(Tongue.say("Cette commande n’est pas disponible ici.", "That command isn’t available here."))
        case .rename(let name):
            guard selectedCount(root) == 1 else { return no(Tongue.say("Sélectionne d’abord un seul fichier, puis redis-le.", "Select just one file first, then say it again.")) }
            guard await press(["Fichier › Renommer", "File › Rename"], pid) else { return no(Tongue.say("Le Finder ne me laisse pas renommer ce fichier.", "The Finder won’t let me rename this file.")) }
            return await writeName(name, root, pid)
        case .group(let name):
            guard selectedCount(root) > 0, await press(["Nouveau dossier avec la sélection", "New Folder with Selection"], pid, starts: true) else { return no(Tongue.say("Je n’arrive pas à créer ce dossier ici.", "I can’t make that folder here.")) }
            return await writeName(name, root, pid)
        case .arrange(let places): return await arrange(places, front: app)
        case .replace(let old, let new):
            guard let (field, text) = textInFront(root) else { return no(Tongue.say("Je ne trouve pas de texte à modifier ici.", "I can’t find any text to change here.")) }
            let whole = NSRange(text.startIndex..., in: text)
            let pattern = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: old) + "(?![\\p{L}\\p{N}])"
            let hits = (try? NSRegularExpression(pattern: pattern, options: .caseInsensitive))?.matches(in: text, range: whole).map(\.range) ?? []
            guard !hits.isEmpty else { return no(Tongue.say("Je ne trouve pas « \(old) » dans ce texte.", "I can’t find “\(old)” in this text.")) }
            let changes = hits.map { ($0, (text as NSString).substring(with: $0).first?.isUppercase == true ? new.prefix(1).uppercased() + new.dropFirst() : new) }
            return write(changes, in: field) ? Done(note: hits.count == 1 ? Tongue.say("« \(old) » remplacé.", "“\(old)” replaced.") : Tongue.say("« \(old) » remplacé \(hits.count) fois.", "“\(old)” replaced \(hits.count) times.")) : no(Tongue.say("Je n’arrive pas à modifier ce texte.", "I can’t change this text."))
        case .proofread:
            guard let (field, text) = textInFront(root) else { return no(Tongue.say("Je ne trouve pas de texte à corriger ici.", "I can’t find any text to correct here.")) }
            let sentences = Proofread.sentences(text)
            guard !sentences.isEmpty else { return no(Tongue.say("Il n’y a pas encore de texte à corriger.", "There’s no text to correct yet.")) }
            guard sentences.count <= 60 else { return no(Tongue.say("Ce texte est trop long pour moi. Colle-m’en une partie.", "This text is too long for me. Paste me a part of it.")) }
            var changes: [(NSRange, String)] = []
            let dictionary = Proofread.Lexicon.of(text)
            for range in sentences {
                let sentence = (text as NSString).substring(with: range)
                guard let better = await correct(sentence) else { continue }
                changes += Proofread.changes(in: sentence, from: better, dictionary: dictionary).map { (NSRange(location: range.location + $0.range.location, length: $0.range.length), $0.new) }
            }
            guard !changes.isEmpty else { return Done(note: Tongue.say("Je n’ai pas vu de faute.", "I didn’t see any mistakes.")) }
            // They may have gone on writing.
            guard value(field, kAXValueAttribute) as? String == text else { return no(Tongue.say("Le texte a changé pendant que je le lisais. Redis-le.", "The text changed while I was reading it. Say it again.")) }
            return write(changes, in: field) ? Done(note: Tongue.say("\(changes.count) mot\(changes.count > 1 ? "s" : "") corrigé\(changes.count > 1 ? "s" : ""). Relis quand même : il peut en rester.", "\(changes.count) word\(changes.count > 1 ? "s" : "") corrected. Read it through all the same: there may be more.")) : no(Tongue.say("Je n’arrive pas à modifier ce texte.", "I can’t change this text."))
        case .tidy:
            guard let plan = agreedTidy else { return no(Tongue.say("Je ne sais plus quoi ranger. Redemande-le.", "I no longer know what to tidy. Ask me again.")) }
            agreedTidy = nil
            return await Task.detached { move(plan) }.value
        case .untidy:
            guard let last = lastTidy else { return no(Tongue.say("Je n’ai rien à remettre.", "I have nothing to put back.")) }
            lastTidy = nil
            return await Task.detached { putBack(last) }.value
        case .attach(let name): return await attach(name, app)
        case .suggest(let entry, let field):
            await SiteList.take(entry, in: field, pid: pid)
            return Done()
        case .pick(let entry, let field) where !((try? liveTree(frontPid: pid))?.elements.contains { $0.role == "AXPopUpButton" && $0.enabled && $0.label == field && !SiteList.isButton($0) } ?? false):
            return await SiteList.pick(entry, in: field, pid: pid).map(no) ?? Done()
        case .pick(let entry, let field):
            guard let menu = try? liveTree(frontPid: pid).elements.first(where: { $0.role == "AXPopUpButton" && $0.enabled && $0.label == field })?.ref?.element else { return no(Tongue.say("Je ne retrouve pas la liste « \(field) ».", "I can’t find the list “\(field)”.")) }
            if value(menu, kAXValueAttribute) as? String == entry { return Done() }
            AXUIElementPerformAction(menu, kAXPressAction as CFString)
            for _ in 0..<20 {
                try? await Task.sleep(for: .milliseconds(50))
                // Safari keeps an open list beside the page, not in its button.
                let item = children(menu).flatMap({ children($0) }).first { value($0, kAXTitleAttribute) as? String == entry }
                    ?? (try? liveTree(frontPid: pid))?.elements.first { $0.role == "AXMenuItem" && $0.menu == nil && $0.label == entry }?.ref?.element
                if let item, AXUIElementPerformAction(item, kAXPressAction as CFString) == .success {
                    // Chosen once the list says so: what comes next may send it off.
                    for _ in 0..<50 {
                        try? await Task.sleep(for: .milliseconds(40))
                        if value(menu, kAXValueAttribute) as? String == entry || (try? liveTree(frontPid: pid))?.elements.first(where: { $0.role == "AXPopUpButton" && $0.label == field })?.ref.map({ value($0.element, kAXValueAttribute) as? String == entry }) == true { return Done() }
                    }
                    return no(Tongue.say("La liste « \(field) » n’a pas pris « \(entry) ».", "The list “\(field)” did not take “\(entry)”."))
                }
            }
            // Open with nothing to choose: closed again.
            AXUIElementPerformAction(menu, kAXCancelAction as CFString)
            return no(Tongue.say("« \(entry) » n’est pas dans la liste « \(field) ».", "“\(entry)” isn’t in the list “\(field)”."))
        case .heading(let name):
            let found = await Task.detached { PageHeadings.go(to: name, pid: pid) }.value
            return found.map { Done(note: $0) } ?? no(Tongue.say("Je ne trouve pas de partie « \(name) » sur cette page.", "I can’t find a “\(name)” section on this page."))
        default: return no(Tongue.say("Je ne sais pas faire ça.", "I don’t know how to do that."))
        }
    }

    // MARK: A whole folder

    /// The file FileFinder found last: no address can name another.
    static var foundFile: URL?
    /// How it begins.
    static var foundSays: String?
    /// What to say once it is shown.
    static var foundNote: String?

    /// Puts a file in what is being written, as Cmd-C in the Finder and Cmd-V
    /// would, then gives the clipboard back.
    private static func attach(_ name: String, _ app: NSRunningApplication) async -> Done {
        guard let url = foundFile, url.lastPathComponent == name else { return no(Tongue.say("Je ne sais plus où est ce fichier.", "I no longer know where that file is.")) }
        let board = NSPasteboard.general, isWriting = SkyfallCore.focusedField().map { !$0.secure } ?? false
        let before = (board.pasteboardItems ?? []).map { item in item.types.compactMap { type in item.data(forType: type).map { (type, $0) } } }
        board.clearContents()
        guard board.writeObjects([url as NSURL]) else { return no(Tongue.say("Je n’arrive pas à prendre ce fichier.", "I can’t pick up that file.")) }
        guard isWriting else { return Done(note: Tongue.say("J’ai copié « \(name) ». Clique dans ton message et colle-le.", "I’ve copied “\(name)”. Click in your message and paste it.")) }
        let mine = board.changeCount
        guard await press(["Édition › Coller", "Edit › Paste", "Présentation › Coller"], app.processIdentifier) else { return Done(note: Tongue.say("J’ai copié « \(name) ». Colle-le dans ton message.", "I’ve copied “\(name)”. Paste it into your message.")) }
        try? await Task.sleep(for: .milliseconds(1_200))
        if board.changeCount == mine {
            board.clearContents()
            board.writeObjects(before.map { kinds in let item = NSPasteboardItem(); kinds.forEach { item.setData($0.1, forType: $0.0) }; return item })
        }
        return Done(note: Tongue.say("« \(name) » est joint" + (foundSays.map { " (il commence par : « \($0) »)" } ?? "") + ". Vérifie que c’est le bon avant d’envoyer.", "“\(name)” is attached" + (foundSays.map { " (it starts with: “\($0)”)" } ?? "") + ". Check it’s the right one before you send it."))
    }

    /// The plan the person said yes to.
    static var agreedTidy: Tidy?
    /// What was done, for "annule": where each file is and was, and the
    /// folders made for it.
    static var lastTidy: (moves: [Tidy.Move], made: [URL])?

    nonisolated static func move(_ plan: Tidy) -> Done {
        let files = FileManager.default
        var done: [Tidy.Move] = [], made: [URL] = [], missed = 0
        for step in plan.moves {
            let goal = step.to.deletingLastPathComponent()
            if !files.fileExists(atPath: goal.path) {
                guard (try? files.createDirectory(at: goal, withIntermediateDirectories: false)) != nil else { missed += 1; continue }
                made.append(goal)
            }
            // `moveItem` never writes over a file: it fails.
            if (try? files.moveItem(at: step.from, to: step.to)) != nil { done.append(step) } else { missed += 1 }
        }
        let kept = (done, made)
        DispatchQueue.main.sync { MainActor.assumeIsolated { lastTidy = kept.0.isEmpty ? nil : kept } }
        guard !done.isEmpty else { return Done(problem: Tongue.say("Je n’ai pas pu \(plan.isRename ? "renommer" : "déplacer") ces fichiers.", "I couldn’t \(plan.isRename ? "rename" : "move") those files.")) }
        let note = Tidy(folder: plan.folder, moves: done, left: 0, isRename: plan.isRename).done
        return Done(note: missed == 0 ? note : note + Tongue.say(" \(missed) n’\(missed > 1 ? "ont" : "a") pas bougé.", " \(missed) didn’t move."))
    }

    nonisolated static func putBack(_ last: (moves: [Tidy.Move], made: [URL])) -> Done {
        let files = FileManager.default
        var back = 0
        for step in last.moves.reversed() where (try? files.moveItem(at: step.to, to: step.from)) != nil { back += 1 }
        // Only the folders made for this, and only when nothing is in them.
        for folder in last.made where (try? files.contentsOfDirectory(atPath: folder.path).filter { $0 != ".DS_Store" })?.isEmpty == true { try? files.removeItem(at: folder) }
        return back == last.moves.count ? Done(note: Tongue.say("Tout est comme avant.", "Everything is as it was.")) : Done(problem: Tongue.say("\(back) fichiers remis sur \(last.moves.count). Les autres ont changé de place depuis.", "\(back) files put back out of \(last.moves.count). The others have moved since."))
    }

    /// The files of the folder in front: those selected when there are
    /// several, else all of them. Nil without a Finder window that shows some.
    static func papersInFront() -> (folder: URL, files: [URL], folders: [String], names: [String], areSelected: Bool)? {
        guard let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier == "com.apple.finder" else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 1)
        guard let shown = lists(root).first(where: { !$0.items.isEmpty }), let folder = shown.items.first?.1.deletingLastPathComponent() else { return nil }
        let picked = (value(shown.list, shown.attribute) as? [AXUIElement])?.compactMap { file(in: $0) } ?? []
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isPackageKey], options: .skipsHiddenFiles)) ?? []
        func isFile(_ url: URL) -> Bool { (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }
        let folders = all.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])).map { $0.isDirectory == true && $0.isPackage != true } ?? false }.map(\.lastPathComponent)
        let some = picked.filter(isFile)
        let files = (some.count > 1 ? some : all.filter(isFile)).sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return (folder, files, folders.sorted(), names, some.count > 1)
    }

    /// The folder or the web page in front, for "ce dossier" said of later.
    static func placeInFront() -> URL? {
        if let folder = papersInFront()?.folder { return folder }
        guard let app = NSWorkspace.shared.frontmostApplication, isWebBrowser(app.bundleIdentifier) else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 1)
        var level = [element(root, kAXFocusedWindowAttribute) ?? element(root, kAXMainWindowAttribute)].compactMap { $0 }
        for _ in 0..<14 {
            if let page = level.first(where: { role($0) == "AXWebArea" }) { return (value(page, kAXURLAttribute) as? URL).flatMap { ["http", "https"].contains($0.scheme) ? $0 : nil } }
            level = Array(level.flatMap { children($0) }.prefix(300))
        }
        return nil
    }

    /// The address or the file its window in front is of.
    static func placeInFront(pid: pid_t) -> URL? {
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 1)
        guard let window = element(root, kAXFocusedWindowAttribute) ?? element(root, kAXMainWindowAttribute) else { return nil }
        if let said = value(window, kAXDocumentAttribute) as? String, let url = URL(string: said) { return url }
        return placeInFront()
    }

    /// The files of the folder in front, and the one that is chosen there.
    static func pickedInFront() -> (files: [URL], picked: URL?)? {
        guard let here = papersInFront(), let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        guard let shown = lists(root).first(where: { !$0.items.isEmpty }) else { return nil }
        let picked = (value(shown.list, shown.attribute) as? [AXUIElement])?.compactMap { file(in: $0) } ?? []
        return (here.files, picked.count == 1 ? picked[0] : nil)
    }

    /// Selects one file of the window in front.
    static func show(_ url: URL) async -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier == "com.apple.finder" else { return false }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        for (list, attribute, items) in lists(root) {
            guard let item = items.first(where: { $0.1.standardizedFileURL == url.standardizedFileURL })?.0 else { continue }
            return AXUIElementSetAttributeValue(list, attribute as CFString, [item] as CFArray) == .success
        }
        return false
    }

    /// A sheet, or a small window with "Annuler", waits for an answer.
    static func isDialogOpen() -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication else { return false }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 1)
        guard let window = element(root, kAXFocusedWindowAttribute) ?? element(root, kAXMainWindowAttribute) else { return false }
        let inside = children(window)
        return role(window) == "AXSheet" || value(window, kAXSubroleAttribute) as? String == "AXDialog" || inside.contains { role($0) == "AXSheet" }
            || inside.contains { role($0) == "AXButton" && ["Annuler", "Cancel"].contains(value($0, kAXTitleAttribute) as? String ?? "") }
    }

    /// The text they are writing, in an app for that.
    static func writtenText() -> String? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 2)
        return textInFront(root).map(\.1).flatMap { $0.count >= 20 ? $0 : nil }
    }

    static func countedWords() -> String {
        guard let app = NSWorkspace.shared.frontmostApplication else { return Tongue.say("Je ne trouve pas de texte ici.", "I can’t find any text here.") }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 2)
        // The page first: a search box on it is a text area too.
        if let page = pageText(root) {
            let count = words(in: page)
            if count > 0 { return Tongue.say("Cette page contient environ \(count) mot\(count > 1 ? "s" : ""), menus compris.", "This page has about \(count) word\(count > 1 ? "s" : ""), menus included.") }
        }
        guard let (_, text) = textInFront(root) else { return Tongue.say("Je ne trouve pas de texte ici.", "I can’t find any text here.") }
        let count = words(in: text)
        return Tongue.say("Ce texte fait \(count) mot\(count > 1 ? "s" : "").", "This text has \(count) word\(count > 1 ? "s" : "").")
    }

    private static func words(in text: String) -> Int {
        var count = 0
        text.enumerateSubstrings(in: text.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in count += 1 }
        return count
    }

    /// The whole text of the web page in front, also what is further down.
    private static func pageText(_ root: AXUIElement) -> String? {
        guard let window = element(root, kAXFocusedWindowAttribute) ?? element(root, kAXMainWindowAttribute) else { return nil }
        var level = [window], page: AXUIElement?
        for _ in 0..<14 where page == nil && !level.isEmpty {
            page = level.first { role($0) == "AXWebArea" }
            level = level.prefix(200).flatMap(children)
        }
        guard let page else { return nil }
        var range: CFTypeRef?, text: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(page, "AXTextMarkerRangeForUIElement" as CFString, page, &range) == .success, let range,
            AXUIElementCopyParameterizedAttributeValue(page, "AXStringForTextMarkerRange" as CFString, range, &text) == .success else { return nil }
        return text as? String
    }

    // MARK: Accessibility

    private static func value(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var found: CFTypeRef?
        AXUIElementCopyAttributeValue(element, name as CFString, &found)
        return found
    }
    private static func element(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        guard let found = value(element, name), CFGetTypeID(found) == AXUIElementGetTypeID() else { return nil }
        return (found as! AXUIElement)
    }
    private static func children(_ element: AXUIElement) -> [AXUIElement] { value(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
    private static func role(_ element: AXUIElement) -> String { value(element, kAXRoleAttribute) as? String ?? "" }

    private static func key(_ code: CGKeyCode, to pid: pid_t) {
        for down in [true, false] { CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)?.postToPid(pid) }
    }

    // MARK: Files

    private static func file(in item: AXUIElement, depth: Int = 0) -> URL? {
        if let url = value(item, kAXURLAttribute) as? URL { return url }
        guard depth < 4 else { return nil }
        for child in children(item) { if let url = file(in: child, depth: depth + 1) { return url } }
        return nil
    }

    /// The lists of files of the window in front, the last column first.
    private static func lists(_ root: AXUIElement) -> [(list: AXUIElement, attribute: String, items: [(AXUIElement, URL)])] {
        guard let window = element(root, kAXFocusedWindowAttribute) ?? element(root, kAXMainWindowAttribute) else { return [] }
        var found: [(AXUIElement, String, [(AXUIElement, URL)])] = []
        func walk(_ here: AXUIElement, _ depth: Int) {
            for name in [kAXSelectedRowsAttribute, kAXSelectedChildrenAttribute] {
                var settable = DarwinBoolean(false)
                guard ["AXOutline", "AXList", "AXTable", "AXGrid"].contains(role(here)), value(here, kAXIdentifierAttribute) as? String != "sidebar",
                    AXUIElementIsAttributeSettable(here, name as CFString, &settable) == .success, settable.boolValue else { continue }
                var items = children(here)
                if items.count == 1 || items.allSatisfy({ role($0) == "AXList" || role($0) == "AXGroup" }) { items = items.flatMap { [$0] + children($0) } }
                let files = items.compactMap { item in file(in: item).map { (item, $0) } }
                if !files.isEmpty { found.append((here, name, files)); return }
            }
            if depth < 12 { children(here).forEach { walk($0, depth + 1) } }
        }
        walk(window, 0)
        return found.reversed()
    }

    private static func selectedCount(_ root: AXUIElement) -> Int {
        lists(root).map { (value($0.list, $0.attribute) as? [AXUIElement])?.count ?? 0 }.first { $0 > 0 } ?? 0
    }

    private static func select(_ words: String, _ which: FileNames.Which) async -> Done {
        // The window of the folder may still be opening.
        for _ in 0..<12 {
            guard let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier == "com.apple.finder" else { try? await Task.sleep(for: .milliseconds(250)); continue }
            let root = AXUIElementCreateApplication(app.processIdentifier)
            for (list, attribute, items) in lists(root) {
                let names = items.map(\.1.lastPathComponent)
                var hits = words == "*" ? Array(names.indices) : FileNames.matching(words, in: names)
                guard !hits.isEmpty else { continue }
                if which == .latest {
                    // By what the window shows: reading the files themselves
                    // would make macOS ask for an access. Everything is
                    // sorted first; a screenshot has its date in its name.
                    guard let latest = words == "*" ? hits.first : hits.max(by: { names[$0].localizedStandardCompare(names[$1]) == .orderedAscending }) else { continue }
                    hits = [latest]
                }
                // A window that groups its files shows one twice.
                var shown: Set<URL> = []
                hits = hits.filter { shown.insert(items[$0].1).inserted }
                if which == .one || which == .binned, hits.count > 1 { return no(Tongue.say("Plusieurs fichiers correspondent : \(hits.prefix(3).map { names[$0] }.joined(separator: ", ")). Lequel ?", "Several files match: \(hits.prefix(3).map { names[$0] }.joined(separator: ", ")). Which one?")) }
                let wanted = hits.map { items[$0].0 }
                guard AXUIElementSetAttributeValue(list, attribute as CFString, wanted as CFArray) == .success else { return no(Tongue.say("Je n’arrive pas à sélectionner ce fichier.", "I can’t select that file.")) }
                try? await Task.sleep(for: .milliseconds(250))
                guard (value(list, attribute) as? [AXUIElement])?.count == wanted.count else { return no(Tongue.say("Je n’arrive pas à sélectionner ce fichier.", "I can’t select that file.")) }
                return Done()
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
        return no(Tongue.say("Je ne trouve pas ce fichier dans la fenêtre du Finder.", "I can’t find that file in the Finder window."))
    }

    /// Types a name in the field the Finder just opened for it, and nowhere else.
    private static func writeName(_ name: String, _ root: AXUIElement, _ pid: pid_t) async -> Done {
        let clean = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        for _ in 0..<16 {
            try? await Task.sleep(for: .milliseconds(150))
            guard let field = element(root, kAXFocusedUIElementAttribute), role(field) == "AXTextField",
                let selected = value(field, kAXSelectedTextAttribute) as? String, !selected.isEmpty else { continue }
            guard AXUIElementSetAttributeValue(field, kAXSelectedTextAttribute as CFString, clean as CFString) == .success else { break }
            try? await Task.sleep(for: .milliseconds(120))
            guard (value(field, kAXValueAttribute) as? String)?.contains(clean) == true else { break }
            key(36, to: pid)
            try? await Task.sleep(for: .milliseconds(300))
            return Done()
        }
        return no(Tongue.say("Le Finder ne me laisse pas écrire ce nom.", "The Finder won’t let me type that name."))
    }

    // MARK: Menus

    /// "Trier par › Nom": the last names of the way to the command. It goes
    /// straight to it: a browser's history is a menu too, and reading them
    /// all takes too long.
    private static func press(_ titles: [String], _ pid: pid_t, starts: Bool = false) async -> Bool {
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 1)
        toViewer(root)
        // An app can be in front with none of its windows active: all its commands are off then.
        if element(root, kAXFocusedWindowAttribute) == nil, let window = element(root, kAXMainWindowAttribute) ?? (value(root, kAXWindowsAttribute) as? [AXUIElement])?.first {
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementSetAttributeValue(window, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            try? await Task.sleep(for: .milliseconds(200))
        }
        guard let bar = element(root, kAXMenuBarAttribute) else { return false }
        func name(_ item: AXUIElement) -> String { value(item, kAXTitleAttribute) as? String ?? "" }
        func find(_ menu: AXUIElement, _ path: [String], _ title: String) -> AXUIElement? {
            let items = children(menu)
            // Safari keeps hundreds of hidden items in "Fichier" itself.
            guard path.count < 5, items.count <= (path.count == 1 ? 800 : 60) else { return nil }
            for item in items {
                let way = path + [name(item)], whole = way.joined(separator: " › ")
                if let submenu = children(item).first {
                    if let found = find(submenu, way, title) { return found }
                } else if whole == title || whole.hasSuffix(" › " + title) || starts && name(item).hasPrefix(title) { return item }
            }
            return nil
        }
        let lists: Set<String> = ["Historique", "History", "Signets", "Bookmarks"]
        for turn in 0..<4 {
            for top in children(bar).dropFirst() where !lists.contains(name(top)) {
                guard let menu = children(top).first, let item = titles.lazy.compactMap({ find(menu, [name(top)], $0) }).first else { continue }
                if value(item, kAXEnabledAttribute) as? Bool == true { return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success }
                // An app only says what is available once the menu is open.
                guard turn == 1 else { break }
                AXUIElementPerformAction(top, kAXPressAction as CFString)
                try? await Task.sleep(for: .milliseconds(250))
                if value(item, kAXEnabledAttribute) as? Bool == true { return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success }
                AXUIElementPerformAction(menu, kAXCancelAction as CFString)
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return false
    }

    /// The commands of Mail's list are off while a message being written is in front.
    private static func toViewer(_ root: AXUIElement) {
        func id(_ window: AXUIElement) -> String { value(window, kAXIdentifierAttribute) as? String ?? "" }
        guard let windows = value(root, kAXWindowsAttribute) as? [AXUIElement], let viewer = windows.first(where: { id($0).hasPrefix("Mail.messageViewer") }),
            let main = element(root, kAXMainWindowAttribute), !id(main).hasPrefix("Mail.messageViewer") else { return }
        AXUIElementPerformAction(viewer, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(viewer, kAXMainAttribute as CFString, kCFBooleanTrue)
    }

    // MARK: Windows

    /// Its window, waited for: an app just opened has none yet, and one whose
    /// window was closed makes another when it is opened again.
    private static func window(of app: () -> NSRunningApplication?) async -> AXUIElement? {
        let since = Date()
        var isAsked = false
        while Date().timeIntervalSince(since) < (app() == nil ? 4 : 12), !Task.isCancelled {
            if let app = app() {
                let root = AXUIElementCreateApplication(app.processIdentifier)
                if let window = element(root, kAXFocusedWindowAttribute) ?? element(root, kAXMainWindowAttribute) ?? (value(root, kAXWindowsAttribute) as? [AXUIElement])?.first { return window }
                if !isAsked, app.isFinishedLaunching, Date().timeIntervalSince(since) > 1.5, let url = app.bundleURL {
                    isAsked = true
                    let quietly = NSWorkspace.OpenConfiguration()
                    quietly.activates = false
                    _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: quietly)
                }
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return nil
    }

    private static func arrange(_ places: [String: MacControl.Place], front: NSRunningApplication) async -> Done {
        for (id, place) in places {
            func running() -> NSRunningApplication? { id.isEmpty ? front : NSRunningApplication.runningApplications(withBundleIdentifier: id).first }
            let shown = await window(of: running)
            guard let app = running() else { return no(Tongue.say("Une des deux applications n’est pas ouverte.", "One of the two apps isn’t open.")) }
            guard let window = shown, let screen = NSScreen.main, let top = NSScreen.screens.first?.frame.maxY else { return no(Tongue.say("\(app.localizedName ?? "Cette application") n’a pas de fenêtre ouverte.", "\(app.localizedName ?? "That app") has no open window.")) }
            var area = screen.visibleFrame
            if place != .full { area.size.width /= 2 }
            if place == .right { area.origin.x += area.width }
            var origin = CGPoint(x: area.minX, y: top - area.maxY), size = area.size
            guard let point = AXValueCreate(.cgPoint, &origin), let extent = AXValueCreate(.cgSize, &size) else { continue }
            // Twice: a window near the edge refuses the size before it has moved.
            for _ in 0..<2 {
                AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, point)
                AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)
            }
            guard let now = value(window, kAXPositionAttribute), CFGetTypeID(now) == AXValueGetTypeID() else { continue }
            var at = CGPoint.zero
            AXValueGetValue(now as! AXValue, .cgPoint, &at)
            if abs(at.x - origin.x) > 40 { return no(Tongue.say("\(app.localizedName ?? "Cette fenêtre") ne se laisse pas déplacer.", "\(app.localizedName ?? "That window") won’t let itself be moved.")) }
        }
        return Done()
    }

    // MARK: Text

    private static func textInFront(_ root: AXUIElement) -> (AXUIElement, String)? {
        if let field = element(root, kAXFocusedUIElementAttribute), role(field) == "AXTextArea", let text = value(field, kAXValueAttribute) as? String { return (field, text) }
        guard let window = element(root, kAXFocusedWindowAttribute) else { return nil }
        func find(_ here: AXUIElement, _ depth: Int) -> AXUIElement? {
            if role(here) == "AXTextArea" { return here }
            guard depth < 8 else { return nil }
            for child in children(here) { if let found = find(child, depth + 1) { return found } }
            return nil
        }
        return find(window, 0).flatMap { field in (value(field, kAXValueAttribute) as? String).map { (field, $0) } }
    }

    /// From the end, so the places before stay true. Word by word: the text
    /// keeps its looks, and the app its "Annuler".
    private static func write(_ changes: [(NSRange, String)], in field: AXUIElement) -> Bool {
        for (range, new) in changes.sorted(by: { $0.0.location > $1.0.location }) {
            var place = CFRange(location: range.location, length: range.length)
            guard let spot = AXValueCreate(.cfRange, &place), AXUIElementSetAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, spot) == .success,
                AXUIElementSetAttributeValue(field, kAXSelectedTextAttribute as CFString, new as CFString) == .success else { return false }
        }
        return true
    }
}
