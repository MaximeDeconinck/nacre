import AppKit
import ImageIO
import PDFKit
import Vision

/// What is inside the files of a folder, to sort them, name them or find one
/// by it. What a file says never becomes an order: d1 picks one of the folders
/// given to it, and LFM3 writes a name that `cleanName` cuts to a few words.
public struct Paper: Sendable {
    public let url: URL
    public let text: String
    /// Small enough for a model that sees; only when there is little to read.
    public let picture: Data?

    public static let mostText = 1_200
    /// For a form, all of it matters.
    public static let wholeText = 6_000
    private static let pictures: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tiff", "tif", "webp", "gif", "bmp"]
    private static let documents: Set<String> = ["docx", "doc", "rtf", "odt"]
    private static let plain: Set<String> = ["txt", "md", "csv", "tsv", "text", "log", "json", "xml", "ics", "vcf"]

    public init(url: URL, text: String, picture: Data? = nil) { (self.url, self.text, self.picture) = (url, text, picture) }

    /// Of a kind that has something to read.
    public static func isReadable(_ url: URL) -> Bool {
        let kind = url.pathExtension.lowercased()
        return kind == "pdf" || pictures.contains(kind) || documents.contains(kind) || plain.contains(kind)
    }

    public static func read(_ url: URL, most: Int = mostText) -> Paper {
        let kind = url.pathExtension.lowercased()
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .ubiquitousItemDownloadingStatusKey])
        // One that is only in iCloud would be downloaded, a film read whole.
        guard values?.ubiquitousItemDownloadingStatus.map({ $0 == .current }) ?? true, values?.fileSize ?? 0 < 80_000_000 else { return Paper(url: url, text: "") }
        // "Chauﬀage": PDFs draw two letters as one, and nobody finds the word.
        func short(_ text: String) -> String { String(PaperNames.apart(text).split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "\n").prefix(most)) }
        if pictures.contains(kind) {
            guard let image = shrunk(url) else { return Paper(url: url, text: "") }
            let text = short(rows(recognizeLines(image)))
            return Paper(url: url, text: text, picture: text.count < 60 ? image : nil)
        }
        if kind == "pdf", let file = PDFDocument(url: url), !file.isLocked {
            let text = short((0..<min(most > mostText ? 40 : 2, file.pageCount)).compactMap { file.page(at: $0)?.string }.joined(separator: "\n"))
            if text.count >= 40 { return Paper(url: url, text: text) }
            // A scan: its first page is a picture.
            guard let page = file.page(at: 0), let image = jpeg(page.thumbnail(of: CGSize(width: 1400, height: 1400), for: .mediaBox)) else { return Paper(url: url, text: text) }
            let seen = short(rows(recognizeLines(image)))
            return Paper(url: url, text: seen, picture: seen.count < 60 ? image : nil)
        }
        if documents.contains(kind), let whole = try? NSAttributedString(url: url, options: [:], documentAttributes: nil) { return Paper(url: url, text: short(whole.string)) }
        if plain.contains(kind), let file = try? FileHandle(forReadingFrom: url) {
            defer { try? file.close() }
            return Paper(url: url, text: short(String(decoding: (try? file.read(upToCount: 8_000)) ?? Data(), as: UTF8.self)))
        }
        return Paper(url: url, text: "")
    }

    /// "TOTAL TTC" and "50,70" are read apart, and stand on one line.
    static func rows(_ lines: [ScreenLine]) -> String {
        var rows: [[ScreenLine]] = []
        for line in lines.sorted(by: { $0.frame.midY < $1.frame.midY }) {
            if let near = rows.lastIndex(where: { row in row.allSatisfy { abs($0.frame.midY - line.frame.midY) < min($0.frame.height, line.frame.height) * 0.5 && ($0.frame.maxX <= line.frame.minX || line.frame.maxX <= $0.frame.minX) } }) { rows[near].append(line) } else { rows.append([line]) }
        }
        return rows.map { $0.sorted { $0.frame.minX < $1.frame.minX }.map(\.text).joined(separator: " ") }.joined(separator: "\n")
    }

    /// Several at a time: most of it is reading text in pictures.
    public static func read(_ urls: [URL], most: Int = mostText) -> [Paper] {
        let box = Box(urls.count)
        DispatchQueue.concurrentPerform(iterations: urls.count) { index in autoreleasepool { box.set(index, read(urls[index], most: most)) } }
        return box.all
    }

    private final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var papers: [Paper?]
        init(_ count: Int) { papers = Array(repeating: nil, count: count) }
        func set(_ index: Int, _ paper: Paper) { lock.withLock { papers[index] = paper } }
        var all: [Paper] { lock.withLock { papers.compactMap { $0 } } }
    }

    private static func shrunk(_ url: URL) -> Data? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1400, kCGImageSourceCreateThumbnailWithTransform: true,
            ] as CFDictionary) else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.8])
    }

    private static func jpeg(_ image: NSImage) -> Data? {
        image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:))?.representation(using: .jpeg, properties: [.compressionFactor: 0.8])
    }

    /// For a model: the name can help, "bail 2026.pdf".
    var shown: String { "File name: \(url.lastPathComponent)\nText in the file:\n\(text)" }
}

