import Foundation

// ---------------------------------------------------------------------------
// PaperForm: "remplis ce formulaire avec ma facture d'électricité"
//
// The file is found (FileFinder), LFM3 says which of its words go in which
// field, and only what stands in the file, letter for letter, is typed. A
// field the file says nothing about stays empty, and nothing is sent.
// ---------------------------------------------------------------------------

public enum PaperForm {
    /// What the file is called: "ma facture d'électricité".
    public static func read(_ request: String) -> String? {
        if Tongue.current == .english { return English.formPaper(request) }
        let said = request.trimmingCharacters(in: CharacterSet(charactersIn: " .!?")).replacingOccurrences(of: "\u{2019}", with: "'")
        let form = "(?:(?:ce|le|cette|la|cet|l')(?: |(?<='))?(?:formulaire|fiche|page|demande|inscription|déclaration|dossier|questionnaire|champs)|les champs|ça|tout)"
        let with = "(?:avec|à partir de|a partir de|d'après|grâce à|en utilisant|depuis)(?: (?:les )?(?:infos?|informations?|données|éléments)(?: (?:de|du|d'))?)?(?: ce qu'il y a (?:dans|sur))?"
        let thing = "((?:mon |ma |mes |le |la |les |l')?[\\p{L}].{2,60}?)"
        for pattern in ["(?:tu peux |peux-tu |est-ce que tu peux )?(?:me )?(?:remplis|remplir|remplit|complète|compléter)(?:-| )?(?:moi )?\(form) \(with) ?\(thing)", "(?:recopie|reporte|mets) (?:les )?(?:infos?|informations|données) (?:de |du |d')\(thing) (?:dans|sur) \(form)"] {
            let search = try! NSRegularExpression(pattern: "^\(pattern)$", options: .caseInsensitive)
            guard let hit = search.firstMatch(in: said, range: NSRange(said.startIndex..., in: said)), let range = Range(hit.range(at: 1), in: said) else { continue }
            let words = String(said[range])
            // "Avec mon nom et mon adresse" says what to write, not where it is.
            guard PaperTask.isPaper(words) else { return nil }
            return words
        }
        return nil
    }

