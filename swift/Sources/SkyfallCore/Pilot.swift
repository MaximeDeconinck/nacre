import Foundation

// ---------------------------------------------------------------------------
// Pilot: a goal that takes several steps, one look at a time
//
// The rules know what people say; they do not know every app. Here d1 gets
// the request, what was done so far and what is on the screen, and answers in
// one pass: is it finished, what comes next, what goes into which field. It
// only ever picks among controls that are there and copies words that were
// said, so nothing on a page can make it write or press something of its own.
// ---------------------------------------------------------------------------

public enum Pilot {
    /// What it goes by.
    public struct Look: Sendable {
        public var goal: String
        public var app: String
        /// "clicked 'Bluetooth'", oldest first.
        public var done: [String]
        public var elements: [Element]
        /// The commands of the closed menus worth offering.
        public var commands: [Element]
        /// What stands in the fields, by label.
        public var values: [String: String]
        public var focused: String?
        /// Apps the request may be about, none of them in front.
        public var apps: [AppRef]
        /// Words on the screen that are not controls.
        public var texts: [String]
        /// Options that were taken on this very screen and changed nothing.
        public var fruitless: Set<String>
        /// The parts of the request that came before this one.
        public var before: [String]
        /// A browser that got here by a click of an earlier part.
        public var canGoBack = false
        public var mayScroll = true
        /// The words of the web page, read only when a name is looked for.
        public var page: (@Sendable () -> String?)?
        public init(goal: String, app: String, done: [String] = [], elements: [Element], commands: [Element] = [], values: [String: String] = [:], focused: String? = nil, apps: [AppRef] = [], texts: [String] = [], fruitless: Set<String> = [], before: [String] = []) {
            (self.goal, self.app, self.done, self.elements, self.commands) = (goal, app, done, elements, commands)
            (self.values, self.focused, self.apps, self.texts, self.fruitless, self.before) = (values, focused, apps, texts, fruitless, before)
        }
    }

    public enum Move: Sendable {
        case click(Element), choose(Element), type(String, into: Element?), press(String), scroll(Direction, at: Element), open(AppRef)
        /// To the page before.
        case back
        case finished
        /// Nothing here does it.
        case lost
    }

    public struct Answer: Sendable {
        public var done: Double
        /// By option, then "none".
        public var next: [Double]
        public var none: Double
        /// Which thing of the screen the request is about.
        public var things: [Double]
        public init(done: Double, next: [Double], none: Double, things: [Double]) { (self.done, self.next, self.none, self.things) = (done, next, none, things) }
    }

    /// Apps a request speaks of without the word "ouvre".
    static let cues: [(name: String, id: String, words: String)] = [
        ("Mail", "com.apple.mail", "\\bmails?\\b|e-mail|courriel"), ("Rappels", "com.apple.reminders", "\\brappel"), ("Notes", "com.apple.Notes", "\\bnotes?\\b"),
        ("Calendrier", "com.apple.iCal", "calendrier|événement|rendez-vous"), ("Réglages Système", "com.apple.systempreferences", "réglages|wi-?fi|bluetooth|notifications"),
        ("Photos", "com.apple.Photos", "\\balbums?\\b"), ("Musique", "com.apple.Music", "\\bplaylists?\\b"), ("Contacts", "com.apple.AddressBook", "\\bcontacts?\\b"),
    ]
    public static func apps(for goal: String, front: String?) -> [AppRef] {
        let lower = goal.lowercased()
        return (Tongue.current == .english ? English.Steps.cues : cues).filter { $0.id != front && lower.range(of: $0.words, options: .regularExpression) != nil }.map { AppRef(bundleId: $0.id, name: $0.name) }
    }

    static func isField(_ element: Element) -> Bool { ["AXTextField", "AXTextArea", "AXSearchField", "AXComboBox"].contains(element.role) }

    static func kind(_ element: Element) -> String {
        switch element.role {
        case "AXRow", "AXCell", "AXOutlineRow": "List item"
        case "AXCheckBox", "AXSwitch": "Switch"
        case "AXRadioButton": "Choice"
        case "AXLink": "Link"
        case "AXButton": "Button"
        case "AXPopUpButton", "AXMenuButton": "Menu button"
        case "AXTab": "Tab"
        default: optionText(role: element.role, label: "").components(separatedBy: " '")[0]
        }
    }

