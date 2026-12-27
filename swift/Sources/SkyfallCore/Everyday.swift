import AppKit
import Foundation

// ---------------------------------------------------------------------------
// Everyday French requests that need no model: "va sur la page de Roger
// Federer", "clique sur le premier lien", "mets pause", "il est quelle heure".
//
// `instant` looks at the words alone. `onScreen` runs once no control on
// screen carries the name that was said.
// ---------------------------------------------------------------------------

/// Sites whose search answers "la page de X" better than Google.
enum KnownSite: String, CaseIterable {
    case wikipedia, youtube, github, amazon, leboncoin, vinted, reddit, twitter, google

    private var template: String {
        switch self {
        // Goes to the article itself when there is one of that name.
        case .wikipedia: "https://\(Tongue.current == .french ? "fr" : "en").wikipedia.org/w/index.php?go=Go&search="
        case .youtube: "https://www.youtube.com/results?search_query="
        case .github: "https://github.com/search?q="
        case .amazon: "https://www.amazon.fr/s?k="
        case .leboncoin: "https://www.leboncoin.fr/recherche?text="
        case .vinted: "https://www.vinted.fr/catalog?search_text="
        case .reddit: "https://www.reddit.com/search/?q="
        case .twitter: "https://x.com/search?q="
        case .google: "https://www.google.com/search?q="
        }
    }

    /// As it is said, without accents.
    fileprivate var names: [String] {
        switch self {
        case .twitter: ["twitter", "x"]
        case .leboncoin: ["leboncoin", "le bon coin"]
        case .google: ["google", "internet", "le web", "le net"]
        default: [rawValue]
        }
    }

    func address(of query: String) -> String? {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        // Letters with accents are alphanumerics too, but not in an address.
        allowed.formIntersection(CharacterSet(charactersIn: Unicode.Scalar(0)...Unicode.Scalar(127)))
        // "Rafael Nadal sur Wikipédia", looked for on Wikipedia.
        // "Arnaque sur internet" on Google is about the internet.
        var said = query.split(whereSeparator: \.isWhitespace)
        if self != .google, said.count > 2, ["sur", "dans"].contains(said[said.count - 2].lowercased()), names.contains(French.fold(String(said[said.count - 1]))) { said.removeLast(2) }
        let words = said.compactMap {
            String($0).addingPercentEncoding(withAllowedCharacters: allowed)
        }
        return words.isEmpty ? nil : template + words.joined(separator: "%20")
    }

    static func named(_ said: String) -> KnownSite? { allCases.first { $0.names.contains(said) } }
    static let spoken = allCases.flatMap(\.names).sorted { $0.count > $1.count }.joined(separator: "|")

    /// The site in front, by the title of its window.
    static func inFront(_ front: FrontAppInfo?, elements: [Element]) -> KnownSite? {
        guard isWebBrowser(front?.bundleId) else { return nil }
        let title = French.plain(front?.title ?? "").joined(separator: " ")
        if title.hasSuffix("recherche google") || title == "google" { return .google }
        if title.hasPrefix("amazon") { return .amazon }
        for site in [KnownSite.wikipedia, .youtube, .github, .leboncoin, .vinted, .reddit]
        where title.hasSuffix(site.rawValue) || title.hasPrefix(site.rawValue) { return site }
        return elements.contains { French.plain($0.label) == ["rechercher", "sur", "wikipedia"] } ? .wikipedia : nil
    }
}

/// Patterns are compiled once: a request tries some sixty of them.
private enum Patterns {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var known: [String: NSRegularExpression] = [:]

    static func whole(_ pattern: String) -> NSRegularExpression? {
        lock.withLock {
            if let regex = known[pattern] { return regex }
            let regex = try? NSRegularExpression(pattern: "^(?:\(pattern))$")
            known[pattern] = regex
            return regex
        }
    }
}

public enum Everyday {
    // MARK: Matching

    /// A request without its polite words, matched word by word: patterns are
    /// written without accents or punctuation, and what they capture comes
    /// back as it was said.
    struct Said {
        let text: String
        let words: [French.Word]
        let plain: String

        init(_ task: String) {
            text = French.verbFirst(withoutPoliteEnding(French.withoutReason(withoutPoliteOpening(task))))
            words = French.split(text)
            plain = words.map(\.plain).joined(separator: " ")
        }

        func match(_ pattern: String) -> [String?]? {
            guard let regex = Patterns.whole(pattern),
                let match = regex.firstMatch(in: plain, range: NSRange(plain.startIndex..., in: plain))
            else { return nil }
            return (0..<match.numberOfRanges).map { group in
                guard let range = Range(match.range(at: group), in: plain), !range.isEmpty else { return nil }
                let from = plain[..<range.lowerBound].filter { $0 == " " }.count
                let to = from + plain[range].split(separator: " ").count - 1
                guard words.indices.contains(from), words.indices.contains(to) else { return nil }
                return String(text[words[from].range.lowerBound..<words[to].range.upperBound])
            }
        }

        func matches(_ pattern: String) -> Bool { match(pattern) != nil }
    }

    private static let goes = "(?:va|vas|aller|allez|ouvre|ouvrir|ouvrez|montre|montrer|affiche|afficher|mets|mettre|lance|trouve|trouver"
        + "|cherche|chercher|emmene|amene|voir|vois|charge|place toi|mets toi)(?: moi| nous)?"
    private static let newTab = "(?:dans|sur) (?:un )?(?:nouvel|nouveau|autre) onglet"
    private static let thisTab = "(?:dans|sur) (?:cet|ce|l) onglet(?: ci| la)?"

    // MARK: Words alone