    /// "Remplis que le fournisseur et la période, regarde ma dernière facture":
    /// some of the fields, and where what goes in them is.
    public static func part(_ request: String) -> (only: String, words: String, isStrict: Bool)? {
        if Tongue.current == .english { return English.formPart(request) }
        let said = request.trimmingCharacters(in: CharacterSet(charactersIn: " .!?")).replacingOccurrences(of: "\u{2019}", with: "'")
        let verb = "(?:tu peux |peux-tu |est-ce que tu peux )?(?:me )?(?:remplis|remplir|remplit|complète|complete|compléter|renseigne|renseigner)(?:-| )?(?:moi )?", strict = "(que |juste |seulement |uniquement |rien que |simplement )?"
        let where_ = "(?:regarde(?:[ -](?:dans|sur))?|va voir(?: dans| sur)?|avec|d'après|à partir de|prends(?: ça)?(?: dans)?|sers-toi de|en lisant|(?:tu (?:trouveras|trouves|verras|as) |tout |(?:tout )?ça |c'|les infos |le reste )(?:tout |ça |les infos |est |sont |se trouve |écrit )*(?:dans|sur))"
        let search = try! NSRegularExpression(pattern: "^\(verb)\(strict)(.{3,90}?)(?: seulement| uniquement)?[ ,;:]+(?:et )?\(where_) ((?:mon |ma |mes |le |la |les |l')?[\\p{L}].{2,60}?)$", options: .caseInsensitive)
        guard let hit = search.firstMatch(in: said, range: NSRange(said.startIndex..., in: said)), let only = Range(hit.range(at: 2), in: said), let words = Range(hit.range(at: 3), in: said), PaperTask.isPaper(String(said[words])) else { return nil }
        // "Ce formulaire", "tout": all of it, see `read`.
        guard said[only].range(of: "^(?:ce|cette|cet|le|la|l'|les|mon|ma)? ?(?:formulaire|fiche|page|demande|inscription|déclaration|dossier|questionnaire|champs|tout|ça|reste)\\b|^(?:ça|tout)\\b", options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        return (String(said[only]), String(said[words]), Range(hit.range(at: 1), in: said) != nil)
    }

    /// Which empty fields "le premier bloc" or "le nom et l'adresse" are; nil
    /// when something was named that the page does not have.
    public static func chosen(_ said: String, in elements: [Element]) -> [String]? {
        if Tongue.current == .english { return English.fields(said, in: elements) }
        let shown = labels(elements), words = French.plain(said), blocks = blocks(elements, shown)
        let ranks = ["premier": 0, "premiere": 0, "1er": 0, "deuxieme": 1, "second": 1, "seconde": 1, "troisieme": 2, "dernier": -1, "derniere": -1]
        if !Set(words).isDisjoint(with: ["bloc", "partie", "section", "cadre", "encadre", "rubrique", "paragraphe"]) {
            if let rank = words.lazy.compactMap({ ranks[$0] }).first { return blocks.count < 2 || rank >= blocks.count ? nil : (rank < 0 ? blocks.last : blocks[rank])?.labels }
            return blocks.first { block in let own = French.plain(block.title).filter { $0.count > 3 }; return !own.isEmpty && own.contains(where: words.contains) }?.labels
        }
        let small: Set<String> = ["le", "la", "les", "l", "de", "du", "des", "d", "mon", "ma", "mes", "un", "une", "champ", "champs", "case", "cases", "compagnie", "tout", "juste", "date"]
        var taken: Set<String> = []
        for piece in said.replacingOccurrences(of: " et | puis | ou |, | plus ", with: "|", options: [.regularExpression, .caseInsensitive]).split(separator: "|") {
            let named = French.plain(String(piece)).filter { !small.contains($0) && $0.count > 2 }
            guard !named.isEmpty else { continue }
            let hits = shown.filter { label in let own = French.plain(label); return named.allSatisfy { word in own.contains { $0 == word || $0 + "s" == word || $0 == word + "s" } } }
            guard !hits.isEmpty else { return nil }
            taken.formUnion(hits)
        }
        return taken.isEmpty ? nil : shown.filter(taken.contains)
    }

    /// The titles of the page, each with the empty fields under it.
    static func blocks(_ elements: [Element], _ shown: [String]) -> [(title: String, labels: [String])] {
        let places = elements.filter { FieldTask.isField($0) && shown.contains($0.label) }.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        let titles = elements.filter { $0.role == "AXHeading" && !$0.label.isEmpty }.sorted { $0.y < $1.y }
        var blocks: [(title: String, labels: [String])] = []
        for field in places {
            let title = titles.last { $0.y <= field.y }?.label ?? ""
            if blocks.last?.title == title { blocks[blocks.count - 1].labels.append(field.label) } else { blocks.append((title, [field.label])) }
        }
        return blocks
    }

    /// "Avec mes documents": none is named, the fields say which are needed.
    public static func isAll(_ words: String) -> Bool { Tongue.current == .english ? English.formHas(all: words) : words.range(of: "^(?:tous )?(?:mes|les) (?:documents?|papiers?|fichiers?|justificatifs?|infos?)(?: personnels?| administratifs?)?$", options: [.regularExpression, .caseInsensitive]) != nil }

    /// A paper a person has at home, and the fields it is the place for.
    struct Source { var name: String, means: String, near: [String], holds: String }
    /// The best place for a field comes first. A payslip also has an address,
    /// that of the company.
    static var sources: [Source] { Tongue.current == .english ? English.sources : frenchSources }
    private static let frenchSources: [Source] = [
        Source(name: "pièce d’identité", means: "An identity card, a passport or a residence permit", near: ["identité", "passeport", "nationalité", "naissance"], holds: "naissance|ne le|nee le|nationalite|carte d identite|piece d identite|nom|prenom"),
        Source(name: "facture d’énergie", means: "A bill for electricity, gas, water, internet or a phone", near: ["facture", "électricité", "abonnement", "consommation"], holds: "adresse|rue|code postal|ville|commune|nom|prenom"),
        Source(name: "avis d’impôt", means: "A tax notice", near: ["impôt", "revenus", "fiscal", "parts"], holds: "fiscal|fiscale|impots?|parts|revenus?|nom|prenom|adresse|code postal|ville"),
        Source(name: "fiche de paie", means: "A payslip", near: ["bulletin", "paie", "salaire", "cotisations"], holds: "employeur|entreprise|societe|profession|poste|emploi|fonction|metier|salaire|net|brut|embauche|entree|anciennete|contrat|securite sociale"),
        Source(name: "bail", means: "A lease or a rent receipt", near: ["bail", "location", "loyer", "locataire"], holds: "loyer|bailleur|proprietaire|surface|locataire|bail"),
        Source(name: "RIB", means: "Bank details: an IBAN", near: ["iban", "bancaire", "bic", "titulaire"], holds: "iban|bic|banque|titulaire|domiciliation|rib"),
        Source(name: "attestation d’assurance", means: "A certificate of insurance", near: ["attestation", "assurance", "assuré", "garanties"], holds: "assureur|assurance|police|assure|societaire|naissance|nom|prenom"),
    ]
    static func isFor(_ label: String, _ source: Source) -> Bool { French.plain(label).joined(separator: " ").range(of: "\\b(?:\(source.holds))\\b", options: .regularExpression) != nil }

    /// Which papers of the Mac are worth opening for these fields.
    static func candidates(_ labels: [String], in scope: [URL]) -> [URL] {
        let wanted = sources.filter { source in labels.contains { isFor($0, source) } }
        // The index takes its time for each, and answers them all at once.
        let lock = NSLock()
        nonisolated(unsafe) var all: [Int: [URL]] = [:]
        DispatchQueue.concurrentPerform(iterations: wanted.count) { index in
            let found = FileFinder.find(wanted[index].near[0], near: Array(wanted[index].near.dropFirst()), in: scope, most: 8).map(\.url)
            lock.withLock { all[index] = found }
        }
        var seen: Set<String> = []
        return wanted.indices.flatMap { all[$0] ?? [] }.filter { seen.insert($0.path).inserted }
    }

    /// The latest paper of each kind. `asks`: one turn of the model.
    static func byKind(_ papers: [Paper], model: any ChoosingModel, asks: (() throws -> Void) -> Void) -> [Int: Paper] {
        var best: [Int: (paper: Paper, p: Double, day: Pile.Day)] = [:]
        for paper in papers where paper.text.count >= 20 {
            var ranked: [Double] = []
            asks { ranked = try model.rank("What is this paper?", about: "Text of a paper, in \(English.isPaper(paper.text) ? "English" : "French"):\n\(paper.text.prefix(700))", options: sources.map(\.means), none: "Something else").options }
            guard let kind = ranked.indices.max(by: { ranked[$0] < ranked[$1] }), ranked[kind] >= 0.5 else { continue }
            let day = Pile.day(in: paper.text) ?? Pile.Day(year: 0, month: 0, day: 0)
            if let known = best[kind], known.day > day || (known.day == day && known.p >= ranked[kind]) { continue }
            best[kind] = (paper, ranked[kind], day)
        }
        return best.mapValues(\.paper)
    }

    /// The form filled in from several papers: the first that says it wins.
    public static func task(_ elements: [Element], in scope: [URL], model: any ChoosingModel, asks: (() throws -> Void) -> Void, progress: (String) -> Void) -> FieldTask? {
        let labels = labels(elements), (values, used) = gathered(labels, in: scope, model: model, asks: asks, progress: progress)
        guard !values.isEmpty else { return nil }
        var task = FieldTask(kind: .form)
        task.fields = labels.compactMap { label in values[label].map { FieldText(text: $0, field: label) } }
        let empty = labels.filter { values[$0] == nil }
        task.remark = Tongue.say("\(values.count) champs, d’après \(used.count) document\(used.count > 1 ? "s" : "") : \(used.map { "« \($0) »" }.joined(separator: ", "))." + (empty.isEmpty ? "" : " Rien trouvé pour : \(empty.joined(separator: ", ")).") + " Relis avant d’envoyer.",
            "\(values.count) fields, from \(used.count) document\(used.count == 1 ? "" : "s"): \(used.map { "“\($0)”" }.joined(separator: ", "))." + (empty.isEmpty ? "" : " Nothing found for: \(empty.joined(separator: ", ")).") + " Check it before you send it.")
        return task
    }

    static func gathered(_ labels: [String], in scope: [URL], model: any ChoosingModel, asks: (() throws -> Void) -> Void, progress: (String) -> Void) -> (values: [String: String], used: [String]) {
        progress(Tongue.say("Je cherche tes documents…", "Looking for your papers…"))
        let urls = candidates(labels, in: scope)
        progress(Tongue.say("Je lis \(urls.count) document\(urls.count > 1 ? "s" : "")…", "Reading \(urls.count) document\(urls.count == 1 ? "" : "s")…"))
        let kinds = byKind(Paper.read(urls, most: Paper.wholeText), model: model, asks: asks)
        var values: [String: String] = [:], used: [String] = []
        for (kind, source) in sources.enumerated() {
            guard let paper = kinds[kind] else { continue }
            let open = labels.filter { values[$0] == nil && isFor($0, source) }
            guard !open.isEmpty else { continue }
            progress(Tongue.say("Je lis ta \(source.name)…".replacingOccurrences(of: "ta bail", with: "ton bail").replacingOccurrences(of: "ta RIB", with: "ton RIB").replacingOccurrences(of: "ta a", with: "ton a"), "Reading your \(source.name)…"))
            var found: [(label: String, value: String)] = []
            asks { found = try model.fill(open, from: paper.text) }
            // The paper seldom calls its own maker "assureur".
            if let label = open.first(where: { ["assureur", "banque", "insurer", "insurance company", "bank", "bank name"].contains(French.plain($0).joined(separator: " ")) }), !found.contains(where: { $0.label == label }) {
                asks { if let name = try model.issuer(of: paper.text) { found.append((label, name)) } }
            }
            for (label, value) in found { values[label] = value }
            if !found.isEmpty { used.append(paper.url.lastPathComponent) }
        }
        return (values, used)
    }

    /// The example says what is wanted; the labels alone would not.
    static var shownSystem: String {
        Tongue.say(
            "Pour chaque document, tu relèves les mêmes informations que dans l'exemple, au même endroit du document, recopiées mot pour mot. Si le document ne le dit pas, laisse le champ vide : \"\".",
            "For each document you pick out the same things as in the example, from the same place in the document, copied word for word. If the document does not say, leave the field empty: \"\".")
    }

    /// Only what stands in the document, letter for letter.
    static func copied(_ json: String, labels: [String], text: String) -> [(label: String, value: String)] {
        guard let reply = JSON.parseOptional(json) else { return [] }
        let page = tidy(text)
        return labels.compactMap { label in
            let value = tidy(reply.get(label)?.stringValue ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " .,;:"))
            return !value.isEmpty && value != "-" && PageTable.stands(value, in: page) ? (label, value) : nil
        }
    }

