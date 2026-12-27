import ApplicationServices
import Foundation

// ---------------------------------------------------------------------------
// OpenTabs: "compare les hôtels que j'ai ouverts"
//
// One page a tab: each is shown for as long as it takes to read it, then the
// first one comes back. LFM3 says what each page has for the same few columns;
// only what stands on the page is kept, and the code compares the figures.
// ---------------------------------------------------------------------------

public enum OpenTabs {
    public struct Wish: Equatable, Sendable {
        /// "hôtels"; nil for "mes onglets".
        public var things: String?
        public var columns: [String]
        /// The app a table is wanted in.
        public var app: String?
        public init(things: String?, columns: [String], app: String?) { (self.things, self.columns, self.app) = (things, columns, app) }
    }

    public static func read(_ request: String) -> Wish? {
        if Tongue.current == .english { return English.tabsWish(request) }
        let said = withoutPoliteEnding(withoutPoliteOpening(request)), words = French.split(said), plain = words.map(\.plain).joined(separator: " ")
        let count = "(?: (?:deux|trois|quatre|cinq|six|sept|huit|\\d))?", whose = "(?:(?:tous |toutes )?(?:ces|les|mes)\(count))"
        let open = "(?:ouverts?|ouvertes?|que j ai ouverts?|que j ai ouvertes?|dans mes onglets|de mes onglets|des onglets(?: ouverts)?|dans les onglets(?: ouverts)?|qui sont ouverts|qui sont ouvertes)"
        let sheet = "(?:fais|faire|cree|prepare|dresse)(?: moi)? (?:un |le )?tableau (?:de |d |avec )?"
        let end = "(?: (?:avec|sur|par|selon|d apres|dans|en) .*)?"
        guard let hit = Daily.groups("(?:(?:compare|comparer|compares)(?: moi)? |\(sheet))\(whose) (?:(?:onglets|pages)(?: \(open))?|((?!onglets|pages)[a-z]+(?: [a-z]+){0,2}?) \(open))\(end)", plain) else { return nil }
        let things = hit[1].flatMap { name in words.first { $0.plain == name.split(separator: " ")[0] } }.map { String(said[$0.range]) }
        let wantsSheet = plain.range(of: "\\b(?:tableau|numbers|excel)\\b", options: .regularExpression) != nil
        var columns: [String] = []
        if let list = said.range(of: "\\b(?:avec|selon|sur|par|d'après)\\s+(?!mes |les onglets)(.+)$", options: [.regularExpression, .caseInsensitive]) {
            columns = String(said[list]).replacingOccurrences(of: "^\\S+\\s+|\\s+(?:dans|sur|en)\\s+(?:un |une )?(?:tableau|numbers|excel|tableur).*$", with: "", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: "\\s*,\\s*(?:et\\s+)?|\\s+et\\s+", with: "|", options: .regularExpression).split(separator: "|").map {
                    $0.trimmingCharacters(in: CharacterSet(charactersIn: " .?!")).replacingOccurrences(of: "^(?:l['’]|le |la |les |leurs? |son |sa |ses |du |des )", with: "", options: [.regularExpression, .caseInsensitive])
                }.filter { !$0.isEmpty && $0.count <= 40 }.prefix(6).map { $0.prefix(1).uppercased() + $0.dropFirst() }
        }
        return Wish(things: things, columns: columns, app: wantsSheet ? (plain.contains("excel") ? "Excel" : "Numbers") : nil)
    }

    // MARK: Reading them

    public static let most = 8

    /// The text of every tab of the window in front, those around the one shown
    /// when there are many: what is compared was opened side by side. The tab that was in front is in front again afterwards.
    public static func pages(pid: pid_t, progress: (Int, Int) -> Void = { _, _ in }) async -> [String] {
        let tabs = tabs(pid: pid)
        guard tabs.count > 1 else { return [] }
        let at = tabs.firstIndex { isShown($0) }, first = at.map { tabs[$0] }
        let start = max(0, min((at ?? 0) - most + 2, tabs.count - most)), some = tabs[start..<min(tabs.count, start + most)]
        var pages: [String] = [], last = ""
        for (index, tab) in some.enumerated() {
            if Task.isCancelled { break }
            progress(index + 1, some.count)
            if !isShown(tab) { AXUIElementPerformAction(tab, kAXPressAction as CFString) }
            // Shown, there, and no longer the one before.
            var text = "", since = DispatchTime.now()
            while elapsedMsPublic(since) < 4_000 {
                let now = isShown(tab) ? LongPage.text(pid: pid) ?? "" : ""
                if now.count > 80, now != last, now == text { break }
                text = now
                try? await Task.sleep(for: .milliseconds(60))
            }
            since = .now()
            if text.count > 80, text != last { pages.append(Planted.without(text).text); last = text }
        }
        if let first { AXUIElementPerformAction(first, kAXPressAction as CFString) }
        return pages
    }

