import Foundation

// ---------------------------------------------------------------------------
// FieldSteps: the next step of a FieldTask on this screen
//
// Nothing is remembered between two steps but what was done: the screen says
// whether the message is open and which fields it has. Sending is always the
// last step, and the session asks before it.
// ---------------------------------------------------------------------------

public enum FieldStep: Sendable {
    case click(Element)
    case type(String, into: Element?)
    case press(KeyCombo)
    /// The last step: what was written goes to someone.
    case send(PlannedAction)
    case open(AppRef)
    case openPage(String)
    /// The text has to be written first: `FieldTask.text(from:)`.
    case write
    /// What the last step opened is not there yet.
    case wait
    case done(String)
    case ask(String)
}

extension FieldTask {
    /// The task in a request, for the app and page in front; nil when it is
    /// not one that is carried out field by field.
    public static func read(_ request: String, app: FrontAppInfo?, elements: [Element]) -> FieldTask? {
        // "Répondre à tous", "envoie ma position": a button does just that.
        func stems(_ text: String) -> Set<String> {
            Set(French.plain(text).filter { !French.determiners.contains($0) && !["moi", "a"].contains($0) }.map { French.infinitive($0) ?? $0 })
        }
        let said = stems(request)
        if said.count >= 2, elements.contains(where: { $0.enabled && !isField($0) && said.isSubset(of: stems($0.label)) && French.plain($0.label).count <= 6 }) { return nil }
        let place = place(app, elements), labels = place == .other ? elements.filter(isField).map(\.label) : []
        return read(request, place: place, labels: labels).flatMap { $0.isFilledIn ? $0 : nil }
    }

    static func place(_ app: FrontAppInfo?, _ elements: [Element] = []) -> Place {
        let id = app?.bundleId?.lowercased() ?? "", title = French.fold(app?.title ?? "")
        if ["com.apple.mail", "com.microsoft.outlook", "com.readdle.smartemail-mac", "it.bloop.airmail2"].contains(id) { return .mail }
        if ["com.apple.mobilesms", "net.whatsapp.whatsapp", "com.tinyspeck.slackmacgap", "ru.keepcoder.telegram", "org.whispersystems.signal-desktop", "com.microsoft.teams2", "com.hnc.discord"].contains(id) { return .chat }
        guard isWebBrowser(app?.bundleId) else { return .other }
        if ["gmail", "outlook", "proton mail", "yahoo mail", "boite de reception", "messagerie"].contains(where: title.contains) { return .mail }
        if ["whatsapp", "slack", "messenger", "discord", "telegram", "microsoft teams", "google chat"].contains(where: title.contains) { return .chat }
        // A company's Gmail has the company's name in the title, not its own.
        let own = [["menu", "principal", "gmail"], ["demander", "a", "gmail"], ["ask", "gmail"], ["main", "menu", "gmail"]]
        if elements.contains(where: { element in
            guard element.label.localizedCaseInsensitiveContains("gmail") else { return false }
            return own.contains { said(element).starts(with: $0) }
        }) { return .mail }
        return .other
    }

    /// First to the app or site the person wants their mails written in.
    public func goingTo(_ place: AppChoice.Place, elements: [Element], app: FrontAppInfo?) -> FieldStep? {
        guard kind == .mail, !Self.message(in: elements).isOpen else { return nil }
        switch place {
        case .app(let own): return app?.bundleId?.lowercased() == own.bundleId.lowercased() ? nil : .open(own)
        case .gmail: return isWebBrowser(app?.bundleId) && Self.place(app, elements) == .mail ? nil : .openPage("https://mail.google.com")
        default: return nil
        }
    }

    /// Whether this is carried out field by field; the others are one line in
    /// an app of their own.
    public var isFilledIn: Bool { [.mail, .reply, .chat, .form].contains(kind) }

    // MARK: Fields

