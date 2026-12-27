import ApplicationServices
import Foundation

/// Something drawn over the screen for the person to see. It is on top of the
/// apps, never in them.
public struct ScreenMark: Equatable, Sendable {
    public enum Shape: String, Sendable { case circle, box, underline, arrow, star, heart, check, cross, line, text
        case smiley, sad, wink, sun, house, flower, cloud, person, triangle, spiral
        /// `text` is the picture, or the words, themselves.
        case emoji, words

        /// Stands on its own: beside a thing, never stretched around it.
        var isFigure: Bool {
            switch self {
            case .circle, .box, .underline, .arrow, .line, .text: false
            default: true
            }
        }
    }
    public var shape: Shape
    public var x: Double, y: Double, width: Double, height: Double
    public var text: String?
    /// "rouge", "bleu"…; none is Nacre's own.
    public var color: String?

    public init(_ shape: Shape, x: Double, y: Double, width: Double, height: Double, text: String? = nil, color: String? = nil) {
        (self.shape, self.x, self.y, self.width, self.height, self.text, self.color) = (shape, x, y, width, height, text, color)
    }
}

/// "Entoure le total", "souligne les dates", "dessine un cœur au milieu".
public struct Drawing: Equatable, Sendable {
    public enum Target: Equatable, Sendable {
        /// Every one of its kind: "tous les prix".
        case all(Relay.What), controls(Set<String>)
        case named(String)
        /// A part of the screen: 0...1 from its left and top.
        case spot(x: Double, y: Double)
        case nothing
        /// Nobody knows how to draw this.
        case unknown(String)
    }

    public var shape: ScreenMark.Shape
    public var target: Target
    public var note: String?
    public var color: String?
    public var size = 150.0
    public var count = 1
    /// "… et un soleil": beside the first.
    public var also: [Drawing] = []

    public init(shape: ScreenMark.Shape, target: Target, note: String? = nil) { (self.shape, self.target, self.note) = (shape, target, note) }

    private static let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
    private static let shapes: [(String, ScreenMark.Shape)] = [
        ("cercle|rond", .circle), ("carré|cadre|rectangle|encadré", .box), ("flèche|fleche", .arrow), ("étoile|etoile", .star), ("cœur|coeur", .heart),
        ("coche", .check), ("croix", .cross), ("trait|ligne", .line),
    ]
    private static let most = 24