    private static func isShown(_ tab: AXUIElement) -> Bool { (axCopyAttribute(tab, "AXValue").0 as? NSNumber)?.boolValue ?? false }

    /// The tab whose own name is in the request, when it is not the one in
    /// front: "deux nuits à la Maison Garonne, ça revient à combien ?"
    public static func named(in request: String, titles: [String], front: String?) -> Int? {
        let hits = allNamed(in: request, titles: titles).filter { index in front.map { French.plain($0).joined(separator: " ") != French.plain(titles[index]).joined(separator: " ") } ?? true }
        return hits.count == 1 ? hits[0] : nil
    }
    /// "Le Quai Rouge, il est plus cher que les Capucins ?": both of them.
    public static func allNamed(in request: String, titles: [String]) -> [Int] {
        let small: Set<String> = Tongue.current == .english ? English.tabSmall : ["le", "la", "les", "de", "du", "des", "l", "d", "et", "un", "une", "au", "aux", "a", "en", "sur", "page", "site", "hotel"]
        let words = titles.map { Set(French.plain($0)).subtracting(small) }, said = Set(French.plain(request))
        // What several titles share names none of them.
        let own = words.indices.map { index in words[index].filter { word in word.count > 2 && words.filter { $0.contains(word) }.count == 1 } }
        return own.indices.filter { !own[$0].isEmpty && own[$0].isSubset(of: said) }
    }
    /// "Montre-moi plutôt celui à 94 euros": the price that names a page.
    public static func pricedAt(_ request: String) -> Double? {
        if Tongue.current == .english { return English.pricedAt(request) }
        let said = Daily.withDigits(request)
        guard said.range(of: "\\b(?:montre|remontre|affiche|ouvre|va|vas|reviens|retourne|remets|mets|passe|bascule|prends|voir|revoir)\\b", options: .regularExpression) != nil,
            let hit = Daily.groups("(?:.* )?(?:celui|celle|lui|page|onglet|hotel|appart|appartement|logement|billet|vol|train|modele|offre|annonce) (?:qui (?:est|coute|fait) )?(?:a |de )?([0-9]+(?:[.,][0-9]+)?) ?(?:euros?|€|balles)(?: .*)?", said)?[1] else { return nil }
        return Double(hit.replacingOccurrences(of: ",", with: "."))
    }
    /// The one page of them all that has this price.
    public static func withPrice(_ price: Double, in pages: [String]) -> Int? {
        let hits = pages.indices.filter { index in Counting.found(pages[index]).contains { Counting.price($0) == price } }
        return hits.count == 1 ? hits[0] : nil
    }
    public static func show(_ index: Int, pid: pid_t) -> Bool {
        let tabs = tabs(pid: pid)
        return tabs.indices.contains(index) && AXUIElementPerformAction(tabs[index], kAXPressAction as CFString) == .success
    }

    public static func titles(pid: pid_t) -> [String] {
        tabs(pid: pid).prefix(20).compactMap { cfToString(axCopyAttribute($0, "AXTitle").0) ?? cfToString(axCopyAttribute($0, "AXDescription").0) }.filter { !$0.isEmpty }
    }

