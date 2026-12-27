import AppKit
import Foundation

/// What a person alone at their desk asks for: files to sort, a text to
/// correct, windows side by side. It goes through the menus of macOS, so the
/// app in front does it and its "Annuler" takes it back.
extension MacControl {
    /// Where a window goes.
    public enum Place: String, Sendable { case left, right, full }

    /// What it does, for a question or a step: "Mettre « lettre » à la
    /// corbeille". Nil when "Ouvrir" and its name will do.
    public var act: String? {
        if Tongue.current == .english { return englishAct }
        return switch self {
        case .select(let words, .binned): "Mettre « \(words) » à la corbeille"
        case .select(_, .latest): "Choisir le plus récent"
        case .select(let words, _): "Sélectionner « \(words) »"
        case .rename(let name): "Renommer en « \(name) »"
        case .group(let name): "Ranger dans « \(name) »"
        case .menu: "Choisir « \(name) »"
        case .arrange: "Placer les fenêtres"
        case .replace(let old, let new): "Remplacer « \(old) » par « \(new) »"
        case .proofread: "Corriger les fautes"
        case .countWords: "Compter les mots"
        case .tidy(let rename): rename ? "Renommer les fichiers" : "Ranger les fichiers"
        case .untidy: "Remettre les fichiers comme avant"
        case .heading(let name): "Aller à « \(name) »"
        case .reveal(let name): "Montrer « \(name) » dans le Finder"
        case .attach(let name): "Joindre « \(name) »"
        case .pick(let entry, let field): "Choisir « \(entry) » dans « \(field) »"
        case .give(let name): "Joindre « \(name) »"
        case .suggest(let entry, let field): "Choisir « \(entry) » sous « \(field) »"
        case .play: "Faire le test de cette page"
        default: nil
        }
    }

    /// These act in the app in front: its own permission counts.
    public var isInApp: Bool {
        switch self {
        case .select, .rename, .group, .menu, .arrange, .replace, .proofread, .countWords, .tidy, .untidy, .heading, .attach, .pick, .give, .suggest, .play: true
        default: false
        }
    }
}

/// Finds files by the words a person uses for them.
public enum FileNames {
    /// `binned`: one, which the next step puts in the bin. It is a case of
    /// its own so that the question before it can say so.
    public enum Which: String, Sendable { case one, all, latest, binned }

    private static let small: Set<String> = ["le", "la", "les", "l", "un", "une", "des", "d", "de", "du", "mon", "ma", "mes", "ce", "cet", "cette", "ces", "fichier", "fichiers", "document", "documents"]

    private static func stem(_ word: String) -> String { word.count > 3 && (word.hasSuffix("s") || word.hasSuffix("x")) ? String(word.dropLast()) : word }

    static func words(_ said: String) -> [String] { French.plain(said).filter { !small.contains($0) && !(Tongue.current == .english && ["the", "my", "a", "an", "this", "that", "file", "files", "of"].contains($0)) }.map(stem) }

    /// The places in `names` of the files that carry every word said. A file
    /// of exactly that name is the only one meant.
    public static func matching(_ said: String, in names: [String]) -> [Int] {
        let wanted = words(said)
        guard !wanted.isEmpty else { return [] }
        let kinds: [String: Set<String>] = ["photo": ["jpg", "jpeg", "heic", "png"], "image": ["jpg", "jpeg", "heic", "png", "gif", "webp"], "picture": ["jpg", "jpeg", "heic", "png", "gif", "webp"], "pdf": ["pdf"], "video": ["mov", "mp4", "m4v"]]
        let hits = names.indices.filter { index in
            let ending = (names[index] as NSString).pathExtension.lowercased()
            let has = French.plain(names[index]).map(stem)
            return wanted.allSatisfy { word in has.contains(word) || kinds[word]?.contains(ending) == true }
        }
        let exact = hits.filter { words((names[$0] as NSString).deletingPathExtension) == wanted }
        return exact.count == 1 ? exact : hits
    }
}

