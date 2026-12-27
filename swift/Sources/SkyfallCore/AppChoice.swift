import Foundation

/// "Utilise Apple Mail pour les mails": the app or site for one kind of task.
public struct AppChoice: Equatable, Sendable {
    public enum Task: String, CaseIterable, Sendable { case mail, maps, notes, reminders, messages, search, web }
    public enum Place: Equatable, Sendable {
        case app(AppRef), gmail, googleMaps, applePlans, engine(String)
    }
    public var task: Task
    public var name: String

    private static let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
    private static let tasks: [(Task, String)] = [
        (.search, "recherches?|chercher|rechercher|cherche"), (.mail, "mails?|courriels?|messagerie"), (.maps, "cartes?|itineraires?|trajets?|adresses?|gps|plans?"),
        (.notes, "notes?"), (.reminders, "rappels?|taches?|courses"), (.messages, "messages?|sms|textos?"), (.web, "liens?|sites?|internet|web|naviguer|navigation|pages"),
    ]
    static let engines = [
        "google": "https://www.google.com/search?q=", "ecosia": "https://www.ecosia.org/search?q=", "qwant": "https://www.qwant.com/?q=",
        "bing": "https://www.bing.com/search?q=", "duckduckgo": "https://duckduckgo.com/?q=", "brave": "https://search.brave.com/search?q=", "startpage": "https://www.startpage.com/do/search?q=",
    ]

    /// nil when it is not a choice of app, or for this once only.
    static func read(_ order: String) -> AppChoice? { frenchRead(order) ?? englishRead(order) }
    private static func frenchRead(_ order: String) -> AppChoice? {
        let text = order.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " .!"))
        let use = "(?:utilise|utiliser|prends|passe par|sers-toi de|choisis|emploie)"
        func parts(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive), let hit = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
            return (1..<hit.numberOfRanges).compactMap { Range(hit.range(at: $0), in: text).map { String(text[$0]) } }
        }
        var found: (name: String, task: String)?
        if let hit = parts("^(?:toujours )?\(use)(?: toujours)? (.+?)(?: toujours)? (?:pour|quand (?:je|tu)|dès que) (.+)$") { found = (hit[0], hit[1]) }
        else if let hit = parts("^pour (.+?),? (?:toujours )?(?:\(use)|c'est)(?: toujours)? (.+)$") { found = (hit[1], hit[0]) }
        else if let hit = parts("^(?:ouvre|mets|écris|cherche|fais|envoie|crée|note)(?:-les)? toujours (.*?) ?(?:dans|sur|avec|via) (.+)$") {
            found = (hit[1], hit[0].isEmpty ? "chercher" : hit[0])
        }
        guard var found else { return nil }
        let words = French.plain(found.task)
        // "Utilise Chrome pour ce lien", "pour le mail à Paul" are for once.
        guard words.count <= 6, !words.contains(where: { ["ce", "cet", "cette", "ces", "ca", "a", "au", "demain", "maintenant"].contains($0) }),
            words.first != "un", words.first != "une" else { return nil }
        guard let task = tasks.first(where: { _, names in words.contains { $0.range(of: "^(?:\(names))$", options: .regularExpression) != nil } })?.0 else { return nil }
        found.name = found.name.replacingOccurrences(of: "^(?:l'app(?:li|lication)? |le |la |l')|(?: par défaut| en priorité)$", with: "", options: options)
        guard !found.name.isEmpty, French.plain(found.name).count <= 4 else { return nil }
        return AppChoice(task: task, name: found.name)
    }

    /// nil when this Mac has no such app and the web no such place.
    public var place: Place? {
        let said = French.plain(name).joined(separator: " ")
        switch task {
        case .search: return Self.engines[said].map { .engine($0) }
        case .mail where ["gmail", "google mail"].contains(said): return .gmail
        case .maps:
            if ["google maps", "maps", "google map"].contains(said) { return .googleMaps }
            if ["plans", "plan", "apple plans", "apple maps"].contains(said) { return .applePlans }
        default: break
        }
        let bare = name.replacingOccurrences(of: "^(?:apple|microsoft|google) ", with: "", options: Self.options)
        return [name, bare].lazy.compactMap { AppIndex.shared.resolve(French.appName($0)).singleApp }.first.map { .app($0) }
    }
}

extension StandingOrders {
    public func place(for task: AppChoice.Task) -> AppChoice.Place? {
        all.lazy.compactMap(AppChoice.read).first { $0.task == task }?.place
    }

    /// The same step in the app the person wants for it, unless the request
    /// names one itself.
    public func adapted(_ action: PlannedAction, request: String) -> PlannedAction {
        guard all.contains(where: { AppChoice.read($0) != nil }) else { return action }
        let said = French.plain(request).joined(separator: " ")
        switch action {
        case .open(let app):
            guard app.bundleId == "com.apple.mail", !said.contains("apple mail"), let place = place(for: .mail) else { return action }
            if case .app(let own) = place { return .open(app: own) }
            return place == .gmail ? .openURL(url: "https://mail.google.com", browser: browser(said)) : action
        case .openURL(var url, let browser):
            let google = AppChoice.engines["google"]!
            if url.hasPrefix(google), !said.contains("google"), case .engine(let engine)? = place(for: .search) { url = engine + url.dropFirst(google.count) }
            if url.hasPrefix("maps://"), said.range(of: "\\bplans?\\b", options: .regularExpression) == nil, place(for: .maps) == .googleMaps {
                url = url.replacingOccurrences(of: "maps://?q=", with: "https://www.google.com/maps/search/?api=1&query=")
                    .replacingOccurrences(of: "maps://?daddr=", with: "https://www.google.com/maps/dir/?api=1&destination=")
            }
            guard browser == nil, url.hasPrefix("http") else { return .openURL(url: url, browser: browser) }
            return .openURL(url: url, browser: self.browser(said))
        default: return action
        }
    }

    private func browser(_ said: String) -> AppRef? {
        guard case .app(let app)? = place(for: .web), isWebBrowser(app.bundleId) else { return nil }
        return app
    }
}