/// Where a file goes.
public enum Folders {
    /// The folders of a person's papers, and what d1 reads for each.
    public static var usual: [(name: String, means: String)] { Tongue.current == .english ? English.folders : frenchUsual }
    static let frenchUsual: [(name: String, means: String)] = [
        ("Factures", "An invoice, a bill, a receipt, a quote or a proof of purchase"),
        ("Banque et impôts", "A bank statement, savings, a budget, taxes"),
        ("Contrats et assurances", "A contract, a lease, a subscription or an insurance policy"),
        ("Travail", "Work: a CV, a cover letter, a payslip, an employment contract, notes of a work meeting"),
        ("Santé", "Health: a prescription, medical results, a vaccine, reimbursed care"),
        ("Voyages", "Travel: a ticket, a hotel booking, an itinerary"),
        ("Recettes", "A cooking recipe"),
        ("École et études", "School: a lesson, exercises, a report card"),
        ("Notices et garanties", "The manual, the assembly instructions or the warranty of an appliance or a piece of furniture"),
    ]
    static let photos = "Photos"
    static var shots: String { Tongue.say("Captures d’écran", "Screenshots") }

    /// What the name alone says.
    static func byKind(_ url: URL) -> String? {
        let name = url.lastPathComponent.precomposedStringWithCanonicalMapping.lowercased().replacingOccurrences(of: "’", with: "'")
        if name.range(of: "^(?:capture d'écran|screenshot|screen shot|screen recording|enregistrement de l'écran|simulator screen)", options: .regularExpression) != nil { return shots }
        switch url.pathExtension.lowercased() {
        case "mov", "mp4", "m4v", "avi", "mkv": return Tongue.say("Vidéos", "Videos")
        case "mp3", "m4a", "wav", "aiff", "flac": return Tongue.say("Sons", "Audio")
        case "dmg", "pkg", "zip", "tar", "gz", "7z", "rar", "iso": return Tongue.say("Installateurs et archives", "Installers and archives")
        default: return nil
        }
    }

    static let threshold = 0.4

    /// `own`: the folders that are already there, when the person wants these.
    public static func pick(for paper: Paper, own: [String] = [], model: any ChoosingModel) throws -> (folder: String?, p: Double) {
        if own.isEmpty, let kind = byKind(paper.url) { return (kind, 1) }
        guard !paper.text.isEmpty else { return (own.isEmpty && paper.picture != nil ? photos : nil, 1) }
        if own.isEmpty, paper.picture != nil { return (photos, 1) }
        let options = own.isEmpty ? usual.map { "\($0.name): \($0.means)" } : own
        let picked = try model.choose("Which folder does this file belong in?", about: paper.shown, options: options, none: "None of these folders")
        guard let index = picked.index, picked.p >= threshold else { return (nil, picked.p) }
        return (own.isEmpty ? usual[index].name : own[index], picked.p)
    }
}

/// A name that says what is in a file.
public enum PaperNames {
    static var system: String { Tongue.say(frenchSystem, English.nameSystem) }
    static var examples: [(String, String)] { Tongue.current == .english ? English.nameExamples : frenchExamples }
    static var looking: (system: String, ask: String) { Tongue.current == .english ? English.looking : frenchLooking }
    private static let frenchSystem = "Tu donnes un nom de fichier clair à un document, en français : 2 à 5 mots, ce que c'est, puis de qui ou de quoi. Jamais de date, de montant, d'heure ni de numéro. Tu réponds par ce nom seul."
    private static let frenchExamples = [
        ("Garage Perrin\nFACTURE 1180 du 6 mai 2025\nVidange et filtre à huile 89,00 €\nTotal TTC 89,00 €", "Facture Garage Perrin vidange"),
        ("Lasagnes aux légumes\n12 feuilles de lasagnes\n2 courgettes\n1 aubergine\nCuire 40 minutes", "Recette lasagnes aux légumes"),
        ("Club de judo de Vannes\nCertificat médical\nNe présente aucune contre-indication à la pratique du judo\nLe 2 septembre 2024", "Certificat médical judo"),
        ("Article;Quantité;Prix\nTentes;4;320\nDuvets;8;200", "Tableau matériel de camping"),
        ("MSI-4410\nMode d'emploi\nRadio-réveil Lumeo\n1. Réglez l'heure", "Notice radio-réveil Lumeo"),
    ]
    private static let frenchLooking = (system: "Tu réponds toujours en français, par quelques mots, sans phrase.", ask: "Que montre cette photo ? Donne-lui un titre de 2 à 5 mots.")

    /// What macOS itself recognizes in a photo, as a hint: with it LFM3-VL
    /// named 11 of 13 photos of macOS right, 8 without.
    static func hint(_ picture: Data) -> String {
        let request = VNClassifyImageRequest()
        guard (try? VNImageRequestHandler(data: picture).perform([request])) != nil else { return "" }
        let words = (request.results ?? []).filter { $0.confidence > 0.3 }.prefix(6).map { $0.identifier.replacingOccurrences(of: "_", with: " ") }
        return words.isEmpty ? "" : Tongue.say("\nIndice, en anglais, à traduire : ", "\nHint: ") + words.reversed().joined(separator: ", ") + "."
    }

