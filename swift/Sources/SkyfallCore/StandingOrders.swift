import Foundation

/// How fast Nacre moves the pointer and goes from one step to the next.
public enum GesturePace: String, CaseIterable, Sendable {
    case calm, balanced, fast

    public static let key = "survole.gesturePace"
    public static func saved(in defaults: UserDefaults = .standard) -> GesturePace {
        defaults.string(forKey: key).flatMap(GesturePace.init) ?? .balanced
    }

    /// The way of the pointer to a target.
    public var moveSteps: Int {
        switch self {
        case .calm: 30
        case .balanced: 5
        case .fast: 1
        }
    }
    /// The wait before a step, so that it can be followed.
    public var pauseMs: Int { self == .calm ? 450 : 0 }
    /// The glide of the drawn cursor, in seconds.
    public var glide: Double {
        switch self {
        case .calm: 0.45
        case .balanced: 0.2
        case .fast: 0.08
        }
    }
}

/// What the person wants every time: "signe toujours Max", "tutoie toujours".
/// They are kept in the person's own words and hold for the texts Nacre
/// writes.
public struct StandingOrders: Equatable, Sendable {
    public enum Change: Equatable, Sendable {
        case add(String)
        /// The ones that speak of this; all of them for an empty text.
        case remove(String)
        case list
        /// A standing order about something else than what is written.
        case unsupported
    }

    public private(set) var all: [String]
    public init(_ all: [String] = []) { self.all = all }

    private static let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
    private static let opening = "^(?:à partir de maintenant|a partir de maintenant|désormais|desormais|dorénavant|dorenavant|à l'avenir|retiens (?:bien )?que|retiens|souviens-toi que|mémorise que|n'oublie jamais que|à chaque fois(?: que tu écris(?: un mail| un message)?)?|pour tous mes (?:mails|messages))[ ,:]+"
    private static let verbs = "signe|signer|signes|tutoie|tutoyer|vouvoie|vouvoyer|écris|ecris|écrire|réponds|reponds|répondre|commence|commencer|termine|terminer|finis|finir|mets|mettre|ajoute|ajouter|utilise|utiliser|emploie|évite|dis|reste|sois"
    /// It is about words, so it can be kept to.
    private static let aboutWriting = "\\b(?:sign|tuto|vouvo|écri|ecri|répon|repon|mails?\\b|messages?\\b|textes?\\b|emojis?|smileys?|formule|bonjour|bonsoir|salut|cordialement|bonne journée|en anglais|en français|en espagnol|en allemand|en italien|poli|courtois|chaleureu|ton\\b|phrases?|exclamation)"

    public static func read(_ request: String) -> Change? {
        if Tongue.current == .english { return englishRead(request) }
        let text = withoutPoliteEnding(withoutPoliteOpening(request)).replacingOccurrences(of: "\u{2019}", with: "'")
            .trimmingCharacters(in: CharacterSet(charactersIn: " .!"))
        let plain = French.plain(text).joined(separator: " ")
        if plain.range(of: "^(?:quelles sont|c est quoi|montre moi|montre|liste|rappelle moi|donne moi) (?:mes|les|toutes mes) (?:consignes|instructions)(?: permanentes)?$", options: .regularExpression) != nil { return .list }
        if let hit = text.range(of: "^(?:oublie|supprime|efface|enlève|annule|retire) (?:toutes )?(?:la|les|mes|ma) (?:consignes?|instructions?)(?: permanentes?)?", options: options) {
            let rest = text[hit.upperBound...].replacingOccurrences(of: "^\\s*(?:sur|de|du|des|qui dit de|pour)?\\s*(?:la |le |les |l')?", with: "", options: options)
            // One consigne, without saying which, is not all of them.
            if rest.isEmpty, text[hit].range(of: "\\b(?:la|ma)\\b", options: options) != nil { return .list }
            return .remove(rest)
        }
        // "Oublie que j'utilise Google Maps", "n'utilise plus Ecosia".
        if let hit = text.range(of: "^(?:oublie que (?:j'utilise|je veux(?: utiliser)?|tu (?:utilises|dois utiliser))|arrête d'utiliser|n'utilise plus) ", options: options) {
            return .remove(String(text[hit.upperBound...]).replacingOccurrences(of: " (?:pour|comme) .*$", with: "", options: options))
        }
        if plain.range(of: "^(?:arrete|ne) .*(?:de signer|signe plus|de tutoyer|tutoie plus|de vouvoyer|vouvoie plus)", options: .regularExpression) != nil {
            return .remove(plain.contains("sign") ? "sign" : plain.contains("tuto") ? "tuto" : "vouvo")
        }
        let opened = text.range(of: opening, options: options)
        // "Utilise Apple Mail pour les mails".
        for said in [text, opened.map { String(text[$0.upperBound...]) }].compactMap({ $0 }) where AppChoice.read(said) != nil {
            return .add(said.prefix(1).uppercased() + said.dropFirst())
        }
        var order = opened.map { String(text[$0.upperBound...]) } ?? text
        order = order.replacingOccurrences(of: "^(?:tu dois |il faut |je veux que tu |que tu )", with: "", options: options)
        let always = order.range(of: "^(?:toujours (?:\(verbs))|(?:\(verbs))(?:-(?:moi|les|leur|lui))? toujours|ne (?:me |les )?(?:\(verbs)|\\p{L}+) jamais|n'(?:\(verbs)|\\p{L}+) jamais)\\b", options: options) != nil
        guard always || opened != nil && order.range(of: "^(?:\(verbs)|ne |n')", options: options) != nil else { return nil }
        // "N'écris jamais à Paul" would forbid an action, which is not kept to.
        guard order.range(of: aboutWriting, options: options) != nil, order.count <= 200 else { return .unsupported }
        return .add(order.prefix(1).uppercased() + order.dropFirst())
    }

