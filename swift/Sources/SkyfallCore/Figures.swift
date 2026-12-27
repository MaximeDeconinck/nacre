import Foundation

/// "Dessine un petit smiley sur mon écran", "dessine trois étoiles bleues en
/// haut à droite", "écris bravo en grand sur l'écran".
extension Drawing {
    private static let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
    private static let onScreen = " (?:sur|à|en travers de|par-dessus|dans) (?:mon |l'|ton |cet |tout l'|le reste de l')écran(?: s'il (?:te|vous) pla[iî]t)?$"
    static let colors = ["rouge", "rose", "bleu", "vert", "jaune", "orange", "violet", "noir", "blanc"]
    private static let numbers = ["deux": 2, "trois": 3, "quatre": 4, "cinq": 5, "six": 6, "sept": 7, "huit": 8, "neuf": 9, "dix": 10, "des": 3, "quelques": 3, "plusieurs": 4, "plein de": 8]

    /// Drawn stroke by stroke; anything else is one of the Mac's pictures.
    private static let strokes: [(String, ScreenMark.Shape)] = [
        ("smiley|smileys|smiley content|smiley souriant|smiley qui sourit|sourire|visage|visage souriant|visage content|tete|bonhomme sourire", .smiley),
        ("smiley triste|smiley pas content|smiley qui pleure|visage triste", .sad), ("smiley qui fait un clin d oeil|clin d oeil|smiley clin d oeil", .wink),
        ("soleil", .sun), ("maison", .house), ("fleur|marguerite", .flower), ("nuage", .cloud), ("bonhomme|bonhomme baton|personnage", .person),
        ("triangle", .triangle), ("spirale|escargot en spirale|tourbillon", .spiral), ("cercle|rond", .circle), ("carre|care|cadre|rectangle", .box),
        ("etoile", .star), ("coeur", .heart), ("coche", .check), ("croix", .cross), ("trait|ligne", .line), ("fleche", .arrow),
    ]

    static func figure(_ request: String) -> Drawing? {
        // "Euh dessine un cœur, enfin un grand cœur rose".
        let text = request.replacingOccurrences(of: "^(?:euh|bon|alors|ben|tu saurais|tu sais|est-ce que tu (?:peux|sais)|je veux que tu|j'aimerais que tu) ", with: "", options: options)
            .replacingOccurrences(of: "^((?:dessin|gribouill)\\p{L}*(?:-moi)? ).+?,? (?:enfin|non|plutôt|ou plutôt|non plutôt)(?: plutôt)?,? (?=une? |des |deux |trois )", with: "$1", options: options)
        if let words = written(text) { return words }
        guard let verb = text.range(of: "^(?:re)?(?:dessine|dessiner|dessinez|gribouille|gribouiller|trace|tracer|fais|fait|faire|mets|mettre|ajoute|ajouter|affiche)(?:-moi| moi)? ", options: options) else { return nil }
        let said = String(text[verb.upperBound...]), saysScreen = (" " + said).range(of: onScreen, options: options) != nil
        let onlyDraws = text.range(of: "^(?:re)?(?:dessin|gribouill)", options: options) != nil
        if !onlyDraws, !saysScreen {
            // "Fais-moi une maison avec un toit rouge": only what is drawn by hand, and nothing an app may hold.
            guard text.range(of: "^(?:re)?(?:fais|fait|faire|trace|tracer)", options: options) != nil, said.range(of: " (?:dans|sur|pour|à) (?!couper|(?:le |la )?(?:gauche|droite|centre|milieu))", options: options) == nil else { return nil }
        }
        let hasTree = said.range(of: "^un (?:petit |grand |beau )?sapin\\b", options: options) != nil
        var name = (" " + said).replacingOccurrences(of: onScreen, with: "", options: options).trimmingCharacters(in: .whitespaces)
        // "… avec un toit rouge et une porte", "… pour couper l'écran en deux".
        let crosses = name.range(of: " pour (?:couper|séparer|diviser) .*$", options: options) != nil
        name = name.replacingOccurrences(of: "(?: qui a)?,? avec .*$| pour (?:couper|séparer|diviser|décorer|faire joli).*$", with: "", options: options)
        // "Un soleil en haut à gauche et un nuage à côté".
        name = name.replacingOccurrences(of: " (?:juste )?(?:à côté|dedans|dessous|au-dessus|en dessous|autour)(?= et |, |$)", with: "", options: options)
        var target = Target.spot(x: 0.5, y: 0.5)
        if let place = name.range(of: " (?:tout )?(?:au|en|à|dans|sur|vers) (?:le |la |l'|un )?(?:coin |bord |côté |partie )?(?:du |de la |en )?(?:beau )?(?:milieu|centre|haut|bas|gauche|droite)\\b(?:(?! et une? |, une? | et des ).)*", options: options) {
            let plain = French.plain(String(name[place])).joined(separator: " ")
            target = .spot(x: plain.contains("gauche") ? 0.2 : plain.contains("droite") ? 0.8 : 0.5, y: plain.contains("haut") ? 0.25 : plain.contains("bas") ? 0.75 : 0.5)
            name.removeSubrange(place)
        } else if name.range(of: " (?:autour|sur|à côté|devant|sous|au-dessus|près|dans|vers|qui (?:montre|pointe)|pour montrer)(?: |$)", options: options) != nil {
            // Around something: the rules for marks know it.
            return nil
        }
        // "Un smiley et un soleil", but not "un smiley et ouvre Notes".
        let parts = name.components(separatedBy: " et ").flatMap { $0.components(separatedBy: ", ") }.filter { !$0.isEmpty }
        let drawings = parts.map { one($0) }
        guard var first = drawings.first.flatMap({ $0 }), !drawings.contains(where: { $0 == nil }) else {
            // A bare "dessine …" is for Nacre, who says what it can do.
            guard onlyDraws, parts.count == 1, drawings[0] == nil, name.range(of: "^(?:une? |le |la |l'|des |moi )", options: options) != nil else { return nil }
            return Drawing(shape: .emoji, target: .unknown(name))
        }
        // By hand only: "fais un café" is no drawing.
        if !onlyDraws, !saysScreen, first.shape == .emoji && !hasTree { return nil }
        if crosses, first.shape == .line { first.size = 4_000 }
        first.target = target
        first.also = drawings.dropFirst().compactMap { $0 }
        return first
    }