    /// "Titre : Rose rapprochée. Indice : …" is "Rose rapprochée".
    static func ofPhoto(_ said: String) -> String? {
        let title = said.replacingOccurrences(of: "^(?:Titre|Sujet|Title|Subject) ?: ?", with: "", options: .regularExpression)
        return clean(title.components(separatedBy: ".")[0].replacingOccurrences(of: Tongue.say("^(?:un|une|des|le|la|les) ", "^(?:a|an|the|some) "), with: "", options: [.regularExpression, .caseInsensitive]))
    }

    /// Without the letters that are drawn as one.
    static func apart(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: { (0xFB00...0xFB06).contains($0.value) }) else { return text }
        return [("\u{FB00}", "ff"), ("\u{FB01}", "fi"), ("\u{FB02}", "fl"), ("\u{FB03}", "ffi"), ("\u{FB04}", "ffl"), ("\u{FB05}", "st"), ("\u{FB06}", "st")].reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1, options: .literal) }
    }

    static let months = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
    /// What papers are called, when they do not say it themselves.
    private static var kinds: Set<String> { Tongue.current == .english ? English.nameKinds : frenchKinds }
    private static var noise: Set<String> { Tongue.current == .english ? English.nameNoise.union(English.months) : frenchNoise }
    private static var loose: Set<String> { Tongue.current == .english ? English.nameLoose : frenchLoose }
    private static let frenchKinds: Set<String> = [
        "facture", "ticket", "reçu", "devis", "recette", "notice", "contrat", "bail", "relevé", "certificat", "attestation", "ordonnance", "résultats", "analyse", "analyses", "compte", "rendu", "billet", "réservation", "programme",
        "itinéraire", "voyage", "train", "avion", "vol", "lettre", "motivation", "candidature", "cv", "cours", "exercices", "bulletin", "notes", "fiche", "paie", "réunion", "garantie", "assurance", "abonnement", "tableau", "budget", "dépenses", "liste", "courses", "photo", "plan", "avis",
        "photos", "impôt", "impôts", "document", "carte", "embarquement", "restaurant", "électricité", "eau", "internet", "téléphone", "maths", "histoire",
    ]
    private static let frenchNoise: Set<String> = ["total", "ttc", "ht", "eur", "lot", "votre", "vos", "notre", "monsieur", "madame", "mme", "samedi", "dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi"]
    private static let frenchLoose: Set<String> = ["de", "du", "des", "la", "le", "les", "l", "d", "à", "a", "au", "aux", "et", "pour", "sur", "en", "avec", "par", "un", "une", "n"]

    /// "octobre 2026", read in the text and never written by the model: it
    /// makes dates up. Old ones are laws and lessons, not the paper's own.
    static func date(in text: String, now: Date = Date()) -> String? {
        let year = Calendar(identifier: .gregorian).component(.year, from: now)
        let plain = text.precomposedStringWithCanonicalMapping.lowercased()
        let pattern = "(?<![0-9])(?:(?:0?[1-9]|[12][0-9]|3[01])/(0?[1-9]|1[0-2])/|(?<!\\p{L})(" + months.joined(separator: "|") + ") )(20[0-9]{2})(?![0-9])"
        guard let search = try? NSRegularExpression(pattern: pattern) else { return nil }
        for hit in search.matches(in: plain, range: NSRange(plain.startIndex..., in: plain)) {
            func part(_ index: Int) -> String? { Range(hit.range(at: index), in: plain).map { String(plain[$0]) } }
            guard let written = part(3).flatMap(Int.init), written > year - 12, written <= year + 2 else { continue }
            if let month = part(2) ?? part(1).flatMap(Int.init).map({ months[$0 - 1] }) { return "\(month) \(written)" }
        }
        return nil
    }

    /// Only words, no path, no hidden file, never empty. A figure stays when
    /// it is part of a name in the text ("Orvane 700").
    static func clean(_ said: String, text: String = "") -> String? {
        var name = said.components(separatedBy: "</think>").last ?? said
        name = name.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        name = name.replacingOccurrences(of: "\\.(?:pdf|jpe?g|png|docx?|txt|heic|md|csv|rtf)$", with: "", options: [.regularExpression, .caseInsensitive])
        name = String(name.map { $0.isLetter || $0.isNumber || " -'’".contains($0) ? $0 : " " })
        var words: [String] = []
        let whole = text.lowercased()
        let known = Set(text.split { !$0.isLetter && !$0.isNumber }.map { $0.lowercased() })
        for word in name.split(separator: " ").map({ $0.trimmingCharacters(in: CharacterSet(charactersIn: "-'’")) }) where !word.isEmpty && words.filter({ !loose.contains($0.lowercased()) }).count < 5 {
            // It thinks aloud in English now and then.
            if Tongue.current == .french, ["wait", "no", "the", "actually"].contains(word.lowercased()), !known.contains(word.lowercased()) { break }
            if months.contains(word.lowercased()) || noise.contains(word.lowercased()) || words.contains(where: { $0.lowercased() == word.lowercased() && !loose.contains(word.lowercased()) }) { continue }
            // "Orvane 700" is a name, the 410 of "27 410 €" is not.
            if !text.isEmpty, word.allSatisfy(\.isNumber), !whole.contains("\(words.last?.lowercased() ?? "") \(word)") { continue }
            if word.contains(where: \.isNumber) && (word.count > 4 || !known.contains(word.lowercased()) || word.range(of: "^(?:19|20)[0-9]{2}$|^[0-9]{1,2}$", options: .regularExpression) != nil) { continue }
            // Every other word has to be in the text: it makes some up.
            let parts = word.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
            if !text.isEmpty, !parts.allSatisfy({ part in part.count < 3 || loose.contains(part) || kinds.contains(part) || known.contains { $0.hasPrefix(part.prefix(max(4, part.count - 2))) } }) { continue }
            if words.last?.lowercased() == word.lowercased() { continue }
            words.append(word)
        }
        while let last = words.last, loose.contains(last.lowercased()) { words.removeLast() }
        name = words.joined(separator: " ")
        // "BULLETIN DE PAIE" shouts.
        if name.contains(where: \.isLetter), name == name.uppercased() { name = name.lowercased() }
        guard name.count > 2, name.contains(where: \.isLetter) else { return nil }
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    /// With what the paper calls itself at its top, and its date.
    static func whole(_ said: String, text: String) -> String? {
        guard var name = clean(said, text: text) else { return nil }
        if Tongue.current == .english { return English.whole(name, text: text) }
        let top = text.prefix(160).lowercased()
        let own = ["facture", "devis", "ordonnance", "relevé", "attestation", "certificat", "contrat", "ticket de caisse", "carte d'embarquement"].first { top.contains($0) }
        if let own, !name.lowercased().contains(own.split(separator: " ")[0]), !name.lowercased().hasPrefix("notice") { name = own.prefix(1).uppercased() + own.dropFirst() + " " + name }
        return date(in: text).map { "\(name) \($0)" } ?? name
    }

    /// The same name twice in a folder gets a number.
    static func free(_ name: String, ending: String, taken: Set<String>) -> String {
        func whole(_ name: String) -> String { ending.isEmpty ? name : "\(name).\(ending)" }
        var tried = whole(name), number = 2
        while taken.contains(tried.lowercased()) { tried = whole("\(name) \(number)"); number += 1 }
        return tried
    }
}