    private static func said(_ element: Element) -> [String] { French.plain(element.label) }
    public static func isField(_ element: Element) -> Bool {
        element.enabled && (isTextField(element.role) || element.role == "AXComboBox") && element.role != "AXSearchField" && !isAddressBar(element.label)
            && Set(said(element)).isDisjoint(with: ["rechercher", "recherche", "search", "demander"])
    }

    struct Message {
        var recipient: Element?, copy: Element?, subject: Element?, body: Element?
        var isOpen: Bool { recipient != nil || subject != nil }
    }

    /// The fields of the message being written.
    static func message(in elements: [Element]) -> Message {
        var found = Message()
        // Mail writes its messages on a page of its own.
        found.body = elements.first { $0.enabled && $0.role == "AXWebArea" && ["message body", "corps du message"].contains(said($0).joined(separator: " ")) }
        for element in elements where isField(element) {
            let label = said(element), words = Set(label)
            if words.contains("cci") || words.contains("bcc") { continue }
            if words.contains("cc") || words.contains("copie") {
                found.copy = found.copy ?? element
            } else if !words.isDisjoint(with: ["destinataire", "destinataires", "recipient", "recipients"]) || ["a", "to", "pour"].contains(label.joined(separator: " ")) {
                found.recipient = found.recipient ?? element
            } else if label.count <= 4, !words.isDisjoint(with: ["objet", "sujet", "subject"]) {
                found.subject = found.subject ?? element
            } else if element.role == "AXTextArea", !words.isDisjoint(with: ["corps", "body", "message", "contenu", "reponse", "reply"]) {
                found.body = found.body ?? element
            }
        }
        return found
    }

    /// The one large field a line of a conversation is written in.
    static func conversationField(in elements: [Element]) -> Element? {
        let fields = elements.filter(isField)
        let named = fields.filter { element in
            let label = said(element)
            return label.contains { ["message", "messages", "imessage", "sms", "rcs", "repondre", "reply", "ecrire"].contains($0) }
        }
        if let last = named.max(by: { $0.y < $1.y }) { return last }
        // The lowest one: over it are the search and the list.
        return fields.max { $0.y < $1.y }
    }

    private static func button(_ elements: [Element], _ names: [String], start: Bool = false) -> Element? {
        let buttons = elements.filter { $0.enabled && ["AXButton", "AXLink", "AXMenuItem", "AXMenuButton", "AXPopUpButton"].contains($0.role) }
        for name in names {
            // Gmail adds the shortcut: "Envoyer (⌘Entrée)".
            let wanted = French.plain(name)
            if let hit = buttons.first(where: { said($0) == wanted }) { return hit }
            if start, let hit = buttons.first(where: { Array(said($0).prefix(wanted.count)) == wanted && ($0.label.contains("⌘") || $0.label.contains("(")) }) { return hit }
        }
        return nil
    }

    static func sendButton(in elements: [Element]) -> Element? {
        button(elements, ["Envoyer", "Envoyer le message", "Envoyer maintenant", "Send", "Send now"], start: true)
    }

    /// The field with this name, by its words or those people use for it.
    static func field(_ name: String, in elements: [Element], taken: Set<String>) -> Element? {
        let same: [Set<String>] = [
            ["mail", "email", "e", "courriel", "messagerie"], ["telephone", "portable", "mobile", "tel", "numero"], ["societe", "entreprise", "organisation", "company"],
            ["postal", "cp", "zip"], ["prenom", "first"], ["ville", "city", "commune", "localite"], ["message", "commentaire", "commentaires", "demande"],
            ["naissance", "ne"], ["fonction", "poste", "metier", "profession"], ["depart", "origine"], ["arrivee", "destination"], ["objet", "sujet"], ["pays", "country"],
        ]
        let small = Tongue.current == .english ? ["the", "my", "your", "of", "code", "address", "adresse", "number", "field", "box", "required", "optional", "line", "name", "for", "a", "de"] : French.determiners.union(["de", "code", "adresse", "numero", "votre", "champ", "obligatoire", "requis", "facultatif", "a", "en"])
        let wanted = French.plain(name)
        var words = Set(wanted).subtracting(small)
        if words.isEmpty { words = Set(wanted) }
        let wide = (Tongue.current == .english ? englishFields : same).filter { !$0.isDisjoint(with: words) }.reduce(words) { $0.union($1) }
        let scored = elements.filter { isField($0) && !taken.contains($0.label) }.compactMap { element -> (Element, Int, Int)? in
            let label = said(element), own = Set(label)
            // "Nom" is not "Prénom" nor "Nom de l'entreprise" when a plain "Nom" is there.
            let exact = own.intersection(words).count, near = own.intersection(wide).count
            guard exact + near > 0 else { return nil }
            return (element, exact * 4 + near, own.subtracting(small).subtracting(wide).count)
        }.sorted { ($0.1, -$0.2) > ($1.1, -$1.2) }
        guard let best = scored.first else { return nil }
        // Two that fit as well: nobody can tell which.
        if scored.count > 1, scored[1].1 == best.1, scored[1].2 == best.2 { return nil }
        return best.0
    }