    static func instant(_ task: String, elements: [Element], front: FrontAppInfo?, now: Date = Date()) -> InstantPlan? {
        if Tongue.current == .english, let own = instantEnglish(task, elements: elements, front: front, now: now) { return own }
        let said = Said(task)
        guard !said.plain.isEmpty else { return nil }
        if let reply = SmallTalk.reply(task) { return plan([.answer(text: reply)], "small talk") }
        if let time = clock(said, now: now) { return plan([.answer(text: time)], "clock") }
        switch Daily.read(said, now: now) {
        case .answer(let text)?: return plan([.answer(text: text)], "worked out here")
        case .steps(let steps, let note, let asks)?:
            var found = plan(steps, note)
            found.confirmation = asks
            return found
        case nil: break
        }
        if isWebBrowser(front?.bundleId), said.matches("remets la page a sa taille normale") { return plan([.press(KeyCombo(machine: "cmd+0")!)], "actual size") }
        if let cookies = cookies(said, elements) { return cookies }
        // The stopwatch's "Effacer" is only there once it is stopped.
        if front?.bundleId == "com.apple.clock", said.matches("(?:remets?|remet)(?: le| la)?(?: chrono(?:metre)?)? a zero|efface") {
            func button(_ name: String) -> Element? { elements.first { $0.enabled && $0.role == "AXButton" && plain($0.label) == name } }
            if let clear = button("effacer") { return plan([.click(element: clear, x: clear.center.x, y: clear.center.y)], "stopwatch") }
            if let stop = button("arreter"), let lap = button("tour") {
                return plan([.click(element: stop, x: stop.center.x, y: stop.center.y), .clickPoint(x: lap.center.x, y: lap.center.y, target: "Effacer")], "stopwatch")
            }
        }
        if takesBack(task) { return plan([.answer(text: "D'accord, je ne fais rien.")], "taken back") }
        if let desk = atTheDesk(said, elements: elements, front: front) { return desk }
        if let own = inMaps(said, front: front) ?? inMusic(said, front: front) ?? inWeather(said, front: front) ?? inCalendar(said, front: front) { return own }
        // "Ouvre le dossier vacances", which this window of the Finder shows.
        if front?.bundleId?.lowercased() == "com.apple.finder", let name = said.match("(?:ouvre|ouvrir|va dans|entre dans|montre)(?: moi)? (?:le |mon )?dossier (.+)")?[1],
            let shown = elements.first(where: { $0.role != "AXRow" && plain($0.label) == plain(name) }) ?? elements.first(where: { plain($0.label) == plain(name) }),
            let place = ["bureau": "Desktop", "desktop": "Desktop", "documents": "Documents", "telechargements": "Downloads", "downloads": "Downloads"][plain(front?.title ?? "")] {
            let url = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(place, isDirectory: true).appendingPathComponent(shown.label, isDirectory: true)
            return plan([.openURL(url: url.absoluteString, browser: nil)], "a folder in this window")
        }
        if let part = partOfPage(said, elements: elements, front: front) { return part }
        if let search = inApp(said, front: front) { return search }
        // "Ouvre internet": the browser they use.
        if said.matches("(?:ouvre|lance|mets|va sur|demarre)(?: moi)? (?:l )?(?:internet|le navigateur|mon navigateur|le web)"),
            let browser = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://www.example.com")!), let id = Bundle(url: browser)?.bundleIdentifier {
            return plan([.open(app: AppRef(bundleId: id, name: FileManager.default.displayName(atPath: browser.path).replacingOccurrences(of: ".app", with: "")))], "the browser")
        }
        if let whole = wholeTab(said, elements: elements, front: front) { return whole }
        if let media = media(said, elements: elements, front: front) { return media }
        if let keys = window(said, front: front) {
            var close = plan([.press(KeyCombo(machine: keys)!)], "window")
            // They asked for it; an unsaved document asks by itself.
            if keys == "cmd+w" { close.confirmation = isTerminalApp(front?.name) }
            return close
        }
        if front?.bundleId?.lowercased() != "com.apple.finder", let folder = folder(said) {
            return plan([.openURL(url: folder.absoluteString, browser: nil)], "folder")
        }
        if let plan = shown(said) ?? wanted(said) ?? named(said, on: elements) ?? here(said, elements: elements, front: front) ?? noted(said, elements: elements, front: front) { return plan }
        if let plan = siteFirst(said, front: front, elements: elements) ?? verbLast(said, elements: elements) { return plan }
        if let url = travel(said) { return plan([.openURL(url: front?.bundleId == "com.apple.Maps" ? Self.inPlans(url) : url, browser: nil)], "directions") }
        if let url = aboutSomeone(said, elements: elements, front: front) { return plan([.openURL(url: url, browser: nil)], "question for the web") }
        if let address = topicOnNamedSite(said, front: front) { return address }
        // "Qu'est-ce que Wikipédia dit sur Napoléon", "regarde sur Google comment …".
        if let hit = said.match("(?:qu est ce que|que) (\(KnownSite.spoken)) dit (?:sur|de|a propos de) (?:(?:le|la|les|l) )?(.+)")
            ?? said.match("(?:que|qu en) dit (\(KnownSite.spoken)) (?:sur|de|d|du|a propos de) (.+)")
            ?? said.match("(?:regarde|regarder|cherche|chercher|vois|voir|demande|demander|verifie|trouve|recherche)(?: moi)? (?:sur|a|dans) (\(KnownSite.spoken)) (?:(?:pour|si|s il y a) )?(.+)"),
            let site = hit[1].flatMap({ KnownSite.named(plain($0)) }), let query = hit[2] {
            return open(query, on: site, tab: .unsaid, front: front, inFront: KnownSite.inFront(front, elements: elements))
        }
        if let hit = said.match("(?:compare|comparer|regarde|cherche|trouve)(?: moi)? ((?:(?:le|les) )?(?:prix|tarifs?) (?:des|du|de la|de l|de|d) .+?)(?: (?:sur|chez) (.+))?"), let query = hit[1],
            let url = KnownSite.google.address(of: query + (hit[2].map { " " + $0 } ?? "")) {
            return plan([.openURL(url: url, browser: nil)], "web search")
        }
        if let (query, site) = searchOnNamedSite(said) {
            return open(query, on: site, tab: .unsaid, front: front, inFront: KnownSite.inFront(front, elements: elements))
        }
        if let query = said.match("(?:fais|faire|lance|lancer)(?: moi)? (?:une |la )?recherche (?:sur )?(?:google|internet|web|le web)(?: sur| de| pour)? (?:(?:le|la|les|l) )?(.+)")?[1],
            let url = KnownSite.google.address(of: query) {
            return plan([.openURL(url: url, browser: nil)], "web search")
        }
        // "Trouve des baskets sur Vinted": a site without a search address here.
        if let hit = said.match("(?:cherche|chercher|trouve|trouver|regarde)(?: moi)? (?:(?:des|un|une|les|le|la|l|du|de la) )?(.+) (?:sur|chez) (.+)"),
            let query = hit[1], !["ca", "cela", "ceci", "tout ca"].contains(plain(query)), let place = hit[2], French.siteAddress(place) != nil, let url = KnownSite.google.address(of: query + " " + place) {
            return plan([.openURL(url: url, browser: nil)], "web search")
        }
        if isWebBrowser(front?.bundleId), said.matches("(?:(?:ouvre|ouvrir|mets|cree|fais)(?: moi)? |besoin d |il (?:me )?faut )?(?:un )?(?:autre|nouvel) onglet|(?:j ai|j aurais) (?:bien )?besoin d un (?:autre|nouvel) onglet") {
            return plan([.press(KeyCombo(machine: "cmd+t")!)], "new tab")
        }
        // "Trouve-moi une vidéo pour réparer un robinet".
        if let about = said.match("(?:trouve|trouver|cherche|chercher|montre|mets)(?: moi)? (?:une|des) videos? (?:pour|de|d|sur|qui montre)(?: comment)? (.+)")?[1], !plain(about).contains(" sur ") {
            return open(about, on: .youtube, tab: .unsaid, front: front, inFront: KnownSite.inFront(front, elements: elements))
        }
        if let place = said.match("(?:direction|cap sur|go sur|on va sur|retour sur) (?:le site (?:de |du )?)?(.+)")?[1], let url = French.siteAddress(place) {
            return plan([.openURL(url: url, browser: nil)], "named site")
        }
        if let named = siteOf(said), let url = French.siteAddress(named) { return plan([.openURL(url: url, browser: nil)], "named site") }
        if let query = siteOf(said) ?? nearby(said), let url = KnownSite.google.address(of: query) {
            return plan([.openURL(url: url, browser: nil)], "web search")
        }
        if said.matches("(?:mets|jette|met|envoie|deplace)(?: moi)? (?:ca|(?:ce|cet|cette)(?: .+)?|(?:le|la) (?:fichier|dossier|document|selection|photo|image)) (?:a|dans|vers) la (?:poubelle|corbeille)|(?:jette|supprime) (?:ca|ce fichier|le fichier)"),
            front?.bundleId?.lowercased() == "com.apple.finder" {
            var plan = plan([.press(KeyCombo(machine: "cmd+delete")!)], "to the bin")
            plan.confirmation = true
            return plan
        }
        // The button asks for its own yes, being called "Supprimer".
        if said.matches("(?:mets|met|jette|envoie|deplace)(?: moi)? (?:ce|cet|cette|le|la) (?:mail|message|courriel|note|photo|e mail)(?: (?:a|dans|vers) la (?:poubelle|corbeille))?") {
            let bins = elements.filter { $0.enabled && $0.role == "AXButton" && ["supprimer", "corbeille", "mettre a la corbeille"].contains(plain($0.label)) }
            if bins.count == 1, let bin = bins.first { return plan([.click(element: bin, x: bin.center.x, y: bin.center.y)], "to the bin") }
        }
        if said.matches("(?:vide|vider)(?: moi)? (?:la )?(?:corbeille|poubelle)"), !elements.contains(where: { $0.role == "AXButton" && plain($0.label) == "vider la corbeille" }) {
            let empty = PlannedAction.press(KeyCombo(machine: "cmd+shift+delete")!)
            let isFinder = front?.bundleId?.lowercased() == "com.apple.finder"
            guard isFinder || AppIndex.shared.resolve("finder").singleApp != nil else { return nil }
            var plan = plan(isFinder ? [empty] : [.open(app: AppIndex.shared.resolve("finder").singleApp!), empty], "empty the bin")
            plan.confirmation = true
            return plan
        }
        if let query = asksTheWeb(said, front: front), let url = KnownSite.google.address(of: query) {
            return plan([.openURL(url: url, browser: nil)], "question for the web")
        }
        return nil
    }

    /// "Retrouve la note où j'avais mis le code de la porte", "crée un dossier
    /// qui s'appelle Vacances sur le bureau", "un rendez-vous chez le coiffeur
    /// vendredi à 15 h".
    /// A reminder, a note or an appointment, whatever words it holds.
    static func writesDown(_ request: String) -> Bool {
        if Tongue.current == .english, englishEntry(request) != nil { return true }
        let request = Plainly.said(request)
        return isReminder(request) || Said(request).matches("(?:note|marque)(?: moi)? .+|(?:fais|cree|ouvre|mets|ajoute|commence|ecris)(?: moi)? une (?:nouvelle |petite )?note .+|(?:mets|ajoute|cree|prends|note|planifie|bloque)(?: moi)? (?:un )?(?:rendez vous|rdv) .+")
    }

    static func asksToClose(_ request: String) -> Bool {
        if Tongue.current == .english { return Wording.whole("(?:close|shut)(?: down)? (?:it|this|that|(?:this|the|that) (?:tab|window|page))", Wording.bare(request)) != nil }
        return Said(Plainly.said(request)).matches("(?:ferme|fermer|fermez)(?: moi)? (?:ca|cet onglet|l onglet|la fenetre|cette fenetre|la page|cette page)")
    }

    /// "Non laisse tomber, j'achète rien": left to a model, the word that
    /// counts for it would be "achète".
    static func takesBack(_ request: String) -> Bool {
        if Tongue.current == .english, englishTakesBack(request) { return true }
        let said = French.plain(request).joined(separator: " ")
        let no = "(?:non|nan|attends|finalement|surtout pas|laisse(?: tomber| ca)?|annule(?: tout)?|merci|en fait|bon|ah|oh|stop|c est bon|oublie(?: ca)?)"
        let not = "(?:(?:j|je|on|tu|n|ne|l|le|la|les|lui|m|me|s) )*(?:achete|commande|appelle|envoie|envoies|eteins|eteint|redemarre|supprime|efface|vide|paie|valide|deconnecte|ferme|lance|fais|touche)s? (?:pas|rien|plus rien)(?: du tout| pour l instant)?"
        func fits(_ pattern: String) -> Bool { said.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }
        return fits("(?:\(no) )*\(not)(?: \(no))*") || fits("(?:\(no) )+\(no)") && said.range(of: "\\b(?:non|nan|laisse|surtout pas|oublie)\\b", options: .regularExpression) != nil || fits("laisse tomber|surtout pas|oublie(?: ca)?|non merci")
    }

    static func isAppointment(_ request: String) -> Bool {
        if Tongue.current == .english { return englishEntry(request)?.kind == .event }
        return Said(request).matches("(?:mets|ajoute|cree|prends|note|planifie|bloque)(?: moi)? (?:un )?(?:rendez vous|rdv) .+")
    }

    public static func isReminder(_ request: String) -> Bool {
        if Tongue.current == .english { return englishEntry(request)?.kind == .reminder }
        return Said(request).matches("(?:rappelle moi|rappelez moi|fais moi penser|mets moi un rappel|mets un rappel|ajoute un rappel|cree un rappel) (?:de |d |a |pour ).+")
    }

    public static func namesFolder(_ request: String) -> Bool { Tongue.current == .english ? englishFolderName(Wording.bare(request)) != nil : folderNamedAfter(Said(request)) != nil }

    static func folderNamedAfter(_ said: Said) -> [String?]? {
        said.match("(?:cree|creer|fais|ajoute|mets)(?: moi)? (?:un )?(?:nouveau |autre )?dossier(?: (?:sur|dans) (?:le |mes |mon |les )?(?:bureau|documents|telechargements))? (?:et )?(?:appelle le|tu l appelles|nomme le|que tu appelles|avec le nom) (.+)")
    }

    private static func inApp(_ said: Said, front: FrontAppInfo?) -> InstantPlan? {
        // Browsers alone: elsewhere "aux favoris" is a menu of the app.
        if said.matches("(?:ajoute|ajouter|mets|met|mettre|enregistre|garde|sauvegarde)(?: moi)? (?:cette page|la page|ce site|le site|cet article)(?: web)? (?:(?:a|dans|en|aux)(?: mes| les)? )?(?:favoris?|marque pages?|signets?)") {
            return plan([.press(KeyCombo(machine: "cmd+d")!)], "bookmark")
        }
        func opened(_ name: String, _ steps: [PlannedAction], _ note: String) -> InstantPlan? {
            AppIndex.shared.resolve(name).singleApp.map { plan([.open(app: $0)] + steps, note) }
        }
        let finds = "(?:retrouve|retrouver|trouve|trouver|cherche|chercher|recherche)(?: moi)?"
        for (thing, app, keys) in [("(?:la |ma |une |mes |les )?notes?", "notes", "cmd+opt+f"), ("(?:le |un |mon |mes |les )?(?:mails?|e mails?|courriels?)", "mail", "cmd+opt+f"), ("(?:la |les |mes |une |des )?photos?", "photos", "cmd+f")] {
            guard let hit = said.match("\(finds) \(thing) (?:(?:ou|dans laquelle|dans lequel) (?:j ai|j avais|on a|il y a|y a)(?: (?:mis|ecrit|note|marque|parle))?|qui parlent?|avec|sur|a propos|de|du|d|des)(?: de| du| d)? ?(?:(?:le|la|les|l) )?(.+)"), let query = hit[1],
                !French.plain(query).contains(where: { ["internet", "google", "web", "unsplash", "pinterest"].contains($0) }) else { continue }
            // "Trouve des photos de chatons" are not one's own.
            if app == "photos", said.matches("\(finds) (?:des|une) .*") { continue }
            return opened(app, [.press(KeyCombo(machine: keys)!), .type(text: query, into: nil)], "search in \(app)")
        }
        // "… un nouveau dossier sur le bureau, appelle-le vacances".
        let named = folderNamedAfter(said).map { [$0[0], $0[1], plain(said.text).contains("telechargements") ? "telechargements" : plain(said.text).contains("documents") ? "documents" : "bureau"] }
        if let hit = named ?? said.match("(?:cree|creer|fais|ajoute|mets)(?: moi)? (?:un )?(?:nouveau |autre )?dossier (?:(?:qui s appelle|nomme|appele|intitule|du nom de) )?(.+?)(?: (?:sur|dans) (?:le |mes |mon |les )?(bureau|documents|telechargements))?"), let name = hit[1],
            !["ici", "la", "dans", "sur", "partage", "vide", "intelligent"].contains(French.plain(name).first ?? "") {
            let place = plain(hit[2] ?? "bureau").contains("doc") ? "Documents" : plain(hit[2] ?? "bureau").contains("tele") ? "Downloads" : "Desktop"
            let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(place, isDirectory: true).absoluteString
            // In the folder that is open, unless another one is named.
            let isHere = front?.bundleId?.lowercased() == "com.apple.finder" && !French.plain(said.text).contains { ["bureau", "documents", "telechargements"].contains($0) }
            return plan((isHere ? [] : [.openURL(url: folder, browser: nil)]) + [.press(KeyCombo(machine: "cmd+shift+n")!), .type(text: name.prefix(1).uppercased() + name.dropFirst(), into: nil), .press(KeyCombo(machine: "return")!)], "a new folder")
        }
        let day = "(?:lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche|demain|aujourd hui|ce soir|apres demain|le [0-9]+|le premier)"
        if let hit = said.match("(?:mets|met|ajoute|cree|prends|note|planifie|programme|bloque)(?: moi)?(?: dans (?:mon |le )?(?:calendrier|agenda))? (?:(?:un |une )?(?:rendez vous|rdv|evenement|reunion|dejeuner|diner) .*\(day).*)(?: (?:dans|a) (?:mon |le )?(?:calendrier|agenda))?"), hit[0] != nil,
            let text = said.match("\\S+(?: moi)?(?: dans (?:mon |le )?(?:calendrier|agenda))? (?:un |une )?(.+?)(?: (?:dans|a) (?:mon |le )?(?:calendrier|agenda))?")?[1] {
            // The Calendar reads the day and the hour in it.
            return opened("calendar", [.press(KeyCombo(machine: "cmd+n")!), .type(text: text.prefix(1).uppercased() + text.dropFirst(), into: nil), .press(KeyCombo(machine: "return")!)], "a new event")
        }
        return nil
    }

    /// The same directions in Plans, when it is the app in front.
    static func inPlans(_ google: String) -> String {
        let ways = ["driving": "d", "walking": "w", "transit": "r", "bicycling": "c"]
        let items = URLComponents(string: google)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        var address = URLComponents(string: "maps://")!
        address.queryItems = [URLQueryItem(name: "daddr", value: value("destination"))]
        if let from = value("origin") { address.queryItems!.append(URLQueryItem(name: "saddr", value: from)) }
        if let way = value("travelmode").flatMap({ ways[$0] }) { address.queryItems!.append(URLQueryItem(name: "dirflg", value: way)) }
        return address.url?.absoluteString ?? google
    }

    private static func cookies(_ said: Said, _ elements: [Element]) -> InstantPlan? {
        // "Refuse les cookies": whatever their button is called.
        if let verb = said.match("(refuse|refuser|rejette|rejeter|vire|enleve|ferme|accepte|accepter|autorise)(?: moi)? (?:tous )?(?:les |le |la |l )?(?:(?:bandeau|banniere|message|fenetre)(?: des?| sur les)? )?cookies")?[1] {
            let names = plain(verb).hasPrefix("accept") || plain(verb) == "autorise"
                ? ["tout accepter", "accepter tout", "accepter et fermer", "accepter les cookies", "tout autoriser", "accepter", "j accepte tout", "j accepte"]
                : Self.refusals
            if let hit = consent(names, elements) { return plan([.click(element: hit, x: hit.center.x, y: hit.center.y)], "cookies") }
            return plan([.answer(text: "Je ne vois pas de bandeau de cookies à l’écran.")], "cookies")
        }
        return nil
    }

    private static let refusals = ["tout refuser", "refuser tout", "continuer sans accepter", "refuser les cookies", "je n accepte rien", "refuser", "rejeter tout", "tout rejeter", "je refuse", "ne pas accepter et fermer", "cookies requis uniquement", "cookies necessaires uniquement", "uniquement les cookies necessaires", "accepter uniquement les cookies necessaires", "accepter uniquement les cookies essentiels", "refuser et fermer", "refuser les cookies optionnels", "refuser les cookies non essentiels", "refuser tous les cookies"]

    /// The label of a button that refuses them.
    static func refusesCookies(_ label: String) -> Bool {
        consent(refusals + englishRefusals, [Element(id: "", role: "AXButton", label: label, x: 0, y: 0, width: 1, height: 1, enabled: true)]) != nil
    }

    /// "Je n'accepte rien: Refuser notre traitement des données et fermer".
    static func consent(_ names: [String], _ elements: [Element]) -> Element? {
        /// Decathlon's says it twice: "Continuer sans accepter Continuer sans accepter".
        func once(_ text: String) -> String {
            let words = text.split(separator: " "), half = words.count / 2
            return words.count > 1 && words.count % 2 == 0 && words[..<half] == words[half...] ? words[..<half].joined(separator: " ") : text
        }
        let buttons = elements.filter { $0.enabled && ["AXButton", "AXLink"].contains($0.role) }.map { ($0, once(plain($0.label)), plain($0.label.components(separatedBy: ":")[0])) }
        for name in names {
            let hits = buttons.filter { $0.1 == name || $0.2 == name }
            if hits.count == 1 { return hits[0].0 }
        }
        return nil
    }

    /// The page is behind a cookie banner that can be refused.
    static func hidesPage(_ elements: [Element]) -> Bool {
        if consent(englishRefusals, elements) != nil, elements.contains(where: { Wording.has("\\b(?:cookies?|consent)\\b", $0.label) }), Tongue.current == .english { return true }
        return consent(refusals, elements) != nil && elements.contains { ["accepte", "accepter", "consentement", "consentements", "cookies"].contains(where: plain($0.label).split(separator: " ").map(String.init).contains) }
    }

    /// Plans in front: places, zoom and the view from the sky.
    private static func inMaps(_ said: Said, front: FrontAppInfo?) -> InstantPlan? {
        guard front?.bundleId == "com.apple.Maps" else { return nil }
        func press(_ keys: String, _ times: Int = 1) -> InstantPlan { plan(Array(repeating: .press(KeyCombo(machine: keys)!), count: times), "in Plans") }
        if said.matches("(?:zoome|zoomer|rapproche|rapproche toi|agrandis|grossis)(?: .*)?") { return press("cmd+=", 2) }
        if said.matches("(?:dezoome|dezoomer|eloigne|eloigne toi|recule|retrecis)(?: .*)?") { return press("cmd+-", 2) }
        if said.matches(".*(?:satellite|vue du ciel|vraies photos|vue aerienne)(?: .*)?") { return press("cmd+4") }
        if said.matches("(?:remets|remet|reviens a|mets|affiche|retourne a) (?:la |sur la )?(?:carte|vue|plan)(?: (?:normale?|classique|simple|d avant))+") { return press("cmd+1") }
        guard let place = said.match("(?:montre|montrer|cherche|chercher|trouve|trouver|affiche|va|emmene|amene|dis)(?: moi)? (?:(?:ou (?:c est|se trouve|est|se situe)|a|au|aux|en|sur) )?(?:(?:une|un|la|le|les|des) )?(.+)")?[1] ?? said.match("(?:ou (?:est|c est|se trouve)|c est ou) (.+)")?[1],
            !plain(place).contains(where: { !$0.isLetter && !$0.isNumber && $0 != " " }),
            KnownSite.allCases.allSatisfy({ !$0.names.contains(plain(place)) }),
            Set(French.plain(place)).isDisjoint(with: ["internet", "bas", "machin", "truc", "avis", "photos", "horaires", "premier", "premiere", "itineraire", "trajet", "carte", "vue", "bouton", "ca", "position", "favoris", "guides"]) else { return nil }
        var address = URLComponents(string: "maps://")!
        let named = place.replacingOccurrences(of: "\\s+(?:dans le coin|pr[èe]s d['’ ]ici|par ici|pas loin|[àa] c[ôo]t[ée]|autour)$", with: "", options: [.regularExpression, .caseInsensitive])
        address.queryItems = [URLQueryItem(name: "q", value: named)]
        return address.url.map { plan([.openURL(url: $0.absoluteString, browser: nil)], "a place") }
    }

    /// Météo in front: "regarde pour Marseille" is a place to add to it.
    private static func inWeather(_ said: Said, front: FrontAppInfo?) -> InstantPlan? {
        guard front?.bundleId == "com.apple.weather",
            let place = (said.match("(?:et )?(?:regarde|cherche|montre|affiche|mets|va|fais voir|quel temps fait il)(?: moi)?(?: la meteo| le temps)? (?:pour|a|de|du|en|au|sur) (.+)") ?? said.match("(?:et )?(?:pour|a) (.+)"))?[1],
            place.first?.isUppercase == true, French.split(place).count <= 4 else { return nil }
        return plan([.press(KeyCombo(machine: "cmd+f")!), .type(text: place, into: nil), .press(KeyCombo(machine: "return")!)], "a place in Météo")
    }

    /// Calendrier in front: its views, by the names people give them.
    private static func inCalendar(_ said: Said, front: FrontAppInfo?) -> InstantPlan? {
        if said.matches("(?:mets|ajoute|cree|note|planifie|prends)(?: moi)? (?:un |une )?(?:rendez vous|rdv|evenement|reunion)") { return plan([.ask(question: "Quel rendez-vous, et quand ? Par exemple : « dentiste mardi à 15 h ».")], "an appointment without a day") }
        if said.matches("(?:rappelle|rappelez) moi (?:le|la|ce|un|mon) (?:truc|chose|machin|rappel)|(?:mets|ajoute|cree)(?: moi)? un rappel") { return plan([.ask(question: "Te rappeler quoi, et quand ? Par exemple : « sortir les poubelles demain à 9 h ».")], "a reminder of nothing") }
        // The hour was wrong: the event just made goes, another takes its place.
        if let whole = said.match("remplace par (.+)")?[1] {
            if isReminder(whole) { return plan([.ask(question: "Je ne sais pas encore changer l'heure d'un rappel. Clique sur le petit « i » à droite du rappel, puis change l'heure.")], "a reminder already made") }
            guard front?.bundleId == "com.apple.iCal", isAppointment(whole), var made = instant(whole, elements: [], front: front) else { return nil }
            made.steps.removeAll { if case .open = $0 { true } else { false } }
            made.steps.insert(.press(KeyCombo(machine: "cmd+z")!), at: 0)
            return made
        }
        guard front?.bundleId == "com.apple.iCal" else { return nil }
        // "Ajoute anniversaire de Paul le douze mars, toute la journée".
        if let text = said.match("(?:mets|ajoute|cree|note|planifie)(?: moi)? (?:un |une |l )?(.+ (?:le [0-9a-z]+ (?:janvier|fevrier|mars|avril|mai|juin|juillet|aout|septembre|octobre|novembre|decembre)|lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche|demain)(?: .*)?)")?[1] {
            var line = Plainly.hours(text).replacingOccurrences(of: ",? *toute la journée", with: "", options: [.regularExpression, .caseInsensitive])
            // It reads "12 mars", not "douze mars".
            if let day = line.range(of: "(?<=\\ble )\\p{L}+(?:-\\p{L}+)*(?= (?:janvier|février|mars|avril|mai|juin|juillet|août|septembre|octobre|novembre|décembre)\\b)", options: [.regularExpression, .caseInsensitive]) {
                line.replaceSubrange(day, with: line[day].lowercased() == "premier" ? "1" : SpokenNumber.digits(in: " \(line[day]) ").trimmingCharacters(in: .whitespaces))
            }
            return plan([.press(KeyCombo(machine: "cmd+n")!), .type(text: line.prefix(1).uppercased() + line.dropFirst(), into: nil), .press(KeyCombo(machine: "return")!)], "a new event")
        }
        let said = Said(said.text.replacingOccurrences(of: "^(?:ah |et )?non,? ", with: "", options: [.regularExpression, .caseInsensitive]))
        func press(_ keys: String) -> InstantPlan { plan([.press(KeyCombo(machine: keys)!)], "in the calendar") }
        let see = "(?:(?:on peut|tu peux|je veux|je peux|je voudrais|affiche|montre|mets|passe|va|voir|regarde|fais voir|reviens)(?: moi)? )*(?:(?:voir|afficher|montrer) )?(?:a |en |sur |par )?(?:toute? )?(?:la |le |l )?(?:vue )?(?:de la |du |de l |par |a la |au )?"
        for (name, key) in [("jour|journee", "1"), ("semaine", "2"), ("mois", "3"), ("annee", "4")] where said.matches("\(see)(?:\(name))(?: entiere?| en entier| complete?| plutot)*") { return press("cmd+" + key) }
        if said.matches("(?:reviens|retourne|va|remets|montre)(?: moi)?(?: a| sur)? (?:aujourd hui|la date du jour|maintenant)|aujourd hui") { return press("cmd+t") }
        if said.matches("(?:va |passe |montre |avance )?(?:moi )?(?:a |au |a la |la |le |d )?(?:un |une )?(?:mois|semaine|jour|annee) (?:d apres|suivante?|prochaine?)|(?:le|la) suivante?") { return press("cmd+right") }
        if said.matches("(?:va |passe |montre |reviens |recule )?(?:moi )?(?:a |au |a la |la |le |d )?(?:un |une )?(?:mois|semaine|jour|annee) (?:d avant|precedente?|derniere?|passee?)|(?:le|la) precedente?") { return press("cmd+left") }
        return nil
    }

    /// Musique in front: a name after "mets" or "cherche" is something to hear.
    private static func inMusic(_ said: Said, front: FrontAppInfo?) -> InstantPlan? {
        guard front?.bundleId == "com.apple.Music" else { return nil }
        func press(_ key: String) -> InstantPlan { plan([.press(KeyCombo(modifiers: [], key: key))], "media key") }
        if said.matches("(?:mets|met|lance|joue)(?: moi)?(?: un peu)?(?: de)?(?: la)? (?:musique|son)(?: en route| en marche)?|(?:remets|relance|reprends|play|lecture)(?: la musique| le son)?") { return press("playpause") }
        if said.matches("(?:coupe|arrete|stop|pause|stoppe)(?: tout| ca| la musique| le son)*") { return press("playpause") }
        if said.matches("(?:(?:j aime pas|je n aime pas|bof) )?(?:passe |mets |va )?(?:a )?(?:la |le )?(?:(?:chanson |morceau |titre )?(?:suivante?|prochaine?|d apres))|(?:j aime pas|change|zappe)(?: celle la| ca)?") { return press("nexttrack") }
        if said.matches("(?:remets|remet|reviens a|mets|retourne a) (?:la |le )?(?:celle|celui|chanson|morceau|precedente?)(?: (?:d avant|precedente?))?") { return press("previoustrack") }
        guard let what = said.match("(?:mets|met|cherche|chercher|joue|lance|trouve|ecouter|passe)(?: moi)? (?:(?:du|de la|de l|des|la chanson|le morceau|l album|de) )?(.+)")?[1],
            Set(French.plain(what)).isDisjoint(with: ["volume", "son", "fort", "pause", "playlist", "liste", "file", "paroles", "aleatoire", "boucle", "favoris", "fenetre", "bibliotheque", "ecran", "mode",
                // Asked for with Musique in front, and no music.
                "titres", "desordre", "reglages", "mac", "ordinateur", "hotel", "restaurant", "chez", "cher", "video", "videos", "photo", "photos", "film", "recette", "recettes", "application", "appli", "onglet", "site", "internet", "google", "youtube", "wikipedia", "itineraire", "meteo", "billet", "billets", "train", "vol", "minuteur"]) else { return nil }
        var address = URLComponents(string: "music://music.apple.com/fr/search")!
        address.queryItems = [URLQueryItem(name: "term", value: what)]
        return address.url.map { plan([.openURL(url: $0.absoluteString, browser: nil)], "music to find") }
    }

    /// "Va à la partie sur l'alimentation", "descends à la préparation": its
    /// link in the contents, else the browser's own search in the page.
    private static func partOfPage(_ said: Said, elements: [Element], front: FrontAppInfo?) -> InstantPlan? {
        guard isWebBrowser(front?.bundleId) else { return nil }
        let goes = "(?:va|vas|descends|remonte|saute|emmene|amene|passe)(?: moi)?(?: directement| tout de suite)?"
        guard let name = (said.match("\(goes) (?:a|dans|jusqu a|vers|sur) (?:la |l |une )?(?:partie|section|chapitre|passage|paragraphe)(?: (?:sur|qui parle|a propos|de|du|des|d))*(?: (?:le|la|les|l|de|du|des|d))* (.+)")
            ?? said.match("(?:descends|remonte|saute)(?: directement)? (?:jusqu )?(?:a la|a l|au|aux) (.+)"))?[1] else { return nil }
        let wanted = plain(name)
        guard wanted.range(of: "^(?:fin|bas|haut|fond|debut|milieu|suite|page|dessus|dessous|maximum|max|champ|onglet|fenetre|suivante?|prochaine?)\\b", options: .regularExpression) == nil else { return nil }
        // Only its link in the contents: "Climat de l'Isère" is another page.
        let links = elements.filter { $0.role == "AXLink" && $0.enabled && plain($0.label).replacingOccurrences(of: "^[0-9. ]+", with: "", options: .regularExpression) == wanted && $0.place == .navigation }
        if let link = links.first { return plan([.click(element: link, x: link.center.x, y: link.center.y)], "part of the page") }
        return plan([.openURL(url: MacControl.heading(name).address, browser: nil)], "part of the page")
    }

    static func plan(_ steps: [PlannedAction], _ note: String) -> InstantPlan {
        InstantPlan(steps: steps, continues: false, note: note)
    }

    // MARK: Wishes

    /// "Il me faudrait le calendrier", "balance Deezer", "amène-moi sur
    /// Marmiton": an app or a site by its name.
    private static func shown(_ said: Said) -> InstantPlan? {
        guard let hit = said.match(
            "(?:il me (?:faut|faudrait)|avoir|sortir|sors|balance|balancer|amene|emmene|ramene|conduis|fais voir|file|fonce|envoie moi|colle|dirige)(?: moi| nous)?(?: directement)?(?: (sur|dans|a|vers|chez))? "
                + "(?:(?:le|la|les|l|mon|ma|mes) )?(?:(?:appli|application|site)(?: de| du)? )?(.+?)(?: (?:sous les yeux|a l ecran|devant moi|devant les yeux|sur l ecran|ouvert|ouverte|ouverts))?"
        ), let name = hit[2], French.split(name).count <= 3 else { return nil }
        if let app = AppIndex.shared.named(name) ?? AppIndex.shared.resolve(French.appName(name)).singleApp { return plan([.open(app: app)], "app by its name") }
        return French.siteAddress(name).map { plan([.openURL(url: $0, browser: nil)], "named site") }
    }

    /// "J'ai envie d'écouter du Goldman".
    private static func wanted(_ said: Said) -> InstantPlan? {
        guard let what = said.match("(?:(?:j ai|j aurais) (?:bien |trop )?envie d(?: e)? )?(?:ecouter|mater|regarder) (?:(?:du|de la|de l|des|un peu de|un|une|le|la|l) )?(.+?)(?: le site| l appli)?")?[1],
            French.split(what).count <= 6, !said.matches(".*(?:ca|cette|ce|cet|celle|celui|musique|video|page|ecran)(?: .*)?"),
            AppIndex.shared.named(what) == nil,
            let url = French.siteAddress(what) ?? KnownSite.youtube.address(of: what) else { return nil }
        return plan([.openURL(url: url, browser: nil)], "to listen or watch")
    }

    /// "Mets la vidéo de la brioche", "l'article sur le renard à l'école": the
    /// one link whose title has all the words that matter.
    private static func named(_ said: Said, on elements: [Element]) -> InstantPlan? {
        guard let about = said.match(
            "(?:\(goes)|lis|lire|joue|regarde|clique|cliquer|choisis|prends)?(?: moi)?(?: sur)? ?(?:la |le |l |les )(?:videos?|articles?|recettes?|reportages?|interviews?|histoires?|infos?|sujet|mails?|messages?|courriels?|notes?|fichiers?|documents?|photos?|conversations?|discussions?|fil) (?:qui parle de|a propos de|de chez|de la|de l|du|des|de|d|sur|avec|chez)(?: (?:la|le|les|l))? (.+)"
        )?[1] else { return nil }
        return titled(about, on: elements)
    }

    static func titled(_ about: String, on elements: [Element]) -> InstantPlan? {
        let small: Set<String> = ["a", "au", "aux", "en", "dans", "sur", "pour", "avec", "chez", "et", "ou", "qui", "que", "est", "s", "se", "sont"]
        func words(_ text: String) -> [String] { French.plain(text).filter { !French.determiners.contains($0) && !small.contains($0) && $0.count > 1 } }
        let wanted = words(about)
        guard !wanted.isEmpty, wanted.joined().count > 3 else { return nil }
        func has(_ label: [String], _ word: String) -> Bool {
            label.contains { $0 == word || word.count > 4 && $0.count > 4 && ($0.hasPrefix(word.dropLast()) || word.hasPrefix($0.dropLast()) || word.count >= 8 && editDistance($0, word) <= 2) }
        }
        let hits = elements.filter { element in
            guard element.enabled, element.menu == nil, ["AXLink", "AXCell", "AXRow", "AXButton", "AXStaticText"].contains(element.role) else { return false }
            let label = words(element.label)
            return (label.count > wanted.count || wanted.count > 1 && label.count == wanted.count) && wanted.allSatisfy { has(label, $0) }
        }
        // The link before the text in it, and a short title before what quotes it.
        let links = hits.filter { $0.role != "AXStaticText" }
        let titles = (links.isEmpty ? hits : links).sorted { ($0.label.count, $0.y) < ($1.label.count, $1.y) }
        guard let first = titles.first, titles.allSatisfy({ $0.label.contains(first.label) || first.holds($0) || $0.holds(first) }) else { return nil }
        return plan([.click(element: first, x: first.center.x, y: first.center.y)], "the one title about it")
    }

    /// "Twitch, tu peux y aller ?", "sur Cdiscount, une télé pas trop grande",
    /// "Wikipédia, page du Mont-Saint-Michel", and the place last: "des
    /// exemples de discours, sur internet".
    private static func siteFirst(_ said: Said, front: FrontAppInfo?, elements: [Element]) -> InstantPlan? {
        var words = said.words
        let isOn = ["sur", "dans"].contains(words.first?.plain ?? "")
        if isOn { words.removeFirst() }
        if let first = words.first?.plain, French.infinitive(first) == nil || first == "marche" {
            for count in stride(from: min(3, words.count - 1), through: 1, by: -1) {
                let name = words[..<(words.startIndex + count)].map(\.plain).joined(separator: " ")
                guard let site = French.siteAddress(name), let from = words.dropFirst(count).first, let to = words.last else { continue }
                let rest = String(said.text[from.range.lowerBound..<to.range.upperBound])
                let asked = Said(rest)
                // "Maps, là, en haut" is on this screen.
                if asked.matches("(?:la |juste )?(?:en|a|au|la)(?: (?:haut|bas|droite|gauche|milieu|dessus|dessous))?(?: .*)?") { return nil }
                if asked.matches("(?:vite|direct|vas y|allez|go|(?:tu peux |on peut |on )?(?:y aller|y va|l ouvrir|me l ouvrir)|ouvre(?: le| la| moi ca)?|va dessus|lance le)(?: .+)?") {
                    return plan([.openURL(url: site, browser: nil)], "named site")
                }
                guard let query = asked.match("(?:(?:la )?page (?:de la|de l|du|des|de|d) |cherche(?: moi)? |(?:je veux|il me faut) )?(?:(?:un|une|des|du|de la|le|la|les|l) )?(.+)")?[1],
                    asked.plain.split(separator: " ").first.map({ ["est", "a", "au", "en", "ne", "marche", "c", "s", "et", "ou", "qui", "que", "dit"].contains($0) }) == false else { return nil }
                // Its own search when that is known, else Google with its name.
                let known = KnownSite.allCases.first { $0 != .google && French.siteAddress($0.rawValue) == site }
                if let known { return open(query, on: known, tab: .unsaid, front: front, inFront: KnownSite.inFront(front, elements: elements)) }
                return KnownSite.google.address(of: query + " " + name).map { plan([.openURL(url: $0, browser: nil)], "web search") }
            }
        }
        guard let first = said.words.first?.plain, !isOn, ["un", "une", "des", "du", "le", "la", "les", "l"].contains(first),
            !["onglet", "page", "bouton", "site", "lien", "menu", "photo"].contains(said.words.dropFirst().first?.plain ?? ""),
            let hit = said.match("(?:(?:un|une|des|du|de la|le|la|les|l) )(.+) sur (\(KnownSite.spoken))"), let query = hit[1],
            let site = hit[2].flatMap({ KnownSite.named(plain($0)) }) else { return nil }
        return open(query, on: site, tab: .unsaid, front: front, inFront: KnownSite.inFront(front, elements: elements))
    }

    /// "Le numéro du centre antipoison, trouve-le-moi", "les erreurs avec le
    /// levain, mets celle-là".
    private static func verbLast(_ said: Said, elements: [Element]) -> InstantPlan? {
        if let thing = said.match("(.+?) (?:(?:mets|lance|ouvre|joue|montre|clique|choisis|prends|affiche)(?: moi)? (?:celle la|celui la|celle ci|celui ci|dessus|le|la|les))(?: moi)?")?[1],
            French.infinitive(French.plain(thing).first ?? "") == nil {
            let about = Said(thing).match("(?:(?:le|la|les|l) )?(?:(?:video|article|recette|mail|message|note|lien)s? (?:de la|de l|du|des|de|d|sur) )?(.+)")?[1] ?? thing
            return titled(about, on: elements)
        }
        guard let thing = said.match("(.+?) (?:(?:trouve|cherche|recherche)(?: (?:le|la|les|ca|moi))+|(?:tu peux|tu pourrais|on peut|il faut)(?: me)?(?: le| la| les| l)? (?:chercher|trouver)(?: ca)?|tu (?:me )?(?:cherches|trouves)(?: ca)?)")?[1],
            French.plain(thing).count > 1, let url = KnownSite.google.address(of: thing) else { return nil }
        return plan([.openURL(url: url, browser: nil)], "web search")
    }

    private static let notesApp = "com.apple.notes", remindersApp = "com.apple.reminders"

    /// Said without naming the button or the field: "fais suivre à Marco",
    /// "mon code postal c'est 69003", "la suite de la recette".
    private static func here(_ said: Said, elements: [Element], front: FrontAppInfo?) -> InstantPlan? {
        let usable = elements.filter { $0.enabled && !$0.label.isEmpty }
        func click(_ element: Element, _ note: String) -> InstantPlan {
            plan([.click(element: element, x: element.center.x, y: element.center.y)], note)
        }
        if said.matches("(?:transfere|transferer|(?:fais|faire|faites)(?: le| la| les| moi)?(?: ca| cela)? suivre)(?: le| la| les)?(?: (?:ce|cet|cette|le|la) (?:mail|message|courriel|e mail|email))?(?: (?:a|au|aux|chez) .+)?") {
            let buttons = usable.filter { $0.role != "AXStaticText" && ["transferer", "faire suivre", "transferer le message", "forward"].contains(plain($0.label)) }
            if buttons.count == 1 { return click(buttons[0], "forwards this message") }
        }
        // A value said with the name of its field.
        if let hit = said.match("(?:mon |ma |mes |le |la |l )(.+?) (?:c est|est|ce sera|sera) (?:le |la )?(.+)"), let name = hit[1], let value = hit[2] {
            let wanted = plain(name)
            let fields = usable.filter { ["AXTextField", "AXTextArea", "AXComboBox"].contains($0.role) && !isAddressBar($0.label) }
            let same = fields.filter { plain($0.label) == wanted }
            let found = same.isEmpty ? fields.filter { plain($0.label).hasPrefix(wanted + " ") } : same
            if found.count == 1 { return plan([.type(text: value, into: found[0])], "the field \(found[0].label)") }
        }
        // "Mets « bonjour tout le monde »": the marks say it is text.
        let raw = said.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let quoted = raw.range(of: "^(?:mets|met|marque|ajoute|note|rajoute)(?:[- ]moi)?\\s*[«\u{201C}\"]\\s*(?=.*[»\u{201D}\"]$)", options: [.regularExpression, .caseInsensitive]) {
            let text = raw[quoted.upperBound...].dropLast().trimmingCharacters(in: .whitespaces)
            let pages = usable.filter { $0.role == "AXTextArea" }
            if !text.isEmpty { return plan([.type(text: text, into: pages.count == 1 ? pages[0] : nil)], "the words between the marks") }
        }
        // "Les poubelles, c'est fait": the box of that reminder, never the list
        // of those that are done.
        if front?.bundleId?.lowercased() == remindersApp, let hit = said.match("(?:(?:le |la |les |l |mon |ma |mes )?(.+?) (?:c est|est|sont) (?:fait|faite|faits|faites|regle|reglee|bon)|j ai (?:fini|termine|fait) (?:le |la |les |l |mon |ma |mes )?(.+))"), let name = hit[1] ?? hit[2] {
            let wanted = plain(name).split(separator: " ").filter { $0.count > 2 }
            let boxes = usable.filter { box in box.role == "AXCheckBox" && !wanted.isEmpty && wanted.allSatisfy { plain(box.label).split(separator: " ").contains($0) } }
            if boxes.count == 1 { return click(boxes[0], "this reminder is done") }
        }
        // The next box of a form, whatever its name.
        if let hit = said.match("(?:(?:passe|va|saute|avance)(?: moi)? (?:au|a la|sur le|sur la) )?(?:champ|case|zone) (suivante?|d apres|precedente?|d avant)") {
            return plan([.press(KeyCombo(machine: plain(hit[1] ?? "").hasPrefix("s") || plain(hit[1] ?? "") == "d apres" ? "tab" : "shift+tab")!)], "the next field")
        }
        if front?.bundleId?.lowercased() == "com.apple.finder", said.matches("(?:(?:cree|creer|fais|ajoute|mets|il me faut|je veux)(?: moi)? )?(?:un )?(?:nouveau |autre )?dossier(?: vide)?(?: (?:ici|la|la dedans|dans ce dossier))?"), said.text.count > 9, !said.matches("dossier(?: vide)?") {
            return plan([.press(KeyCombo(machine: "cmd+shift+n")!)], "a new folder here")
        }
        // The two ends of a page. A song has a start too: only where one reads.
        if isWebBrowser(front?.bundleId) || ["com.apple.preview", "com.apple.iwork.pages", "com.apple.textedit"].contains(front?.bundleId?.lowercased() ?? ""),
            let hit = said.match("(?:reviens|retourne|remonte|va|ramene moi|redescends|descends)(?: tout)? (?:au|a la) (?:tout |toute )?(debut|fin)(?: (?:de |du |de l |des )(?:la )?(?:page|article|texte|document|histoire|recette))?"), let end = hit[1].map(plain) {
            return plan([.press(KeyCombo(machine: end == "debut" ? "cmd+up" : "cmd+down")!)], "the \(end == "debut" ? "start" : "end") of the page")
        }
        // The rest of a page is further down, unless the page has a link to it.
        if isWebBrowser(front?.bundleId), said.matches("(?:(?:montre|affiche|fais voir|voir|donne|lis)(?: moi)? )?la suite(?: (?:de|du|des|d) .+)?"),
            !usable.contains(where: { ["AXLink", "AXButton"].contains($0.role) && ["suite", "lire la suite", "voir la suite", "page suivante"].contains(plain($0.label)) && !isToolbar($0, among: usable) }) {
            return plan([.scroll(direction: .down, amount: 1, at: nil)], "further down the page")
        }
        return nil
    }

    /// The browser's own "Page suivante" stands next to "Page précédente" or
    /// the address.
    static func isToolbar(_ element: Element, among all: [Element]) -> Bool {
        all.contains { (isAddressBar($0.label) || plain($0.label) == "page precedente") && abs($0.center.y - element.center.y) < 30 }
    }

    /// "Réponds ça marche", "note acheter du pain", "rappelle-moi d'appeler
    /// Paul". Written, never sent.
    private static func noted(_ said: Said, elements: [Element], front: FrontAppInfo?) -> InstantPlan? {
        let front = front?.bundleId?.lowercased()
        func new(_ text: String, in bundle: String, app name: String) -> InstantPlan? {
            let write: [PlannedAction] = [.press(KeyCombo(machine: "cmd+n")!), .type(text: text, into: nil)]
            if front == bundle { return plan(write, "a new line") }
            return AppIndex.shared.resolve(name).singleApp.map { plan([.open(app: $0)] + write, "a new line") }
        }
        if ["com.apple.mobilesms", "net.whatsapp.whatsapp", "com.tinyspeck.slackmacgap", "ru.keepcoder.telegram", "org.whispersystems.signal-desktop"].contains(front ?? ""),
            let text = said.match("(?:reponds|repond|repondre|reponds lui|dis lui|ecris lui|ecris leur|reponds leur|dis leur)(?: que| qu)? (.+)")?[1],
            !["a", "au", "aux", "sur", "dans"].contains(French.plain(text).first ?? "") {
            let fields = elements.filter { $0.enabled && ["AXTextArea", "AXTextField"].contains($0.role) && !plain($0.label).contains("recherch") }
            return plan([.type(text: text, into: fields.count == 1 ? fields[0] : nil)], "an answer, not sent")
        }
        if let text = said.match("(?:rappelle moi|rappelez moi|fais moi penser|mets moi un rappel|mets un rappel|ajoute un rappel|cree un rappel) (?:de |d |a |pour )(.+)")?[1] {
            // Rappels proposes the day and the hour it reads: Down and Return
            // take them, or nothing would ring. Then Return ends the line, and
            // Escape leaves the empty one that follows.
            let line = Plainly.dated(text)
            guard var made = new(line, in: remindersApp, app: "reminders") else { return nil }
            if line.range(of: "\\d:\\d{2}$", options: .regularExpression) != nil { made.steps += [.press(KeyCombo(machine: "down")!), .press(KeyCombo(machine: "return")!)] }
            made.steps += [.press(KeyCombo(machine: "return")!), .press(KeyCombo(machine: "escape")!)]
            return made
        }
        // "Écris dedans, bonjour, je serai en retard": in the message that is open.
        if let text = said.match("(?:ecris|ecrit|mets|marque|ajoute|tape)(?: lui)? (?:dedans|a l interieur|dans le (?:mail|message|corps)|dans le corps du (?:mail|message)) (?:que )?(.+)")?[1] {
            if let body = FieldTask.message(in: elements).body { return plan([.type(text: text.prefix(1).uppercased() + text.dropFirst(), into: body)], "in this message, not sent") }
            let pages = elements.filter { $0.enabled && $0.role == "AXTextArea" }
            if pages.count == 1 { return plan([.type(text: text.prefix(1).uppercased() + text.dropFirst(), into: pages[0])], "in this page") }
        }
        // "Fais-en une liste avec des cases à cocher": every line but the title.
        if front == notesApp, said.matches("(?:(?:fais|transforme|mets|passe)(?: en| la| le| les| ca| tout)?|ajoute)(?: en)? (?:une |des )?(?:liste )?(?:avec des |de |a |des )?(?:petites )?(?:cases? )?a cocher") {
            return plan(["cmd+up", "down", "shift+cmd+down", "shift+cmd+l"].map { .press(KeyCombo(machine: $0)!) }, "the lines of this note")
        }
        // "Fais une nouvelle note, liste des courses", "note quelque part, …".
        if let text = said.match("(?:fais|fait|cree|creer|ouvre|mets|ajoute|commence|ecris)(?: moi)? (?:une )(?:nouvelle |petite )?note (?:(?:qui s appelle|appelee|intitulee|nommee|avec|pour dire|disant|ou tu mets|ou tu ecris) )?(.+)")?[1] ?? said.match("(?:note|marque|ecris)(?: moi)? (?:ca )?(?:quelque part|dans un coin|dans mes notes|dans une note) (.+)")?[1],
            !["sur", "dans", "partagee", "vide", "vierge", "rapide", "a", "de"].contains(French.plain(text).first ?? "") {
            return new(text.prefix(1).uppercased() + text.dropFirst(), in: notesApp, app: "notes")
        }
        // "Ajoute du lait" to the note in front: a line of its own, at the end.
        if front == notesApp, let text = said.match("(?:et |ah et |ah )?(?:ajoute|rajoute|mets aussi|ajoute aussi)(?: moi)?(?: aussi)? (.+)")?[1] ?? said.match("(?:ah |oh |oui )?et ((?:du|de la|des|de l|un|une) .+?)(?: aussi)?")?[1],
            text.range(of: "\\b(?:note|dossier|tableau|photo|image|lien|titre|liste|pièce|dessin|tag|étiquette|case|cases)\\b", options: [.regularExpression, .caseInsensitive]) == nil,
            let page = elements.filter({ $0.enabled && $0.role == "AXTextArea" }).max(by: { $0.width * $0.height < $1.width * $1.height }) {
            let line = text.replacingOccurrences(of: "\\s*,?\\s*\\b(?:euh|heu|hum)\\b,?", with: "", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: " aussi$", with: "", options: .regularExpression)
            // "Du lait, des œufs et du pain" are three things to buy.
            let things = line.components(separatedBy: ", ").flatMap { $0.components(separatedBy: " et ") }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let lines = things.allSatisfy { ["du", "de", "des", "d", "un", "une", "l", "le", "la", "les", "deux", "trois"].contains(French.plain($0).first ?? "") } ? things : [line]
            return plan([.click(element: page, x: page.center.x, y: page.center.y), .press(KeyCombo(machine: "cmd+down")!)]
                + lines.flatMap { [.press(KeyCombo(machine: "return")!), .type(text: $0, into: nil)] }, "a line in this note")
        }
        guard let hit = said.match("(note|noter|marque|marquer|ajoute|ajouter|rajoute|rajouter)(?: moi)? (?:(?:qu il faut|qu il faudra|qu on doit|que je dois|qu il faut que je pense a|de) )?(.+)"), let verb = hit[1], let text = hit[2],
            let first = French.plain(text).first else { return nil }
        let isTask = French.infinitive(first) == first || first.count > 4 && ["er", "ir", "re"].contains(String(first.suffix(2)))
        let page = elements.first { $0.enabled && $0.role == "AXTextArea" }
        // "Rajoute longue vie aux amoureux" in a document.
        if front == "com.apple.textedit", let page, !French.determiners.contains(first), !["en", "a", "au", "dans", "sur", "ca", "cela", "ce", "cette", "comme", "plus"].contains(first) {
            return plan([.type(text: text, into: page)], "in this document")
        }
        // On a list of things to do, "ajoute du lait" is one of them.
        let isThing = front == remindersApp && !said.matches(".*(?:rappels?|liste|section|date|heure|etiquette|sous tache)(?: .*)?")
        guard isTask || isThing else { return nil }
        if front == remindersApp { return new(text, in: remindersApp, app: "reminders") }
        if front == notesApp, let page {
            return plan([.type(text: text, into: page)], "in this note")
        }
        return front == notesApp || ["note", "marq"].contains(plain(verb).prefix(4)) ? new(text, in: notesApp, app: "notes") : nil
    }

    /// "Un itinéraire pour aller à Rennes en voiture".
    private static func travel(_ said: Said) -> String? {
        // "De Bordeaux à Toulouse en voiture": from there, not from here.
        if let hit = said.match("(?:(?:\(goes)|donne|calcule)(?: moi)? )?(?:l |un |le |la |une )?(?:itineraire|trajet|route|chemin) (?:de|depuis|entre) (.+?) (?:a|et|jusqu a|vers) (.+?)(?: (en voiture|a pied|a velo|en velo|en train|en transports?|en metro|en bus))?"),
            let from = hit[1].flatMap({ KnownSite.google.address(of: $0)?.components(separatedBy: "q=").last }), let to = hit[2].flatMap({ KnownSite.google.address(of: $0)?.components(separatedBy: "q=").last }) {
            let by = plain(hit[3] ?? "en voiture")
            return "https://www.google.com/maps/dir/?api=1&origin=\(from)&destination=\(to)&travelmode=" + (by.contains("voiture") ? "driving" : by.contains("pied") ? "walking" : by.contains("velo") ? "bicycling" : "transit")
        }
        // "Combien de temps entre ma position et Paris", "d'ici à Rennes".
        if let hit = said.match("(?:(?:il (?:y a|faut|me faut) |c est |ca (?:prend|fait) )?combien (?:de temps|de minutes|d heures|de kilometres|de km)(?: (?:il faut|ca prend|de (?:route|trajet|voiture)))? (?:entre (?:ma position|ici|chez moi|la ou je suis) et|(?:d ici|de ma position|de chez moi|depuis (?:ma position|ici|chez moi)) (?:a|jusqu a|pour)|pour aller (?:a|au|en|jusqu a))|(?:a )?quelle distance (?:entre (?:ma position|ici) et|d ici a)) (.+?)(?: (en voiture|a pied|a velo|en velo|en train|en transports?|en metro|en bus))?"),
            let to = hit[1].flatMap({ KnownSite.google.address(of: $0)?.components(separatedBy: "q=").last }) {
            let by = hit[2].map(plain).map { $0.contains("voiture") ? "driving" : $0.contains("pied") ? "walking" : $0.contains("velo") ? "bicycling" : "transit" }
            return "https://www.google.com/maps/dir/?api=1&destination=\(to)" + (by.map { "&travelmode=\($0)" } ?? "")
        }
        guard let hit = said.match(
            "(?:(?:\(goes)|fais voir|donne|donner|calcule|c est quoi|quel est)(?: moi)? )?(?:(?:l |un |le |la )?(?:itineraire|trajet|route|chemin)(?: le plus (?:court|rapide))?(?: pour aller| pour| vers| jusqu)?|(?:comment|par ou)(?: (?:on|je|tu))? (?:va|vais|aller|se rendre|me rendre|passe)(?: t on)?) (?:a|au|aux|chez|vers|en) (.+?)(?: (en voiture|a pied|a velo|en velo|en train|en transports?|en metro|en bus))?"
        ), let place = hit[1], !plain(place).contains("ligne") else { return nil }
        let mode = hit[2].map(plain).map { $0.contains("voiture") ? "driving" : $0.contains("pied") ? "walking" : $0.contains("velo") ? "bicycling" : "transit" }
        guard let to = KnownSite.google.address(of: place)?.components(separatedBy: "q=").last else { return nil }
        return "https://www.google.com/maps/dir/?api=1&destination=\(to)" + (mode.map { "&travelmode=\($0)" } ?? "")
    }

    /// "Où est né Teddy Riner", when no page about them is in front.
    private static func aboutSomeone(_ said: Said, elements: [Element], front: FrontAppInfo?) -> String? {
        guard let name = said.match("(?:(?:ou|quand|en quelle annee|dans quelle ville|a quelle date)(?: est ce qu)?(?: il| elle)? est(?: il| elle)? (?:ne|nee|mort|morte|decede|decedee)|(?:il|elle) est (?:ne|nee|mort|morte) (?:quand|ou|en quelle annee)) (.+)")?[1]
            ?? said.match("(?!(?:il|elle|ils|elles|on) )(.+?) (?:est|etait) (?:ne|nee|mort|morte) (?:quand|ou|en quelle annee|dans quelle ville|a quelle date)")?[1],
            let last = French.plain(name).last, French.split(name).count <= 5 else { return nil }
        let isHere = plain(front?.title ?? "").contains(last) || elements.contains { French.plain($0.label).contains(last) }
        return isHere ? nil : KnownSite.google.address(of: said.text)
    }

    private static func clock(_ said: Said, now: Date) -> String? {
        let format = DateFormatter()
        format.locale = Locale(identifier: "fr_FR")
        let lead = "(?:c est quoi |donne |donner |dis |dire |quelle est |quel est |t as |tu as )?(?:moi )?"
        if said.matches("(?:il est )?quelle heure(?: est il| il est| il est la)?|\(lead)l heure(?: qu il est)?|il est quelle heure la") {
            format.dateFormat = "HH:mm"
            return "Il est \(format.string(from: now).replacingOccurrences(of: ":", with: " h "))."
        }
        // "Quand il est 18 h ici, il est quelle heure à Montréal ?"
        let hour = "([0-9]{1,2})(?: ?(?:h|heures?|:) ?([0-9]{2})?)?", there = "(?:a|au|aux|en) ([a-z][a-z ]*?)"
        if let hit = said.match("(?:quand |si |s |lorsqu )?(?:il est |on est a |a )?\(hour) (?:ici|en france|chez moi|chez nous|a paris)(?: ca fait| c est| il est| ca donne)? (?:quelle heure|combien)(?: est il| il est)? \(there)"), let time = hit[1].flatMap({ Int($0.prefix { $0.isNumber }) }), time < 24,
            let place = hit[3], let zone = Daily.zone(of: place) {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .current
            guard let here = calendar.date(bySettingHour: time, minute: hit[2].flatMap { Int(String($0.suffix(2))) } ?? 0, second: 0, of: now) else { return nil }
            func written(_ zone: TimeZone) -> String { format.timeZone = zone; format.dateFormat = "HH:mm"; return format.string(from: here).replacingOccurrences(of: ":", with: " h ") }
            calendar.timeZone = zone
            let there = calendar.component(.day, from: here)
            calendar.timeZone = .current
            let day = there == calendar.component(.day, from: here) ? "" : zone.secondsFromGMT(for: here) < TimeZone.current.secondsFromGMT(for: here) ? ", la veille" : ", le lendemain"
            return "Quand il est \(written(.current)) ici, il est \(written(zone)) à \(place.prefix(1).uppercased() + place.dropFirst())\(day)."
        }
        if said.matches(
            "(?:on est |nous sommes |c est )?quel jour(?: on est| est on| sommes nous| on est aujourd hui| est ce| sommes nous aujourd hui)?(?: aujourd hui)?"
                + "|on est (?:le combien|quelle date|quel jour)(?: aujourd hui| deja| la)*|\(lead)la date(?: d aujourd hui| du jour| aujourd hui)?|quelle date on est"
        ) {
            format.dateFormat = "EEEE d MMMM yyyy"
            return "Nous sommes le \(format.string(from: now))."
        }
        // "Quel jour tombe le 14 juillet 2027 ?", "Noël tombe quel jour".
        let feasts = ["noel": "25 decembre", "le jour de l an": "1 janvier", "le nouvel an": "1 janvier", "la saint valentin": "14 fevrier", "la fete nationale": "14 juillet", "halloween": "31 octobre", "la toussaint": "1 novembre"]
        let months = PaperNames.months.map(French.fold), date = "((?:le )?(?:[0-9]{1,2}|premier|1er) (?:\(months.joined(separator: "|")))|\(feasts.keys.sorted().joined(separator: "|")))(?: (?:de |en )?(20[0-9]{2}|l annee prochaine|cette annee))?"
        if let hit = said.match("(?:c est |ca )?(?:quel jour(?: de la semaine)?|quand) (?:tombe|tombera|tombait|est|sera|c est|c etait|on est|ca tombe) (?:donc )?\(date)") ?? said.match("\(date) (?:ca )?(?:tombe|tombera|tombait|c est|est|sera) (?:(?:un |le )?quel jour|un quoi|quand|(?:un |le |en |pendant (?:le |un )?)?(?:week ?end|jour ferie|jour de semaine|lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche))(?: de la semaine)?"), let day = hit[1].map(plain) {
            let words = (feasts[day] ?? day).split(separator: " ").map(String.init).filter { $0 != "le" }
            guard words.count == 2, let month = months.firstIndex(of: words[1]) else { return nil }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .current
            let number = Int(words[0]) ?? 1, today = calendar.dateComponents([.year, .month, .day], from: now), year = today.year ?? 2026
            let isPast = (month + 1, number) < (today.month ?? 1, today.day ?? 1)
            let wanted = hit[2].map(plain).map { Int($0) ?? ($0.contains("prochaine") ? year + 1 : year) } ?? (isPast ? year + 1 : year)
            let parts = DateComponents(year: wanted, month: month + 1, day: number)
            // The 31st of June is no day.
            guard let found = calendar.date(from: parts), calendar.component(.day, from: found) == number else { return nil }
            format.dateFormat = "EEEE d MMMM yyyy"
            let name = format.string(from: found)
            return "C’est un \(name.split(separator: " ")[0]) : le \(number == 1 ? name.replacingOccurrences(of: " 1 ", with: " 1er ") : name)."
        }
        return nil
    }

    // MARK: Sound and playback

    private static let played = "(?:la |le |l |cette |ce |ma )?(?:musique|video|chanson|morceau|titre|lecture|film|son|podcast|piste|episode)"

    private static func media(_ said: Said, elements: [Element], front: FrontAppInfo?) -> InstantPlan? {
        // A video in the browser: the arrows are its own, and do no harm elsewhere.
        let title = plain(front?.title ?? "")
        if isWebBrowser(front?.bundleId), title.range(of: "youtube|dailymotion|netflix|twitch|vimeo|arte|france tv|video|replay", options: .regularExpression) != nil || !elements.filter({ $0.label.hasSuffix("(k)") }).isEmpty,
            let hit = said.match("(avance|avancer|recule|reculer|reviens)(?: moi)?(?: la video)?(?: un peu| encore| beaucoup| en arriere| plus loin| (?:de )?([0-9]+|dix|trente|vingt) secondes?)*(?: (?:dans )?la video)?") {
            let count = said.plain.contains("beaucoup") || said.plain.contains("trente") || said.plain.contains("30") ? 6 : said.plain.contains("vingt") || said.plain.contains("20") ? 4 : 2
            return plan(Array(repeating: .press(KeyCombo(modifiers: [], key: hit[1]?.lowercased().hasPrefix("a") == true ? "right" : "left")), count: count), "video")
        }
        // Its buttons hide while it plays; its keys do not.
        let playsYouTube = isWebBrowser(front?.bundleId) && title.hasSuffix("youtube") && title != "youtube"
        if said.matches("(?:quitte|quitter|sors|enleve|ferme|arrete|reduis)(?: moi)? (?:du |le )?(?:plein|grand) ecran") {
            if let out = button(["quitter le plein ecran", "quitter le mode plein ecran"], elements) { return out }
            if playsYouTube || isWebBrowser(front?.bundleId) { return plan([.press(KeyCombo(machine: "escape")!)], "out of full screen") }
        }
        func keys(_ key: String, _ times: Int = 1) -> InstantPlan {
            plan(Array(repeating: .press(KeyCombo(modifiers: [], key: key)), count: times), "media key")
        }
        // A player's own button; "bouton Plein écran" is that of the window.
        if said.matches("(?:mets |met |mettre |passe |passer |affiche )?(?:moi )?(?:\(played) )?(?:en )?plein ecran") {
            return button(["plein ecran"], elements) ?? (playsYouTube ? keys("f") : nil)
        }
        let much = said.plain.contains("beaucoup") || said.plain.contains(" fond") ? 6 : 2
        let more = "(?: un peu| beaucoup| encore| encore un peu| a fond| au maximum| au max)?"
        if said.matches("(?:monte|monter|augmente|augmenter|hausse)(?: moi)?\(more) (?:le |du )?(?:son|volume)\(more)|(?:mets |met )?(?:le son |la musique |ca )?(?:un peu )?plus fort|(?:mets |met )?le (?:son|volume) a fond") {
            return keys("volumeup", much)
        }
        if said.matches("(?:baisse|baisser|diminue|diminuer|reduis)(?: moi)?\(more) (?:le |du )?(?:son|volume)\(more)|(?:mets |met )?(?:le son |la musique |ca )?(?:un peu )?moins fort") {
            return keys("volumedown", much)
        }
        if said.matches("plus de son(?: du tout)?") { return keys("mute") }
        if said.matches("(?:coupe|couper|enleve|desactive|remets|remet|retablis|reactive) (?:moi )?le (?:son|volume)(?: de la video)?|(?:mets |met |passe )?(?:en )?(?:muet|sourdine|silencieux)") {
            return button(["couper le son", "muet", "sourdine", "reactiver le son", "desactiver le son", "activer le son"], elements) ?? keys("mute")
        }
        if said.matches("(?:mets |met |mettre |fais )?(?:moi )?(?:\(played) )?(?:en |sur )?pause(?: \(played))?|(?:arrete|arreter|stoppe|stop|coupe) \(played.replacingOccurrences(of: "|son", with: ""))") {
            return button(["pause", "mettre en pause"], elements) ?? keys("playpause")
        }
        if said.matches("lecture|play|(?:mets |met )?(?:en )?(?:lecture|play)|(?:relance|reprends|reprendre|remets|remet|relancer|continue|lance|joue|demarre) \(played)|(?:mets|met|lance|joue) de la musique") {
            return button(["lecture", "lire", "reprendre la lecture"], elements) ?? keys("playpause")
        }
        let next = "(?:passe |va |mets |met |saute )?(?:moi )?(?:a )?"
        if said.matches("\(next)\(played) (?:suivante?|d apres)|(?:passe|saute|zappe) \(played)|(?:chanson|musique|morceau) d apres|(?:j aime pas|je n aime pas|bof|non) (?:celle la|celui la|ce morceau|cette chanson|ca|du tout)? ?(?:la |le )?suivante?|change(?: de)? (?:musique|chanson|morceau)") {
            return button(["suivant", "suivante", "morceau suivant", "piste suivante", "video suivante", "titre suivant"], elements) ?? keys("nexttrack")
        }
        if said.matches("(?:reviens |retourne |remets |remet |mets )?(?:a )?\(played) (?:precedente?|d avant)") {
            return button(["precedent", "precedente", "morceau precedent", "piste precedente", "video precedente"], elements) ?? keys("previoustrack")
        }
        return nil
    }

    /// The button of that name. YouTube adds the key: "Pause (k)".
    static func button(_ names: [String], _ elements: [Element]) -> InstantPlan? {
        // Not the arrows of a toolbar, which change the page.
        let buttons = elements.filter { $0.enabled && ["AXButton", "AXLink"].contains($0.role) && $0.y > 90 }
        for name in names {
            let hits = buttons.filter {
                let label = $0.label.replacingOccurrences(of: "\\s*\\(.*$", with: "", options: .regularExpression)
                return French.plain(label).joined(separator: " ") == name
            }
            guard hits.count == 1, let hit = hits.first else { continue }
            return plan([.click(element: hit, x: hit.center.x, y: hit.center.y)], "media button")
        }
        return nil
    }

    // MARK: Windows, tabs and folders

    /// "Mets l'onglet Wikipédia en plein écran": that tab first.
    private static func wholeTab(_ said: Said, elements: [Element], front: FrontAppInfo?) -> InstantPlan? {
        guard isWebBrowser(front?.bundleId), let name = said.match("(?:mets|met|mettre|passe|affiche|ouvre)(?: moi)? (?:l |mon |le |la )?(?:onglet|page) (?:(?:de |d |du )(?:la |l )?)?(.+?) en (?:plein|grand) ecran")?[1] else { return nil }
        let wanted = plain(name), whole = PlannedAction.press(KeyCombo(machine: "cmd+ctrl+f")!)
        if plain(front?.title ?? "").contains(wanted) { return plan([whole], "the tab in front, whole screen") }
        guard let tab = elements.first(where: { ["AXRadioButton", "AXTab", "AXTabButton"].contains($0.role) && $0.place == nil && plain($0.label).contains(wanted) }) else {
            return plan([.answer(text: "Je ne vois pas d’onglet « \(name) ».")], "no such tab")
        }
        return plan([.click(element: tab, x: tab.center.x, y: tab.center.y), whole], "a tab, whole screen")
    }

    private static func window(_ said: Said, front: FrontAppInfo?) -> String? {
        let ended = "(?: (?:que je viens de fermer|que j ai fermee?|fermee?|d avant))*"
        if isWebBrowser(front?.bundleId), said.matches(
            "(?:rouvre|rouvrir|reouvre|reouvrir|remets|restaure|recupere|ouvre)(?: moi)? (?:le |l )(?:dernier |dernier )?onglet (?:ferme|que je viens de fermer|que j ai ferme)(?: par erreur)?"
                + "|(?:rouvre|reouvre|restaure)(?: moi)? (?:le |l )?(?:dernier )?onglet\(ended)(?: par erreur)?|(?:rouvre|reouvre) (?:la )?(?:derniere )?page\(ended)"
        ) { return "cmd+shift+t" }
        if said.matches("(?:reduis|reduire|minimise|minimiser|range|baisse)(?: moi)? (?:la |cette |ma )?fenetre(?: dans le dock| en bas)?|mets (?:la |cette )fenetre (?:dans le dock|de cote|en bas)") {
            return "cmd+m"
        }
        if let name = front?.name, let asked = said.match("(?:reduis|reduire|minimise|minimiser|range)(?: moi)? (.+)")?[1],
            AppIndex.shared.named(asked)?.bundleId == front?.bundleId || plain(asked) == plain(name) { return "cmd+m" }
        if said.matches("(?:cache|masque)(?: moi)? (?:ca|la fenetre|cette fenetre|l appli|l application|cette appli|cette application)") { return "cmd+h" }
        if said.matches("(?:ferme|fermer|fermez)(?: moi)?(?: ca| cela| tout ca| cet onglet| l onglet)?") { return "cmd+w" }
        return nil
    }

    static func isFolder(_ name: String) -> Bool { folders.contains { Said(name).matches("(?:le |les |mon |mes |la )?(?:dossier )?(?:des |de |du )?(?:\($0.said))") } }

    private static let folders: [(said: String, search: FileManager.SearchPathDirectory)] = [
        ("telechargements?|downloads?", .downloadsDirectory), ("documents", .documentDirectory), ("bureau|desktop", .desktopDirectory),
        ("images|pictures", .picturesDirectory), ("videos|movies", .moviesDirectory), ("applications", .applicationDirectory),
        ("musique|music", .musicDirectory),
    ]

    private static func folder(_ said: Said) -> URL? {
        for (name, directory) in folders {
            let named = "(?:le |les |mon |mes |la )?(?:dossier )?(?:des |de |du |mes |les )?"
            guard said.matches("\(goes)(?: ce qu il y a)?(?: dans| sur| a| au)? \(named)(?:\(name))(?: dans le finder)?") else { continue }
            // "Montre-moi mes vidéos" on a site is about the site.
            if [.moviesDirectory, .picturesDirectory, .musicDirectory].contains(directory), !said.plain.contains("dossier") { return nil }
            let domain: FileManager.SearchPathDomainMask = directory == .applicationDirectory ? .localDomainMask : .userDomainMask
            return FileManager.default.urls(for: directory, in: domain).first
        }
        return nil
    }

    // MARK: Pages and searches

    /// "Va sur la page Wikipédia de Roger Federer": the site is named.
    private static func topicOnNamedSite(_ said: Said, front: FrontAppInfo?) -> InstantPlan? {
        // "Je veux voir Stromae sur Wikipédia".
        if let hit = said.match("(?:voir|lire|regarder|trouver|va voir|regarde) (?:(?:la page|l article|la fiche) (?:de |du |sur )?)?(.+) sur (\(KnownSite.spoken))"),
            let query = hit[1], let site = hit[2].flatMap({ KnownSite.named(plain($0)) }) {
            return open(query, on: site, tab: .unsaid, front: front, inFront: nil)
        }
        if let topic = topic(said), let site = topic.site { return open(topic.query, on: site, tab: topic.tab, front: front, inFront: nil) }
        // "Va sur Rafael Nadal sur Wikipédia": a name, not a place of the site.
        guard let hit = said.match("(?:va|vas|aller|allez|retourne|emmene|amene|ouvre|montre|affiche|mets)(?: moi)? (?:sur |a |chez )?(.+) (?:sur|dans) (\(KnownSite.spoken))"),
            let query = hit[1], let site = hit[2].flatMap({ KnownSite.named(plain($0)) }), KnownSite.named(plain(query)) == nil, French.siteAddress(query) == nil,
            query.first?.isUppercase == true, AppIndex.shared.named(query) == nil else { return nil }
        return open(query, on: site, tab: .unsaid, front: front, inFront: nil)
    }

    enum Tab { case new, this, unsaid }

    /// Whose page is asked for, on which site and in which tab.
    private static func topic(_ said: Said) -> (query: String, site: KnownSite?, tab: Tab)? {
        var said = said, tab = Tab.unsaid
        for (words, wanted) in [(newTab, Tab.new), (thisTab, Tab.this)] {
            if let rest = said.match("\(words) (.+)")?[1] ?? said.match("(.+) \(words)")?[1] {
                said = Said(rest)
                tab = wanted
            }
        }
        let site = "(?: (?:sur|dans|de|chez) (\(KnownSite.spoken)))?"
        let page = "(?:la |une |le |l )?(?:page|fiche|article|profil|chaine|compte)(?: (?:web|internet))?"
        let of = "(?: qui parle de| consacree? a| a propos de| de la| de l| du| des| de| d| sur la| sur les| sur le| sur l| sur)"
        // The greedy name would take "sur Wikipédia" with it.
        if let hit = said.match("(?:\(goes) )?(?:sur |a |dans )?\(page)(?: (\(KnownSite.spoken)))?\(of) (.+?)\(site)"), let query = hit[2] {
            guard KnownSite.named(plain(query)) == nil, !query.contains(".") else { return nil }
            let named = (hit[1] ?? hit[3]).flatMap { KnownSite.named(plain($0)) }
            guard !["accueil", "precedente", "suivante"].contains(plain(query)), !["bas", "haut", "milieu"].contains(French.plain(query).first ?? "") else { return nil }
            return (query, named, tab)
        }
        return nil
    }

    /// "Cherche une machine à café sur Amazon", "mets-moi des vidéos de chats
    /// sur YouTube".
    private static func searchOnNamedSite(_ said: Said) -> (query: String, site: KnownSite)? {
        let verb = "(?:cherche|chercher|recherche|rechercher|trouve|trouver|mets|met|montre|affiche|regarde|fais une recherche|lance)(?: moi)?(?: sur| de| pour)?"
        guard let hit = said.match("\(verb) (?:(?:des|de la|du|un|une|les|le|la|l) )?(.+) (?:sur|dans) (\(KnownSite.spoken))"),
            let query = hit[1], let site = hit[2].flatMap({ KnownSite.named(plain($0)) }), !["pause", "ca", "cela", "ceci", "tout ca"].contains(plain(query))
        else { return nil }
        return (query, site)
    }

    /// "Le site de la SNCF": Google knows where it is.
    private static func siteOf(_ said: Said) -> String? {
        said.match("\(goes)(?: sur| a)? (?:le )?site(?: officiel| internet| web)?(?: de la| de l| du| des| de| d) (.+)")?[1]
    }

    static func plain(_ text: String) -> String { French.plain(text).joined(separator: " ") }

    static func open(_ query: String, on site: KnownSite, tab: Tab, front: FrontAppInfo?, inFront: KnownSite?) -> InstantPlan? {
        guard let url = site.address(of: query) else { return nil }
        // Staying on a site is staying in its tab, as with its search box.
        let stays = tab == .this || tab == .unsaid && site == inFront
        guard stays, isWebBrowser(front?.bundleId) else { return plan([.openURL(url: url, browser: nil)], "page of a topic") }
        return plan(inThisTab(url), "page of a topic, in this tab")
    }

    static func inThisTab(_ url: String) -> [PlannedAction] {
        [
            .press(KeyCombo(modifiers: ["command"], key: "l")), .type(text: url, into: nil),
            .press(KeyCombo(modifiers: [], key: "return")),
        ]
    }

    /// Weather, news and scores are not on the screen in front.
    private static func asksTheWeb(_ said: Said, front: FrontAppInfo?) -> String? {
        guard front?.bundleId != "com.apple.weather" else { return nil }
        let about = "(?:meteo|temps|temperature|actualites?|actu|infos|nouvelles du jour|news|score|resultats? du match)"
        let asks = "(?:c est quoi|quelle est|quelles sont|quel est|quels sont|quel|quelle|donne moi|dis moi|montre moi|affiche|cherche|regarde)"
        let isAsked = said.matches("\(asks) (?:le |la |les |l )?\(about)(?: .+)?")
            || said.matches("(?:je prends|il faut|faut il|on prend|prendre)(?: un| mon)? (?:parapluie|manteau)(?: .+)?|(?:il|ca) (?:fait|fera|va faire) (?:quel temps|beau|chaud|froid|combien (?:dehors|de degres|a))(?: .+)?")
            || said.matches("(?:est ce qu )?il (?:va|pleut|pleuvra|neige|neigera)(?: pleuvoir| neiger)?(?: .+)?")
                && ["pleu", "neig"].contains(where: said.plain.contains)
            || said.matches("(?:est ce qu )?(?:il )?y a(?: t il)? (?:de la neige|du vent|du soleil|des bouchons|de l orage)(?: .+)?")
            || said.matches("quel temps (?:fait il|il fait|fera t il|va t il faire|il va faire)(?: .+)?")
        guard isAsked, !said.matches(".*(?:page|ecran|document|texte|ici)") else { return nil }
        guard let query = said.match("(?:(?:c est quoi|quelle est|quelles sont|quel est|quels sont|donne moi|dis moi|montre moi|affiche|cherche|regarde) )?(?:(?:le|la|les|l) )?(.+)")?[1]
        else { return nil }
        if said.matches("(?:il|ca) fait (?:combien|chaud|froid|beau)(?: dehors| aujourd hui)*") { return "météo aujourd'hui" }
        if said.plain.contains("parapluie") || said.plain.contains("manteau") { return "météo" + (said.plain.contains("demain") ? " demain" : "") }
        // The page in front may be the weather.
        return plain(front?.title ?? "").contains("meteo") && plain(query).split(separator: " ").count < 3 ? nil : query
    }

    /// "La pharmacie la plus proche".
    private static func nearby(_ said: Said) -> String? {
        said.matches(".*(?:le|la|les) plus proches?(?: .*)?|.*(?:pres d ici|pres de chez moi|autour de moi|a proximite|dans le coin)")
            ? said.text.replacingOccurrences(of: "\\s+c['\u{2019}]est (?:laquelle|lequel|où|quoi)$", with: "", options: [.regularExpression, .caseInsensitive]) : nil
    }

    /// A question about the world and not about the page in front, asked when
    /// the page does not hold the answer.
    static func worldQuestion(_ task: String) -> String? {
        if Tongue.current == .english { return English.isWorldQuestion(task) ? KnownSite.google.address(of: withoutPoliteEnding(task)) : nil }
        let said = Said(task.replacingOccurrences(of: ",? (?:en ce moment|ce soir|cette semaine|ce week-end)", with: "", options: [.regularExpression, .caseInsensitive]))
        guard !said.matches(".*(?:page|ecran|document|texte|article|mail|message|note|contrat|facture|recette|notice|tableau|liste|reunion|ici|ce|cet|cette|ces|mon|ma|mes|notre|nos)(?: .*)?"),
            said.matches("qui a (?:gagne|remporte|invente|decouvert|ecrit|chante|realise|joue) .+|(?:quelle est|c est quoi) la (?:capitale|population|definition) .+|comment (?:on )?dit(?: on)? .+|qu est ce que c est (?:que )?.+|(?:a quelle heure|quand) joue .+"
                + "|(?:ca veut dire quoi|que (?:veut dire|signifie)|qu est ce que (?:ca )?veut dire|definition (?:de |du |d )?) ?.+|combien de temps (?:il faut|faut il|ca prend|ca met|on fait|doit on) .+|comment (?:on fait|faire|fait on|cuire|enlever|nettoyer) .+|quelle est la difference entre .+"
                + "|(?:c est combien|combien coutent?|ca coute combien|quel est le prix d|ca vaut combien|combien vaut) (?:un|une|des|le|la|l) .+|.*(?:passe|sort|joue)(?: t il| t elle)? (?:dans )?(?:quels? cinemas?|quand|ou|quelle chaine).*|(?:il|elle|ils|elles)? ?(?:passe|passent|joue|jouent|est) (?:quand|ou) en concert .+|.*(?:prochain|prochaine|en) concert .+|.*(?:quels? cinemas?|quelle chaine|quel cinema) .*")
                || (said.match("(?:c est qui|qui est|qui etait|quel age a|il a quel age) (.+)")?[1]).map({ $0.first?.isUppercase == true }) == true
        else { return nil }
        return KnownSite.google.address(of: said.text)
    }

    // MARK: On this screen

    /// Runs when nothing on screen has the name that was said.
    static func onScreen(_ task: String, elements: [Element], front: FrontAppInfo?) -> InstantPlan? {
        let said = Said(task)
        if let element = numbered(said, in: elements) {
            return plan([.click(element: element, x: element.center.x, y: element.center.y)], "by its place in the list")
        }
        // "Payer" is the button "Payer 64,80 €".
        if said.words.count == 1, let verb = French.infinitive(said.plain) {
            let hits = elements.filter { $0.enabled && $0.menu == nil && $0.role == "AXButton" && French.plain($0.label).first == verb }
            if hits.count == 1, let hit = hits.first { return plan([.click(element: hit, x: hit.center.x, y: hit.center.y)], "the one button for it") }
        }
        // "Passe en mode cinéma": YouTube's button is "Mode cinéma (t)".
        if let name = said.match("(?:passe|passer|mets|met|mettre|active|activer|desactive|coupe|enleve|affiche)(?: moi)?(?: en| le| la| les| l)* (.+)")?[1].map(plain) {
            let hits = elements.filter { element in
                element.enabled && ["AXButton", "AXCheckBox", "AXLink"].contains(element.role) && element.label.hasSuffix(")")
                    && plain(element.label.replacingOccurrences(of: "\\s*\\([^)]*\\)$", with: "", options: .regularExpression)) == name
            }
            if hits.count == 1, let hit = hits.first { return plan([.click(element: hit, x: hit.center.x, y: hit.center.y)], "the button with that name") }
        }
        // "La partie questions fréquentes".
        if let name = said.match("(?:(?:\(goes)|clique|cliquer) )?(?:sur |a |dans )?(?:la |le |l )(?:partie|section|rubrique|categorie) (.+)")?[1].map(plain) {
            let hits = elements.filter { $0.enabled && $0.menu == nil && plain($0.label) == name }
            if let hit = hits.first(where: { ["AXLink", "AXButton"].contains($0.role) }) ?? hits.first { return plan([.click(element: hit, x: hit.center.x, y: hit.center.y)], "the part with that name") }
        }
        // "Trouve un hôtel pas cher à Strasbourg": one of many is not on this screen.
        if let hit = said.match("(?:trouve|trouver|degote|deniche|propose)(?: moi| nous)? (?:un|une|des|du|de la) (.+)"), let what = hit[1],
            !said.matches(".*(?:mail|message|courriel|note|fichier|dossier|contact|rappel|evenement|onglet|page|ecran|ici|bouton|document)s?(?: .*)?") {
            let outside = said.matches(".*(?:pas cher|pas chere|hotel|restaurant|resto|vol|vols|train|billets?|recettes?|appart|appartement|location|pres d ici|coiffeur|medecin|dentiste|garage|plombier)(?: .*)?")
            let site = KnownSite.inFront(front, elements: elements)
            if let site, site != .google, !outside || site == .leboncoin { return open(what, on: site, tab: .unsaid, front: front, inFront: site) }
            let hasSearch = (searchFieldTarget(elements) ?? searchBox(elements)) != nil
            if outside || isWebBrowser(front?.bundleId) && !hasSearch, let url = KnownSite.google.address(of: what) {
                return plan([.openURL(url: url, browser: nil)], "web search")
            }
        }
        // "Je veux tout savoir sur les dauphins", unless they are on the page.
        if let hit = said.match("(?:(?:en |tout |plus )*(?:savoir|connaitre|apprendre)(?: plus| tout| des choses| quelque chose)?|renseigne toi|renseigner|informe toi|documente toi|(?:donne |trouve |cherche )?(?:moi )?(?:des |les |quelques )?(?:infos?|informations|renseignements)|(?:fais moi |me faire )?(?:lire|voir|ouvrir) (?:l |un |la |une )(?:article|page|fiche)|(?:regarde|consulte|demande|ouvre|cherche) (?:sur |a |dans )?(\(KnownSite.spoken)) pour)(?: (?:sur|de|du|a propos de|concernant|qui parle de))? (?:(?:le|la|les|l) )?(.+)"),
            let about = hit[2], !["ca", "cela", "cette", "ce", "cet", "ici", "page"].contains(French.plain(about).first ?? "") {
            let wanted = French.plain(about).filter { $0.count > 3 }
            let isHere = !wanted.isEmpty && (elements.map(\.label) + [front?.title ?? ""]).contains { label in
                let words = French.plain(label)
                return wanted.allSatisfy(words.contains)
            }
            let site = KnownSite.inFront(front, elements: elements)
            if !isHere { return open(about, on: hit[1].flatMap { KnownSite.named(plain($0)) } ?? (site == .wikipedia ? .wikipedia : .google), tab: .unsaid, front: front, inFront: site) }
        }
        // "Retrouve le mail sur la copropriété".
        if let about = said.match("(?:retrouve|retrouver|trouve|trouver|cherche|chercher|recherche|rechercher|ressors)(?: moi)? (?:le |la |les |l |un |une |mon |ma |mes )?(?:mails?|messages?|courriels?|notes?|fichiers?|photos?|documents?|chansons?|morceaux?|rappels?) (?:(?:qui parle|qui parlent) )?(?:de la|de l|du|des|de|d|sur|a propos de|avec|pour) (.+)")?[1],
            !isWebBrowser(front?.bundleId) {
            let fields = elements.filter { $0.enabled && $0.role.contains("Field") && ["rechercher", "recherche", "search"].contains(plain($0.label)) }
            let query = French.split(about).drop { French.determiners.contains($0.plain) }
            if fields.count == 1, let first = query.first, let last = query.last {
                return plan([
                    .type(text: String(about[first.range.lowerBound..<last.range.upperBound]), into: fields[0]), .press(KeyCombo(modifiers: [], key: "return")),
                ], "search here")
            }
        }
        guard isWebBrowser(front?.bundleId) else { return nil }
        let site = KnownSite.inFront(front, elements: elements)
        // "Regarde s'il y a quelque chose sur les pingouins".
        if let about = said.match(
            "(?:(?:regarde|regarder|vois|voir|verifie|cherche|dis moi) )?(?:s il y a|si y a|si tu trouves|s ils ont|s ils parlent|si ca parle|y a t il|il y a|est ce qu il y a|t as|tu as) "
                + "?(?:quelque chose|des choses|un truc|des trucs|une page|un article|des infos|des videos|une video)? ?(?:sur|de|a propos de) (?:(?:les|le|la|l|des|un|une) )?(.+)"
        )?[1] { return open(about, on: site ?? .google, tab: .unsaid, front: front, inFront: site) }
        // "J'aimerais voir ce qu'ils disent sur le Titanic".
        if let about = said.match("(?:(?:voir|lire|regarder|savoir|regarde|montre moi) )?(?:ce qu (?:ils|elle|il|on) (?:disent|dit|raconte|racontent|ont|a)|ce qui se dit|ce que ca dit) (?:sur|de|a propos de) (?:(?:les|le|la|l) )?(.+)")?[1], let site {
            return open(about, on: site, tab: .unsaid, front: front, inFront: site)
        }
        // "Et maintenant Teddy Riner".
        if let site, site != .google, let name = said.match("(?:et )?(?:maintenant|ensuite|puis|apres|pareil pour|idem pour|et) (?:(?:le|la|les|l) )?(.+)")?[1],
            name.first?.isUppercase == true, French.split(name).count <= 4 { return open(name, on: site, tab: .unsaid, front: front, inFront: site) }
        // "L'onglet de la bibliothèque".
        if let about = said.match("(?:\(goes) )?(?:sur |a |dans )?(?:l )?onglet (?:de la|de l|du|des|de|d|sur|avec) (.+)")?[1] {
            let wanted = Set(French.plain(about)).subtracting(French.determiners)
            let tabs = elements.filter { $0.enabled && ["AXRadioButton", "AXTab"].contains($0.role) && wanted.isSubset(of: French.plain($0.label)) }
            if tabs.count == 1, let tab = tabs.first { return plan([.click(element: tab, x: tab.center.x, y: tab.center.y)], "the tab with that name") }
        }
        // "Et maintenant celle de Djokovic".
        if let site, let next = said.match("(?:et )?(?:(?:maintenant|ensuite|puis|apres|aussi|va sur|montre moi) )*(?:celle|celui|la page|l article) (?:de la|de l|du|des|de|d|sur) (.+)")?[1], !["accueil", "bas", "haut", "milieu"].contains(French.plain(next).first ?? "") {
            return open(next, on: site, tab: .unsaid, front: front, inFront: site)
        }
        if let topic = topic(said) {
            // "La page de Louis de Funès": someone's page is the one of the encyclopedia.
            let isSomeone = topic.query.range(of: "^\\p{Lu}[\\p{L}'’-]+(?: (?:de |du |des |le |la |d'|van |von )?\\p{Lu}[\\p{L}'’-]+){1,3}$", options: .regularExpression) != nil && said.plain.range(of: "\\b(?:chaine|compte|profil|site)\\b", options: .regularExpression) == nil
            return open(topic.query, on: site ?? (isSomeone ? .wikipedia : .google), tab: topic.tab, front: front, inFront: site)
        }
        // "Va sur Roger Federer" on Wikipedia: a name, written with a capital.
        if let site, let name = said.match("(?:va|vas|aller|ouvre|montre|affiche|emmene)(?: moi)?(?: sur| a| chez| voir)? (?:(?:le|la|les|l) )?(.+)")?[1],
            name.first?.isUppercase == true, French.split(name).count <= 6 {
            return open(name, on: site, tab: .unsaid, front: front, inFront: site)
        }
        return nil
    }

    private static let ranks: [(String, Int)] = [
        ("premiere?|1er|1ere|1re|1", 0), ("deuxieme|seconde?|2e|2eme|2", 1), ("troisieme|3e|3eme|3", 2), ("quatrieme|4e|4eme|4", 3),
        ("cinquieme|5e|5eme|5", 4), ("sixieme|6e|6eme|6", 5), ("derniere?", -1),
    ]

    /// "Le premier lien", "la deuxième vidéo", in reading order.
    private static func numbered(_ said: Said, in elements: [Element]) -> Element? {
        let verb = "(?:(?:clique|cliquer|appuie|va|vas|ouvre|ouvrir|lance|mets|met|choisis|prends|selectionne|joue|regarde|lis|affiche|montre)(?: moi)?(?: sur| dans| a)? )?"
        let nouns = "(liens?|resultats?|videos?|articles?|mails?|messages?|fichiers?|elements?|produits?|photos?|titres?|recettes?|sites?|lignes?|choix)"
        for (rank, index) in ranks {
            guard let noun = said.match("\(verb)(?:le |la |l |les )?(?:tout |toute )?(?:\(rank)) \(nouns)(?: .+)?")?[1] else { continue }
            let list = listed(plain(noun), in: elements)
            let place = index < 0 ? list.count - 1 : index
            return list.indices.contains(place) ? list[place] : nil
        }
        // "Le premier train", "la deuxième dans la liste à droite": the names
        // of one size under each other are the list.
        for (rank, index) in ranks {
            guard said.matches("\(verb)(?:coche |decoche |reserve )?(?:le |la |l )(?:\(rank))(?: (?!onglet|fenetre|page|fois|jour|ligne)[a-z]+)?(?: (?:dans|de|a|en|sur) (?:la |le |l |les )?(?:liste|droite|gauche|haut|bas|page|ecran).*)?") else { continue }
            let list = lookalikes(elements)
            let place = index < 0 ? list.count - 1 : index
            return list.indices.contains(place) ? list[place] : nil
        }
        return nil
    }

    static func lookalikes(_ elements: [Element]) -> [Element] {
        let shown = elements.filter { $0.enabled && $0.menu == nil && $0.width > 0 && $0.y > 60 && ($0.role == "AXStaticText" && $0.width >= 200 && $0.height >= 30 || ["AXLink", "AXRow", "AXCell", "AXCheckBox", "AXRadioButton", "AXButton"].contains($0.role)) }
        let columns = Dictionary(grouping: shown) { "\($0.role) \(Int($0.x)) \(Int($0.width)) \(Int($0.height))" }.values.filter { $0.count >= 3 }.sorted { $0.count > $1.count }
        // Two lists of one length: which one is not known.
        guard let first = columns.first, columns.count == 1 || columns[1].count < first.count else { return [] }
        return first.sorted { $0.y < $1.y }
    }

    static func listed(_ noun: String, in elements: [Element]) -> [Element] {
        var shown = elements.filter { $0.enabled && $0.menu == nil && $0.width > 0 && $0.height > 0 }
        // What the page is about, not the menus around it.
        let main = shown.filter { $0.place == .main }, inside = shown.filter { $0.place != nil && $0.place?.isFrame == false }
        if main.filter({ $0.role == "AXLink" }).count >= 2 { shown = main } else if inside.filter({ $0.role == "AXLink" }).count >= 2 { shown = inside }
        let rows = shown.filter { ["AXRow", "AXCell", "AXOutlineRow"].contains($0.role) }
        var found = shown.filter { $0.role == "AXLink" }
        if ["mail", "message", "fichier", "ligne", "element", "photo"].contains(where: noun.hasPrefix), !rows.isEmpty { found = rows }
        if found.first?.role == "AXLink" {
            // What a page is about has long names and lies below its search
            // box; the links around it are "Accueil", "Images", "Aide".
            let boxes = shown.filter { ["AXSearchField", "AXComboBox", "AXTextField"].contains($0.role) && !French.addressBars.contains(plain($0.label)) }
            let top = boxes.filter { $0.y < 260 }.map { $0.y + $0.height }.max() ?? 0
            let below = found.filter { $0.y >= top }
            let long = below.filter { $0.label.count >= 16 && $0.width >= 90 }
            found = long.isEmpty ? below.isEmpty ? found : below : long
            // Cards of one size are the list; the channel's name is not.
            let cards = Dictionary(grouping: found) { "\(Int($0.width)) \(Int($0.height))" }.values.max { $0.count < $1.count } ?? []
            if cards.count >= 3 { found = cards }
        }
        if found.isEmpty, ["mail", "message", "fichier", "ligne", "element", "photo", "titre"].contains(where: noun.hasPrefix) {
            // Lists without rows: names of one width under each other.
            let columns = Dictionary(grouping: shown.filter { $0.role == "AXStaticText" && $0.width >= 200 && $0.height >= 20 }) { "\($0.x) \($0.width) \($0.height)" }
            // The list is on the left, the open message on the right.
            found = columns.values.filter { $0.count >= 3 }.min { $0[0].x < $1[0].x } ?? []
        }
        // The same link may be listed twice: its picture and its title.
        var seen: Set<String> = []
        return found.sorted { abs($0.y - $1.y) > 12 ? $0.y < $1.y : $0.x < $1.x }.filter { seen.insert($0.label).inserted }
    }
}