    /// The tabs of the window in front, left to right.
    static func tabs(pid: pid_t) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let window = axCopyAttribute(app, "AXFocusedWindow").0.flatMap(axElement(of:)) ?? axCopyAttribute(app, "AXMainWindow").0.flatMap(axElement(of:)) else { return [] }
        var waiting = [window], seen = 0, tabs: [AXUIElement] = []
        while seen < min(500, waiting.count) {
            let element = waiting[seen]
            seen += 1
            let attributes = axCopyAttributes(element, ["AXRole", "AXSubrole", "AXChildren"]), role = cfToString(attributes["AXRole"]) ?? ""
            // Buttons of the page itself are no tabs.
            if role == "AXWebArea" { continue }
            if role == "AXRadioButton" || cfToString(attributes["AXSubrole"]) == "AXTabButton" { tabs.append(element); continue }
            waiting += attributes["AXChildren"].map(cfArrayElements)?.compactMap(axElement(of:)) ?? []
        }
        return tabs
    }

    // MARK: Comparing them

    static var system: String { Tongue.say(frenchSystem, English.tabSystem) }
    static var examples: [(String, String)] { Tongue.current == .english ? English.tabExamples : frenchExamples }
    static var columnSystem: String { Tongue.say(frenchColumnSystem, English.tabTitleSystem) }
    static var columnExamples: [(String, String)] { Tongue.current == .english ? English.tabTitleExamples : frenchColumnExamples }
    private static let frenchSystem = "On te donne le texte d'une page web et des rubriques. Pour chaque rubrique, recopie mot pour mot ce que dit la page, en cinq mots au plus. Si la page ne le dit pas, laisse la rubrique vide : \"\"."
    static func asking(_ columns: [String], _ page: String) -> String { Tongue.current == .english ? English.tabAsking(columns, page) : frenchAsking(columns, page) }
    private static func frenchAsking(_ columns: [String], _ page: String) -> String { "Page :\n\(page.prefix(6_000))\n\nRubriques : \(columns.joined(separator: " ; "))" }
    private static let frenchExamples = [
        (frenchAsking(["Camping", "Prix", "Note", "Piscine", "Animaux"], "Camping des Dunes\nAccueil | Tarifs | Contact\n8,4 / 10 sur 212 avis\nEmplacement tente : 24 € la nuit\nPiscine chauffée de mai à septembre\nRéserver"), #"{"Camping":"Camping des Dunes","Prix":"24 € la nuit","Note":"8,4 / 10","Piscine":"chauffée de mai à septembre","Animaux":""}"#),
        (frenchAsking(["Aspirateur", "Prix", "Autonomie"], "Maison Lumeo\nAspirateur balai Silvo X2\nPrix conseillé 289 €\n249,00 €\nJusqu'à 45 minutes\nLivraison offerte\nAjouter au panier"), #"{"Aspirateur":"Silvo X2","Prix":"249,00 €","Autonomie":"Jusqu'à 45 minutes"}"#),
    ]
    /// What to compare, when the person does not say it.
    private static let frenchColumnSystem = "On veut comparer des choses du même genre, une par page. Tu donnes les titres des colonnes du tableau, quatre ou cinq, séparés par « | » : d'abord le nom de la chose, puis le prix s'il y en a un, puis ce qui aide à choisir et que toutes les pages disent."
    static func askingColumns(_ things: String?, _ first: String, _ second: String) -> String { Tongue.current == .english ? English.tabTitleAsking(things, first, second) : frenchAskingColumns(things, first, second) }
    private static func frenchAskingColumns(_ things: String?, _ first: String, _ second: String) -> String { "Page 1 :\n\(first.prefix(1_600))\n\nPage 2 :\n\(second.prefix(1_600))\n\nÀ comparer : \(things ?? "ces pages")\nColonnes :" }
    private static let frenchColumnExamples = [
        (frenchAskingColumns("campings", "Camping des Dunes\n8,4 / 10 sur 212 avis\nTente : 24 € la nuit\nPiscine chauffée\nÀ 300 m de la plage", "Camping du Lac\nNote 7,9 / 10\nTente 19 € la nuit\nPas de piscine\nPlage à 1 km"), "Camping | Prix | Note | Piscine | Plage"),
        (frenchAskingColumns("aspirateurs", "Silvo X2\n249,00 €\nAutonomie 45 minutes\n2,6 kg\nGaranti 2 ans", "Orvane Air\n199,00 €\nAutonomie 30 minutes\n3,1 kg\nGarantie 3 ans"), "Aspirateur | Prix | Autonomie | Poids | Garantie"),
    ]

    static let askedSystem = "On compare plusieurs pages web. On te dit ce que la personne demande. Réponds par le titre de la colonne à relever sur chaque page, en quatre mots au plus."
    static let askedExamples = [("lequel est le plus grand", "Surface"), ("y en a un qui accepte les chiens", "Animaux acceptés"), ("c'est lequel qui a la meilleure note", "Note"), ("lequel est le plus proche de la plage", "Distance de la plage"), ("lequel est livré le plus vite", "Délai de livraison"), ("lequel est le moins cher", "Prix")]
    /// "Lequel est le plus près de la gare ?": read on every page, then
    /// answered from what was read, which is shown.
    public static func answer(_ question: String, pages all: [String], front: String?, model: any ChoosingModel) throws -> String? {
        let pages = try alike(all, front: front, model: model)
        guard let column = try model.write(question, system: Tongue.say(askedSystem, English.askedSystem), examples: Tongue.current == .english ? English.askedExamples : askedExamples, most: 16)?.trimmingCharacters(in: CharacterSet(charactersIn: " .\"\n")), !column.isEmpty, column.count < 40,
            let name = try model.columns(for: nil, pages[0], pages[1]).first, let table = try table(Wish(things: nil, columns: [column], app: nil), pages: pages, model: model, name: name), table.rows.count > 2 else { return nil }
        let lines = table.rows.dropFirst().map { $0[0] + Tongue.say(" : ", ": ") + ($0[1].isEmpty ? Tongue.say("rien d'écrit", "nothing written") : $0[1]) }.joined(separator: "\n")
        let said = try model.answer(question, from: "\(column)\n\(lines)", progress: nil).text
        return said + "\n" + lines
    }

    /// The mail and the weather are open too: only what is of the same kind as
    /// the page in front is compared. All of them when that leaves none.
    public static func alike(_ pages: [String], front: String?, model: any ChoosingModel) throws -> [String] {
        guard pages.count > 2, let front = front.map({ Planted.without($0).text }), front.count > 80 else { return pages }
        let kept = try pages.filter { page in
            try page.prefix(200) == front.prefix(200) || model.sure(["Are these two pages about two things of the same kind, such as two hotels, two flats, two jobs or two products?"], about: "Page 1:\n\(front.prefix(600))\n\nPage 2:\n\(page.prefix(600))")[0] >= (Tongue.current == .english ? 0.25 : 0.5)
        }
        return kept.count > 1 ? kept : pages
    }

    public static func table(_ wish: Wish, pages: [String], model: any ChoosingModel, name: String? = nil, front: String? = nil) throws -> PictureText.Table? {
        let things = wish.things
        let kept = try things.map { name in try pages.filter { try model.sure(["Is this page about one of these: \"\(name)\"?"], about: "Text of a web page:\n\($0.prefix(1_200))")[0] >= 0.4 } } ?? alike(pages, front: front, model: model)
        guard kept.count > 1 else { return nil }
        var columns: [String]
        if wish.columns.isEmpty { columns = try model.columns(for: things, kept[0], kept[1]); if Tongue.current == .english { columns = English.tabColumns(columns, kept) } }
        else { columns = [things.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? name ?? Tongue.say("Nom", "Name")] + wish.columns }
        guard columns.count > 1 else { return nil }
        var rows = try kept.map { page in try row(columns, model.details(columns, of: page) ?? "", page: page) }.filter { !$0[0].isEmpty }
        // The inbox is open too, and says nothing of what is compared.
        if Tongue.current == .english, case let told = rows.filter({ $0.dropFirst().contains { !$0.isEmpty } }), told.count > 1 { rows = told }
        // A column hardly any page speaks of only makes holes.
        let used = columns.indices.filter { column in column == 0 || rows.filter { !$0[column].isEmpty }.count * 2 > rows.count }
        rows = rows.map { row in used.map { row[$0] } }
        return rows.count > 1 && used.count > 1 ? PictureText.Table(rows: [used.map { columns[$0] }] + rows) : nil
    }

    /// What the writer took from the page, less what is not on it.
    static func row(_ columns: [String], _ json: String, page: String) -> [String] {
        let reply = JSON.parseOptional(json), flat = PageTable.flat(page)
        return columns.enumerated().map { index, column in
            let value = (reply?.get(column)?.stringValue ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " .,;:|"))
            if !value.isEmpty, value != "-", PageTable.stands(PageTable.flat(value), in: flat) {
                // "du Quai Rouge": the name is the line it ends, "Hôtel du Quai Rouge".
                guard index == 0 else { return value }
                return page.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.first { $0.count <= 48 && $0.hasSuffix(value) && $0.dropLast(value.count).last.map { $0 == " " } ?? true } ?? value
            }
            return index == 0 ? String(page.split(separator: "\n").first ?? "").prefix(48).trimmingCharacters(in: .whitespaces) : ""
        }
    }

    /// A line for each, then which is the cheapest and the best rated.
    public static func compared(_ table: PictureText.Table) -> String {
        if Tongue.current == .english { return English.compared(table) }
        let head = table.rows[0], rows = Array(table.rows.dropFirst())
        func column(_ pattern: String) -> Int? { head.indices.dropFirst().first { French.plain(head[$0]).joined(separator: " ").range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil } }
        let price = column("prix|tarif|cout|total|montant"), rate = column("note|avis|evaluation|etoiles")
        let shown = price.map { at in rows.sorted { (Counting.price($0[at]) ?? .infinity) < (Counting.price($1[at]) ?? .infinity) } } ?? rows
        var said = shown.map { row in
            "\(row[0]) : " + head.indices.dropFirst().filter { !row[$0].isEmpty }.map { at in
                // "Oui" and "gratuite" say nothing without their title.
                at == price || PageTable.flat(row[at]).hasPrefix(PageTable.flat(head[at])) ? row[at] : "\(head[at].lowercased()) \(row[at])"
            }.joined(separator: ", ")
        }.joined(separator: "\n")
        let priced = price.map { at in shown.compactMap { row in Counting.price(row[at]).map { (row[0], row[at], $0) } } } ?? []
        if priced.count == rows.count, priced[0].2 < priced[1].2 { said += "\nLe moins cher : \(priced[0].0), \(priced[0].1)." }
        let rated = (rate.map { at in rows.compactMap { row in Counting.price(row[at]).map { (row[0], row[at], $0) } } } ?? []).sorted { $0.2 > $1.2 }
        if rated.count == rows.count, rated[0].2 > rated[1].2, rated[0].2 <= 10 { said += "\nLe mieux noté : \(rated[0].0), \(rated[0].1)." }
        return said
    }
}
