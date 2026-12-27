import Foundation

/// "Apprends-moi à créer un rappel": the steps are shown one after the other,
/// and the person carries them out.
public enum Lesson {
    /// The task to be taught, as a request; nil for another request.
    public static func read(_ request: String) -> String? {
        if Tongue.current == .english { return englishRead(request) }
        let text = withoutPoliteEnding(withoutPoliteOpening(request)).replacingOccurrences(of: "\u{2019}", with: "'")
        let pattern = "^(?:(?:apprends|apprenez|apprendre|enseigne|explique|montre|montrez)[- ](?:moi|nous) (?:à |a |comment (?:on |je |faire pour |on fait pour |je fais pour |je peux |on peut )?|étape par étape (?:comment |à )?)|guide[- ]moi (?:pour |étape par étape pour |dans )|aide[- ]moi à apprendre à |je veux apprendre à |apprendre à )"
        guard let hit = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { return howTo(text) }
        let task = text[hit.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?"))
        guard let first = French.plain(task).first, Relay.order(task) != nil || French.infinitive(first) != nil else { return nil }
        // "Montre-moi comment ça marche" wants an explanation.
        return ["ca", "c", "cela", "etre", "avoir", "marche"].contains(first) ? nil : task
    }

    /// "Comment ouvrir un nouvel onglet sur Safari ?": what the Mac does by a
    /// command is shown, not done. "Comment faire un nœud" is for the web.
    private static func howTo(_ text: String) -> String? {
        guard let hit = text.range(of: "^comment (?:on (?:fait pour )?|je (?:fais pour |peux )?|(?:est-ce qu'on |est-ce que je )(?:fait pour |fais pour |peut |peux )?|faire pour |fait-on pour )?", options: [.regularExpression, .caseInsensitive]) else { return nil }
        let task = text[hit.upperBound...].replacingOccurrences(of: " (?:sur|dans|avec|avec le) (?:mon |le |un )?(?:mac|ordi|ordinateur|clavier|safari|chrome|firefox|finder|navigateur)(?= *[?!.]*$)", with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?"))
        guard case .single(let command)? = French.parse(task) else { return nil }
        switch command {
        case .openURL, .open, .type, .find, .point, .highlight, .repeatLast, .sessionControl, .scroll, .quitApp: return nil
        default: return task
        }
    }

    /// What to tell the person to do.
    public static func instruction(for action: PlannedAction) -> String {
        if Tongue.current == .english { return englishInstruction(for: action) }
        switch action {
        case .click(let element, _, _):
            if let menu = element.menu { return "Dans la barre des menus : " + (menu + [element.shownName]).joined(separator: " › ") }
            return "Clique sur « \(element.shownName) »"
        case .clickPoint(_, _, let target): return "Clique sur « \(target) »"
        case .press(let combo): return "Appuie sur \(combo.display)"
        case .type(let text, let into):
            let place = into.map { $0.label.isEmpty ? "" : " dans « \($0.label) »" } ?? ""
            return "Écris\(place) : \(text)"
        case .scroll(let direction, _, _): return direction == .up ? "Fais défiler vers le haut" : "Fais défiler vers le bas"
        case .open(let app): return "Ouvre \(app.name)"
        case .openURL(let url, _): return "Va sur \(URL(string: url)?.host ?? url)"
        case .drag: return "Dessine ici"
        case .point(_, _, _, let target): return target
        case .highlight(let text, _, _, _, _), .annotate(_, let text): return text
        case .answer(let text), .decline(let text), .ask(let text): return text
        }
    }
}