    /// Carries out a change and says what is now true, in French.
    public mutating func apply(_ change: Change) -> String {
        switch change {
        case .add(let order):
            if let choice = AppChoice.read(order), choice.place == nil { return Tongue.say("Je ne trouve pas \(choice.name) sur ce Mac.", "I can\u{2019}t find \(choice.name) on this Mac.") }
            // The newest one on the same subject holds.
            let subject = Self.subject(order)
            all.removeAll { subject != nil && Self.subject($0) == subject || French.fold($0) == French.fold(order) }
            all.append(order)
            return Tongue.say("C'est retenu : \(order).", "I\u{2019}ll remember that: \(order).")
        case .remove(let about):
            let stems = French.plain(about).filter { $0.count > 3 }.map { $0.prefix(4) }
            let kept = about.isEmpty ? [] : all.filter { order in !French.plain(order).contains { word in stems.contains { word.hasPrefix($0) } } }
            if kept.count == all.count { return all.isEmpty ? Tongue.say("Tu n'as aucune consigne enregistrée.", "You haven\u{2019}t given me any instructions to keep.") : Tongue.say("Je n'ai pas trouvé cette consigne. ", "I didn\u{2019}t find that instruction. ") + listed }
            let gone = all.filter { !kept.contains($0) }
            all = kept
            return Tongue.say("Consigne oubliée : \(gone.joined(separator: " ; ")).", "Forgotten: \(gone.joined(separator: "; ")).")
        case .list: return listed
        case .unsupported where Tongue.current == .english: return "For now I can only remember instructions about the texts I write (“always sign my emails Max”) and about the apps to use (“use Gmail for my emails”)."
        case .unsupported: return "Pour l'instant, je ne sais retenir que des consignes sur les textes que j'écris (« signe toujours Max ») et sur les apps à utiliser (« utilise Gmail pour les mails »)."
        }
    }

    private var listed: String {
        if Tongue.current == .english { return Self.englishListed(all) }
        return all.isEmpty ? "Tu n'as aucune consigne enregistrée. Dis par exemple « signe toujours Max »." : "Tes consignes :\n" + all.map { "• \($0)" }.joined(separator: "\n")
    }

    private static func subject(_ order: String) -> String? {
        let plain = French.plain(order).joined(separator: " ")
        if let choice = AppChoice.read(order) { return "app:" + choice.task.rawValue }
        if signature(in: order) != nil { return "signature" }
        return plain.range(of: "^(?:toujours )?(?:tutoie|tutoyer|vouvoie|vouvoyer)(?: toujours)?$", options: .regularExpression) != nil ? "address" : nil
    }

    private static func signature(in order: String) -> String? {
        if let name = englishSignature(in: order) { return name }
        guard let hit = order.range(of: "^(?:toujours )?sign(?:e|es|er)(?: toujours)?(?: (?:tous )?(?:mes|les) (?:mails|e-mails|messages))?(?: (?:avec|par|de|du nom de|comme))? ", options: options) else { return nil }
        let name = order[hit.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: " «»\""))
        return name.isEmpty || name.count > 60 || name.lowercased().hasPrefix("mes ") || name.lowercased().hasPrefix("les ") ? nil : name
    }

    /// What ends every mail.
    public var signature: String? { all.lazy.compactMap(Self.signature).first }
    /// True for "tu", false for "vous", nil when it was not said.
    var saysTu: Bool? {
        for order in all where Self.subject(order) == "address" { return French.plain(order).contains { $0.hasPrefix("tuto") } }
        return nil
    }
    /// Said again right before the text, where the writer heeds it most.
    var reminder: String {
        if Tongue.current == .english { return writing.isEmpty ? "" : " (" + writing.joined(separator: "; ") + ")" }
        let address = saysTu.map { [$0 ? "tutoie la personne : « tu », « te », « ton », jamais « vous »" : "vouvoie la personne : « vous », « votre », jamais « tu »"] } ?? []
        let all = address + writing
        return all.isEmpty ? "" : " (" + all.joined(separator: " ; ") + ")"
    }

    /// False when the text speaks to someone the way the person does not want.
    func isKept(in text: String) -> Bool {
        guard Tongue.current == .french, let tu = saysTu else { return true }
        let pattern = tu ? "\\b(?:vous|votre|vos)\\b" : "\\b(?:tu|te|ton|ta|tes|toi)\\b|\\bt'"
        return text.range(of: pattern, options: Self.options) == nil
    }

    /// What the writer is told; the signature is added to its text instead.
    var writing: [String] { all.filter { Self.subject($0) == nil } }

    /// The text with the signature under it, unless it is there already.
    func signed(_ text: String, kind: FieldTask.Kind) -> String {
        guard kind == .mail || kind == .reply, let signature else { return text }
        let last = text.split(separator: "\n").last.map(String.init) ?? ""
        return French.fold(last).hasSuffix(French.fold(signature)) ? text : text + "\n\n" + signature
    }
}

/// Where the standing orders are kept between two launches.
public struct StandingOrderStore: @unchecked Sendable {
    public static let key = "survole.standingOrders"
    private let defaults: UserDefaults
    public init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var orders: StandingOrders { StandingOrders(defaults.stringArray(forKey: Self.key) ?? []) }
    /// What to answer the person.
    public func apply(_ change: StandingOrders.Change) -> String {
        var orders = orders
        let said = orders.apply(change)
        defaults.set(orders.all, forKey: Self.key)
        return said
    }
}