    /// "Refais-le mais plus gros et en vert", "plus haut", about the drawing on
    /// the screen; nil when it is about something else.
    public func changed(by request: String) -> Drawing? {
        if Tongue.current == .english { return englishChanged(by: request) }
        let plain = French.plain(request).joined(separator: " ")
        let colors = Self.colors.joined(separator: "|")
        let more = "plus (?:gros|grosse|grand|grande|petit|petite|haut|bas|a gauche|a droite)", there = "en haut|en bas|a gauche|a droite|au milieu|au centre"
        let change = "(?:(?:mais |et |un peu |beaucoup |bien )*(?:\(more)|en (?:plus )?(?:grand|petit|gros|\(colors))|\(there)) ?)+"
        let again = "(?:(?:refais|redessine|fais|mets|deplace|dessine|change|passe|recommence)(?: (?:le|la|les|ca))? )?"
        guard plain.range(of: "^\(again)\(change)$", options: .regularExpression) != nil else { return nil }
        guard case .spot(var x, var y) = target else { return nil }
        var drawing = self
        if plain.range(of: "(?:plus (?:gros|grand)|en (?:plus )?(?:grand|gros))", options: .regularExpression) != nil { drawing.size = min(size * 1.8, 700) }
        if plain.range(of: "(?:plus petit|en (?:plus )?petit)", options: .regularExpression) != nil { drawing.size = max(size * 0.55, 40) }
        if plain.contains("haut") { y = plain.contains("plus haut") ? max(y - 0.2, 0.1) : 0.25 }
        if plain.contains(" bas") { y = plain.contains("plus bas") ? min(y + 0.2, 0.9) : 0.75 }
        if plain.contains("gauche") { x = plain.contains("plus a gauche") ? max(x - 0.2, 0.1) : 0.2 }
        if plain.contains("droite") { x = plain.contains("plus a droite") ? min(x + 0.2, 0.9) : 0.8 }
        if plain.contains("milieu") || plain.contains("centre") { (x, y) = (0.5, 0.5) }
        drawing.target = .spot(x: x, y: y)
        if let color = Self.colors.first(where: { plain.contains("en " + $0) || plain.contains("et " + $0) }) { drawing.color = color }
        return drawing
    }