/// Keeps of a correction only what is a correction: the same word, spelled
/// or agreed otherwise. A small model also rewrites, and that is dropped.
public enum Proofread {
    public static let prompt = "Tu es un correcteur. On te donne une phrase entre guillemets. Tu la recopies à l'identique en corrigeant seulement l'orthographe, les accords et les conjugaisons. Tu ne réponds jamais à la phrase."
    public static let examples: [(String, String)] = [
        ("Corrige : « Je suis désoler pour hier, j'ai pas vue ton message. »", "Je suis désolé pour hier, j'ai pas vu ton message."),
        ("Corrige : « Est-ce que tu a eu le temps de lire les document que je t'es envoyé ? »", "Est-ce que tu as eu le temps de lire les documents que je t'ai envoyés ?"),
        ("Corrige : « Les réunion son prévu a 10h, il faudra ce dépêché. »", "Les réunions sont prévues à 10h, il faudra se dépêcher."),
        ("Corrige : « Tout est prêt pour lundi. »", "Tout est prêt pour lundi."),
    ]

    private static let pairs: Set<Set<String>> = [
        ["et", "est"], ["a", "à"], ["a", "as"], ["ce", "se"], ["ces", "ses"], ["son", "sont"], ["on", "ont"], ["ou", "où"], ["es", "ai"], ["es", "est"], ["sa", "ça"], ["la", "là"], ["ai", "est"],
    ]

    static func words(_ text: String) -> [(text: String, range: NSRange)] {
        if isEnglish(text) { return englishWords(text) }
        let whole = NSRange(text.startIndex..., in: text)
        return (try? NSRegularExpression(pattern: "[\\p{L}\\p{N}]+"))?.matches(in: text, range: whole).map { ((text as NSString).substring(with: $0.range), $0.range) } ?? []
    }

    static func isSpelling(_ old: String, _ new: String) -> Bool {
        guard old != new, !(old + new).contains(where: \.isNumber) else { return false }
        let (a, b) = (old.lowercased(), new.lowercased())
        if a == b { return false }
        if pairs.contains([a, b]) { return true }
        let (x, y) = (Array(a.folding(options: .diacriticInsensitive, locale: nil)), Array(b.folding(options: .diacriticInsensitive, locale: nil)))
        if x == y { return true }
        guard min(x.count, y.count) >= 4 else { return false }
        let start = zip(x, y).prefix { $0 == $1 }.count
        return start >= max(3, x.count / 2) && abs(x.count - y.count) <= 3
    }

    /// What a dictionary says: is it a word, and the words close to it.
    public struct Lexicon {
        var knows: (String) -> Bool
        var near: (String) -> [String]

        public init(knows: @escaping (String) -> Bool, near: @escaping (String) -> [String]) { (self.knows, self.near) = (knows, near) }

        /// The French one of macOS, on this Mac, asked on the main thread.
        public static func french() -> Lexicon {
            func ask<T>(_ question: () -> T) -> T { Thread.isMainThread ? question() : DispatchQueue.main.sync(execute: question) }
            return Lexicon(
                knows: { word in ask { NSSpellChecker.shared.checkSpelling(of: word, startingAt: 0, language: "fr", wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).length == 0 } },
                near: { word in ask { NSSpellChecker.shared.guesses(forWordRange: NSRange(word.startIndex..., in: word), in: word, language: "fr", inSpellDocumentWithTag: 0) ?? [] } })
        }

        /// "chaudière" for "chaudiere": the one word with the same letters, but
        /// not "Courier" for "courier".
        func twin(of word: String) -> String? {
            let same = Set(near(word).filter { $0 != word && $0.folding(options: .diacriticInsensitive, locale: nil) == word.folding(options: .diacriticInsensitive, locale: nil) })
            return same.count == 1 ? same.first : nil
        }
    }

    static func letters(_ word: String) -> String { word.lowercased().folding(options: .diacriticInsensitive, locale: nil) }