    static var system: String { Tongue.say(frenchSystem, English.formSystem) }
    static var examples: [(String, String)] { Tongue.current == .english ? English.formExamples : frenchExamples }
    private static let frenchSystem = """
        Tu remplis un formulaire avec les informations d'un document. Pour chaque champ, recopie mot pour mot ce que dit le document, sans rien changer ni compléter. \
        Si le document ne le dit pas, laisse le champ vide : "". \
        « Nom », « Prénom », « Adresse », « Code postal », « Ville », « Téléphone » et « E-mail », sans autre précision, sont ceux de la personne à qui est le document (client, voyageur, assuré, patient), jamais ceux de l'entreprise ou du médecin.
        """
    private static let frenchExamples = [(
        frenchAsking(["Nom", "Prénom", "Code postal", "Téléphone", "Date de la facture", "Date de naissance"], "Garage Perrin, 5 rue Haute, 35000 Rennes, 02 99 00 00 01\nFacture du 6 mai 2025\nM. Karim Benali\n17 avenue du Lac, 35200 Rennes\nVidange : 89,00 €"),
        #"{"Nom":"Benali","Prénom":"Karim","Code postal":"35200","Téléphone":"","Date de la facture":"6 mai 2025","Date de naissance":""}"#
    ), (
        frenchAsking(["Ville de départ", "Ville d'arrivée", "Montant", "Téléphone"], "Autocars du Lac - Service client : 04 50 00 00 09\nAnnecy - Genève\nVendredi 6 mars 2026, 18 h 05\nPassagère : Mme Rose Amiel\nTotal : 12,50 €"),
        #"{"Ville de départ":"Annecy","Ville d'arrivée":"Genève","Montant":"12,50 €","Téléphone":""}"#
    )]
    static func asking(_ labels: [String], _ text: String) -> String { Tongue.current == .english ? English.formAsking(labels, text) : frenchAsking(labels, text) }
    private static func frenchAsking(_ labels: [String], _ text: String) -> String { "Document :\n\(text.prefix(5_000))\n\nChamps : \(labels.joined(separator: " ; "))" }
    static func schema(_ labels: [String]) -> JSONValue {
        .object([
            ("type", .string("object")), ("required", .array(labels.map { .string($0) })), ("additionalProperties", .bool(false)),
            ("properties", .object(labels.map { ($0, .object([("type", .string("string")), ("maxLength", .int(120))])) })),
        ])
    }