    /// "Deux petites étoiles bleues".
    private static func one(_ said: String) -> Drawing? {
        var words = French.plain(said), drawing = Drawing(shape: .emoji, target: .spot(x: 0.5, y: 0.5))
        if words.starts(with: ["plein", "de"]) { drawing.count = 8; words.removeFirst(2) }
        else if let first = words.first, let count = numbers[first] ?? Int(first) { drawing.count = min(max(count, 1), 12); words.removeFirst() }
        else if let first = words.first, ["un", "une", "le", "la", "l", "mon", "ma", "d", "de"].contains(first) { words.removeFirst() }
        while let first = words.first {
            if ["petit", "petite", "petits", "petites", "mini"].contains(first) { drawing.size = 90 }
            else if ["grand", "grande", "grands", "grandes", "gros", "grosse", "grosses", "enorme", "enormes", "immense", "geant"].contains(first) { drawing.size = 300 }
            else if !["joli", "jolie", "jolis", "jolies", "beau", "belle", "beaux", "belles", "bel", "super"].contains(first) { break }
            words.removeFirst()
        }
        func color(_ word: String) -> String? {
            colors.first { [$0, $0 + "s", $0 + "e", $0 + "es"].contains(word) } ?? (["blanche", "blanches"].contains(word) ? "blanc" : ["violette", "violettes"].contains(word) ? "violet" : nil)
        }
        if words.count > 1, let last = words.last {
            if ["grand", "enorme", "geant", "geante"].contains(last) { drawing.size = 300; words.removeLast(words.dropLast().last == "en" ? 2 : 1) }
            else if last == "petit", words.dropLast().last == "en" { drawing.size = 90; words.removeLast(2) }
        }
        if words.count > 1, let last = words.last, let found = color(last) {
            drawing.color = found
            words.removeLast(words.count > 2 && words.dropLast().last == "en" ? 2 : 1)
        }
        guard !words.isEmpty else { return nil }
        // "Des étoiles", "des cœurs", "des gâteaux".
        let single = words.map { $0.count > 3 && ($0.hasSuffix("s") || $0.hasSuffix("x")) ? String($0.dropLast()) : $0 }
        for name in [words.joined(separator: " "), single.joined(separator: " ")] {
            if let stroke = strokes.first(where: { $0.0.split(separator: "|").contains(Substring(name)) }) { drawing.shape = stroke.1; return drawing }
            if let picture = Pictures.named(name) { drawing.note = picture; return drawing }
        }
        return nil
    }

    /// "Écris bravo en grand sur l'écran".
    private static func written(_ text: String) -> Drawing? {
        guard let verb = text.range(of: "^(?:[ée]cris|[ée]crire|[ée]crivez|marque|affiche)(?:-moi)? (?:le mot |les mots |le texte )?", options: options),
            let end = text.range(of: onScreen, options: options), end.lowerBound > verb.upperBound else { return nil }
        var words = String(text[verb.upperBound..<end.lowerBound]), drawing = Drawing(shape: .words, target: .spot(x: 0.5, y: 0.45))
        if let big = words.range(of: " en (?:très )?(?:grand|gros|énorme)$", options: options) { words.removeSubrange(big); drawing.size = 300 }
        words = words.trimmingCharacters(in: CharacterSet(charactersIn: " «»\"“”:"))
        // "Affiche les photos à l'écran" is about the app.
        guard !words.isEmpty, words.count <= 120, !(text.lowercased().hasPrefix("affiche") && ["le", "la", "les", "l", "mes", "mon", "ma", "tous", "toutes"].contains(French.plain(words).first ?? "")) else { return nil }
        drawing.note = words.prefix(1).uppercased() + words.dropFirst()
        return drawing
    }
}

/// The pictures of the Mac's keyboard, by their French names.
enum Pictures {
    private static let byName: [String: String] = {
        let file = "/System/Library/PrivateFrameworks/CoreEmoji.framework/Resources/fr.lproj/AppleName.strings"
        guard let names = NSDictionary(contentsOfFile: file) as? [String: String] else { return [:] }
        return Dictionary(names.map { (French.plain($0.value).joined(separator: " "), $0.key) }, uniquingKeysWith: min)
    }()
    private static let usual = [
        "ballon": "⚽️", "ballon de foot": "⚽️", "gateau": "🎂", "drapeau francais": "🇫🇷", "drapeau": "🚩", "pouce": "👍", "pouce en l air": "👍", "lune": "🌙", "eclair": "⚡️",
        "bateau": "⛵️", "tete de mort": "💀", "feu": "🔥", "flamme": "🔥", "arc en ciel": "🌈", "train": "🚆", "poisson": "🐟", "oiseau": "🐦", "sapin": "🎄", "cadeau": "🎁",
    ]

    static func named(_ name: String) -> String? {
        if let known = usual[name] ?? byName[name] { return known }
        // "Un bonhomme de neige" is the start of a longer name.
        guard name.count >= 4 else { return nil }
        return byName.filter { $0.key.hasPrefix(name + " ") }.min { ($0.key.count, $0.key) < ($1.key.count, $1.key) }?.value
    }
}
