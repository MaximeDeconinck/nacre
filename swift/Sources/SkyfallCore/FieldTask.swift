import Foundation

// ---------------------------------------------------------------------------
// FieldTask: work of several fields in one tool
//
// "Envoie à kais@exemple.com objet test et rédige un petit message" is no
// single control: a new message is opened, three fields are filled, and only
// then is something sent. The rules read what goes where, always in the words
// of the request; the writer only writes a text the request describes. The
// screen says at each step what is still to be done.
// ---------------------------------------------------------------------------

public struct FieldTask: Equatable, Sendable {
    public enum Kind: String, Sendable { case mail, reply, chat, reminder, note, event, form }
    /// What the app in front is for.
    enum Place { case mail, chat, other }

    public var kind: Kind
    public var to: [String] = []
    public var copies: [String] = []
    public var subject: String?
    /// The text, word for word.
    public var body: String?
    /// What the text is to say, when it still has to be written.
    public var brief: String?
    public var title: String?
    public var when: String?
    var fields: [FieldText] = []
    /// The messaging app the request names.
    var tool: String?
    public var sends = false
    /// Said once it is filled in: where the values are from.
    var remark: String?
    /// What the person wants in every text.
    public var orders = StandingOrders()
}

// MARK: Reading the request

extension FieldTask {
    private static let mailNouns = "mails?|e[- ]?mails?|courriels?|mél"
    private static let chatApps = "whatsapp|slack|messages|imessage|messenger|telegram|signal|teams|discord|sms|textos?"
    /// A message whose words the person gave, or described.
    static func saysItsText(_ request: String) -> Bool {
        guard let task = read(request, place: .mail), task.isFilledIn else { return false }
        return task.body != nil || task.subject != nil
    }

    private static let tools = ["imessage": "messages", "sms": "messages", "texto": "messages"]
    private static let any: NSRegularExpression.Options = [.caseInsensitive]