    /// How many letters to add, drop or change.
    static func distance(_ a: String, _ b: String) -> Int {
        let (x, y) = (Array(letters(a)), Array(letters(b)))
        var row = Array(0...y.count)
        for i in x.indices {
            var before = row[0]
            row[0] = i + 1
            for j in y.indices { (before, row[j + 1]) = (row[j + 1], min(row[j + 1] + 1, row[j] + 1, before + (x[i] == y[j] ? 0 : 1))) }
        }
        return row[y.count]
    }

    /// What `old` becomes, `new` being what the model wrote in its place. A
    /// word that does not exist becomes its twin with accents or a word very
    /// close to it: the model once made "chaufferie" of "chaudiere".
    static func kept(_ old: String, _ new: String, _ dictionary: Lexicon?) -> String? {
        guard let dictionary, old.count >= 3, !dictionary.knows(old) else { return isSpelling(old, new) ? new : nil }
        // A name in the middle of a sentence looks like a mistake as well.
        let twin = old.first?.isUppercase == true && new == old ? nil : dictionary.twin(of: old)
        guard isSpelling(old, new), dictionary.knows(new), distance(old, new) <= 2 else { return twin }
        // "chaudières" for "chaudiere" agrees with its sentence, "pince" for "piece" is another word.
        if let twin, letters(new) != letters(old), !letters(new).hasPrefix(letters(twin).dropLast()) { return twin }
        return new
    }

    /// The changes to make in `text`, in its order. When the model did not
    /// keep as many words, it wrote something else: only the dictionary counts.
    public static func changes(in text: String, from corrected: String, dictionary: Lexicon? = nil) -> [(range: NSRange, new: String)] {
        if isEnglish(text) { return englishChanges(in: text, from: corrected, dictionary: dictionary) }
        let old = words(text), wrote = words(corrected)
        let new = old.count == wrote.count ? wrote : old
        return zip(old, new).compactMap { was, now in
            kept(was.text, now.text, dictionary).flatMap { $0 == was.text ? nil : (was.range, $0) }
        }
    }

    /// The sentences of a text, short enough for the model.
    public static func sentences(_ text: String) -> [NSRange] {
        var found: [NSRange] = []
        text.enumerateSubstrings(in: text.startIndex..., options: [.bySentences]) { part, range, _, _ in
            if let part, words(part).count >= 2 { found.append(NSRange(range, in: text)) }
        }
        return found
    }
}

extension Everyday {
    private static func done(_ steps: [PlannedAction], _ note: String, asks: Bool? = nil) -> InstantPlan {
        var plan = InstantPlan(steps: steps, continues: false, note: note)
        plan.confirmation = asks
        return plan
    }
    private static func control(_ control: MacControl) -> PlannedAction { .openURL(url: control.address, browser: nil) }
    private static func key(_ keys: String) -> PlannedAction { .press(KeyCombo(machine: keys)!) }

    /// "Mets le vieux brouillon à la corbeille" is about a file, not a mail.
    public static func isAtTheDesk(_ task: String, elements: [Element], front: FrontAppInfo?) -> Bool {
        if Tongue.current == .english, englishDesk(Wording.bare(task).trimmingCharacters(in: CharacterSet(charactersIn: " .!?")), elements: elements, front: front) != nil { return true }
        return atTheDesk(Said(task), elements: elements, front: front) != nil
    }