    /// What goes in each field; those the file says nothing sure about are
    /// left out.
    static func values(_ json: String, labels: [String], text: String) -> [(label: String, value: String)] {
        if Tongue.current == .english, English.isForm(labels) { return English.formValues(json, labels: labels, text: text) }
        guard let reply = JSON.parseOptional(json) else { return [] }
        let page = tidy(text), lines = text.split(separator: "\n").map { tidy(String($0)) }
        func said(for label: String) -> String { tidy(reply.get(label)?.stringValue ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " .,;:")) }
        func label(_ words: [String]) -> String? { labels.first { French.plain($0) == words } }
        var first = label(["prenom"]).map(said(for:)) ?? "", last = label(["nom"]).map(said(for:)) ?? ""
        last = cut(last, "^(?:m\\.|mr|mme|mlle|monsieur|madame|mademoiselle|docteur|dr)\\s+")
        if label(["prenom"]) != nil {
            let words = last.split(separator: " ").map(String.init)
            if !first.isEmpty, last.count > first.count, let range = last.range(of: first, options: [.caseInsensitive, .diacriticInsensitive]) {
                last = last.replacingCharacters(in: range, with: "").trimmingCharacters(in: .whitespaces)
            } else if first.isEmpty, words.count == 2 {
                // "KELLER Bruno" and "Bruno Keller".
                let isLastFirst = words[0] == words[0].uppercased() && words[1] != words[1].uppercased()
                (first, last) = isLastFirst ? (words[1], words[0]) : (words[0], words[1])
            }
        }
        // The one person named so in the paper is whose it is.
        if label(["nom"]) != nil, label(["prenom"]) != nil, let person = person(in: text) { (first, last) = person }
        // "Mme Camille Aubert" is a first name, then a name.
        if !first.isEmpty, !last.isEmpty, last != last.uppercased(), !page.contains("\(first) \(last)"), page.contains("\(last) \(first)") { (first, last) = (last, first) }
        // "Tours - Bordeaux Saint-Jean", on a line of its own.
        let trip = lines.lazy.compactMap { line -> (from: String, to: String)? in
            let ends = line.components(separatedBy: line.contains(" → ") ? " → " : " - ")
            return ends.count == 2 && ends.allSatisfy({ $0.count > 2 && $0.count < 40 && $0.rangeOfCharacter(from: .decimalDigits) == nil && !$0.contains(":") }) ? (ends[0], ends[1]) : nil
        }.first
        let postal = labels.first { Set(French.plain($0)).isSuperset(of: ["code", "postal"]) }.map(said(for:)).flatMap { code in code.range(of: "\\b\\d{5}\\b", options: .regularExpression).map { String(code[$0]) } }
        return labels.compactMap { label in
            let name = French.plain(label), all = Set(name)
            var value = switch name { case ["nom"]: last; case ["prenom"]: first; default: said(for: label) }
            if let trip, !all.isDisjoint(with: ["gare", "ville", "aeroport", "lieu"]) {
                if all.contains("depart") { value = trip.from } else if all.contains("arrivee") || all.contains("destination") { value = trip.to }
            }
            if all.isSuperset(of: ["code", "postal"]), let code = value.range(of: "\\b\\d{5}\\b", options: .regularExpression) { value = String(value[code]) }
            // "37000 Tours": the town that goes with the code.
            if name == ["ville"] || name == ["commune"], let postal, let line = lines.first(where: { $0.contains(postal) }), let town = line.range(of: "(?<=\\b\(postal) )\\p{Lu}[\\p{L}'-]+(?:[ -](?:(?:sur|sous|en|la|le|les|de|du|des|lès)[ -])?\\p{Lu}[\\p{L}'-]+)*", options: .regularExpression) { value = String(line[town]) }
            // "88213 - Sociétaire n° 4 556 120" is a number and more.
            if !all.isDisjoint(with: ["numero", "reference", "ref"]), let cut = value.range(of: " - ") { value = String(value[..<cut.lowerBound]) }
            // "Du 12 août au 11 octobre" is a period, not the date of anything.
            if all.contains("date"), value.range(of: "\\d.*\\b(?:au|à|jusqu'au)\\b.*\\d", options: [.regularExpression, .caseInsensitive]) != nil { return nil }
            // "Samedi 14 novembre 2026, départ 09 h 12" holds the date and more.
            if all.contains("date"), let date = value.range(of: "\\b\\d{1,2}(?:er)? (?:janvier|février|mars|avril|mai|juin|juillet|août|septembre|octobre|novembre|décembre)(?: \\d{4})?|\\b\\d{1,2}[/.-]\\d{1,2}[/.-]\\d{2,4}", options: [.regularExpression, .caseInsensitive]) { value = String(value[date]) }
            // The number to call them at is not the person's.
            if ["telephone", "mail", "email", "portable", "mobile"].contains(French.plain(label).last ?? ""), French.plain(label).count <= 2, let line = lines.first(where: { $0.contains(value) }),
                line.range(of: "service|assistance|contact|joindre|accueil|docteur|dr |standard|appel", options: [.regularExpression, .caseInsensitive]) != nil { return nil }
            guard !value.isEmpty, value != "-", PageTable.stands(value, in: page) else { return nil }
            return (label, value)
        }
    }
    /// "Mme Camille Aubert", when nobody else is called so.
    static func person(in text: String) -> (first: String, last: String)? {
        let name = "\\p{Lu}[\\p{L}'-]+", search = try! NSRegularExpression(pattern: "(?<!\\p{L})(?:M\\.|Mr|Mme|Mlle|Monsieur|Madame|Mademoiselle) (\(name))((?: (?:de |du |d')?\(name)){1,2})(?!\\p{L})")
        let found = Set(text.split(separator: "\n").map { tidy(String($0)) }.flatMap { line in
            search.matches(in: line, range: NSRange(line.startIndex..., in: line)).compactMap { hit in Range(hit.range(at: 1), in: line).flatMap { first in Range(hit.range(at: 2), in: line).map { [String(line[first]), line[$0].trimmingCharacters(in: .whitespaces)] } } }
        })
        guard found.count == 1, let one = found.first else { return nil }
        // "M. BENALI Karim".
        return one[0].count > 1 && one[0] == one[0].uppercased() && one[1] != one[1].uppercased() ? (one[1], one[0]) : (one[0], one[1])
    }
    private static func cut(_ text: String, _ pattern: String) -> String { text.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive]) }
    private static func tidy(_ text: String) -> String {
        text.replacingOccurrences(of: "[\u{A0}\u{202F}\\s]+", with: " ", options: .regularExpression).replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: .whitespaces)
    }

    /// Never from a file: the person types these.
    public static func isSecret(_ label: String) -> Bool {
        label.range(of: "mot de passe|password|code secret|cryptogramme|cvv|cvc|carte bancaire|numéro de carte$|code pin|code de sécurité|passcode|\\bpin\\b|security code|card number|secret (?:question|answer|word)|memorable (?:word|information)", options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func isWhatIsPaid(_ label: String) -> Bool {
        if Tongue.current == .english, English.isWhatIsPaid(label) { return true }
        return French.plain(label).joined(separator: " ").range(of: "^(?:montant|total|somme)(?: (?:total|ttc|preleve|paye|regle|a payer|de la facture|facture|du|en euros|a rembourser))*$", options: .regularExpression) != nil
    }

    /// The fields of the page that are still empty.
    public static func labels(_ elements: [Element]) -> [String] {
        var seen: Set<String> = []
        return elements.filter { FieldTask.isField($0) && isEmpty($0) && !$0.label.isEmpty && $0.label.count < 80 && !isSecret($0.label) }
            .map(\.label).filter { seen.insert($0).inserted }.prefix(30).map { $0 }
    }

    private static func isEmpty(_ field: Element) -> Bool {
        guard let ref = field.ref else { return true }
        return (cfToString(axCopyAttribute(ref.element, "AXValue").0) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The form filled in from `paper`; nil when it says nothing of use.
    public static func task(_ elements: [Element], from paper: Paper, model: any ChoosingModel) throws -> FieldTask? {
        let labels = labels(elements)
        guard !labels.isEmpty else { return nil }
        var values = try model.fill(labels, from: paper.text)
        guard !values.isEmpty else { return nil }
        // "Montant prélevé": the bill calls it "Total TTC", and the code knows
        // which of its amounts is the one that is paid.
        if let paid = labels.first(where: { isWhatIsPaid($0) }), !values.contains(where: { $0.label == paid }), let cents = Pile.amount(in: paper.text) { values.append((paid, Coin.of(paper.text).write(cents))) }
        var task = FieldTask(kind: .form)
        task.fields = values.map { FieldText(text: $0.value, field: $0.label) }
        let empty = labels.filter { label in !values.contains { $0.label == label } }
        task.remark = Tongue.say("D’après « \(paper.url.lastPathComponent) »." + (empty.isEmpty ? "" : " Il ne dit rien pour : \(empty.joined(separator: ", ")).") + " Relis avant d’envoyer.",
            "From “\(paper.url.lastPathComponent)”." + (empty.isEmpty ? "" : " It says nothing for: \(empty.joined(separator: ", ")).") + " Check it before you send it.")
        return task
    }
}

/// A whole file for a landlord, from papers that lie about in `folder`
/// (scripts/papiers.py).
public func benchHome(folder: URL) throws {
    let right = [
        "Nom": ["Aubert"], "Prénom": ["Camille"], "Date de naissance": ["14 mars 1991"], "Adresse actuelle": ["8 rue du Port", "8 rue du Port, 37000 Tours"], "Code postal": ["37000"], "Ville": ["Tours"], "Employeur": ["Ateliers Morvan"],
        "Profession": ["Assistante comptable"], "Type de contrat": ["CDI", "CDI, temps plein"], "Date d’embauche": ["3 octobre 2022"], "Salaire net mensuel": ["1 912,00 €"], "Revenu fiscal de référence": ["27 410 €"], "Nombre de parts": ["1"],
        "Loyer actuel": ["640 €", "640 € hors charges"], "Propriétaire actuel": ["M. Hervé Tassin", "Hervé Tassin"], "Assureur": ["Assurances du Vieux Port"], "IBAN": ["FR76 0000 0000 0000 0000 0000 097"], "Téléphone": [""],
    ]
    let labels = ["Nom", "Prénom", "Date de naissance", "Adresse actuelle", "Code postal", "Ville", "Téléphone", "Employeur", "Profession", "Type de contrat", "Date d’embauche", "Salaire net mensuel", "Revenu fiscal de référence", "Nombre de parts", "Loyer actuel", "Propriétaire actuel", "Assureur", "IBAN"]
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { throw SkyfallError("no model") }
    _ = try model.ensureReady()
    let started = DispatchTime.now()
    let (values, used) = PaperForm.gathered(labels, in: [folder], model: model, asks: { work in try? work() }, progress: { print("\(Int(elapsedMsPublic(started))) ms: \($0)") })
    for label in labels where !(right[label] ?? []).contains(values[label] ?? "") { print("WRONG \(label): \(values[label] ?? "-")") }
    print("\(labels.filter { (right[$0] ?? []).contains(values[$0] ?? "") }.count) of \(labels.count) right, from \(used.joined(separator: ", ")), \(Int(elapsedMsPublic(started))) ms")
}

public func benchForms(file: URL, split: String?, verbose: Bool) throws {
    struct Item: Decodable { var split: String, id: String, text: String, fields: [[Field]] }
    enum Field: Decodable {
        case name(String), values([String])
        init(from decoder: Decoder) throws {
            let box = try decoder.singleValueContainer()
            if let name = try? box.decode(String.self) { self = .name(name) } else { self = .values(try box.decode([String].self)) }
        }
    }
    let items = try JSONDecoder().decode([Item].self, from: Data(contentsOf: file)).filter { split == nil || $0.split == split }
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { throw SkyfallError("no model") }
    _ = try model.ensureReady()
    var tally: [String: (right: Int, empty: Int, wrong: Int, count: Int)] = [:], times: [Double] = []
    for item in items {
        let wanted = item.fields.map { pair -> (String, [String]) in if case .name(let name) = pair[0], case .values(let values) = pair[1] { return (name, values) }; return ("", []) }
        let started = DispatchTime.now(), got = try model.fill(wanted.map(\.0), from: item.text)
        times.append(elapsedMsPublic(started))
        var row = tally[item.split] ?? (0, 0, 0, 0)
        for (label, values) in wanted {
            let value = got.first { $0.label == label }?.value ?? "", isRight = values.contains(value)
            row.count += 1
            if isRight { row.right += 1 } else if value.isEmpty { row.empty += 1 } else { row.wrong += 1 }
            if verbose || !isRight { print("\(isRight ? "ok" : value.isEmpty ? "empty" : "WRONG") \(item.id) \(label): \(value) (\(values.joined(separator: " / ")))") }
        }
        tally[item.split] = row
    }
    for (split, row) in tally.sorted(by: { $0.key < $1.key }) { print("\(split): \(row.right) right, \(row.wrong) wrong, \(row.empty) left empty, of \(row.count)") }
    print("median \(Int(times.sorted()[times.count / 2])) ms")
}