    // MARK: Steps

    private static func click(_ element: Element) -> PlannedAction { .click(element: element, x: element.center.x, y: element.center.y) }

    private static func typed(_ text: String, _ done: [String]) -> Bool { done.contains { $0.hasPrefix("type \"\(text)\"") } }
    private static func filled(_ element: Element?, _ done: [String]) -> Bool {
        guard let element else { return false }
        return done.contains { $0.hasPrefix("type ") && $0.hasSuffix("into \(element.label)") }
    }
    private static func clicked(_ element: Element, _ done: [String]) -> Bool { done.contains { $0.hasPrefix("click \(element.label)") } }

    /// `written` is the text the writer made; nil while there is none.
    /// `usesGmail`: where mail is written when no mail is in front.
    public func next(
        done: [String], elements: [Element], app: FrontAppInfo?, written: String? = nil, usesGmail: Bool = false
    ) -> FieldStep? {
        let place = Self.place(app, elements)
        // First to the tool this belongs in.
        if kind == .mail, place != .mail, !Self.message(in: elements).isOpen || place == .chat {
            if done.contains(where: { $0.hasPrefix("open ") }) { return .wait }
            if usesGmail { return .openPage("https://mail.google.com") }
            return AppIndex.shared.resolve("mail").singleApp.map { .open($0) }
        }
        if kind == .chat, place != .chat {
            if done.contains(where: { $0.hasPrefix("open ") }) { return .wait }
            guard let app = AppIndex.shared.resolve(tool ?? "messages").singleApp else { return .ask(Tongue.say("Je ne trouve pas \(tool ?? "Messages") sur ce Mac.", "I can't find \(tool ?? "Messages") on this Mac.")) }
            return .open(app)
        }
        return switch kind {
        case .mail: messageStep(done: done, elements: elements, written: written)
        case .reply: replyStep(done: done, elements: elements, written: written)
        case .chat: chatStep(done: done, elements: elements, app: app, written: written)
        case .form: formStep(done: done, elements: elements)
        case .reminder, .note, .event: nil
        }
    }