/// The file somebody means by what is in it: "la facture du plombier".
public enum PaperSearch {
    /// On the two folders of dossier.py: 37 of 46 found, none wrong, and
    /// nothing for 20 that were not there.
    public static let threshold = 0.45
    /// From here on it is worth showing, as a maybe.
    public static let maybe = 0.25

    /// d1 does not know every French word: "bail" is a lease.
    static func hint(_ near: [String], _ said: String = "") -> String {
        let words = " " + French.plain(said).joined(separator: " ") + " "
        let kind = (Tongue.current == .english ? English.glossary : english).first { words.contains(" \($0.0) ") }.map { "\nThat is \($0.1)." } ?? ""
        return kind + (near.isEmpty ? "" : "\nSuch a paper is likely to say: \(near.joined(separator: ", "))")
    }
    private static let english = [
        ("bail", "a lease, a rental contract"), ("quittance", "a rent receipt"), ("ordonnance", "a medical prescription"), ("devis", "a quote for some work"), ("avis d impot", "a tax notice"), ("taxe fonciere", "a property tax notice"),
        ("carte d embarquement", "a boarding pass for a flight"), ("addition", "a restaurant bill"), ("notice", "the manual of an appliance"), ("mode d emploi", "the manual of an appliance"), ("cv", "a résumé"), ("fiche de paie", "a payslip"),
        ("bulletin de paie", "a payslip"), ("bulletin de salaire", "a payslip"), ("bulletin de notes", "a school report card"), ("releve de compte", "a bank statement"), ("budget", "a sheet of income and expenses"), ("mutuelle", "health insurance"),
        ("attestation", "a certificate"), ("quittances", "rent receipts"), ("lettre de motivation", "a cover letter"), ("billet", "a travel ticket"), ("billets", "travel tickets"), ("facture", "an invoice"), ("compte rendu", "a report"),
    ]

    /// The line of each paper that has a word of the question few papers have:
    /// "ma vidange" is far below the name of the garage.
    static func lines(of question: String, in papers: [Paper]) -> [Int: String] {
        let wanted = Set(FileFinder.words(question).flatMap { French.plain($0) }.filter { $0.count >= 4 }.map { String($0.prefix(7)) })
        var hits: [String: [Int: String]] = [:]
        for index in papers.indices {
            for line in papers[index].text.split(separator: "\n") {
                for word in French.plain(String(line)) where word.count >= 4 {
                    if let start = wanted.first(where: { word.hasPrefix($0) }), hits[start]?[index] == nil { hits[start, default: [:]][index] = String(line.prefix(110)) }
                }
            }
        }
        var found: [Int: String] = [:]
        for (_, lines) in hits.sorted(by: { ($0.value.count, $0.key) < ($1.value.count, $1.key) }) where lines.count <= max(3, papers.count / 3) {
            for (index, line) in lines where found[index] == nil { found[index] = line }
        }
        return found
    }