    static func atTheDesk(_ said: Said, elements: [Element], front: FrontAppInfo?) -> InstantPlan? {
        let app = front?.bundleId?.lowercased()
        if said.matches("(?:quelles?|c est quoi les) (?:applications?|applis?|apps?)(?: qui)? (?:sont|est|j ai) (?:ouvertes?|lancees?|en route)|qu est ce qui est ouvert") {
            let names = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.localizedName).sorted()
            return done([.answer(text: "\(names.count) applications ouvertes : \(names.joined(separator: ", ")).")], "open apps")
        }
        if said.matches("(?:qu est ce qui|c est quoi qui|pourquoi)(?: est ce que)? .*(?:ralentit|rame|lent|chauffe|ventile).*"), said.plain.contains("mac") || said.plain.contains("ordi") {
            return done([.open(app: AppRef(bundleId: "com.apple.ActivityMonitor", name: "Moniteur d’activité"))], "what slows the Mac")
        }
        if let hit = said.match("(?:ouvre|ouvrir|montre|va dans|affiche)(?: moi)? (?:les |le )?(?:reglages?|parametres?|preferences?) (?:du |de la |de l |des |de )?(wi ?fi|bluetooth|son|batterie|ecran|clavier|souris|trackpad|imprimantes?)")?[1] {
            let pane = ["wi": "wifi-settings", "bl": "BluetoothSettings", "so": "Sound-Settings", "ba": "Battery-Settings", "ec": "Displays-Settings", "cl": "Keyboard-Settings", "tr": "Trackpad-Settings", "im": "Print-Scan-Settings"]
            let start = String(French.plain(hit).joined().prefix(2))
            let name = French.plain(hit).joined() == "souris" ? "Mouse-Settings" : pane[start]
            if let name { return done([.openURL(url: "x-apple.systempreferences:com.apple.\(name).extension", browser: nil)], "settings") }
        }
        if asksForWords(said), app != "com.apple.finder" { return done([control(.countWords)], "words of the text") }
        if let plan = windows(said) { return plan }
        if app == "com.apple.finder" { if let plan = files(said, elements: elements) { return plan } }
        if let plan = latest(said) { return plan }
        if app == "com.apple.preview" { if let plan = pages(said, title: front?.title) { return plan } }
        if app == "com.apple.mail" {
            if said.matches("(?:montre|affiche|voir|filtre)(?: moi)? (?:que |seulement |juste )?(?:les |mes )?(?:mails?|messages?|courriers?) non lus|(?:les |mes )?(?:mails?|messages?) non lus") {
                return done([control(.menu(["Filtrer › Activer le filtre de messages", "Filter › Enable Message Filter"]))], "unread mail")
            }
            if let who = said.match("(?:cherche|trouve|retrouve|recherche)(?: moi)? (?:les |le |mes |un )?(?:mails?|messages?|courriers?) (?:de la |de l |du |des |de |d |sur |a propos de )(.+)")?[1] {
                return done([control(.menu(["Rechercher › Rechercher dans la boîte", "Find › Mailbox Search"])), .type(text: who, into: nil), key("return")], "search in Mail")
            }
        }
        if isWebBrowser(front?.bundleId) {
            if said.matches("(?:copie|copier|prends)(?: moi)? (?:le lien|l adresse|l url)(?: de (?:cette|la) page| du site)?") {
                return done([key("cmd+l"), key("cmd+c"), key("escape")], "link of the page")
            }
            if said.matches("(?:enregistre|sauvegarde|exporte|telecharge|convertis|mets)(?: moi)? (?:cette page|la page|ca|cet article)(?: web)? (?:en|au format) pdf") {
                return done([control(.menu(["Exporter au format PDF…", "Export as PDF…"]))], "page as PDF")
            }
            if app == "com.apple.safari", said.matches("(?:traduis|traduire|mets)(?: moi)? (?:cette page|la page|ca|cet article|le site)(?: en francais)?"), said.plain != "mets ca", said.plain != "mets la page" {
                return done([control(.menu(["Traduction › Traduire en français", "Translation › Translate to French"]))], "page in French")
            }
            if let word = said.match("(?:cherche|trouve|recherche)(?: moi)? le mots? (.+?)(?: (?:dans|sur) (?:cette |la )?(?:page|article))?")?[1] {
                return done([key("cmd+f"), .type(text: word, into: nil), key("return")], "word in the page")
            }
        }
        if elements.contains(where: { $0.role == "AXTextArea" }), !isWebBrowser(front?.bundleId), app != "com.apple.finder" { return text(said) }
        return nil
    }

    /// "Il y a combien de mots sur cette page ?", not "en français".
    private static func asksForWords(_ said: Said) -> Bool {
        let thing = "(?:page|texte|article|lettre|document|mail|message|note|site|pdf)(?: web)?"
        let here = "(?: (?:sur|dans|de|du|a|en)(?: (?:cette|cet|ce|la|le|l|ma|mon))? ?(?:\(thing)|tout|total)| ici| la| au total| en tout| tout ca| tout ce texte)*"
        return said.matches("(?:(?:il )?y a(?: t il)? |ca fait |j ai (?:ecrit )?)?combien de mots(?: (?:il )?y a(?: t il)?| ca fait| j ai ecrits?| (?:contient|fait|compte) (?:cette|cet|ce|la|le|l|ma|mon) ?\(thing))?\(here)")
            || said.matches("(?:cette|cet|ce|la|le|l|ma|mon) ?\(thing) (?:fait|contient|compte|a) combien de mots")
            || said.matches("(?:il|elle|ca) (?:fait|contient|compte|a) combien de mots(?: (?:en tout|au total|cette|cet|ce|la|le|l|ma|mon))*(?: ?\(thing))?")
            || said.matches("(?:compte|compter|donne|dis)(?: moi)? (?:le nombre de |les )mots\(here)|(?:quel est |c est quoi )?le nombre de mots\(here)")
    }

    // MARK: Files

    private static func files(_ said: Said, elements: [Element]) -> InstantPlan? {
        let names = elements.map(\.label)
        func here(_ words: String) -> Bool { !FileNames.matching(words, in: names).isEmpty }
        // "Cette facture" is the one already selected, not a name.
        let file = "(?!(?:ce|cet|cette|ces) )(?:le |la |les |l |mon |ma |mes )?(.+?)"
        if let look = said.match("(?:affiche|mets|montre|passe)(?: moi)?(?: (?:ca|tout|les|(?:les |mes )?(?:fichiers|documents|dossiers)))? (?:en|par) (listes?|icones?|colonnes?)")?[1] {
            let title = French.plain(look)[0].hasPrefix("l") ? ("Par liste", "as List") : French.plain(look)[0].hasPrefix("i") ? ("Par icônes", "as Icons") : ("Par colonnes", "as Columns")
            return done([control(.menu([title.0, title.1]))], "look of the folder")
        }
        // Sorted, the biggest comes first: sizes read off the screen mislead a small model.
        if said.matches("(?:c est quoi|quel est|montre(?: moi)?|trouve) (?:le |les )(?:fichiers?|documents?) les? plus (?:lourds?|gros|volumineux)(?: ici| du dossier)?|qu est ce qui prend (?:le plus )?de (?:la )?place(?: ici)?") {
            return done([control(.menu(["Trier par › Taille", "Sort By › Size"]))], "biggest first")
        }
        if let by = said.match("(?:trie|trier|classe|range|ordonne)(?: moi)?(?: (?:ca|tout|les|(?:les |mes )?(?:fichiers|documents|dossiers)))? par (date|nom|taille|type|ordre alphabetique)(?: de modification)?")?[1] {
            let title = ["date": ("Date de modification", "Date Modified"), "taille": ("Taille", "Size"), "type": ("Type", "Kind")][French.plain(by).first ?? ""] ?? ("Nom", "Name")
            return done([control(.menu(["Trier par › \(title.0)", "Sort By › \(title.1)"]))], "sort files")
        }
        if let hit = said.match("(?:mets|range|regroupe|deplace|rassemble|classe)(?: moi)? (?:toutes |tous )?(?:les |mes )(.+) dans un (?:nouveau )?dossier(?: (?:qui s appelle|appele|nomme|intitule))? ?(.+)?"), let what = hit[1], here(what) {
            let folder = hit[2] ?? what
            return done([control(.select(what, .all)), control(.group(folder.prefix(1).uppercased() + folder.dropFirst()))], "files into a folder")
        }
        if let hit = said.match("(?:renomme|renommer) \(file) en (.+)"), let what = hit[1], let name = hit[2] {
            if ["ca", "fichier", "dossier", "document", "photo", "image", "selection"].contains(French.plain(what).joined(separator: " ")) { return done([control(.rename(name))], "rename") }
            if here(what) { return done([control(.select(what, .one)), control(.rename(name))], "rename") }
            // "Le dossier Impôts" is called "Impôts".
            let bare = what.replacingOccurrences(of: "^(?:dossier|fichier|document|photo|image|scan) (?=\\S)", with: "", options: [.regularExpression, .caseInsensitive])
            if bare != what, here(bare) { return done([control(.select(bare, .one)), control(.rename(name))], "rename") }
        }
        if let name = said.match("(?:renomme|renommer) (?:le|la|l|ca|ce fichier|ce dossier|ce document)(?: en)? (?!(?:dossier|fichier|document|photo|image|scan) )(.+)")?[1] { return done([control(.rename(name))], "rename") }
        if let what = said.match("(?:selectionne|selectionner|choisis) (?:toutes |tous )(?:les |mes )(.+)")?[1], here(what) { return done([control(.select(what, .all))], "select files") }
        if let what = said.match("(?:selectionne|selectionner|choisis) \(file)")?[1], here(what) { return done([control(.select(what, .one))], "select a file") }
        let acts: [(String, [PlannedAction], Bool?)] = [
            ("(?:fais|faire)(?: moi)? une (?:copie|sauvegarde) (?:de la |de l |du |des |de |d )?(.+)|(?:duplique|dupliquer) \(file)", [control(.menu(["Dupliquer", "Duplicate"]))], nil),
            ("(?:compresse|compresser|zippe|zipper) \(file)", [control(.menu(["Compresser", "Compress"]))], nil),
            ("(?:mets|jette|envoie|deplace|supprime) \(file)(?: (?:a|dans) la (?:corbeille|poubelle))|(?:supprime|jette) \(file)", [key("cmd+delete")], true),
            ("(?:ouvre|ouvrir)(?: moi)? \(file)", [key("cmd+o")], nil),
        ]
        for (pattern, steps, asks) in acts {
            guard let what = said.match(pattern)?.dropFirst().compactMap({ $0 }).first, here(what), !FileNames.words(what).contains("derniere"), !FileNames.words(what).contains("dernier") else { continue }
            return done([control(.select(what, asks == true ? .binned : .one))] + steps, "a file by its name", asks: asks)
        }
        return nil
    }

    private static func latest(_ said: Said) -> InstantPlan? {
        let opens = "(?:ouvre|ouvrir|montre|affiche)(?: moi)? "
        if said.matches(opens + "(?:la |ma )derniere (?:capture(?: d ecran)?|copie d ecran)") {
            let desktop = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Desktop", isDirectory: true)
            return done([.openURL(url: desktop.absoluteString, browser: nil), control(.select("capture écran", .latest)), key("cmd+o")], "last screenshot")
        }
        if said.matches(opens + "(?:le |mon )dernier (?:fichier|document|telechargement|truc)(?: que j ai)?(?: telecharge)?"), said.plain.contains("telecharge") {
            let downloads = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads", isDirectory: true)
            return done([.openURL(url: downloads.absoluteString, browser: nil), control(.menu(["Trier par › Date de l’ajout", "Sort By › Date Added"])), control(.select("*", .latest)), key("cmd+o")], "last download")
        }
        return nil
    }

    // MARK: Windows

    private static func windows(_ said: Said) -> InstantPlan? {
        let side = "(?:a|sur la|sur le cote) (gauche|droite)(?: de l ecran)?"
        func place(_ word: String?) -> MacControl.Place { word.map { French.plain($0) == ["gauche"] } == true ? .left : .right }
        if let hit = said.match("(?:mets|place|affiche|ouvre|range)(?: moi)? (.+?) \(side) et (.+?) \(side)"),
            let one = hit[1].flatMap({ AppIndex.shared.resolve($0).singleApp }), let two = hit[3].flatMap({ AppIndex.shared.resolve($0).singleApp }), one.bundleId != two.bundleId {
            return done([.open(app: two), .open(app: one), control(.arrange([one.bundleId: place(hit[2]), two.bundleId: place(hit[4])]))], "side by side")
        }
        if let hit = said.match("(?:mets|place|affiche|ouvre)(?: moi)? (.+?) et (.+?) cote a cote"),
            let one = hit[1].flatMap({ AppIndex.shared.resolve($0).singleApp }), let two = hit[2].flatMap({ AppIndex.shared.resolve($0).singleApp }), one.bundleId != two.bundleId {
            return done([.open(app: two), .open(app: one), control(.arrange([one.bundleId: .left, two.bundleId: .right]))], "side by side")
        }
        let this = "(?:ca|(?:cette |la |ma )?fenetre)"
        if let hit = said.match("(?:mets|place|deplace|range|colle|cale)(?: moi)? \(this) \(side)") { return done([control(.arrange(["": place(hit[1])]))], "window on a side") }
        if said.matches("(?:mets|agrandis|affiche)(?: moi)? \(this)(?: (?:en grand|sur tout l ecran|au maximum|a fond))"), !said.plain.hasPrefix("mets ca") { return done([control(.arrange(["": .full]))], "large window") }
        return nil
    }

    // MARK: Pages and text

    private static func pages(_ said: Said, title: String?) -> InstantPlan? {
        if let turn = said.match("(?:tourne|pivote|fais pivoter|retourne)(?: moi)? (?:la |cette |le |ce )?(?:page|image|photo|document|pdf)(?: (?:dans l autre sens|(?:a|vers la) (droite|gauche)))?") {
            return done([control(.menu(turn[1].map { French.plain($0) == ["gauche"] } == true ? ["Outils › Rotation à gauche", "Tools › Rotate Left"] : ["Outils › Rotation à droite", "Tools › Rotate Right"]))], "turn the page")
        }
        if said.matches("(?:envoie|envoyer|partage)(?: moi)? (?:ce |cette |le |la )(?:document|pdf|fichier|facture|image|photo) (?:par|dans un) e? ?mail") {
            return done([control(.menu(["Partager › Mail", "Share › Mail"]))], "document in a mail")
        }
        let goes = "(?:va|vas|aller|reviens|retourne|passe|saute|montre|affiche)(?: moi)? (?:a |sur )?(?:la )?"
        let page: String
        if said.matches(goes + "premiere page|(?:reviens|retourne|va) au (?:debut|depart)") { page = "1" }
        else if said.matches(goes + "derniere page|va a la fin"), let last = title?.split(whereSeparator: { !$0.isNumber }).last, title?.contains(" sur ") == true || title?.contains(" of ") == true { page = String(last) }
        else if let number = said.match(goes + "page (\\d+)")?[1] { page = number }
        else { return nil }
        return done([control(.menu(["Aller à la page…", "Go to Page…"])), .type(text: page, into: nil), key("return")], "page of the document")
    }

    private static func text(_ said: Said) -> InstantPlan? {
        let whole = "(?:ce |le |mon |tout le |ma |la |cette )?(?:texte|lettre|message|document|note|mail)"
        if said.matches("(?:corrige|corriger|verifie|enleve)(?: moi)?(?: (?:les|mes))? (?:fautes?|orthographe|l orthographe|erreurs)(?: (?:d orthographe|dans|de|du)(?: .+)?)?|corrige(?: moi)? (?:ca|\(whole))") { return done([control(.proofread)], "spelling") }
        if let hit = said.match("(?:remplace|remplacer|change) (.+?) par (.+)"), let old = hit[1], let new = hit[2] { return done([control(.replace(old, new))], "replace a word") }
        if said.matches("(?:copie|copier) (?:tout(?: le texte)?|\(whole))") { return done([key("cmd+a"), key("cmd+c")], "copy it all") }
        return nil
    }
}