    private func messageStep(done: [String], elements: [Element], written: String?) -> FieldStep? {
        let message = Self.message(in: elements)
        let sent = Self.sendButton(in: elements).map { Self.clicked($0, done) } ?? done.contains { $0.hasPrefix("click Envoyer") || $0.hasPrefix("click Send") }
        if sent { return .done(Tongue.say("C'est envoyé.", "It's sent.")) }
        guard message.isOpen else {
            if done.contains(where: { $0.hasPrefix("click ") || $0.hasPrefix("type ") }) { return .wait }
            let new = Self.button(elements, ["Nouveau message", "Nouveau courriel", "Nouvel e-mail", "Nouveau mail", "Rédiger", "New Message", "New mail", "Compose"], start: true)
            return new.map { .click($0) } ?? .wait
        }
        if !to.isEmpty {
            let all = to.joined(separator: ", ")
            guard let field = message.recipient ?? (Self.typed(all, done) ? message.subject : nil) else { return .wait }
            if !Self.typed(all, done) { return .type(all, into: field) }
            // A name becomes an address when the field's own suggestion is
            // taken; who that is shows before anything is sent.
            if !all.contains("@"), done.last?.hasPrefix("type \"\(all)\"") == true { return .press(KeyCombo(modifiers: [], key: "tab")) }
        }
        if !copies.isEmpty {
            let all = copies.joined(separator: ", ")
            if !Self.typed(all, done) {
                if let field = message.copy { return .type(all, into: field) }
                if let button = Self.button(elements, ["Cc", "Ajouter des destinataires en copie", "Ajouter Cc"], start: true) ?? elements.first(where: { Self.said($0).first == "cc" && $0.enabled }),
                    !Self.clicked(button, done) { return .click(button) }
                return .ask(Tongue.say("Je ne vois pas où mettre \(all) en copie. Ajoute-le, puis dis-moi d'envoyer.", "I can't see where to copy in \(all). Add them, then tell me to send it."))
            }
            if !all.contains("@"), done.last?.hasPrefix("type \"\(all)\"") == true { return .press(KeyCombo(modifiers: [], key: "tab")) }
        }
        if let subject, !Self.typed(subject, done) {
            guard let field = message.subject else { return .wait }
            return .type(subject, into: field)
        }
        if let step = bodyStep(message.body, done: done, written: written) { return step }
        guard sends else { return .done(Tongue.say("C'est prêt. Je n'ai rien envoyé.", "It's ready. I haven't sent anything.") + (remark.map { " " + $0 } ?? "")) }
        if to.isEmpty { return .done(Tongue.say("C'est prêt, mais il manque le destinataire : je n'ai rien envoyé.", "It's ready, but there's nobody to send it to: I haven't sent anything.")) }
        guard let send = Self.sendButton(in: elements) else { return .done(Tongue.say("C'est prêt, mais je ne vois pas le bouton pour envoyer.", "It's ready, but I can't see the button to send it.")) }
        return .send(Self.click(send))
    }

    /// nil once the text is there, or none was asked for.
    private func bodyStep(_ field: Element?, done: [String], written: String?) -> FieldStep? {
        if Self.filled(field, done) { return nil }
        if let body {
            guard !Self.typed(body, done) else { return nil }
            return field.map { .type(body, into: $0) } ?? .wait
        }
        guard brief != nil else { return nil }
        guard let field else { return .wait }
        return written.map { .type($0, into: field) } ?? .write
    }

    private func replyStep(done: [String], elements: [Element], written: String?) -> FieldStep? {
        if done.contains(where: { $0.hasPrefix("click Envoyer") || $0.hasPrefix("click Send") }) { return .done(Tongue.say("C'est envoyé.", "It's sent.")) }
        let message = Self.message(in: elements)
        guard let field = message.body else {
            if done.contains(where: { $0.hasPrefix("click ") }) { return .wait }
            return Self.button(elements, ["Répondre", "Reply"], start: true).map { .click($0) } ?? .ask(Tongue.say("Ouvre d'abord le mail auquel répondre.", "First open the email you want to reply to."))
        }
        if let step = bodyStep(field, done: done, written: written) { return step }
        guard sends else { return .done(Tongue.say("La réponse est prête. Je n'ai rien envoyé.", "The reply is ready. I haven't sent anything.")) }
        guard let send = Self.sendButton(in: elements) else { return .done(Tongue.say("La réponse est prête, mais je ne vois pas le bouton pour envoyer.", "The reply is ready, but I can't see the button to send it.")) }
        return .send(Self.click(send))
    }