    /// "Mon bail" is 0.12 sure for d1 and "le contrat de location" 0.70, for
    /// the same paper: it is told both.
    public static func known(_ said: String) -> String {
        if Tongue.current == .english { return English.known(said) }
        var said = said
        for (short, long) in [("d[ée]j", "déjeuner"), ("annul(?:er|e|es)", "annuler (annulation, remboursable)"), ("bail", "contrat de location (bail)"), ("v[ée]to", "vétérinaire"), ("resto", "restaurant"), ("proprio", "propriétaire"), ("frigo", "réfrigérateur"), ("s[ée]cu", "sécurité sociale"), ("kin[ée]", "kinésithérapeute"), ("appart", "appartement"), ("ordo", "ordonnance"), ("assur", "assurance"), ("abo", "abonnement"), ("t[ée]l", "téléphone"), ("élec", "électricité")] {
            said = said.replacingOccurrences(of: "\\b\(short)\\b", with: long, options: [.regularExpression, .caseInsensitive])
        }
        return said
    }

    /// The papers that may say it, the best first: "il finit quand, mon bail ?".
    public static func likely(_ question: String, in papers: [Paper], model: any ChoosingModel) throws -> [Int] {
        let written = papers.indices.filter { !papers[$0].text.isEmpty }, spoken = lines(of: known(question), in: papers), rare = spoken.count <= 2 ? Set(spoken.keys) : []
        var all: [(index: Int, p: Double)] = []
        for start in stride(from: 0, to: written.count, by: 25) {
            let some = Array(written[start..<min(start + 25, written.count)])
            let options = some.map { "\(papers[$0].url.lastPathComponent): \(papers[$0].text.prefix(200).replacingOccurrences(of: "\n", with: ", "))" + (spoken[$0].map { " … \($0)" } ?? "") }
            let ranked = try model.rank("In which paper is the answer written?", about: "The user of a Mac asks in \(Tongue.current.name): \"\(known(question))\"" + hint([], question), options: options, none: "In none of these papers")
            // A word hardly any of them has is worth a look inside.
            all += zip(some, ranked.options).map { ($0, rare.contains($0) ? max($1, 0.2) : $1) }
        }
        return all.filter { $0.p >= 0.12 }.sorted { $0.p > $1.p }.prefix(3).map(\.index)
    }

    public static func find(_ said: String, near: [String] = [], in papers: [Paper], model: any ChoosingModel) throws -> (index: Int?, p: Double) {
        let written = papers.indices.filter { !papers[$0].text.isEmpty }
        var best: (index: Int?, p: Double) = (nil, 0)
        for start in stride(from: 0, to: written.count, by: 25) {
            let some = Array(written[start..<min(start + 25, written.count)])
            let options = some.map { "\(papers[$0].url.lastPathComponent): \(papers[$0].text.prefix(220).replacingOccurrences(of: "\n", with: ", "))" }
            let ranked = try model.rank("Which file is the user looking for?", about: "The user of a Mac says in \(Tongue.current.name): \"\(known(said))\"" + hint(near, said), options: options, none: "None of these files")
            if let top = ranked.options.indices.max(by: { ranked.options[$0] < ranked.options[$1] }), ranked.options[top] > best.p { best = (some[top], ranked.options[top]) }
        }
        if best.p >= threshold { return best }
        // Not written anywhere: one of the photos, looked at one by one.
        for index in papers.indices.filter({ papers[$0].picture != nil }).prefix(40) {
            guard let picture = papers[index].picture else { continue }
            let p = try model.shows(said, in: picture)
            if p > best.p { best = (index, p) }
        }
        return best.p >= maybe ? best : (nil, best.p)
    }
}

/// "Range ces fichiers", "renomme ces photos selon ce qu'il y a dessus",
/// "trouve la facture du plombier": said in front of a folder.
public enum PaperTask: Equatable, Sendable {
    /// `own`: into the folders that are already there. `named`: and each gets
    /// a name that says what it is.
    case sort(own: Bool, named: Bool = false), rename, find(String, open: Bool)

    private static let things = "(?:tous |toutes |tout |l ensemble de )?(?:(?:ce|le|mon) (?:dossier|bazar|bureau)|(?:ces|les|mes|des) (?:fichiers|documents|papiers|photos|images|telechargements|pdf|scans|trucs)|ca|tout)(?: (?:du|dans ce|de ce) dossier)?(?: ici)?"

    /// What a paper is called. "Ouvre la calculatrice", "où sont les spams",
    /// "trouve un restaurant" are for the other rules.
    private static let papers = "(?:factures?|tickets?|reçus?|devis|quittances?|ordonnances?|résultats?|analyses?|certificats?|attestations?|contrats?|bail|relevés?|avis|billets?|réservations?|cv|lettres?|fiches?|bulletins?|recettes?|notices?|modes? d'emploi|garanties?|photos?|images?|scans?|pdf|documents?|fichiers?|papiers?|cours|exercices?|devoirs?|budget|programme|itinéraire|cartes? d'embarquement|comptes?(?: |-)rendus?|rapports?|assurances?|mutuelle|taxes?|impôts?|preuves?|diplômes?|passeport|justificatifs?|remboursements?|plan|tableaux?|présentation|exposé|dossier médical)"