    public static func read(_ request: String) -> Drawing? {
        if Tongue.current == .english { return readEnglish(request) }
        let text = withoutPoliteEnding(withoutPoliteOpening(request)).replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: ":-?\\)|🙂|😀|😊", with: "smiley", options: .regularExpression).replacingOccurrences(of: ";-?\\)|😉", with: "smiley clin d'oeil", options: .regularExpression)
            .replacingOccurrences(of: ":-?\\(|🙁|😢", with: "smiley triste", options: .regularExpression).replacingOccurrences(of: "<3|❤️?", with: "cœur", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " .!"))
        func rest(_ pattern: String) -> String? {
            text.range(of: "^(?:\(pattern))(?:-moi)?(?= |$)", options: options).map { text[$0.upperBound...].trimmingCharacters(in: .whitespaces) }
        }
        if let left = rest("efface|effacer|enlève|enleve|enlever|retire|supprime|vire|gomme") {
            let what = "^(?:juste )?(?:tous |toutes |tout )?(?:les |mes |tes |le |la |ce |cette |l')?(?:derniers? |dernière )?(?:dessins?|annotations?|cercles?|ronds?|flèches?|traits?|marques|gribouillis|étoiles?|cœurs?|croix|smileys?|figures?|soleils?|(?:tout )?(?:ce )?(?:que |qu'il )(?:tu as|t'as|t as|y a) (?:dessiné|écrit|entouré|souligné))(?: (?:à|sur|de) (?:l'|mon )écran)?$"
            return left.range(of: what, options: options) == nil ? nil : Drawing(shape: .circle, target: .nothing)
        }
        if let figure = figure(text) { return figure }
        // "Annote le total : à vérifier", "annote le total avec à vérifier".
        if let left = rest("annote|annoter|commente") {
            guard let cut = left.range(of: " ?: | avec (?:le mot |la note |le texte )?| en écrivant ", options: options) else { return nil }
            let note = left[cut.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: " «»\"“”"))
            let target = aim(String(left[..<cut.lowerBound]))
            return note.isEmpty || target == .nothing ? nil : Drawing(shape: .box, target: target, note: String(note.prefix(80)))
        }
        for (verb, shape) in [("entoure|entourer|entourez|encercle|encercler", ScreenMark.Shape.circle), ("encadre|encadrer", .box), ("souligne|souligner", .underline)] {
            guard var left = rest(verb) else { continue }
            var color: String?
            if let hit = left.range(of: "(?:^| )en (?:\(colors.joined(separator: "|")))(?= |$)", options: options) {
                color = String(left[hit].split(separator: " ").last ?? "").lowercased()
                left.removeSubrange(hit)
                left = left.trimmingCharacters(in: .whitespaces)
            }
            var drawing = Drawing(shape: shape, target: aim(left))
            drawing.color = color
            return drawing.target == .nothing ? nil : drawing
        }
        guard let left = rest("dessine|dessiner|trace|tracer|fais|faire|mets|mettre|ajoute|ajouter|pose") else { return nil }
        let onlyDraws = text.range(of: "^(?:dessine|trace)", options: options) != nil
        for (names, shape) in shapes {
            guard let hit = left.range(of: "^(?:une? |des )?(?:grande? |petite? |gros |grosse )?(?:\(names))s?(?: rouges?| roses?| bleue?s?)?(?= |$)", options: options) else { continue }
            let after = left[hit.upperBound...].trimmingCharacters(in: .whitespaces)
            if after.isEmpty { return onlyDraws ? Drawing(shape: shape, target: .spot(x: 0.5, y: 0.5)) : nil }
            if let spot = spot(after) { return Drawing(shape: shape, target: spot) }
            guard let place = after.range(of: "^(?:qui (?:montre|pointe)(?: vers| sur)?|autour|sur|vers|à côté|devant|sous|pour montrer) ?(?:de |d'|du |des )?", options: options) else { return nil }
            // "Autour du total" lost its article.
            let target = aim(String(after[place.upperBound...]))
            return target == .nothing ? nil : Drawing(shape: shape, target: target)
        }
        return nil
    }

    private static func spot(_ said: String) -> Target? {
        let plain = French.plain(said).joined(separator: " ")
        guard plain.range(of: "^(?:au|en|a|dans|sur) .*(?:milieu|centre|haut|bas|gauche|droite)(?: de l ecran| de la page)?$", options: .regularExpression) != nil else { return nil }
        let x = plain.contains("gauche") ? 0.2 : plain.contains("droite") ? 0.8 : 0.5
        return .spot(x: x, y: plain.contains("haut") ? 0.25 : plain.contains("bas") ? 0.75 : 0.5)
    }

    private static func aim(_ said: String) -> Target {
        let plain = French.plain(said).joined(separator: " ")
        guard !plain.isEmpty else { return .nothing }
        if let many = plain.range(of: "^(?:toutes les|tous les|chaque|les) ", options: .regularExpression) {
            let name = plain[many.upperBound...]
            func all(_ words: String) -> Bool { name.range(of: "^(?:\(words))(?: (?:de la page|a l ecran|qui sont a l ecran|affiches))?$", options: .regularExpression) != nil }
            if all("prix|montants?|tarifs?|sommes") { return .all(.amount) }
            if all("dates?|jours") { return .all(.date) }
            if all("numeros? de telephone|telephones") { return .all(.phone) }
            if all("adresses? mails?|e mails?|mails?|adresses? e mails?") { return .all(.email) }
            if all("adresses?") { return .all(.address) }
            if all("boutons?") { return .controls(["AXButton", "AXPopUpButton", "AXMenuButton"]) }
            if all("liens?") { return .controls(["AXLink"]) }
            if all("champs?|cases?") { return .controls(["AXTextField", "AXTextArea", "AXComboBox", "AXCheckBox", "AXSearchField"]) }
            if all("titres?") { return .controls(["AXHeading"]) }
        }
        return .named(said.trimmingCharacters(in: CharacterSet(charactersIn: " «»\"“”")))
    }

    /// What to draw on this screen; empty when it is not there. `elements`
    /// are the controls and the texts.
    public func marks(on elements: [Element], screen: (width: Double, height: Double)) -> [ScreenMark] {
        switch target {
        case .nothing, .unknown: return []
        case .spot(let x, let y):
            let row = ([self] + also).flatMap { Array(repeating: $0, count: $0.count) }
            if shape == .line, count == 1, also.isEmpty {
                let width = min(size, screen.width * 0.94)
                return [ScreenMark(.line, x: min(max(x * screen.width - width / 2, 20), screen.width - width - 20), y: y * screen.height, width: width, height: 4, color: color)]
            }
            let gap = 1.25, size = min(size, screen.width * 0.85 / (gap * Double(row.count)))
            let width = gap * size * Double(row.count - 1) + size
            // The row stays on the screen, away from its edges.
            let left = min(max(x * screen.width - width / 2, 40), screen.width - width - 40)
            let top = min(max(y * screen.height - size / 2, 60), screen.height - size - 60)
            return row.enumerated().map { index, drawing in
                ScreenMark(
                    drawing.shape, x: left + Double(index) * gap * size, y: top, width: size, height: drawing.shape == .line ? 4 : size,
                    text: drawing.note, color: drawing.color
                )
            }
        case .controls(let roles):
            return Self.apart(elements.filter { roles.contains($0.role) && $0.width >= 8 && $0.height >= 8 }.map { mark(around: $0) })
        case .all(let what):
            return Self.apart(elements.flatMap { element -> [ScreenMark] in
                guard element.label.count <= 2_000 else { return [] }
                return Relay.candidates(what, in: element.label).map { mark(around: element, part: $0.value) }
            })
        case .named(let name):
            return Self.element(called: name, in: elements).map { [mark(around: $0, part: name)] } ?? []
        }
    }

    /// The control people call so, by the rules that point at one.
    public static func control(called name: String, in elements: [Element]) -> Element? {
        if case .point(let element, _, _, _)? = guidancePlan(target: name, elements: elements, highlight: false)?.steps.first { element } else { nil }
    }

    /// The shortest text or control with these words.
    public static func element(called name: String, in elements: [Element]) -> Element? {
        let bare = name.replacingOccurrences(of: "^(?:le |la |les |l'|un |une |mon |ma |mes )?(?:(?:bouton|lien|mot|texte|titre|champ|onglet|phrase|passage)s? )?(?:de |du |« ?)?", with: "", options: options)
        for said in [name, Tongue.current == .english ? englishBare(name) : bare] where !said.isEmpty {
            let plain = French.plain(said)
            guard !plain.isEmpty else { continue }
            if let same = elements.first(where: { $0.width > 0 && French.plain($0.label) == plain }) { return same }
            let holding = elements.filter { element in
                element.width > 0 && " \(French.plain(element.label).joined(separator: " ")) ".contains(" \(plain.joined(separator: " ")) ")
            }
            if let short = holding.min(by: { $0.label.count < $1.label.count }) { return short }
        }
        return nil
    }

    /// Around the words themselves when the app says where they are.
    public func mark(around element: Element, part: String? = nil) -> ScreenMark {
        let box = part.flatMap { element.label.count > $0.count + 2 ? Self.frame(of: $0, in: element) : nil }
            ?? CGRect(x: element.x, y: element.y, width: element.width, height: element.height)
        return mark(around: box)
    }

    /// Around a place on the screen.
    public func mark(around box: CGRect) -> ScreenMark {
        if shape.isFigure, shape != .check, shape != .cross {
            let side = max(34, min(box.height * 1.4, 90))
            return ScreenMark(shape, x: box.maxX + 8, y: box.midY - side / 2, width: side, height: side, text: note, color: color)
        }
        return ScreenMark(shape, x: box.minX, y: box.minY, width: box.width, height: box.height, text: note, color: color)
    }

    private static func frame(of words: String, in element: Element) -> CGRect? {
        guard let ref = element.ref?.element else { return nil }
        let value = (axCopyAttribute(ref, "AXValue").0 as? String) ?? element.label
        let range = (value as NSString).range(of: words, options: [.caseInsensitive, .diacriticInsensitive])
        guard range.location != NSNotFound else { return nil }
        var wanted = CFRange(location: range.location, length: range.length), found: CFTypeRef?
        guard let input = AXValueCreate(.cfRange, &wanted),
            AXUIElementCopyParameterizedAttributeValue(ref, "AXBoundsForRange" as CFString, input, &found) == .success,
            let found, CFGetTypeID(found) == AXValueGetTypeID() else { return nil }
        var box = CGRect.zero
        guard AXValueGetValue(found as! AXValue, .cgRect, &box), box.width > 2, box.height > 2 else { return nil }
        // Some apps answer with a place that is not in the element at all.
        return CGRect(x: element.x - 4, y: element.y - 4, width: element.width + 8, height: element.height + 8).contains(box) ? box : nil
    }

    /// A button and the text in it are one thing.
    private static func apart(_ marks: [ScreenMark]) -> [ScreenMark] {
        var kept: [ScreenMark] = []
        for mark in marks where kept.count < most && !kept.contains(where: { abs($0.x + $0.width / 2 - mark.x - mark.width / 2) < 12 && abs($0.y + $0.height / 2 - mark.y - mark.height / 2) < 10 }) {
            kept.append(mark)
        }
        return kept
    }
}