    private func chatStep(done: [String], elements: [Element], app: FrontAppInfo?, written: String?) -> FieldStep? {
        if done.last?.hasPrefix("press ") == true, done.contains(where: { $0.hasPrefix("type ") }) { return .done(Tongue.say("C'est envoyé.", "It's sent.")) }
        guard let field = Self.conversationField(in: elements) else { return .wait }
        // To the right person: the conversation has to be theirs.
        if let name = to.first, !done.contains(where: { $0.hasPrefix("type ") }) {
            let wanted = French.plain(name).filter { !French.determiners.contains($0) }
            func carries(_ text: String) -> Bool { !wanted.isEmpty && Set(wanted).isSubset(of: French.plain(text)) }
            let isOpen = carries(app?.title ?? "") || carries(field.label)
            if !isOpen {
                let rows = elements.filter { $0.enabled && !Self.isField($0) && carries($0.label) && !Self.clicked($0, done) }
                if done.contains(where: { $0.hasPrefix("click ") }) {
                    // The row was opened; its name is not always in the title.
                } else if let row = rows.first {
                    return .click(row)
                } else {
                    return .ask(Tongue.say("Je ne vois pas la conversation avec \(name). Ouvre-la, puis redemande-moi.", "I can't see the conversation with \(name). Open it, then ask me again."))
                }
            }
        }
        // A line break would send the first line alone.
        var line = self
        line.body = body.map(Self.oneLine)
        if let step = line.bodyStep(field, done: done, written: written.map(Self.oneLine)) { return step }
        guard sends else { return .done(Tongue.say("C'est écrit. Je n'ai rien envoyé.", "It's written. I haven't sent anything.")) }
        return .send(.press(KeyCombo(modifiers: [], key: "return")))
    }