    /// A file somewhere on the Mac, whatever is in front: it is the person's
    /// own ("mon CV", "ma facture d'eau"), called a file, or to be joined to
    /// what they are writing.
    public enum Wish: Equatable, Sendable {
        case show(String), open(String), attach(String)
        public var words: String { switch self { case .show(let words), .open(let words), .attach(let words): words } }
    }
    /// "Quel est le loyer dans mon bail ?", "résume mon contrat de travail": a
    /// question about a paper of theirs. An empty question asks for its gist.
    public static func asked(_ request: String) -> (question: String, words: String)? {
        if Tongue.current == .english { return English.askedOfPaper(request) }
        let said = request.trimmingCharacters(in: CharacterSet(charactersIn: " .!?")).replacingOccurrences(of: "\u{2019}", with: "'")
        let mine = "((?:mon |ma |mes )\(papers)(?!\\p{L})[^,?]*?|(?:le |les |un |ce )(?:fichier|document|pdf|scan)s? [^,?]+?)"
        func hit(_ pattern: String) -> [String]? {
            let search = try! NSRegularExpression(pattern: "^\(pattern)$", options: .caseInsensitive)
            return search.firstMatch(in: said, range: NSRange(said.startIndex..., in: said)).map { match in (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: said).map { String(said[$0]) } } }
        }
        if let words = hit("(?:résume|résumer|résume-moi|fais(?:-moi)? (?:un|le) résumé (?:de|du)|dis-moi ce qu'il y a dans|qu'est-ce qu'il y a dans|de quoi parle(?:nt)?|que dit|que disent) \(mine)")?.last { return ("", words) }
        let asks = "((?:(?:dis|donne|rappelle)(?:-| )moi |c'est )?(?:quel(?:le)?s?|combien|quand|qui|où|à quel(?:le)?|de quel(?:le)?|jusqu'(?:à )?quand|c'est quoi|qu'est-ce|est-ce que|comment|le |la |les |mon |ma |y a-t-il).+?)"
        if let parts = hit("\(asks) (?:dans|sur|d'après|selon) \(mine)"), parts.count == 2 { return (parts[0], parts[1]) }
        if let parts = hit("(?:dans|sur|d'après|selon) \(mine),? \(asks)"), parts.count == 2 { return (parts[1], parts[0]) }
        return nil
    }

    static func isPaper(_ words: String) -> Bool { Tongue.current == .english ? English.isPaper(called: words) : words.range(of: "^(?:mon |ma |mes |le |la |les |l'|un |une )?(?:derni(?:er|ère)s? |ancien(?:ne)?s? |vie(?:ux|ille) |nouve(?:au|lle)s? )?\(papers)(?!\\p{L})", options: [.regularExpression, .caseInsensitive]) != nil }

    public static func anywhere(_ request: String) -> Wish? {
        if Tongue.current == .english { return English.anywhere(request) }
        let said = request.trimmingCharacters(in: CharacterSet(charactersIn: " .!?")).replacingOccurrences(of: "\u{2019}", with: "'")
        func hit(_ pattern: String) -> String? {
            let search = try! NSRegularExpression(pattern: "^\(pattern)$", options: .caseInsensitive)
            return search.firstMatch(in: said, range: NSRange(said.startIndex..., in: said)).flatMap { Range($0.range(at: 1), in: said) }.map { String(said[$0]) }
        }
        let kind = "(?:fichier|document|pdf|scan|papier)s?", place = "(?: (?:sur|dans) (?:mon mac|mon ordi(?:nateur)?|l'ordi(?:nateur)?|mes (?:fichiers|documents|dossiers|papiers|téléchargements|photos)))"
        let own = "((?:mon |ma |mes |le |la |les |l')?\(papers)(?!\\p{L}).*?)", mine = "((?:mon |ma |mes )\(papers)(?!\\p{L}).*?|(?:le |les |un |ce )\(kind) .+?)"
        if let words = hit("(?:tu peux |peux-tu |est-ce que tu peux )?(?:joins|joindre|joint|attache|attacher|ajoute|ajouter|mets|mettre)(?:-| )?(?:moi )?\(own) (?:à (?:ce|mon|cet?|l') ?(?:mail|e-mail|email|message|courriel|réponse)|en pièce jointe|en pj|dans (?:ce|mon|le) (?:mail|e-mail|message|courriel))") { return .attach(words) }
        if let words = hit("(?:joins|attache)(?:-| )?(?:moi )?\(own)") { return .attach(words) }
        let find = "(?:(?:re)?trouve(?:r)?(?:-| )?(?:moi )?|(?:où|ou) (?:est|sont|se trouvent?|j'ai mis|est passée?)(?: rangée?)? |je (?:cherche|retrouve (?:pas|plus)|trouve (?:pas|plus)|ne (?:retrouve|trouve) (?:pas|plus)) |cherche(?:-| )?(?:moi )?|montre(?:-| )?(?:moi )?)"
        // "Retrouve": they had it once.
        let again = "(?:retrouve(?:r)?(?:-| )?(?:moi )?|je (?:ne )?retrouve (?:pas|plus) )"
        if let words = hit(find + own + place) ?? hit(find + mine) ?? hit(again + own) { return .show(words) }
        if let words = hit("ouvre(?:-| )?(?:moi )?\(own)\(place)") ?? hit("ouvre(?:-| )?(?:moi )?\(mine)") { return .open(words) }
        return nil
    }

    /// `loosely`: no rule knew the request, so anything may be the paper.
    public static func read(_ request: String, loosely: Bool = false) -> PaperTask? {
        if Tongue.current == .english { return English.paperTask(request, loosely: loosely) }
        let plain = Conversation.plain(request)
        func groups(_ pattern: String) -> [String?]? { Daily.groups(pattern, plain) }
        let please = "(?:(?:tu peux|tu pourrais|peux tu|est ce que tu peux|j aimerais que tu|je veux que tu|il faudrait) )?(?:me |m )?"
        let own = " (?:dans|selon) (?:mes|les(?: bons)?|leurs?(?: bons)?) (?:sous )?dossiers?(?: (?:existants?|deja la|qui existent(?: deja)?|que j ai(?: deja)?))?"
        let named = "( (?:et|puis) (?:(?:donne|donner|mets|trouve) leur (?:(?:un|des|de) )?(?:(?:vrais?|bons?|meilleurs?) )?noms?(?: (?:plus )?(?:clairs?|corrects?|parlants?))?|(?:renomme|renommer)(?: les)?(?: (?:correctement|proprement|clairement|mieux))?))"
        let by = "(?: (?:par|selon|d apres|en fonction de) (?:le |leur |leurs )?(?:contenu|sujet|theme|categorie|ce qu il y a (?:dedans|dessus|dans chacun)|ce qu ils contiennent|ce qui est ecrit dedans))"
        if let hit = groups("\(please)(?:range|ranger|ranges|trie|trier|tries|classe|classer|classes|organise|organiser|organises)(?: moi)? \(things)(\(own))?\(by)?(?: dans des (?:sous )?dossiers)?\(named)?") { return .sort(own: hit[1] != nil, named: hit[2] != nil) }
        if groups("\(please)(?:mets|mettre|remets|fais) (?:de l ordre|un peu d ordre|le menage|du rangement|du tri|le tri) (?:dans|ici)(?: \(things))?") != nil { return .sort(own: false) }
        if groups("\(please)(?:renomme|renommer|renommes)(?: moi)? \(things)(?:\(by)| (?:correctement|proprement|clairement|mieux|avec (?:de |des )?(?:vrais|bons) noms|pour qu on s y retrouve))?") != nil,
            plain.range(of: "renommer? (?:moi )?ca$", options: .regularExpression) == nil { return .rename }
        if groups("\(please)(?:donne|donner|trouve|mets)(?: (?:un|des))?(?: (?:vrais?|bons?|meilleurs?))? noms?(?: (?:plus )?(?:clairs?|corrects?|parlants?))? a \(things)") != nil { return .rename }
        // The words are kept as said, with their accents.
        let thing = loosely ? "((?:le|la|les|l'|mon|ma|mes|ce que|comment)[ ]?.+?)" : "((?:le |la |les |l'|mon |ma |mes |cette |ce )\(papers)(?!\\p{L}).*?)"
        let said = request.trimmingCharacters(in: CharacterSet(charactersIn: " .!?")).replacingOccurrences(of: "\u{2019}", with: "'")
        for (pattern, opens) in [
            ("(?:re)?trouve(?:r)?(?:-| )?(?:moi )?\(thing)(?: dans (?:ce dossier|mes fichiers|ces fichiers|tout ça))?", false), ("(?:où|ou) (?:est|sont|se trouve|j'ai mis)(?: passée?| rangée?)? \(thing)", false),
            ("sélectionne(?:-| )?(?:moi )?\(thing)", false), ("je (?:cherche|retrouve (?:pas|plus)|trouve (?:pas|plus)) \(thing)", false), ("c'est (?:lequel|laquelle),? \(thing)", false), ("ouvre(?:-| )?(?:moi )?\(thing)", true),
        ] {
            // Written here, so a broken one is a mistake to see at once.
            let search = try! NSRegularExpression(pattern: "^\(pattern)$", options: .caseInsensitive)
            guard let hit = search.firstMatch(in: said, range: NSRange(said.startIndex..., in: said)), let range = Range(hit.range(at: 1), in: said) else { continue }
            let words = String(said[range])
            // A place of the Mac or a control, not a paper.
            guard French.plain(words).count >= 2, words.count > 5, !words.contains(","), !words.contains("?"), !words.contains("je viens"), words.range(of: "\\b(?:bouton|menu|dossier|corbeille|fenêtre|onglet|application|réglages|téléchargements|bureau|finder|internet|google|site|page)\\b", options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
            return .find(words, open: opens)
        }
        return nil
    }
}