    /// What stands in the text fields of the screen, by label.
    public static func values(in elements: [Element]) -> [String: String] {
        var values: [String: String] = [:]
        for element in elements.filter({ isField($0) && $0.ref != nil }).prefix(16) {
            guard let ref = element.ref?.element, let text = axCopyAttribute(ref, "AXValue").0 as? String, !text.isEmpty, text != element.label,
                axCopyAttribute(ref, "AXSubrole").0 as? String != "AXSecureTextField" else { continue }
            values[element.label] = String(text.prefix(200))
        }
        return values
    }

    /// A step of the live loop's history, in the words `state` uses.
    public static func told(_ step: String) -> String {
        func rest(_ verb: String) -> String { String(step.dropFirst(verb.count)) }
        if step.hasPrefix("click ") { return "clicked '\(rest("click ").replacingOccurrences(of: " \\(was (on|off)\\)$", with: "", options: .regularExpression))'" }
        if step.hasPrefix("type \"") {
            guard let end = step.range(of: "\" into ", options: .backwards) else { return "wrote '\(rest("type \"").dropLast())'" }
            return "wrote '\(step[step.index(step.startIndex, offsetBy: 6)..<end.lowerBound])' in '\(step[end.upperBound...])'"
        }
        if step == "press ⌘[" { return "went back to the page before" }
        if step.hasPrefix("press ") { return rest("press ") == KeyCombo(modifiers: [], key: "return").display ? "pressed Return" : "pressed \(rest("press "))" }
        if step.hasPrefix("scroll ") { return "scrolled \(rest("scroll ").split(separator: " ").first ?? "down")" }
        if step.hasPrefix("open ") { return "opened the app \(rest("open "))" }
        return step
    }

    struct Option { var text: String; var move: Move }

    static func options(_ look: Look) -> [Option] {
        var all: [Option] = []
        for app in look.apps { all.append(Option(text: "Open the app '\(app.name)'", move: .open(app))) }
        for element in look.elements where element.enabled && !element.label.isEmpty && element.menu == nil && !["AXMenuBarItem", "AXWebArea", "AXGroup", "AXScrollArea"].contains(element.role) {
            if isField(element) {
                let value = look.values[element.label] ?? ""
                all.append(Option(text: "Write in the field '\(element.label)'" + (value.isEmpty ? ", empty now" : ", which says '\(value.prefix(60))'"), move: .type("", into: element)))
            } else {
                all.append(Option(text: "\(kind(element)) '\(element.label)'" + (element.on.map { $0 ? ", on now" : ", off now" } ?? ""), move: .click(element)))
            }
        }
        if let focused = look.focused, !look.elements.contains(where: { isField($0) && $0.label == focused && !focused.isEmpty }) {
            all.append(Option(text: "Write in the field that is open now" + (focused.isEmpty ? "" : ", which says '\(focused.prefix(60))'"), move: .type("", into: nil)))
        }
        for command in look.commands { all.append(Option(text: "Menu command '\(command.label)'", move: .choose(command))) }
        if let last = look.done.last, last.hasPrefix("wrote"), returnOnlyConfirms(last, app: look.app) { all.append(Option(text: "Press Return to confirm what was written", move: .press("return"))) }
        if look.mayScroll, let area = look.elements.first(where: { $0.area?.below == true }) { all.append(Option(text: "Scroll down to see the rest of the list", move: .scroll(.down, at: area))) }
        if look.mayScroll, let area = look.elements.first(where: { $0.area?.above == true }) { all.append(Option(text: "Scroll up to see the start of the list", move: .scroll(.up, at: area))) }
        // Every row of Reminders has a circle of the same name.
        let twins = Dictionary(grouping: all.indices, by: { all[$0].text }).values.filter { $0.count > 1 }.joined()
        for index in twins {
            guard case .click(let element) = all[index].move, let beside = beside(element, in: look.elements) else { continue }
            all[index].text += ", beside '\(beside)'"
        }
        return all.filter { option in
            if look.fruitless.contains(option.text) { return false }
            switch option.move {
            // Menus hold a hundred commands: only those the request speaks of.
            case .choose(let element): return requestNamesElement(task: look.goal, element: element) || makes(element) && creates(look.goal)
            // What cannot be taken back is offered only when it was asked for.
            case .click(let element) where isVerb(element.label, of: look.goal) && ["AXRow", "AXCell", "AXOutlineRow"].contains(element.role): return false
            case .click(let element):
                return requestNamesElement(task: look.goal, element: element) || !(isHighRisk(element) || isUnaskedChange(task: look.goal, element: element))
            case .type(_, let field?):
                return !isSearch(field) || searches(look.goal)
            default: return true
            }
        }
    }

    static func isSearch(_ field: Element) -> Bool { field.role == "AXSearchField" || isAddressBar(field.label) || words(field.label).contains { $0.hasPrefix("recherch") || $0 == "search" } }
    static func searches(_ goal: String) -> Bool {
        if Tongue.current == .english { return words(goal).contains { word in English.Steps.searching.contains { word.hasPrefix($0) } } }
        return words(goal).contains { word in ["cherch", "recherch", "trouv", "tape", "search", "adresse"].contains { word.hasPrefix($0) } }
    }
    /// In a chat, Return sends: it is pressed only where it looks something up
    /// or ends a name.
    static func returnOnlyConfirms(_ wrote: String, app: String) -> Bool {
        ["Finder", "Rappels", "Reminders"].contains(app) || words(wrote.components(separatedBy: "' in '").last ?? "").contains { $0.hasPrefix("recherch") || $0 == "search" }
    }
    static func isMore(_ option: Option) -> Bool {
        switch option.move {
        case .scroll(.down, _): true
        case .click(let element): saysMore(option.text) && element.role != "AXTextField"
        default: false
        }
    }
    static func saysMore(_ text: String) -> Bool { text.range(of: "'(afficher|voir|charger|montrer|load|show) (plus|more|la suite)\\b", options: [.regularExpression, .caseInsensitive]) != nil }

    /// "Archives" in the sidebar, when the request is to archive something.
    static func isVerb(_ label: String, of goal: String) -> Bool {
        guard let verb = words(goal).first, words(label).count == 1, let name = words(label).first else { return false }
        return verb.count >= 4 && name.commonPrefix(with: verb).count >= max(4, verb.count - 2)
    }

    /// "Nouvelle note", "Ajouter un rappel".
    static func makes(_ element: Element) -> Bool { ["nouveau", "nouvelle", "nouvel", "ajouter", "créer", "creer", "new", "add", "create"].contains(words(element.label).first ?? "") }
    static func creates(_ goal: String) -> Bool {
        if Tongue.current == .english { return !English.Steps.creating.isDisjoint(with: words(goal)) }
        return words(goal).contains { word in ["crée", "cree", "créer", "ajoute", "ajouter", "nouveau", "nouvelle", "nouvel", "écris", "ecris", "note", "rappelle"].contains(word) }
    }

    /// The words to write, where the request marks them itself.
    static func dictated(_ goal: String) -> (text: String, subject: Bool)? {
        for (place, pattern) in (Tongue.current == .english ? English.Steps.dictations : dictations).enumerated() {
            guard let match = pattern.firstMatch(in: goal, range: NSRange(goal.startIndex..., in: goal)), let range = Range(match.range(at: 1), in: goal) else { continue }
            return (goal[range].trimmingCharacters(in: CharacterSet(charactersIn: "\"“”«» \u{A0}.:")), place == 0)
        }
        return nil
    }
    private static let dictations = [
        "(?:avec )?(?:comme |pour |l['’])objet (.+)$", "\\b(?:qui s['’]appelle|qui s['’]intitule|appelée?|intitulée?|nommée?) (.+)$",
        "\\b(?:en disant|pour dire|qui dit|et dis|et réponds|disant)(?: que| qu['’])? (.+)$", "^renomme .+ en (.+)$",
        "^(?:ajoute|note|mets) (.+) (?:à|dans|sur) (?:mes|ma|la|ma liste de) (?:rappels|courses|liste|notes|tâches)\\b", "^rappelle[- ]moi (?:de |d['’])(.+)$",
    ].map { try! NSRegularExpression(pattern: $0, options: .caseInsensitive) }

    /// The name on the same line, nearest first.
    static func beside(_ element: Element, in elements: [Element]) -> String? {
        let middle = element.y + element.height / 2
        return elements.filter { $0.label != element.label && !$0.label.isEmpty && $0.y <= middle && $0.y + $0.height >= middle && $0.height < element.height * 3 + 30 }
            .min { abs($0.x + $0.width / 2 - element.x) < abs($1.x + $1.width / 2 - element.x) }?.label
    }

    /// The parts of a request, each a sentence of its own: "désactive le
    /// Wi-Fi et le Bluetooth" is two things to switch off.
    public static func parts(_ goal: String) -> [String] {
        if Tongue.current == .english { return English.Steps.parts(goal) }
        let pieces = goalParts(goal, payload: nil).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var parts: [String] = []
        for piece in pieces {
            // "Et aussi le vase", "et deux bougies".
            let piece = piece.replacingOccurrences(of: "^(?:aussi|puis|ensuite|également) (?=(?:le|la|les|un|une|des|mon|ma|mes) |l['’])", with: "", options: [.regularExpression, .caseInsensitive])
            let first = words(piece).first ?? ""
            if ["le", "la", "les", "l", "un", "une", "des", "mon", "ma", "mes"].contains(first) || counts[first] != nil, let verb = parts.last?.split(separator: " ").first { parts.append("\(verb) \(piece)") } else { parts.append(piece) }
        }
        // "Mets la théière et la lampe dans le panier": both go there.
        if let last = parts.last, parts.count > 1, let verb = last.split(separator: " ").first, puts.contains(French.plain(String(verb)).first ?? ""), parts.allSatisfy({ $0.split(separator: " ").first == verb }),
            let place = last.range(of: " (?:dans|au|aux|à la|à l['’]|à mes|sur) .+$", options: .regularExpression) {
            parts = parts.map { $0.range(of: " (?:dans|au|aux|à la|à l['’]|à mes|sur) ", options: .regularExpression) == nil ? $0 + last[place] : $0 }
        }
        return parts.isEmpty ? [goal] : parts.flatMap(each)
    }

    private static let counts = ["deux": 2, "trois": 3, "quatre": 4, "cinq": 5, "2": 2, "3": 3, "4": 4, "5": 5]
    /// "Mets deux bougies dans mon panier": the same button, twice.
    static func each(_ part: String) -> [String] {
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        guard part.range(of: " (?:dans|au) (?:le |mon )?panier", options: options) != nil, let hit = part.range(of: " (?:deux|trois|quatre|cinq|[2-5]) (?!fois)\\p{L}+", options: options) else { return [part] }
        let said = part[hit].split(separator: " ").map(String.init)
        guard said.count == 2, let count = counts[said[0].lowercased()] else { return [part] }
        let one = part.replacingCharacters(in: hit, with: " 1 " + (said[1].hasSuffix("s") ? String(said[1].dropLast()) : said[1]))
        return Array(repeating: one, count: count)
    }

    /// Verbs that take a thing to a place.
    private static let puts: Set<String> = ["mets", "met", "mettre", "ajoute", "ajouter", "range", "ranger", "deplace", "deplacer", "copie", "copier", "glisse", "place", "note", "noter", "envoie", "colle"]

    /// What a request names beside the command itself: "lampe", "bureau" in
    /// "mets la lampe de bureau dans le panier" for "Ajouter au panier".
    static func names(_ goal: String, beside command: String) -> [String] {
        let command = French.plain(command), fillers = Tongue.current == .english ? English.Steps.fillers : fillers
        return French.plain(goal).dropFirst().filter { word in word.count >= 4 && !fillers.contains(word) && !command.contains { sameStem($0, word) } }
    }
    private static let fillers: Set<String> = ["dans", "avec", "pour", "cette", "celui", "celle", "message", "mail", "note", "page", "fichier", "dossier", "rappel", "evenement", "produit", "article", "photo", "bouton", "tout", "tous", "toutes", "maintenant", "encore", "mets", "moi"]
    private static func sameStem(_ a: String, _ b: String) -> Bool { a == b || min(a.count, b.count) >= 4 && a.commonPrefix(with: b).count >= max(4, min(a.count, b.count) - 2) }

    private static func sameName(_ a: Option, _ b: Option) -> Bool {
        guard case .click(let one) = a.move, case .click(let other) = b.move else { return false }
        return one.role == other.role && one.label == other.label
    }
    /// "Ajoute ce livre au panier" on the page of a book, with its own large
    /// button above the small ones of three others: the large one. In a list
    /// they are all alike, and none is "this one".
    static func standsOut(_ options: [Option], like first: Int, _ goal: String, _ p: [Double]) -> Int? {
        guard goal.range(of: Tongue.current == .english ? English.Steps.thisOne : "\\b(?:ce|cet|cette|ça|celui-ci|celle-ci)\\b|^\\p{L}+-(?:le|la)\\b", options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        let twins = options.indices.filter { sameName(options[$0], options[first]) }
        guard twins.count >= 2, twins.map({ p[$0] }).reduce(0, +) >= 0.4 else { return nil }
        let frames = twins.compactMap { index -> (index: Int, element: Element)? in if case .click(let element) = options[index].move { (index, element) } else { nil } }
        let high = frames.sorted { $0.element.y < $1.element.y }
        guard let top = high.first, let next = high.dropFirst().first, top.element.role == "AXButton", top.element.y + top.element.height <= next.element.y,
            top.element.height * top.element.width >= 1.15 * (high.dropFirst().map { $0.element.height * $0.element.width }.max() ?? 0) else { return nil }
        return top.index
    }

    /// For something to open: the links and rows with a word of its name that no
    /// other thing here has. One name only, or it is d1's to say which.
    static func bearing(_ options: [Option], _ goal: String) -> [Int] {
        let kinds = Tongue.current == .english ? English.Steps.kinds : kinds
        guard opens(goal) else { return [] }
        let named = names(goal, beside: "").filter { $0.count >= 5 && !kinds.contains($0) }
        guard !named.isEmpty else { return [] }
        let hits = options.indices.filter { index in
            guard case .click(let element) = options[index].move, ["AXLink", "AXRow", "AXCell"].contains(element.role) else { return false }
            let label = French.plain(element.label)
            return named.allSatisfy { word in label.contains { sameStem($0, word) } }
        }
        let labels = Set(hits.compactMap { index -> String? in if case .click(let element) = options[index].move { element.label } else { nil } })
        return labels.count == 1 ? hits : []
    }
    /// Asks to see something that is there already.
    static func opens(_ goal: String) -> Bool {
        (Tongue.current == .english ? English.Steps.opening : ["ouvre", "ouvrir", "va", "affiche", "montre", "regarde", "lis"]).contains(French.plain(goal).first ?? "")
    }
    /// What a thing is, which its name need not say.
    private static let kinds: Set<String> = ["livre", "livres", "categorie", "rubrique", "section", "ticket", "annonce", "recette", "video", "discussion", "conversation", "resultat", "lien", "onglet", "premier", "premiere", "deuxieme", "dernier", "derniere", "suivant", "suivante"]

    /// Of buttons with one name, the one on the line of what was named.
    static func namedTwin(_ options: [Option], _ look: Look) -> Int? {
        let hits = options.indices.filter { index in
            guard case .click(let element) = options[index].move, element.on == nil, let cut = options[index].text.range(of: ", beside '"), requestNamesElement(task: look.goal, element: element) else { return false }
            let named = names(look.goal, beside: element.label), beside = French.plain(String(options[index].text[cut.upperBound...]))
            return !named.isEmpty && named.allSatisfy { word in beside.contains { sameStem($0, word) } }
        }
        return hits.count == 1 ? hits[0] : nil
    }

    /// In a browser, what a request is about is on the page: its tabs, bars
    /// and bookmarks carry the names of thirty other things.
    public static func onPage(_ elements: [Element], goal: String) -> [Element] {
        guard goal.range(of: Tongue.current == .english ? English.Steps.browserItself : "onglet|signet|favori|barre|recharge|actualise|retour|précédent|navigateur|fenêtre", options: [.regularExpression, .caseInsensitive]) == nil else { return elements }
        let inside = elements.filter { $0.place != nil || $0.dialog != nil }
        return inside.count >= 2 ? inside : elements
    }

    /// False when the request names something this screen does not show: on the
    /// page of the teapot, "Ajouter au panier" is not for the lamp.
    static func isHere(_ element: Element, _ look: Look) -> Bool {
        let named = names(look.goal, beside: element.label)
        if named.isEmpty || !look.done.isEmpty { return true }
        let shown = look.elements.flatMap { French.plain($0.label) } + look.texts.flatMap(French.plain)
        return named.contains { word in shown.contains { sameStem($0, word) } }
    }

    /// "Ajoute les sandales au panier" on the page of the teapot: the name asked
    /// for, when neither the controls nor the words of the page have it. Only
    /// for buttons that take what the page shows, whatever it is.
    static func missing(_ goal: String, for element: Element, among elements: [Element], page: () -> String?) -> String? {
        guard element.label.range(of: Tongue.current == .english ? English.Steps.taking : "panier|acheter|commander|réserver|favoris|envies|\\bcart\\b|basket|buy|wish", options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        let named = names(goal, beside: element.label)
        guard !named.isEmpty else { return nil }
        func has(_ text: String) -> Bool { let words = French.plain(text); return named.contains { name in words.contains { sameStem($0, name) } } }
        if elements.contains(where: { has($0.label) }) || page().map(has) ?? true { return nil }
        return French.split(goal).filter { named.contains($0.plain) }.map { String(goal[$0.range]) }.joined(separator: " ")
    }

    static func state(_ look: Look) -> String {
        var lines = ["The user of a Mac asks in \(Tongue.current.name): \"\(look.goal)\"", "App in front: \(look.app)"]
        if !look.before.isEmpty { lines.insert("Before that, this was asked and is done: \"\(look.before.joined(separator: ", "))\"", at: 1) }
        lines.append(look.done.isEmpty ? "Done so far: nothing" : "Done so far:\n" + look.done.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n"))
        let written = look.values.filter { !$0.value.isEmpty }.map { "Field '\($0.key)': \($0.value)" }.sorted()
        if !written.isEmpty { lines.append(written.joined(separator: "\n")) }
        if !look.texts.isEmpty { lines.append("Text on the screen:\n" + look.texts.joined(separator: "\n").prefix(1_200)) }
        return lines.joined(separator: "\n")
    }

    static let isDone = "Is everything the user asked for already done?"
    static let whatNext = "What is the next single step, on this screen, to do what the user asks? The message, file, reminder or page the request is about is opened or selected first, then comes what to do with it."
    static let whichThing = "Which one of these is the message, file, note, event, product, page or setting that the request is about?"
    static let noThing = "None of these: it is not on this screen, or the request makes something new"
    /// Of six wordings on 33 requests with a button, the one that tells them
    /// apart best (AUC 0.99; "Does the user ask for" was 0.98 and too strict).
    static var committing: [String] { Tongue.current == .english ? English.Steps.committing : frenchCommitting }
    private static let frenchCommitting = ["enregistr", "valid", "envo", "soumet", "confirm", "appliqu", "sauvegard", "gard", "termin", "publi", "save", "submit", "send", "ok"]
    static func asksFor(_ name: String) -> String { "Does the button '\(name)' carry out what the user asks?" }
    static let askedThreshold = 0.45
    static func wantsOn(_ name: String) -> String { "Does the user want '\(name)' to be on, rather than off?" }

    static var wordingSystem: String { Tongue.current == .english ? English.Steps.wordingSystem : frenchWordingSystem }
    static var wordingExamples: [(String, String)] { Tongue.current == .english ? English.Steps.wordingExamples : frenchWordingExamples }
    private static let frenchWordingSystem = "On te donne une demande et un champ à remplir. Tu recopies seulement les mots de la demande qui vont dans ce champ, sans rien ajouter. Si la demande ne dit rien pour ce champ, tu réponds : rien."
    private static let frenchWordingExamples = [
        ("Demande : ajoute appeler le garage à mes rappels\nChamp : nouveau rappel", "appeler le garage"),
        ("Demande : écris un mail à Lucie avec comme objet Vacances\nChamp : À", "Lucie"),
        ("Demande : écris un mail à Lucie avec comme objet Vacances\nChamp : Objet", "Vacances"),
        ("Demande : écris un mail à Lucie avec comme objet Vacances\nChamp : Corps du message", "rien"),
        ("Demande : mets 8 rue des Lilas dans l'adresse et valide\nChamp : Adresse", "8 rue des Lilas"),
        ("Demande : réponds à Paul que je serai en retard\nChamp : Corps du message", "je serai en retard"),
        ("Demande : cherche une lampe de bureau et ouvre la première\nChamp : Rechercher", "une lampe de bureau"),
        ("Demande : renomme la photo du chien en Rex à la plage\nChamp : nom", "Rex à la plage"),
    ]
    static func asking(_ goal: String, field: String) -> String { Tongue.current == .english ? English.Steps.asking(goal, field: field) : "Demande : \(goal)\nChamp : \(field.isEmpty ? "texte" : field)" }

    /// What the writer copied, only when the request really says it.
    static func wording(_ said: String, in goal: String) -> String? {
        let line = (said.split(whereSeparator: \.isNewline).first.map(String.init) ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "\"“”«».' \u{A0}"))
        if Tongue.current == .english, let whole = Optional(English.Steps.withoutOrder(line)), whole != line { return wording(whole, in: goal) }
        guard !line.isEmpty, !["rien", "nothing"].contains(line.lowercased()), let found = goal.range(of: line, options: [.caseInsensitive, .diacriticInsensitive]) else { return nil }
        return String(goal[found])
    }

    public static let back = KeyCombo(modifiers: ["cmd"], key: "[")
    static let doneThreshold = 0.6
    static let stepThreshold = 0.35, thingThreshold = 0.4, sureStep = 0.6, certainlyDone = 0.8

    /// A button does something: it has to be in the request, by its name or by
    /// what it means. After "écris Berlin dans la ville", "Enregistrer" is not.
    static func isAsked(_ element: Element, _ look: Look, _ model: any ChoosingModel, _ why: inout String) throws -> Bool {
        // "J'ai emménagé quand, déjà ?" in front of a form: a question never
        // sends, pays or deletes anything, not even by asking first.
        if !ToolPick.mayPress(element), ToolPick.onlyAsks(look.goal) {
            why += "; a question presses no such button"
            return false
        }
        if let page = look.page, let name = missing(look.goal, for: element, among: look.elements, page: { ([page() ?? ""] + look.done).joined(separator: "\n") }) {
            why += "; not on this page: \(name)"
            return false
        }
        if makes(element) && creates(look.goal) { return true }
        if element.on == nil, !look.before.isEmpty, !isHere(element, look) {
            why += "; what it is about is not here"
            return false
        }
        // "Open the issue about the time zone" shares a word with "New issue"
        // and wants none.
        if makes(element), opens(look.goal) {
            why += "; nothing new was asked for"
            return false
        }
        if !makes(element), requestNamesElement(task: look.goal, element: element) { return true }
        if let verb = words(look.goal).first, Tongue.current == .english ? ["tick", "check", "mark"].contains(verb) : verb.hasPrefix("coche"), element.on == false { return true }
        // d1 likes to tidy up after itself: what ends a form is only pressed
        // when the request ends it.
        if let last = words(element.label).first, committing.contains(where: { last.hasPrefix($0) }) {
            return words(look.goal).contains { word in committing.contains { word.hasPrefix($0) } }
        }
        let p = try model.sure([asksFor(element.label)], about: "The user of a Mac asks in \(Tongue.current.name): \"\(look.goal)\"").first ?? 0
        why += "; asked for '\(element.label)': \(String(format: "%.2f", p))"
        return p >= askedThreshold
    }

    /// One look, one move. `p` is how sure d1 is of it.
    public static func next(_ look: Look, model: any ChoosingModel) throws -> (move: Move, p: Double, why: String, option: String) {
        let options = options(look)
        // What a request can be about: all but fields, switches and what makes
        // something new. Asked until one of them is open.
        let started = look.done.contains { step in ["clicked", "chose", "wrote"].contains { step.hasPrefix($0) } && !saysMore(step) }
        let things = started ? [] : options.indices.filter { index in
            guard case .click(let element) = options[index].move else { return false }
            return element.on == nil && !makes(element) && !isVerb(element.label, of: look.goal)
        }
        let dictated = dictated(look.goal)
        let owes = dictated.map { said in !look.done.contains { $0.hasPrefix("wrote '\(said.text)'") } } ?? false
        let answer = try model.pilot(state(look), options: options.map(\.text), things: things.map { options[$0].text })
        // A letter with nobody to go to is not finished.
        if started, look.goal.range(of: Tongue.current == .english ? "\\bto \\p{L}" : "\\b(à|a|au|aux) \\p{L}", options: .regularExpression) != nil,
            let index = options.firstIndex(where: { if case .type(_, let field?) = $0.move { ["à", "to", "destinataire", "destinataires", "recipient", "recipients"].contains(words(field.label).joined(separator: " ")) && (look.values[field.label] ?? "").isEmpty } else { false } }),
            case .type(_, let field?) = options[index].move, !look.done.contains(where: { $0.hasSuffix("in '\(field.label)'") }),
            let who = try Tongue.current == .english ? English.Steps.recipient(look.goal) : model.wording(look.goal, field: "À"), who != dictated?.text {
            return (.type(who, into: field), 1, "nobody to send it to yet: \(who)", options[index].text)
        }
        if Tongue.current == .english, look.done.isEmpty, look.apps.count == 1, English.Steps.namesPlace(look.goal) { return (.open(look.apps[0]), 1, "it goes into \(look.apps[0].name)", options[0].text) }
        // "Ouvre le livre sur l'Himalaya": the link that says Himalaya, not
        // the one called "Books", whatever d1 finds nearer.
        let bearers = started ? [] : bearing(options, look.goal)
        let order = options.indices.sorted { answer.next[$0] > answer.next[$1] }
        let sure = order.first.map { answer.next[$0] } ?? 0
        if !look.done.isEmpty, !owes, answer.done >= certainlyDone || answer.done >= doneThreshold && sure < sureStep { return (.finished, answer.done, "done \(answer.done)", "") }
        // A new folder waits for the name that was said: the only field there.
        if owes, sure < sureStep, let dictated, let last = look.done.last, last.range(of: "^(?:chose|clicked) '(?:nouve|new |ajouter|add |cr[eé])", options: [.regularExpression, .caseInsensitive]) != nil {
            let fields = options.indices.filter { if case .type(_, let field) = options[$0].move { field.map { !isSearch($0) } ?? true } else { false } }
            if fields.count == 1, case .type(_, let field) = options[fields[0]].move { return (.type(dictated.text, into: field), 1, "the only field of what was just made", options[fields[0]].text) }
        }
        let thing = zip(things, answer.things).max { $0.1 < $1.1 }
        var why = "done \(String(format: "%.2f", answer.done)), none \(String(format: "%.2f", answer.none)); " + order.prefix(3).map { "\(options[$0].text) \(String(format: "%.2f", answer.next[$0]))" }.joined(separator: " | ")
            + (thing.map { "; about \(options[$0.0].text) \(String(format: "%.2f", $0.1))" } ?? "")
        // "Ajouter au panier" beside the very thing that was named.
        if let index = bearers.max(by: { answer.next[$0] < answer.next[$1] }) { return (options[index].move, 1, why + "; bears the name", options[index].text) }
        if !started, let first = order.first, let index = standsOut(options, like: first, look.goal, answer.next), case .click(let element) = options[index].move, try isAsked(element, look, model, &why) {
            return (options[index].move, options.indices.filter { sameName(options[$0], options[index]) }.map { answer.next[$0] }.reduce(0, +), why + "; the one of this page", options[index].text)
        }
        if !started, let index = namedTwin(options, look) { return (options[index].move, 1, why + "; beside what was named", options[index].text) }
        // First the thing, then what to do with it.
        let direct = order.first.map { best in
            switch options[best].move {
            case .click(let element): makes(element) || element.on != nil
            case .choose(let element): makes(element)
            case .type, .open: true
            default: false
            }
        } ?? false
        let types = order.first.map { if case .type = options[$0].move { true } else { false } } ?? false
        if let thing, thing.1 >= thingThreshold, !(direct && sure >= (types ? 0.4 : 0.5)), case .click(let element) = options[thing.0].move,
            try element.role != "AXButton" || isAsked(element, look, model, &why) { return (options[thing.0].move, thing.1, why, options[thing.0].text) }
        // It is not here: look further before anything unsure.
        if sure < sureStep, let more = options.first(where: isMore) { return (more.move, 1 - (thing?.1 ?? 0), why, more.text) }
        // What is ruled out below gives its share to the rest.
        var left = 1.0
        for best in order.prefix(4) {
            let p = answer.next[best] / max(left, 0.01)
            guard p >= stepThreshold, p > answer.none / max(left, 0.01) else { break }
            switch options[best].move {
            case .type(_, let field):
                let name = (field?.label ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " :"))
                let isSubject = words(name).contains { ["objet", "sujet", "subject", Tongue.say("titre", "title")].contains($0) }
                let isWho = Tongue.current == .english && words(name).contains { ["to", "recipient", "recipients", "invitee", "invitees", "guests"].contains($0) }
                let text = try isWho ? English.Steps.recipient(look.goal) : dictated.flatMap { $0.subject == isSubject || !$0.subject ? $0.text : nil } ?? model.wording(look.goal, field: name)
                why += "; text: \(text ?? "nothing")"
                if let text, !look.done.contains(where: { $0.hasPrefix("wrote '\(text)'") }) { return (.type(text, into: field), p, why, options[best].text) }
            case .click(let element) where element.on != nil && element.role != "AXRadioButton":
                let wanted = try model.sure([wantsOn(element.label)], about: state(look)).first ?? 0.5
                why += "; wanted on: \(String(format: "%.2f", wanted))"
                if (wanted >= 0.5) == element.on { return (.finished, max(wanted, 1 - wanted), why, "") }
                if try !isAsked(element, look, model, &why) { break }
                return (options[best].move, p, why, options[best].text)
            case .click(let element) where ["AXButton", "AXMenuButton", "AXPopUpButton", "AXRadioButton"].contains(element.role), .choose(let element):
                if try isMore(options[best]) || isAsked(element, look, model, &why) { return (options[best].move, p, why, options[best].text) }
            default: return (options[best].move, p, why, options[best].text)
            }
            left -= answer.next[best]
        }
        // Only things nobody asked for are left.
        if !look.done.isEmpty, !owes, answer.done >= 0.5 { return (.finished, answer.done, why, "") }
        // The part before this one left a list for one of its pages.
        if look.canGoBack, look.done.isEmpty { return (.back, answer.none, why, "back") }
        return (.lost, answer.none, why, "")
    }
}

/// How far a goal has come: its parts, and the steps each of them took.
public struct PilotRun: Sendable {
    public var parts: [String]
    public var place = 0
    /// Steps of the history that belong to earlier parts.
    public var before = 0
    public var fruitless: Set<String> = []
    public var lastOption: String?
    public init(_ goal: String) { parts = Pilot.parts(goal) }
    public var part: String? { parts.indices.contains(place) ? parts[place] : nil }
}