    static func oneLine(_ text: String) -> String { text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " ") }

    private func formStep(done: [String], elements: [Element]) -> FieldStep? {
        var taken: Set<String> = [], missing: [String] = []
        for entry in fields {
            if let step = done.first(where: { $0.hasPrefix("type \"\(entry.text)\" into ") }) {
                taken.insert(String(step.dropFirst("type \"\(entry.text)\" into ".count)))
                continue
            }
            guard let field = Self.field(entry.field, in: elements, taken: taken) else {
                missing.append(entry.field)
                continue
            }
            return .type(entry.text, into: field)
        }
        if missing.count == fields.count { return nil }
        if !missing.isEmpty { return .done(Tongue.say("J'ai rempli le reste, mais je ne trouve pas : \(missing.joined(separator: ", ")).", "I've filled in the rest, but I can't find: \(missing.joined(separator: ", ")).") + (remark.map { " " + $0 } ?? "")) }
        guard sends else { return .done(Tongue.say("C'est rempli. Je n'ai rien envoyé.", "It's filled in. I haven't sent anything.") + (remark.map { " " + $0 } ?? "")) }
        guard let button = Self.sendButton(in: elements) ?? Self.button(elements, ["Valider", "Soumettre", "Submit", "Continuer"] + (Tongue.current == .english ? ["Continue", "Submit form", "Confirm"] : [])) else {
            return .done(Tongue.say("C'est rempli, mais je ne vois pas le bouton pour envoyer.", "It's filled in, but I can't see the button to send it."))
        }
        return Self.clicked(button, done) ? .done(Tongue.say("C'est envoyé.", "It's sent.")) : .send(Self.click(button))
    }

    // MARK: Writing the text

    var writingPrompt: String {
        if Tongue.current == .english { return englishPrompt }
        let form = switch kind {
        case .chat: "un message court à un proche : une ou deux phrases simples, sans bonjour ni formule de fin. Tutoie"
        case .reply: "la réponse à un mail : « Bonjour, », puis une à trois phrases. Vouvoie"
        default: "un mail : « Bonjour, », puis une à trois phrases. Vouvoie"
        }
        let addressed = orders.saysTu.map { form.replacingOccurrences(of: $0 ? "Vouvoie" : "Tutoie", with: $0 ? "Tutoie" : "Vouvoie") } ?? form
        let always = orders.writing.isEmpty ? "" : "\nConsignes à suivre dans tous les cas : " + orders.writing.joined(separator: " ; ") + "."
        return """
            Tu écris à la place d'une personne. Elle te dit ce que doit contenir son texte. Écris \(addressed) celui ou celle qui va lire.
            Parle à la première personne, comme si tu étais elle. « Lui », « elle », « son » désignent celui ou celle qui va lire : « lui demander si elle vient » devient « Est-ce que vous venez ? » ou « Tu viens ? ».
            Garde le sens exact : « ça marche plus » veut dire que c'est en panne. Reprends toutes les dates, tous les nombres et tous les noms, sans en ajouter.
            Pas d'objet, pas de signature, pas de crochets, pas d'explication : seulement le texte.\(always)
            """
    }

    /// The request without what only says that something is to be written:
    /// "envoie un mail à la mairie pour se plaindre …" is about the rest.
    static func writingRequest(_ brief: String, kind: Kind) -> String {
        if Tongue.current == .english { return englishRequest(brief, kind: kind) }
        let starts = "\\b(?:pour (?=(?:lui |leur |me |m'|se |s'|le |la |les |l'|nous |ne )*\\p{L}+(?:er|ir|re|dre|é)\\b)|(?:dis|demande|explique|rappelle|préviens|previens|propose|annonce|remercie|félicite|souhaite|précise|signale)(?:s|[- ](?:lui|leur)|[- ]moi)?\\b|(?:faut |il faut )(?:lui|leur) |tu (?:lui |leur )?(?=(?:demande|dis|explique|propose|rappelle|annonce)s?\\b)|(?<!est-ce )(?<!aimerais )(?<!faudrait )(?:que (?!tu p)|qu')|où j|parce que|en demandant|en disant|je veux|j'ai\\b(?! besoin)|accepte|refuse|d'invitation|de (?:relance|test|remerciement|motivation|félicitations?|réclamation))"
        func swap(_ text: String, _ pattern: String, _ new: String) -> String {
            text.replacingOccurrences(of: pattern, with: new, options: [.regularExpression, .caseInsensitive])
        }
        // How it is to be handled, and spoken French the writer misreads.
        var brief = swap(brief, "[ ,]*(?:fais(?:[- ]moi)? (?:juste )?(?:le|un) brouillon|je (?:le |la )?relir?ai[^,]*|par mail|merci)[ .?!]*$", "")
        brief = swap(brief, "\\b(pour (?:lui |leur )\\p{L}+)é\\b", "$1er")
        brief = swap(brief, "(?<!ne )(?<!n')\\b((?:marche|fonctionne|répond|s'allume|charge)(?:nt)? (?:plus|pas))\\b", "ne $1")
        let language = brief.range(of: "\\ben (?:anglais|espagnol|allemand|italien|portugais)\\b", options: [.regularExpression, .caseInsensitive]).map { String(brief[$0]) }
        var gist = brief
        if let regex = try? NSRegularExpression(pattern: starts, options: .caseInsensitive),
            let hit = regex.firstMatch(in: brief, range: NSRange(brief.startIndex..., in: brief)), let range = Range(hit.range, in: brief) {
            gist = String(brief[range.lowerBound...])
            if gist.lowercased().hasPrefix("que ") || gist.lowercased().hasPrefix("qu'") { gist = "pour dire " + gist }
        } else {
            gist = brief.replacingOccurrences(
                of: "^\\W*(?:(?:tu peux|tu pourrais|j'aimerais que tu|il faut|faudrait) )?(?:m'|me )?(?:envoie|envoyer|écris|ecris|écrire|rédige|rediger|redige|prépare|prepare|préparer|fais|faire|crée)(?:[- ](?:moi|lui|leur))? ", with: "",
                options: [.regularExpression, .caseInsensitive]
            )
        }
        gist = gist.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;"))
        let thing = (kind == .chat ? "message" : "mail") + (language.map { gist.contains($0) ? "" : " \($0)" } ?? "")
        // "Un petit mail de test" says already what it is.
        return gist.range(of: "^(?:un|une|le|la) (?:\\p{L}+ )?(?:mail|message|mot|réponse|courriel|texte)", options: [.regularExpression, .caseInsensitive]) != nil
            ? "Écris \(gist)" : "Écris un \(thing) \(gist)"
    }

    /// Requests of the same sort with their texts, for the writer.
    /// In the way the person wants others to be spoken to: the writer follows
    /// its examples more than what it is told.
    var writingExamples: [(String, String)] {
        if Tongue.current == .english { return englishExamples }
        guard let tu = orders.saysTu else { return plainExamples }
        let swaps = tu
            ? [("Avez-vous reçu", "As-tu reçu"), ("Quand pouvez-vous", "Quand peux-tu"), ("Bonjour", "Salut")]
            : [("Tu as retrouvé ton sac ?", "Avez-vous retrouvé votre sac ?"), ("Ça te dit un resto mardi ?", "Un restaurant mardi vous conviendrait-il ?"), ("Bravo pour ton permis", "Bravo pour votre permis")]
        return plainExamples.map { asked, text in (asked, swaps.reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }) }
    }

    private var plainExamples: [(String, String)] {
        kind == .chat
            ? [
                ("Écris un message pour lui dire que je serai en retard de dix minutes", "Je serai en retard de dix minutes."),
                ("Écris un message pour savoir si elle a retrouvé son sac", "Tu as retrouvé ton sac ?"),
                ("Écris un message pour lui proposer un resto mardi", "Ça te dit un resto mardi ?"),
                ("Écris un petit mot pour sa réussite au permis", "Bravo pour ton permis !"),
            ]
            : [
                ("Écris un mail pour lui dire que je serai absent lundi", "Bonjour,\n\nJe serai absent lundi.\n\nBonne journée"),
                ("Écris un petit mail de test", "Bonjour,\n\nCeci est un message de test.\n\nBonne journée"),
                ("Écris un mail pour savoir s'il a reçu mon devis", "Bonjour,\n\nAvez-vous reçu mon devis ?\n\nMerci d'avance"),
                ("Écris un mail pour commander dix pains au lait", "Bonjour,\n\nJe voudrais commander dix pains au lait.\n\nMerci d'avance"),
                ("Écris un mail mon évier fuit toujours, demande-lui quand il peut passer", "Bonjour,\n\nMon évier fuit toujours. Quand pouvez-vous passer ?\n\nMerci d'avance"),
                ("Écris un mail pour refuser l'invitation au concert", "Bonjour,\n\nMerci pour l'invitation au concert, mais je ne pourrai pas venir.\n\nBonne journée"),
            ]
    }

    /// The writer's reply as it may go into the field; nil when it is no text
    /// to send.
    static func text(from reply: String) -> String? {
        var lines = reply.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        lines.removeAll { line in
            line.range(of: "^\\W*(?:objet|sujet|subject|à)\\s*:", options: [.regularExpression, .caseInsensitive]) != nil || line.contains("[") || line.hasPrefix("---")
        }
        if Tongue.current == .english { lines = onlyOnce(lines) }
        let text = lines.joined(separator: "\n").replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " \n\"«»"))
        // It speaks of itself, not for the person.
        if Tongue.current == .english, isNoEnglishText(text) { return nil }
        if text.range(of: "\\b(?:je suis une ia|en tant qu'ia|intelligence artificielle|je (?:ne )?(?:peux|suis) pas (?:en mesure |capable )?(?:d'|de |pas )?(?:envoyer|rédiger|accéder|écrire|consulter)|(?:me )?fournir (?:le contenu|le texte|plus de (?:détails|contexte))|voici (?:le|un|votre)|brouillon|(?:écrire|écris|rédiger|répondre|envoyer|réponds) (?:un|une|à|au|ce|cette|son)|(?:nouveau|un) (?:mail|courriel))\\b", options: [.regularExpression, .caseInsensitive]) != nil { return nil }
        return text.count >= 2 && text.count <= 1500 ? text : nil
    }
}