/// What will happen to the files of a folder: shown first, done after a yes,
/// taken back by "annule".
public struct Tidy: Equatable, Sendable {
    public struct Move: Equatable, Sendable {
        public let from: URL, to: URL
        public init(from: URL, to: URL) { (self.from, self.to) = (from, to) }
    }
    public let folder: URL
    public let moves: [Move]
    /// Files nothing was found for.
    public let left: Int
    public let isRename: Bool
    public init(folder: URL, moves: [Move], left: Int, isRename: Bool) { (self.folder, self.moves, self.left, self.isRename) = (folder, moves, left, isRename) }

    /// Folders where files belong to an app or to a program being written.
    public static func mayTouch(_ folder: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser, inside names: [String]) -> Bool {
        let path = folder.standardizedFileURL.pathComponents
        guard path.count > 2, folder.standardizedFileURL.path != home.standardizedFileURL.path else { return false }
        guard !["System", "Library", "Applications", "usr", "bin", "opt", "etc"].contains(path[1]), !path.contains("Library"), !path.contains(where: { $0.hasSuffix(".app") || $0.hasSuffix(".photoslibrary") }) else { return false }
        return Set(names).isDisjoint(with: [".git", "package.json", "Package.swift", "Makefile", "Cargo.toml", "pyproject.toml", "node_modules", "pom.xml", "go.mod"])
    }