    private static func ranges(_ pattern: String, _ text: String) -> [[Range<String.Index>?]] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: any) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text) }
        }
    }
    private static func has(_ pattern: String, _ text: String) -> Bool { !ranges(pattern, text).isEmpty }
    private static func cut(_ pattern: String, _ text: String, with new: String = " ") -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: any) else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: new)
    }
    private static func tidy(_ text: String) -> String {
        cut("\\s+", text).trimmingCharacters(in: CharacterSet(charactersIn: " ,;:.\"\u{201C}\u{201D}«»\u{A0}\u{202F}"))
    }

    /// "paul arobase exemple point fr" as it is written.
    static func spokenAddresses(_ text: String) -> String {
        var text = cut("\\s+(?:arobase|arobaze|arrobase)\\s+", text, with: "@")
        while true {
            let next = cut("(@[\\w.-]+)\\s+(?:point|dot)\\s+(\\w+)", text, with: "$1.$2")
            if next == text { break }
            text = next
        }
        for (word, sign) in [("point", "."), ("tiret", "-"), ("underscore", "_")] {
            while true {
                let next = cut("(\\w+)\\s+\(word)\\s+([\\w.-]+@)", text, with: "$1\(sign)$2")
                if next == text { break }
                text = next
            }
        }
        return text
    }

    /// nil when the request is no such work: "ouvre le mail de Paul".
    ///
    /// `labels`: the names of the fields on screen, which part a form's values.
    static func read(_ request: String, place: Place = .other, labels: [String] = []) -> FieldTask? {
        if Tongue.current == .english { return readEnglish(request, place: place, labels: labels) }
        var text = spokenAddresses(request).replacingOccurrences(of: "\u{2019}", with: "'")
        text = cut("^(?:\\s*(?:euh|bon|alors|ok|bonjour|salut|dis|stp|allez|vas-y|tiens|hop|s'il te pla[iî]t|s'il vous pla[iî]t)\\b[ ,]*)+", text, with: "")
        text = cut("[ ,]*\\b(?:s'il te pla[iî]t|s'il vous pla[iî]t|stp|svp|merci d'avance)\\s*[.!?]*\\s*$", text, with: "")
        text = cut("\\s+(?:stp|svp|s'il te pla[iî]t)(?=\\W)", text, with: "")
        text = cut("\\benvoi(?= (?:un|une|lui|leur|à|a|le|la|ce|moi)\\b)", text, with: "envoie")
        text = cut("\\benvoi(?= le\\W*$|\\W*$)", text, with: "envoie")
        text = cut("^repond(?=\\W)", text, with: "réponds")
        text = cut("^[eé]crit(?= (?:un|une|lui|leur|à|a|dans|que)\\b)", text, with: "écris")
        text = cut("\\brapel(?=s?\\b)", text, with: "rappel")
        guard let kind = kind(of: text, place: place, labels: labels) else { return nil }
        var task = FieldTask(kind: kind)
        switch kind {
        case .mail, .reply, .chat:
            if kind == .chat { task.tool = ranges("\\b(?:sur|dans|via|par|un) (whatsapp|slack|messages|imessage|messenger|telegram|signal|teams|discord|sms|texto)\\b", text).first?[1].map { tools[text[$0].lowercased()] ?? String(text[$0]) } }
            task.readMessage(text)
        case .form: task.readForm(text, labels: labels)
        case .reminder, .note, .event: task.readEntry(text)
        }
        return task.isEmpty ? nil : task
    }

    var isEmpty: Bool {
        to.isEmpty && copies.isEmpty && subject == nil && body == nil && brief == nil && title == nil && fields.isEmpty
    }

    private static func kind(of text: String, place: Place, labels: [String]) -> Kind? {
        let start = "^(?:(?:est-ce que )?(?:tu peux|tu pourrais|peux-tu|pourrais-tu|vous pouvez|pouvez-vous|je veux|je voudrais|j'aimerais|il faut|faut|faudrait|il faudrait)(?: que tu)? ?(?:me |m'|nous )?)?"
        let writes = has("\\b(?:envoi(?:e|es|er)|envoyer|envoyez|écri(?:s|re|ves|vez)|ecri(?:s|re|ves)|rédige[rsz]?|redige[rsz]?|prépare[rsz]?|prepare[rsz]?|compose[rsz]?|balance[rsz]?|expédie[rsz]?|expedie[rsz]?|adresse[rz]?|fai[st]|faire|crée[rsz]?|cree[rsz]?|commence[rsz]?|mets?|mettre|ajoute[rsz]?|transf[eéè]re[rsz]?)\\b", text)
        // What is there is opened, looked for, read or thrown away.
        if has(start + "(?:ouvre|ouvrir|cherche|chercher|trouve|trouver|retrouve|retrouver|montre|montrer|affiche|afficher|supprime|supprimer|efface|effacer|archive|archiver|lis|lire|résume|resume|résumer|resumer|ferme|fermer|imprime|copie|copier|va|aller|marque|clique|cliquer|annule|scrolle|descends|remonte|traduis|c'est|combien|quand|qui|quel|quelle|quels|quelles|où|est-ce que? (?!tu p)|est-ce qu'|j'ai reçu|à quelle|explique|il y a|déplace|range|classe|corrige|remplace|(?:mets|met)(?:[- ]moi)? (?:ce|le|cette|la) (?:mail|message|courriel|note)|combien)\\b", text),
            !has("\\bouvr(?:es?|ir)(?:[- ]moi)? (?:un |le )?(?:nouveau )?(?:nouveau (?:message|mail|courriel)|mail|message|brouillon)\\b", text) || has("\\bouvre(?:[- ]moi)? (?:le |ce )(?!nouveau)", text) { return nil }
        if has("^(?:comment|pourquoi)\\b", text) { return nil }
        let mail = has("\\b(?:\(mailNouns))\\b", text), address = has("[\\w.+-]+@[\\w.-]+", text)
        // Two fields of the screen are named.
        if place == .other, labels.count(where: { !$0.isEmpty && has("\\b\(NSRegularExpression.escapedPattern(for: $0))\\b", text) }) >= 2 { return .form }
        if place != .chat, !mail || !has("\\b(?:objet|destinataire)\\b", text), has("\(start)(?:remplis|remplir|complète|complete|compléter|completer|renseigne|renseigner|mets?|mettre|saisis|entre)\\b", text) {
            var form = FieldTask(kind: .form)
            form.readForm(text, labels: labels)
            if form.fields.count >= 2, form.fields.allSatisfy({ French.plain($0.field).count <= 5 }) { return .form }
        }
        if place != .chat, has("\\bformulaires?\\b|\\b(?:les|ces) (?:champs|cases)\\b|\\b(?:le champ|la case)\\b", text) { return .form }
        if has("\\b(?:répon(?:ds|dre|dez|de)|repon(?:ds|dre|dez|de)|réponses?|reponses?)\\b", text), !address || has("\\bce (?:mail|message|courriel)\\b", text) { return place == .chat ? .chat : .reply }
        // "Fais-moi un brouillon pour lui dire que…", in front of a mail: "lui" is who wrote it.
        if place == .mail, !address, writes, has("\\b(?:pour|de) (?:lui|leur) (?:dire|demander|confirmer|expliquer|annoncer|donner|préciser|preciser)\\b", text) { return .reply }
        if !mail, !address {
            if has("\\brappell?e[rz]?[- ](?:moi|nous)\\b|\\bme rappell?e[rs]?\\b|\\brappels?\\b|\\b(?:me|moi) (?:faire )?penser\\b|\\bfais[- ]moi penser\\b", text) { return .reminder }
            if has("\\b(?:agenda|calendrier|planning)\\b|\\b(?:événement|evenement|évènement)\\b|\\b(?:planifie|planifier|programme|programmer|cale|caler|bloque|bloquer)\\b", text) { return .event }
            if has("\\b(?:une|la|nouvelle|mes|les) (?:nouvelle |petite )?notes?\\b|\(start)(?:note|noter|notes)\\b|^note[rsz]?\\b|\\b(?:prends|prendre) (?:en )?note\\b", text) { return .note }
            if has("\\b(?:ajoute|ajouter|mets|mettre|crée|cree|créer|creer|prends|inscris|inscrire|pose)\\b.*\\b(?:rendez-vous|rdv|réunion|reunion)\\b", text), place == .other { return .event }
        }
        if !mail, !address, place != .mail,
            has("\\b(?:\(chatApps))\\b|\\bconversation\\b", text) && (writes || has("\\b(?:dis|préviens|previens|demande)\\b", text)) { return .chat }
        if place == .chat, !mail, !address, writes && has("\\b(?:envoie|envoyer|message|mot|écris|ecris)\\b", text) || place == .chat && has("^(?:dis|demande|préviens|previens|écris|ecris)[- ](?:lui|leur|à|a)\\b", text) { return .chat }
        if has("^(?:un )?nouveau (?:\(mailNouns)|message)\\b", text), mail || address || place == .mail { return .mail }
        if (mail && (writes || has("\\b(?:un|petit|nouveau) (?:petit )?(?:\(mailNouns))\\b", text))) || address { return .mail }
        let asked = has("\\b(?:message|brouillon)\\b", text) && writes
        if asked { return place == .chat ? .chat : place == .mail || has("\\b(?:objet|destinataire|brouillon)\\b", text) ? .mail : .chat }
        if place == .mail, has("\\b(?:objet|destinataire|en copie)\\b", text), writes { return .mail }
        return nil
    }

    private mutating func readMessage(_ request: String) {
        var text = request
        // Whether it goes out. "Écris … et tu envoies", "ne l'envoie pas".
        let never = "[ ,]*\\b(?:mais |et )?(?:surtout )?(?:(?:ne )?(?:l'|le |la )?envoi?es? pas(?: encore)?|(?:ne |n')(?:l'|le |la )?envoi?es? (?:pas|rien)(?: encore| tout de suite)?|sans (?:l')?envoyer|laisse[- ]moi l'envoyer(?: moi[- ]même)?|je (?:l'enverrai|l'envoie|relis|relirai)(?: moi[- ]même| après| avant)?.*$|(?:ne )?(?:l')?envoie surtout pas|ne l'envoie[^.,]*pas|(?:montre|fais)[- ][^,]*avant (?:de l'envoyer|d'envoyer|que ça parte)|(?:à|a) envoyer plus tard|garde[- ](?:le|la) (?:en|dans les) brouillons?|je (?:taperai|écrirai|ecrirai|mettrai|ferai) (?:le |la )?[^,]*moi[- ]même|avant (?:de l'|d')envoyer)"
        let held = Self.has(never, text) || Self.has("\\bbrouillon\\b", text)
        text = Self.cut(never, text)
        let after = "[ ,]*(?:\\b(?:et|puis|et puis) )?(?:\\btu (?:peux |me )?)?\\b(?:l'|le |la )?(?:envoies?(?:[- ](?:le|la))?|envoyer|envoyez)(?: (?:direct|directement|tout de suite|ensuite|après))?\\s*[.!]*\\s*(?=$|\\s(?:à|a) \\S+@\\S+$)"
        let ends = Self.has(after, text) && !Self.has("^\\W*(?:envoie|envoyer)\\W*$", text)
        if ends { text = Self.cut(after, text) }
        // "Demande-lui de m'envoyer les photos" sends nothing by itself.
        let orders = Self.cut("(?:\\b(?:de|d'|me|m'|nous|vous|te|t'|s'il peut|si tu peux)\\s?)+(?:l'|le |la |les )?envo(?:yer|ies?|ie)\\b", text)
        sends = !held && (ends || Self.has("\\bfai(?:s|re) partir\\b|^\\W*(?:balance|expédie|expedie)\\b", text) || Self.has("\\benvoi(?:e|es)\\b|\\benvoyer\\b|\\benvoyez\\b", orders) || Self.has("^\\W*(?:tu peux |tu pourrais )(?:m')?envoyer\\b", text))
        // An answer or a line in a conversation is meant to go out, unless
        // only its text is asked for.
        if !held, kind != .mail, Self.has("^\\W*(?:répon(?:ds|dez)|repon(?:ds|dez)|dis|demande|préviens|previens)\\b", text) { sends = true }

        // Where it is written is not part of it.
        text = Self.cut("^\\s*(?:à|a) (?:ce|son|leur) (?:mail|message|courriel)[ ,]+", text, with: "")
        text = Self.cut("^(\\W*(?:envoie|réponds|reponds|mets)(?:[- ](?:lui|leur))?) (?:en|comme) (?:réponse|reponse)\\b\\s*:?", text, with: "$1 ")
        text = Self.cut("^\\W*tu (?:peux |vas )?(?:lui |leur )?(?=(?:réponds|reponds|répond|envoies|écris|ecris|mets)\\b)", text, with: "")
        text = Self.cut("\\b(?:dans|sur) (?:le champ|la zone)(?: de)? (?:message|texte|saisie)\\b", text, with: " ")
        text = Self.cut("^\\s*(?:dans|sur) (?:la|le|cette|ce|ma) (?:réponse|reponse|conversation|message|mail|discussion)[ ,]+", text, with: "")
        text = Self.cut("^((?:tu peux )?(?:écris|ecris|mets|tape|envoie)) (?:dans|sur) (?:la|le|cette|ce) (?:réponse|reponse|conversation|message|mail|discussion)\\b[ :,]*", text, with: "$1 ")
        text = Self.cut("[ ,]*\\b(?:dans|sur) (?:la|le|cette|ce) (?:réponse|reponse|conversation|message|mail|discussion)[ .]*$", text, with: "")

        // Quoted text is taken as it is, before anything else is read in it.
        var quoted: String?
        if let hit = Self.ranges("[«\u{201C}\"]\\s*([^»\u{201D}\"]+?)\\s*[»\u{201D}\"]", text).first, let inside = hit[1], let all = hit[0] {
            let before = String(text[..<all.lowerBound]).suffix(24)
            if Self.has("(?:objet|sujet)\\W*(?:c'est|est)?\\W*$", String(before)) { subject = String(text[inside]) } else { quoted = String(text[inside]) }
            text.replaceSubrange(all, with: " \u{1} ")
        }

        // Addresses, and who only gets a copy.
        let lead = "(?:\\b(?:son adresse|à|a|pour|au|avec|et|ou|destinataires?|adressée?|adresse|l'adresse|en|mets?|c'est|destinée?|envoies?|envoyer)\\b[ ,:]*|\\bl'|\u{2}[ ,]*)*"
        while let hit = Self.ranges("(\(lead))([\\w.+-]+@[\\w-]+(?:\\.[\\w-]+)+)( en (?:copie|cc)| en destinataire| comme destinataire)?", text).first, let all = hit[0], let address = hit[2] {
            let before = String(text[..<address.lowerBound].suffix(22)), after = hit[3].map { String(text[$0]) } ?? ""
            let copied = Self.has("\\b(?:copie|cc)\\W*(?:à|a|de|pour)?\\W*$", before) || after.contains("copie") || after.contains("cc")
            if copied { copies.append(String(text[address])) } else { to.append(String(text[address])) }
            text.replaceSubrange(all, with: " \u{2} ")
        }
        let stop = "(?=\\s*(?:[,;:\u{1}\u{2}?!]|\\.\\s|\\.?$|\\b(?:objet|sujet|avec|en|pour|que|qu'|qui|et|sur|dans|puis|comme|disant|dont|lui|leur|si|s'il|le texte|tu|faut|texte|corps|je|j'|où|mets)(?=\\W|$)))"
        if let hit = Self.ranges("\\b(?:en copie|en cc|cc)(?: à| a| de)? ((?!\u{2})\\p{L}[\\p{L}' -]*?)\(stop)", text).first, let name = hit[1], let all = hit[0] {
            copies.append(Self.tidy(String(text[name])))
            text.replaceSubrange(all, with: " \u{2} ")
        } else if let hit = Self.ranges("\\b(?:mets?|avec|et) (\\p{L}[\\p{L}'-]*(?: \\p{L}[\\p{L}'-]*)?) en (?:copie|cc)\\b", text).first, let name = hit[1], let all = hit[0] {
            copies.append(Self.tidy(String(text[name])))
            text.replaceSubrange(all, with: " \u{2} ")
        }
        let toThem = Self.has("^\\W*(?:envoie|écris|ecris|dis|demande|réponds|reponds|propose|souhaite)[- ](?:lui|leur)\\b", text)
        if to.isEmpty, !toThem {
            let nouns = "\(Self.mailNouns)|messages?|mots?|brouillon|réponse|reponse|sms|textos?|slack|whatsapp"
            let verbs = "envoi(?:e|es|er)|envoyer|écri(?:s|re|ves)|ecri(?:s|re|ves)|répon(?:ds|dre)|repon(?:ds|dre)|dis|dire|demande|adressée?|transf[eéè]re[rz]?"
            for pattern in kind == .reply ? ["^\\W*(?:réponds|reponds|répondre|repondre) (?:à|a|au|aux) (\\p{L}[\\p{L}' -]*?)\(stop)"] : [
                "^\\s*pour (\\p{Lu}[\\p{L}-]+)(?=,)",
                "\\b(?:destinée?|adressée?) (?:à|a|au|aux) (\\p{L}[\\p{L}' -]*?)\(stop)",
                "\\bdestinataires?[ :,]*(?:c'est )?(\\p{L}[\\p{L}' -]*?)\(stop)",
                kind == .chat ? "^\\W*(?:préviens|previens) (?!que|qu'|de)(\\p{L}[\\p{L}' -]*?)\(stop)" : "\\b(?:préviens|previens|prévenir|prevenir) (?!que|qu'|de)(\\p{L}[\\p{L}' -]*?)\(stop)",
                "\\b(?:\(nouns))\\b[^,:\u{1}\u{2}]{0,28}?\\s(?:à|a|au|aux|pour)\\s+(\\p{L}[\\p{L}' -]*?)\(stop)",
                "\\b(?:\(verbs))\\b[^,:\u{1}\u{2}]{0,28}?\\s(?:à|a|au|aux)\\s+(\\p{L}[\\p{L}' -]*?)\(stop)",
            ] {
                guard let hit = Self.ranges(pattern, text).first(where: { $0[1].map { Self.isPerson(String(text[$0])) } == true }),
                    let name = hit[1] else { continue }
                let said = Self.tidy(String(text[name]))
                let bare = Self.tidy(Self.cut("\\b(?:groupe |fil |canal )?(?:\(Self.chatApps))\\b", said))
                to = bare.isEmpty || French.plain(bare) == ["groupe"] ? [] : [bare]
                // The words before stay: "écris à Nadia pour …" loses only "à Nadia".
                var from = name.lowerBound
                if let small = Self.ranges("(?:^|\\s)(?:à|a|au|aux|pour|destinataires?|destinée?s? (?:à|au)|adressée?s? (?:à|au))[ :,]+$", String(text[..<from])).first?[0] {
                    from = text.index(text.startIndex, offsetBy: text[..<from].distance(from: text.startIndex, to: small.lowerBound))
                }
                text.replaceSubrange(from..<name.upperBound, with: " \u{2} ")
                // "À Paul et Marie".
                if let more = Self.ranges("\u{2}\\s*(?:et|,) (?:à )?(\\p{Lu}[\\p{Ll}-]+)\(stop)", text).first, let other = more[1], let all = more[0],
                    text[other].first?.isUppercase == true {
                    to.append(String(text[other]))
                    text.replaceSubrange(all, with: " \u{2} ")
                }
                break
            }
        }

        // The subject: named before or after its words.
        let next = "(?=\\s*[,;.]?\\s*(?:\u{1}|\u{2}|$|(?:et |puis |, |avec )*(?:\\b(?:tu |je )?(?:lui |leur )?(?:écris|ecris|rédige[sz]?|redige[sz]?|dis|dit|mets|demandes?|propose[sz]?|explique[sz]?|remercie[sz]?|préviens|previens|précise[sz]?|indique[sz]?|raconte[sz]?|annonce[sz]?|accepte[sz]?|refuse[sz]?|insiste[sz]?|taperai|écrirai|envoie[sz]?|rappelle[sz]?)\\b|(?:le |comme |en |pour |un )?(?:petit )?(?:texte|corps|contenu|destinataire)\\b|(?:le |un )?(?:petit )?message\\b|pour (?:lui|leur|l'|le |la |les |dire|demander|prévenir|se )|(?:qui dit|où tu|disant|et que|et le|et c'est)\\b)))"
        if subject == nil {
            let before = "\\b(?:mets?|mettre|avec)\\s+(?:juste )?((?!comme\\b|en\\b|pour\\b|un objet|objet|l'objet|le sujet)[^\u{1}\u{2}]+?)\\s+(?:en|comme|dans l')\\s?(?:objet|sujet)\\b(?:\\s+d(?:u|'un)\\s+(?:nouveau )?(?:\(Self.mailNouns)|message))?"
            let named = "(?:\\b(?:avec|et|ayant|comme|en|pour|dont|un|le|mets?|a)\\s+|\\bl')*\\b(?<!au )(?:objet|sujet|titre|intitulé|intitule|titré)\\b(?!\\s+de ce)(?:\\s*(?:c'est|est|sera|du mail|:|,))*\\s+([^\u{1}\u{2}]+?)\(next)"
            for pattern in [before, named] {
                guard let hit = Self.ranges(pattern, text).first, let value = hit[1], let all = hit[0] else { continue }
                let said = Self.tidy(String(text[value]))
                guard !said.isEmpty else { continue }
                subject = said
                text.replaceSubrange(all, with: " \u{2} ")
                break
            }
        }

        // The text itself, or what it is to say.
        if let quoted {
            body = quoted
            return
        }
        text = Self.cut("[ ,;.\u{2}]+$", text, with: "")
        let exact = [
            "\\b(?:avec |et )?(?:avec|écrit|ecrit|marqué|juste)\\s+(?:écrit |ecrit |marqué )?dedans\\s*:?\\s*([^\u{1}\u{2}]+)$",
            "\\b(?:(?:avec|et|mets?|juste|comme|en|le|pour|son)\\s+|,\\s*)*(?:texte|corps|contenu)(?: du (?:mail|message))?\\s*(?:c'est|est|suivant|sera|:)*\\s*((?!de\\b|pour\\b|qui\\b|poli|où\\b)[^\u{1}\u{2}]+)$",
            "\\b(?:le |comme |avec le |avec comme )?message\\s*(?:c'est|est|suivant)?\\s*:\\s*([^\u{1}]+)$",
            "\\b(?:message|texte|corps)\\s+(?:c'est|suivant)\\s+([^\u{1}\u{2}]+)$",
            "\\b(?:texte|corps|contenu)\\s*(?:c'est|est|:)\\s*([^\u{1}\u{2}]+?)[ ,]*\u{2}",
            "\\b(?:tu (?:lui |leur |y )?(?:écris|ecris|mets|dis)(?: juste)?|qui dit|disant|écris juste|dis juste|dis-lui juste|mets juste|et (?:écris|ecris|mets|marque)(?: dedans)?)\\s*:?\\s*(?!que\\b|qu'|qu'il|un\\b|une\\b|à\\b|lui\\b|quelque|le (?:texte|message))([^\u{1}\u{2}]+)$",
            "^[^:]{3,80}\\s?:\\s*([^\u{1}\u{2}]+)$",
            "^\\W*(?:tape|saisis)\\s+([^\u{1}\u{2}]+)$",
        ] + (kind == .mail ? [] : [
            "^\\W*(?:répon(?:ds|dre|dez)|repon(?:ds|dre|dez))(?:[- ](?:lui|leur|juste|simplement))*[ ,:\u{2}]+(?!que\\b|qu'|à\\b|a\\b|pour\\b|de\\b|en\\b|un\\b|une\\b|ce\\b|poliment|gentiment|sur\\b|au\\b|favorablement)([^\u{1}]+)$",
            "^\\W*(?:tu peux |et )?(?:envoie|envoyer|écris|ecris|mets)(?:[- ](?:lui|leur|juste|simplement))*[ ,:\u{2}]+(?!que\\b|qu'|à\\b|a\\b|pour\\b|de\\b|un\\b|une\\b|le\\b|ce\\b|sur\\b|moi\\b)([^\u{1}\u{2}]+?)(?: (?:dans|sur|à|en réponse) (?:cette|la|ce|notre|slack|whatsapp|messages)\\b.*)?$",
        ])
        for pattern in exact {
            guard let hit = Self.ranges(pattern, text).first, let value = hit[1] else { continue }
            let said = Self.cut("\\s+", String(text[value]).replacingOccurrences(of: "\u{2}", with: " ")).trimmingCharacters(in: CharacterSet(charactersIn: " ,;:"))
            guard !said.isEmpty else { continue }
            body = said
            return
        }
        // Whatever is left that says something is what the text is about.
        let idle: Set<String> = [
            "mail", "mails", "email", "e", "courriel", "message", "messages", "mot", "brouillon", "nouveau", "nouvelle", "reponse", "repondre", "reponds",
            "envoie", "envoyer", "envoies", "ecris", "ecrire", "ecrives", "redige", "rediger", "prepare", "preparer", "fais", "faire", "fait", "cree", "creer",
            "commence", "compose", "mets", "met", "mettre", "ajoute", "tu", "peux", "pourrais", "me", "m", "moi", "j", "je", "aimerais", "voudrais", "veux", "que", "faudrait", "faut",
            "il", "on", "s", "te", "plait", "stp", "svp", "et", "puis", "avec", "comme", "en", "pour", "a", "au", "sur", "dans", "ce", "cette", "c", "est", "ouvres", "ouvre",
            "adresse", "destinataire", "objet", "sujet", "sms", "texto", "slack", "whatsapp", "lui", "leur", "juste", "direct", "petit", "conversation", "bonjour", "merci", "suite", "destine", "adresse", "hop", "intitule", "titre", "balance", "partir", "dedans", "allez",
            // "Mais tu l'envoies pas" says nothing to write.
            "mais", "pas", "surtout", "ne", "n", "l", "encore", "rien", "attends", "sans", "vide",
        ]
        let left = Self.tidy(text.replacingOccurrences(of: "\u{2}", with: " "))
        let words = French.plain(left).filter { !idle.contains($0) && !French.determiners.contains($0) }
        // "Un petit message de test" is asked for by its kind alone.
        if words.contains(where: { $0.count > 2 }) { brief = left }
    }

    private static func isPerson(_ said: String) -> Bool {
        let words = French.plain(said)
        guard let first = words.first, words.count <= 5, Set(words).isDisjoint(with: ["mail", "message", "conversation", "courriel", "reponse"]) else { return false }
        if ["lui", "leur", "elle", "me", "se", "s", "ce", "cet", "cette", "dire", "que", "qu", "moi", "nous", "y", "quoi", "son", "sa", "ses", "un", "une", "tous", "toutes", "tout", "plus", "bientot", "midi", "demain", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"].contains(first) { return false }
        if first.count > 3, first.hasSuffix("er") || first.hasSuffix("ir") || first.hasSuffix("oir"), French.infinitive(first) != nil || !(said.first?.isUppercase ?? false) { return false }
        if ["l", "le", "la", "les"].contains(first), words.count > 1, French.infinitive(words[1]) != nil { return false }
        return !Set(words).isSubset(of: French.determiners)
    }

    // MARK: Forms

    private mutating func readForm(_ request: String, labels: [String]) {
        let request = Self.cut("[ ,]*(?:et |puis )*\\b(?:envoyer|envoie|envoies|valider|valide|soumettre|soumets) (?:le |ce )?formulaire\\W*$", request, with: ", et tu envoies")
        var text = Self.cut("^.*?\\b(?:formulaire(?: (?:de|d')\\s?\\p{L}+)?|les champs|ces champs)\\b\\s*(?:avec|:|,)?\\s*", request)
        text = Self.cut("^\\s*(?:sur|dans) (?:la|cette) page(?: (?:de|d'|du)\\s?\\p{L}+)?[ ,:]*", text)
        if Self.cut("\\W+", text, with: "").isEmpty { text = Self.cut("\\b(?:remplis|complète|complete)?\\s*(?:dans |sur )?(?:le|ce) formulaire\\b", request) }
        text = Self.cut("[ ,]*\\b(?:tu peux )?(?:me )?(?:mets?|mettre|remplis|remplir)(?:[- ])?(?:ça |tout ça )?(?:dans|sur) (?:le|ce|la|cette|l') ?(?:formulaire|page|annonce)\\W*$", text)
        text = Self.cut("\\b(?:dans|sur) (?:(?:le|ce|la|cette) (?:formulaire|page)|l'annonce)\\b", text)
        text = Self.cut("^\\W*(?:remplis|complète|complete)(?:[- ]moi)? (?:ça|les cases|la fiche|tout)\\s*(?:avec)?\\s*:?", text)
        sends = Self.has("\\benvoi(?:e|es)\\b|\\b(?:valide|valides|soumets)\\b", request) && !Self.has("\\b(?:sans (?:l')?envoyer|envoi?es? pas|valides? pas)\\b", request)
        text = Self.cut("[ ,]*\\b(?:et |puis |mais )*(?:tu |ne |n')*(?:l')?(?:envoies?|valides?|soumets)\\b.*$|[ ,]*\\bsans (?:l')?envoyer.*$", text)
        text = Self.cut("^\\s*(?:(?:tu peux |tu pourrais )?(?:me )?(?:mets?|mettre|remplis|remplir|renseigne|renseigner|complète|complete|compléter|completer|entre|tape|saisis|avec|et)(?: (?:la|cette) page)?(?: avec)?)\\s+", text, with: "")
        let glue = "(?:mon |ma |mes |le |la |les |l'|son |sa )?"
        // "Lyon comme ville", "69003 en code postal", "Morel dans le champ nom".
        for part in Self.pieces(text) where readPairs(part, labels: labels) == false {
            let part = Self.cut("^(?:mets?|remplis|écris|ecris|entre|tape|saisis|avec|puis|et)\\s+", part, with: "")
            if let hit = Self.ranges("^(.+?) (?:comme|en|pour|dans|au|à la) (?:(?:le |la |les |mon |ma |l')?(?:champ|case|rubrique) )?\(glue)(\\p{L}[\\p{L}' -]*)$", part).first, let value = hit[1], let name = hit[2] {
                fields.append(FieldText(text: Self.tidy(String(part[value])), field: Self.tidy(String(part[name]))))
            } else if let hit = Self.ranges("^\(glue)(?:champ )?(\\p{L}[\\p{L}' -]*?)(?:\\s*:\\s*| c'est | est | avec | = )(.+)$", part).first, let name = hit[1], let value = hit[2] {
                fields.append(FieldText(text: Self.tidy(String(part[value])), field: Self.tidy(String(part[name]))))
            }
        }
        if fields.count < 2 || fields.contains(where: { $0.text.count > 60 }) {
            let kept = fields
            fields = []
            if !readPairs(text, labels: labels) || fields.count < kept.count { fields = kept }
        }
    }

    /// "Nom Morel prénom Zoé ville Lille": the names of common fields part it.
    @discardableResult
    private mutating func readPairs(_ text: String, labels: [String]) -> Bool {
        let before = fields.count
        // "Dans le champ secteur alimentation", "pour le mail c'est …".
        let text = Self.cut("^\\s*(?:(?:dans|pour|en|avec|et|mets?) )*(?:le |la |mon |ma |l')?(?:champ |case )?", text, with: "")
        // "Lyon comme ville" is said the other way round.
        if Self.has("\\s(?:comme|en|dans)\\s", text), !Self.has("^(?:\(Self.names(labels)))\\b\\s*(?:tu mets|c'est|:)", text) { return false }
        let names = Self.names(labels)
        let hits = Self.ranges("\\b(\(names))\\b(?:\\s*(?::|c'est|est|tu mets|mets|avec))?\\s+", text)
        guard hits.first?[0]?.lowerBound == text.startIndex else { return false }
        for (index, hit) in hits.enumerated() {
            guard let all = hit[0], let name = hit[1] else { continue }
            let end = index + 1 < hits.count ? hits[index + 1][0]!.lowerBound : text.endIndex
            guard all.upperBound < end else { continue }
            let value = Self.tidy(Self.cut("[ ,]+(?:et|puis)?(?: (?:le|la|mon|ma|l'))?\\s*$", String(text[all.upperBound..<end])))
            if !value.isEmpty { fields.append(FieldText(text: value, field: String(text[name]))) }
        }
        return fields.count > before
    }

    private static func names(_ labels: [String]) -> String {
        let shown = labels.map { tidy(cut("\\s*(?:\\*|\\(.*\\)).*$", $0, with: "")) }.filter { $0.count > 1 && $0.count < 40 }
            .sorted { $0.count > $1.count }.map(NSRegularExpression.escapedPattern(for:))
        return (shown + [usualNames]).joined(separator: "|")
    }

    private static let usualNames = "code postal|nom de famille|date de naissance|date de départ|date de retour|numéro de téléphone|nombre de personnes|nom|prénom|prenom|adresse mail|adresse|e-?mail|mail|téléphone|telephone|portable|ville|pays|société|societe|entreprise|départ|depart|arrivée|arrivee|destination|date|heure|sujet|objet|message|commentaire|fonction|métier|quantité|personnes|voyageurs|passagers"

    private static func pieces(_ text: String) -> [String] {
        var parts: [String] = [], start = text.startIndex
        for hit in ranges("\\s*,\\s*(?:et )?|\\s+(?:et|puis)\\s+", text) {
            guard let range = hit[0] else { continue }
            parts.append(String(text[start..<range.lowerBound]))
            start = range.upperBound
        }
        parts.append(String(text[start...]))
        return parts.map(tidy).filter { !$0.isEmpty }
    }

    // MARK: Reminders, notes, events

    private static let day = "(?:lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche|aujourd'hui|demain|après-demain|apres-demain|ce soir|ce matin|cet après-midi|ce midi|tout à l'heure|la semaine prochaine|le mois prochain|ce week-end|tous les (?:jours|soirs|matins|midis|mois|ans)|toutes les semaines)"
    private static let months = "(?:janvier|février|fevrier|mars|avril|mai|juin|juillet|août|aout|septembre|octobre|novembre|décembre|decembre)"
    private static let hour = "(?:midi|minuit|\\d{1,2}\\s?(?:h|heures?)(?:\\s?\\d{2}| et demie| et quart)?|\\d{1,2}:\\d{2})"
    private static var moment: String {
        let date = "(?:\\d{1,2}|1er|premier)(?: \(months)|(?= du mois) du mois)?"
        let one = "(?:(?:pour |avant |dès |le |la |ce |à partir de |chaque |tous les )*(?:\(day)|le \(date)|dans (?:\\d+|une|deux|trois|quelques|un quart d'|une demi-)\\s?(?:minutes?|heures?|jours?|semaines?|mois))(?:s)?(?: prochaine?s?)?(?: (?:au )?(?:matin|midi|soir|après-midi|apres-midi))?(?: \(date))?|du \(date) au \(date)|(?:à|a|de|vers|pour|dès|avant|jusqu'à) \(hour)(?: (?:à|a|jusqu'à) \(hour))?(?: du (?:matin|soir))?)"
        return "\(one)(?:[ ,]+(?:\(one)|\(hour)|toute la journée))*"
    }

    private mutating func readEntry(_ request: String) {
        var text = request
        if let hit = Self.ranges("(?:^|(?<=[\\s,]))\(Self.moment)(?=$|[\\s,.!?])", text).max(by: { a, b in
            text.distance(from: a[0]!.lowerBound, to: a[0]!.upperBound) < text.distance(from: b[0]!.lowerBound, to: b[0]!.upperBound)
        }), kind != .note, let all = hit[0] {
            when = Self.tidy(Self.cut("^(?:pour)\\s+", String(text[all]), with: ""))
            text.replaceSubrange(all, with: " \u{2} ")
        }
        if let hit = Self.ranges("[«\u{201C}\"]\\s*([^»\u{201D}\"]+?)\\s*[»\u{201D}\"]", text).first, let inside = hit[1] {
            title = Self.tidy(String(text[inside]))
            return
        }
        text = Self.cut("\\b(?:dans|sur|à|a) (?:mon |mes |le |les |l'|ma |la )?(?:app |application |liste (?:de |des )?)?(?:agenda|calendrier|planning|rappels?|notes)\\b", text)
        text = Self.cut("[ ,]*\\b(?:tu peux |et )?(?:tu )?(?:me )?(?:mets?|note|ajoute|inscris|rajoute)(?:[- ](?:le|la|les|ça|moi ça|moi|un rappel))+\\s*[ ,\u{2}]*$", text)
        let polite = "(?:(?:est-ce que )?(?:faut|tu peux|tu pourrais|peux-tu|pourrais-tu|je veux|je voudrais|j'aimerais|il faut|faudrait|il faudrait)(?: que tu)? ?(?:me |m'|nous )?)?"
        let verb = "(?:prends en|garde(?: ça)?|ajoute[rsz]?|rajoute[rsz]?|mets?|mettre|crée[rsz]?|cree[rsz]?|créer|fai[st]|faire|note[rsz]?|prends?|prendre|inscris|inscrire|planifie[rsz]?|programme[rsz]?|cale[rsz]?|bloque[rsz]?|pose[rsz]?|écris|ecris|rappell?e[rsz]?|rappeler|pense[rz]?|penser)"
        let thing = "(?:(?:dans )?(?:un |une |le |la |mon |ma |petit |petite |nouveau |nouvelle |nouvel )*(?:rappel|note|événement|evenement|évènement|mémo|memo|créneau))"
        let link = "(?:intitulée?s?|appelée?s?|qui s'appelle|qui dit|avec|avec écrit|pour(?: me rappeler)?|que|qu'il faut|qu'|de|d'|du|à|sur|quelque part|vite fait|rapidement|dedans|suivante?|comme titre|titre|:|,|\u{2})"
        text = Self.cut("^[\\s,\u{2}]*\(polite)\(verb)?(?:[- ](?:moi|nous|me))?\\s*\(kind == .note ? "" : "(?:penser )?")\(thing)?(?:\\s*\(link)(?![\\p{L}]))*(?:\\s*(?:qu'|d')(?:il faut )?)?\\s*", text, with: "")
        // "J'ai rendez-vous chez le kiné".
        text = Self.cut("^\\s*(?:faut que je|j'ai|on a|il y a|je dois|il faut que je\(kind == .note ? "" : "|penser à"))\\s+(?:un |une )?", text, with: "")
        if kind == .event { text = Self.cut("^\\s*(?:un|une|le|la|mon|ma|mes)\\s+", text, with: "") }
        let said = Self.tidy(Self.cut("\\s+(?:pour|le|à|de|avant)\\s*$", text.replacingOccurrences(of: "\u{2}", with: " ")))
        title = said.isEmpty ? nil : said
    }
}