    /// `names`: those that get another name on the way.
    public static func sorted(_ papers: [(url: URL, folder: String?)], names: [URL: String] = [:], in folder: URL, exists: (URL) -> Bool) -> Tidy {
        var taken: Set<String> = [], moves: [Move] = []
        for (url, name) in papers {
            guard let name else { continue }
            let goal = folder.appendingPathComponent(name, isDirectory: true)
            let called = names[url].map { url.pathExtension.isEmpty ? $0 : "\($0).\(url.pathExtension)" } ?? url.lastPathComponent
            moves.append(Move(from: url, to: goal.appendingPathComponent(free(called, in: goal, taken: &taken, exists: exists))))
        }
        return Tidy(folder: folder, moves: moves, left: papers.count - moves.count, isRename: false)
    }

    public static func renamed(_ papers: [(url: URL, name: String?)], in folder: URL, exists: (URL) -> Bool) -> Tidy {
        var taken: Set<String> = [], moves: [Move] = []
        for (url, name) in papers {
            guard let name else { continue }
            let whole = url.pathExtension.isEmpty ? name : "\(name).\(url.pathExtension)"
            guard whole != url.lastPathComponent else { continue }
            moves.append(Move(from: url, to: folder.appendingPathComponent(free(whole, in: folder, taken: &taken, exists: exists))))
        }
        return Tidy(folder: folder, moves: moves, left: papers.count - moves.count, isRename: true)
    }

    /// Nothing is ever written over.
    private static func free(_ name: String, in folder: URL, taken: inout Set<String>, exists: (URL) -> Bool) -> String {
        let ending = (name as NSString).pathExtension, base = (name as NSString).deletingPathExtension
        var tried = name, number = 2
        while taken.contains(folder.appendingPathComponent(tried).path.lowercased()) || exists(folder.appendingPathComponent(tried)) {
            tried = ending.isEmpty ? "\(base) \(number)" : "\(base) \(number).\(ending)"
            number += 1
        }
        taken.insert(folder.appendingPathComponent(tried).path.lowercased())
        return tried
    }

    private static func count(_ number: Int) -> String { "\(number) fichier\(number > 1 ? "s" : "")" }

    public var question: String {
        if Tongue.current == .english { return English.question(self) }
        let stays = left == 0 ? "" : "\n\(Self.count(left)) reste\(left > 1 ? "nt" : "") là : je ne sais pas."
        if isRename {
            let shown = moves.prefix(4).map { "\($0.from.lastPathComponent) → \($0.to.lastPathComponent)" }.joined(separator: "\n")
            return "Renommer \(Self.count(moves.count)) :\n\(shown)\(moves.count > 4 ? "\n… et \(moves.count - 4) autre\(moves.count > 5 ? "s" : "")" : "")\(stays)\n\(Project.ending)"
        }
        var folders: [(String, Int)] = []
        for move in moves {
            let name = move.to.deletingLastPathComponent().lastPathComponent
            if let index = folders.firstIndex(where: { $0.0 == name }) { folders[index].1 += 1 } else { folders.append((name, 1)) }
        }
        let shown = isNamed ? "\n" + moves.filter { $0.from.lastPathComponent != $0.to.lastPathComponent }.prefix(2).map { "\($0.from.lastPathComponent) → \($0.to.lastPathComponent)" }.joined(separator: "\n") : ""
        return "Ranger\(isNamed ? " et renommer" : "") \(Self.count(moves.count)) :\n" + folders.sorted { ($1.1, $0.0) < ($0.1, $1.0) }.map { "\($0.0) : \($0.1)" }.joined(separator: "\n") + shown + stays + "\n" + Project.ending
    }
    private var isNamed: Bool { !isRename && moves.contains { $0.from.lastPathComponent != $0.to.lastPathComponent } }

    public var done: String { Tongue.current == .english ? English.done(self) : "\(Self.count(moves.count)) \(isRename ? "renommé" : "rangé")\(moves.count > 1 ? "s" : "")\(isNamed ? " et renommé\(moves.count > 1 ? "s" : "")" : "") · « annule » possible" }
}
